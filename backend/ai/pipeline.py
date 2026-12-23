"""AI Pipeline: pose extraction, similarity analysis, scoring, and coaching report generation."""

import json
import math
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable

import numpy as np

AI_MODEL_VERSION = "mediapipe-0.10.35-tasks-primary-athlete"
_POSE_MODEL_PATH = Path(__file__).parent / "models" / "pose_landmarker_lite.task"
GPT_PROMPT_VERSION = "v1.0"

DEFAULT_WEIGHTS = {
    "similarity": 0.25,
    "footwork": 0.15,
    "timing": 0.15,
    "balance": 0.10,
    "alignment": 0.10,
    "technique": 0.15,
    "motion_quality": 0.10,
}

JOINT_INDICES = {
    "left_ankle": 27, "right_ankle": 28,
    "left_knee": 25, "right_knee": 26,
    "left_hip": 23, "right_hip": 24,
    "left_shoulder": 11, "right_shoulder": 12,
    "left_elbow": 13, "right_elbow": 14,
    "left_wrist": 15, "right_wrist": 16,
    "nose": 0,
}

# MediaPipe Pose 33-landmark left/right pairs (swap when horizontally mirroring).
_POSE_LR_PAIRS = (
    (1, 4), (2, 5), (3, 6), (7, 8), (9, 10),
    (11, 12), (13, 14), (15, 16), (17, 18), (19, 20), (21, 22),
    (23, 24), (25, 26), (27, 28), (29, 30), (31, 32),
)


@dataclass
class PoseFrame:
    landmarks: np.ndarray  # shape (33, 3) x,y,visibility (image space)
    timestamp: float
    world_landmarks: np.ndarray | None = None  # optional (33, 3) world x,y,z meters


@dataclass
class AnalysisResult:
    overall_score: float
    similarity_score: float
    footwork_score: float
    timing_score: float
    balance_score: float
    body_alignment_score: float
    technique_score: float
    motion_quality_score: float
    user_poses: list[dict] = field(default_factory=list)
    reference_poses: list[dict] = field(default_factory=list)
    frame_markers: dict = field(default_factory=dict)


# Calibrated against coach-labeled pairs: similar clips ~70–90, mismatched ~15–40.
_DISTANCE_SHARPNESS = 9.2
_VISIBILITY_MIN = 0.45


def _mp_landmarks_to_array(landmarks) -> np.ndarray:
    return np.array(
        [[p.x, p.y, getattr(p, "visibility", getattr(p, "presence", 1.0))] for p in landmarks],
        dtype=float,
    )


def _pose_hip_center(lm: np.ndarray) -> np.ndarray:
    return (lm[JOINT_INDICES["left_hip"], :2] + lm[JOINT_INDICES["right_hip"], :2]) / 2.0


def _pose_athlete_score(lm: np.ndarray, *, prev_lm: np.ndarray | None = None, selected_hip: np.ndarray | None = None) -> float:
    """
    Prefer the main moving athlete over sideline staff (e.g. cricket umpire).
    Higher = larger in frame, more central, and more motion vs prior frame.
    """
    if lm.shape[0] < 29:
        return -1.0
    vis = lm[:, 2] >= 0.25
    if int(vis.sum()) < 8:
        return -1.0

    pts = lm[vis, :2]
    width = float(pts[:, 0].max() - pts[:, 0].min())
    height = float(pts[:, 1].max() - pts[:, 1].min())
    area = max(0.0, width * height)

    hip = _pose_hip_center(lm)
    shoulder = (lm[JOINT_INDICES["left_shoulder"], :2] + lm[JOINT_INDICES["right_shoulder"], :2]) / 2.0
    torso = float(np.linalg.norm(shoulder - hip))
    if torso < 1e-4:
        return -1.0

    # Central athletes score higher; umpires often stand on the edge.
    cx, cy = float(pts[:, 0].mean()), float(pts[:, 1].mean())
    center = 1.0 - min(1.0, float(np.hypot(cx - 0.5, cy - 0.55)) / 0.75)

    # Motion vs previous frame (bowler moves a lot; umpire is nearly still).
    motion = 0.0
    if prev_lm is not None and prev_lm.shape == lm.shape:
        # Match by nearest prior hip, then measure joint travel.
        motion = float(np.linalg.norm(lm[:, :2] - prev_lm[:, :2])) / max(1, lm.shape[0])

    score = area * 3.0 + torso * 5.0 + center * 2.0 + motion * 12.0

    # Stick to the previously chosen athlete unless another is clearly better.
    if selected_hip is not None:
        prox = float(np.linalg.norm(hip - selected_hip))
        if prox < 0.12:
            score += 2.0
        elif prox > 0.35:
            score -= 0.8
    return score


def _select_primary_pose_index(
    pose_landmarks_list: list,
    *,
    prev_candidates: list[np.ndarray],
    selected_hip: np.ndarray | None,
) -> int:
    best_i = 0
    best_score = -1e9
    for i, landmarks in enumerate(pose_landmarks_list):
        lm = _mp_landmarks_to_array(landmarks)
        prev_lm = None
        if prev_candidates:
            hip = _pose_hip_center(lm)
            dists = [float(np.linalg.norm(hip - _pose_hip_center(p))) for p in prev_candidates]
            prev_lm = prev_candidates[int(np.argmin(dists))]
        score = _pose_athlete_score(lm, prev_lm=prev_lm, selected_hip=selected_hip)
        if score > best_score:
            best_score = score
            best_i = i
    return best_i


def _extract_poses_mediapipe(
    video_path: Path,
    target_fps: float = 15.0,
    on_progress: Callable[[int], None] | None = None,
    boost_windows: list[tuple[float, float]] | None = None,
) -> list[PoseFrame]:
    """Extract poses using MediaPipe Tasks API (0.10+). Legacy mp.solutions.pose was removed."""
    import cv2
    import mediapipe as mp
    from mediapipe.tasks import python as mp_tasks
    from mediapipe.tasks.python import vision

    if not _POSE_MODEL_PATH.exists():
        raise FileNotFoundError(
            f"Pose model not found at {_POSE_MODEL_PATH}. "
            "Download pose_landmarker_lite.task from Google MediaPipe models."
        )

    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        return []

    native_fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
    frame_interval = max(1, int(round(native_fps / target_fps)))
    boost_interval = max(1, int(round(native_fps / min(30.0, target_fps * 2))))
    poses: list[PoseFrame] = []
    frame_idx = 0
    last_timestamp_ms = -1
    prev_candidates: list[np.ndarray] = []
    selected_hip: np.ndarray | None = None

    options = vision.PoseLandmarkerOptions(
        base_options=mp_tasks.BaseOptions(model_asset_path=str(_POSE_MODEL_PATH)),
        running_mode=vision.RunningMode.VIDEO,
        # Detect several people, then pick the main moving athlete (not umpire/staff).
        num_poses=4,
        min_pose_detection_confidence=0.45,
        min_pose_presence_confidence=0.45,
        min_tracking_confidence=0.45,
    )

    def _in_boost(t: float) -> bool:
        if not boost_windows:
            return False
        for a, b in boost_windows:
            if a <= t <= b:
                return True
        return False

    with vision.PoseLandmarker.create_from_options(options) as landmarker:
        while cap.isOpened():
            ret, frame = cap.read()
            if not ret:
                break
            t_sec = frame_idx / native_fps
            interval = boost_interval if _in_boost(t_sec) else frame_interval
            if frame_idx % interval == 0:
                rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
                mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb)
                timestamp_ms = int(cap.get(cv2.CAP_PROP_POS_MSEC))
                if timestamp_ms <= last_timestamp_ms:
                    timestamp_ms = last_timestamp_ms + 33
                last_timestamp_ms = timestamp_ms

                result = landmarker.detect_for_video(mp_image, timestamp_ms)
                if result.pose_landmarks:
                    idx = _select_primary_pose_index(
                        list(result.pose_landmarks),
                        prev_candidates=prev_candidates,
                        selected_hip=selected_hip,
                    )
                    landmarks = result.pose_landmarks[idx]
                    lm = _mp_landmarks_to_array(landmarks)
                    world = None
                    worlds = getattr(result, "pose_world_landmarks", None)
                    if worlds and idx < len(worlds):
                        wl = worlds[idx]
                        world = np.array([[p.x, p.y, p.z] for p in wl], dtype=float)
                    timestamp = frame_idx / native_fps
                    poses.append(PoseFrame(landmarks=lm, timestamp=timestamp, world_landmarks=world))
                    selected_hip = _pose_hip_center(lm)
                    prev_candidates = [_mp_landmarks_to_array(p) for p in result.pose_landmarks]

                if on_progress and total_frames > 0:
                    on_progress(min(99, int(frame_idx / total_frames * 100)))
            frame_idx += 1

    cap.release()
    if on_progress:
        on_progress(100)
    return poses


def extract_poses(
    video_path: Path,
    on_progress: Callable[[int], None] | None = None,
    boost_windows: list[tuple[float, float]] | None = None,
) -> list[PoseFrame]:
    return _extract_poses_mediapipe(video_path, on_progress=on_progress, boost_windows=boost_windows)


def _normalize_poses(poses: list[PoseFrame]) -> list[np.ndarray]:
    """
    Hip-center, scale by torso length, and rotate upright so camera side/tilt
    does not dominate the comparison — only body shape and motion remain.
    Low-visibility joints are zeroed so they do not pollute DTW/scoring.
    """
    normalized = []
    for pf in poses:
        lm = pf.landmarks.copy()
        vis = lm[:, 2]
        hip_center = (lm[JOINT_INDICES["left_hip"]][:2] + lm[JOINT_INDICES["right_hip"]][:2]) / 2
        shoulder_center = (lm[JOINT_INDICES["left_shoulder"]][:2] + lm[JOINT_INDICES["right_shoulder"]][:2]) / 2
        torso = shoulder_center - hip_center
        torso_len = float(np.linalg.norm(torso))
        if torso_len < 1e-6:
            torso_len = 1.0
        # Upright rotation
        angle = math.atan2(float(torso[0]), float(torso[1]))
        cos_a, sin_a = math.cos(-angle), math.sin(-angle)
        rot = np.array([[cos_a, -sin_a], [sin_a, cos_a]])
        xy = (lm[:, :2] - hip_center) / torso_len
        xy = xy @ rot.T
        # Visibility gate: drop unreliable joints from the shape vector
        for i in range(len(xy)):
            if vis[i] < _VISIBILITY_MIN:
                xy[i] = 0.0
        normalized.append(xy.flatten())
    return normalized


def _mirror_landmarks(lm: np.ndarray) -> np.ndarray:
    """Flip pose horizontally in image space and swap anatomical left/right."""
    out = lm.copy()
    out[:, 0] = 1.0 - out[:, 0]
    for left_i, right_i in _POSE_LR_PAIRS:
        out[[left_i, right_i]] = out[[right_i, left_i]].copy()
    return out


def _mirror_pose_frames(poses: list[PoseFrame]) -> list[PoseFrame]:
    out = []
    for p in poses:
        world = None
        if p.world_landmarks is not None:
            w = p.world_landmarks.copy()
            w[:, 0] = -w[:, 0]
            for left_i, right_i in _POSE_LR_PAIRS:
                w[[left_i, right_i]] = w[[right_i, left_i]].copy()
            world = w
        out.append(PoseFrame(landmarks=_mirror_landmarks(p.landmarks), timestamp=p.timestamp, world_landmarks=world))
    return out


def _facing_sign(poses: list[PoseFrame]) -> float:
    """
    Combined facing cue in roughly [-1, 1].
    Uses shoulders + nose-vs-hips so both front and profile shots work when
    athletes are filmed from the left or right side of the frame.
    """
    if not poses:
        return 0.0
    step = max(1, len(poses) // 20)
    shoulder_vals: list[float] = []
    nose_vals: list[float] = []
    for p in poses[::step]:
        lm = p.landmarks
        ls, rs = lm[JOINT_INDICES["left_shoulder"]], lm[JOINT_INDICES["right_shoulder"]]
        lh, rh = lm[JOINT_INDICES["left_hip"]], lm[JOINT_INDICES["right_hip"]]
        nose = lm[JOINT_INDICES["nose"]]
        if ls[2] >= 0.25 or rs[2] >= 0.25:
            shoulder_vals.append(float(rs[0] - ls[0]))
        hip_x = (lh[0] + rh[0]) / 2
        if nose[2] >= 0.25:
            nose_vals.append(float(nose[0] - hip_x))
    parts: list[float] = []
    if shoulder_vals:
        parts.append(float(np.median(shoulder_vals)))
    if nose_vals:
        parts.append(float(np.median(nose_vals)))
    if not parts:
        return 0.0
    return float(np.mean(parts))


def _canonicalize_facing(poses: list[PoseFrame]) -> tuple[list[PoseFrame], bool]:
    """Mirror a clip so facing cue is non-negative (shared camera convention)."""
    if _facing_sign(poses) < 0:
        return _mirror_pose_frames(poses), True
    return poses, False


def _pose_probe_distance(user_poses: list[PoseFrame], ref_poses: list[PoseFrame]) -> float:
    """Cheap DTW distance on a subsample — used to pick the best viewpoint."""
    if len(user_poses) < 2 or len(ref_poses) < 2:
        return 1e9
    su = max(1, len(user_poses) // 24)
    sr = max(1, len(ref_poses) // 24)
    un = _normalize_poses(user_poses[::su])
    rn = _normalize_poses(ref_poses[::sr])
    dist, _ = _dtw_align(un, rn)
    return float(dist)


def _align_facing(
    user_poses: list[PoseFrame],
    ref_poses: list[PoseFrame],
) -> tuple[list[PoseFrame], list[PoseFrame], bool, bool, dict[str, Any]]:
    """
    Viewpoint-invariant alignment: athletes on the left or right of frame,
    facing either way, are mapped into a shared body orientation before DTW.

    1. Canonicalize each clip's facing independently.
    2. Probe original vs remirrored user against the canonical reference and
       keep whichever movement match is better (handles ambiguous profiles).
    """
    user_c, user_canon_mirrored = _canonicalize_facing(user_poses)
    ref_c, ref_canon_mirrored = _canonicalize_facing(ref_poses)
    user_remirror = _mirror_pose_frames(user_c)

    d_canon = _pose_probe_distance(user_c, ref_c)
    d_remirror = _pose_probe_distance(user_remirror, ref_c)

    # Prefer remirror only when it is meaningfully better (ambiguous / still opposite).
    use_remirror = d_remirror < d_canon * 0.98
    user_out = user_remirror if use_remirror else user_c
    # Net user mirror relative to the original uploaded clip.
    user_net_mirrored = user_canon_mirrored != use_remirror

    meta = {
        "facing_aligned": True,
        "side_invariant": True,
        "user_mirrored": user_net_mirrored,
        "reference_mirrored": ref_canon_mirrored,
        "user_facing_sign": round(_facing_sign(user_poses), 4),
        "reference_facing_sign": round(_facing_sign(ref_poses), 4),
        "facing_probe_canonical": round(d_canon, 4),
        "facing_probe_remirror": round(d_remirror, 4),
        "facing_probe_original": round(d_canon, 4),
        "facing_probe_mirrored": round(d_remirror if use_remirror else d_canon, 4),
    }
    return user_out, ref_c, user_net_mirrored, ref_canon_mirrored, meta


def _joint_angle_match(
    user_poses: list[PoseFrame],
    ref_poses: list[PoseFrame],
    dtw_path: list[tuple[int, int]],
) -> float:
    """
    Side-robust similarity from joint angles (flexion), which stay meaningful
    after left/right filming once facing is aligned.
    """
    if not dtw_path or not user_poses or not ref_poses:
        return 0.0
    keys = ["left_elbow", "right_elbow", "left_knee", "right_knee", "left_hip", "right_hip"]
    tols = {"left_elbow": 18, "right_elbow": 18, "left_knee": 22, "right_knee": 22, "left_hip": 18, "right_hip": 18}
    step = max(1, len(dtw_path) // 40)
    scores: list[float] = []
    for ui, ri in dtw_path[::step]:
        if ui >= len(user_poses) or ri >= len(ref_poses):
            continue
        ua = _pose_joint_angles(user_poses[ui])
        ra = _pose_joint_angles(ref_poses[ri])
        frame_scores = []
        for k in keys:
            diff = abs(ua.get(k, 0) - ra.get(k, 0))
            frame_scores.append(max(0.0, 100.0 - diff / tols[k] * 100.0))
        if frame_scores:
            scores.append(float(np.mean(frame_scores)))
    return round(float(np.mean(scores)), 1) if scores else 0.0


def _compute_angle(a: np.ndarray, b: np.ndarray, c: np.ndarray) -> float:
    ba = a - b
    bc = c - b
    cos_angle = np.dot(ba, bc) / (np.linalg.norm(ba) * np.linalg.norm(bc) + 1e-8)
    return float(np.degrees(np.arccos(np.clip(cos_angle, -1, 1))))


def _joint_angles(lm: np.ndarray) -> dict[str, float]:
    def pt(idx: int) -> np.ndarray:
        # Prefer 3D world coords when z is present (shape N,3 without visibility semantics).
        if lm.shape[1] >= 3 and float(np.max(np.abs(lm[:, 2]))) > 0.05 and float(np.mean(lm[:, 2])) < 0.9:
            return lm[idx, :3]
        return lm[idx, :2]

    return {
        "left_elbow": _compute_angle(pt(11), pt(13), pt(15)),
        "right_elbow": _compute_angle(pt(12), pt(14), pt(16)),
        "left_knee": _compute_angle(pt(23), pt(25), pt(27)),
        "right_knee": _compute_angle(pt(24), pt(26), pt(28)),
        "left_hip": _compute_angle(pt(11), pt(23), pt(25)),
        "right_hip": _compute_angle(pt(12), pt(24), pt(26)),
    }


def _pose_joint_angles(pose: PoseFrame) -> dict[str, float]:
    """Use world landmarks for angles when available (more camera-invariant)."""
    if pose.world_landmarks is not None and pose.world_landmarks.shape[0] >= 29:
        return _joint_angles(pose.world_landmarks)
    return _joint_angles(pose.landmarks)


def _resample_seq(seq: list[np.ndarray], target_len: int) -> list[np.ndarray]:
    if not seq or target_len <= 0:
        return []
    return [seq[int(i * len(seq) / target_len)] for i in range(target_len)]


def _timestamp_to_index(poses: list[PoseFrame], t: float) -> int:
    """Map a timestamp (seconds) to the nearest pose frame index."""
    if not poses:
        return 0
    best_i = 0
    best_d = abs(poses[0].timestamp - t)
    for i, pf in enumerate(poses):
        d = abs(pf.timestamp - t)
        if d < best_d:
            best_d = d
            best_i = i
    return best_i


def _keyframe_label_times(side: dict[str, Any]) -> list[tuple[str, float]]:
    """Return ordered (label, seconds) for start / optional impact / end."""
    def _sec(value: Any, default: float = 0.0) -> float:
        try:
            return float(value)
        except (TypeError, ValueError):
            return default

    labels: list[tuple[str, float]] = [("start", _sec(side.get("start"), 0.0))]
    impact = side.get("impact")
    if impact is not None and str(impact).strip() != "":
        labels.append(("impact", _sec(impact)))
    labels.append(("end", _sec(side.get("end"), labels[0][1] + 0.5)))
    return labels


def _align_with_keyframes(
    user_poses: list[PoseFrame],
    ref_poses: list[PoseFrame],
    user_norm: list[np.ndarray],
    ref_norm: list[np.ndarray],
    keyframes: dict[str, Any],
) -> tuple[
    list[PoseFrame],
    list[PoseFrame],
    list[np.ndarray],
    list[np.ndarray],
    float,
    list[tuple[int, int]],
    dict[str, Any],
]:
    """
    Crop both sequences to manual start–end windows, piecewise-sync between
    matching keyframes, then DTW-refine within each segment.
    """
    user_side = keyframes.get("user") or {}
    ref_side = keyframes.get("reference") or {}
    user_labels = _keyframe_label_times(user_side)
    ref_labels = _keyframe_label_times(ref_side)

    user_idxs = [(lab, _timestamp_to_index(user_poses, t)) for lab, t in user_labels]
    ref_idxs = [(lab, _timestamp_to_index(ref_poses, t)) for lab, t in ref_labels]

    # Ensure strictly increasing indices after nearest-frame mapping.
    def _enforce_increasing(pairs: list[tuple[str, int]], n: int) -> list[tuple[str, int]]:
        fixed: list[tuple[str, int]] = []
        last = -1
        for lab, idx in pairs:
            idx = max(0, min(n - 1, idx))
            if idx <= last:
                idx = min(n - 1, last + 1)
            fixed.append((lab, idx))
            last = idx
        return fixed

    user_idxs = _enforce_increasing(user_idxs, len(user_poses))
    ref_idxs = _enforce_increasing(ref_idxs, len(ref_poses))

    u0, u1 = user_idxs[0][1], user_idxs[-1][1]
    r0, r1 = ref_idxs[0][1], ref_idxs[-1][1]
    if u1 <= u0 or r1 <= r0:
        # Degenerate window — fall back to full-clip DTW.
        dtw, path = _dtw_align(user_norm, ref_norm)
        return user_poses, ref_poses, user_norm, ref_norm, dtw, path, {
            "alignment_mode": "dtw_full",
            "keyframes": keyframes,
            "keyframe_fallback": "degenerate_window",
        }

    user_poses_c = user_poses[u0 : u1 + 1]
    ref_poses_c = ref_poses[r0 : r1 + 1]
    user_norm_c = user_norm[u0 : u1 + 1]
    ref_norm_c = ref_norm[r0 : r1 + 1]

    user_seg = [(lab, idx - u0) for lab, idx in user_idxs]
    ref_seg = [(lab, idx - r0) for lab, idx in ref_idxs]

    path: list[tuple[int, int]] = []
    segment_dists: list[float] = []
    segment_meta: list[dict[str, Any]] = []

    for i in range(len(user_seg) - 1):
        us, ue = user_seg[i][1], user_seg[i + 1][1]
        rs, re = ref_seg[i][1], ref_seg[i + 1][1]
        seg_u = user_norm_c[us : ue + 1]
        seg_r = ref_norm_c[rs : re + 1]
        if len(seg_u) < 2 or len(seg_r) < 2:
            # Linear map for tiny segments
            n = max(len(seg_u), len(seg_r), 1)
            for j in range(n):
                ui = us + min(len(seg_u) - 1, int(j * len(seg_u) / n)) if seg_u else us
                ri = rs + min(len(seg_r) - 1, int(j * len(seg_r) / n)) if seg_r else rs
                path.append((ui, ri))
            segment_dists.append(0.0)
            segment_meta.append({
                "from": user_seg[i][0],
                "to": user_seg[i + 1][0],
                "mode": "linear",
                "user_frames": len(seg_u),
                "ref_frames": len(seg_r),
            })
            continue

        dist, seg_path = _dtw_align(seg_u, seg_r)
        segment_dists.append(dist)
        for ui, ri in seg_path:
            path.append((us + ui, rs + ri))
        segment_meta.append({
            "from": user_seg[i][0],
            "to": user_seg[i + 1][0],
            "mode": "dtw",
            "dtw_distance": round(dist, 4),
            "user_frames": len(seg_u),
            "ref_frames": len(seg_r),
        })

    # Deduplicate consecutive identical pairs from segment joins.
    deduped: list[tuple[int, int]] = []
    for pair in path:
        if not deduped or deduped[-1] != pair:
            deduped.append(pair)
    path = deduped

    overall_dtw = float(np.mean(segment_dists)) if segment_dists else 1.0
    meta = {
        "alignment_mode": "keyframe_dtw",
        "keyframes": keyframes,
        "user_window": {"start_idx": u0, "end_idx": u1},
        "reference_window": {"start_idx": r0, "end_idx": r1},
        "segments": segment_meta,
    }
    return user_poses_c, ref_poses_c, user_norm_c, ref_norm_c, overall_dtw, path, meta


def _dtw_align(seq_a: list[np.ndarray], seq_b: list[np.ndarray]) -> tuple[float, list[tuple[int, int]]]:
    """Return normalized DTW distance and warping path (user_idx, ref_idx)."""
    min_len = min(len(seq_a), len(seq_b))
    if min_len == 0:
        return 1.0, []
    a = _resample_seq(seq_a, min_len)
    b = _resample_seq(seq_b, min_len)
    try:
        from fastdtw import fastdtw
        from scipy.spatial.distance import euclidean

        dist, path = fastdtw(a, b, dist=euclidean)
        mapped = [
            (int(ui * (len(seq_a) - 1) / max(min_len - 1, 1)), int(ri * (len(seq_b) - 1) / max(min_len - 1, 1)))
            for ui, ri in path
        ]
        return dist / min_len, mapped
    except Exception:
        path = [(int(i * len(seq_a) / min_len), int(i * len(seq_b) / min_len)) for i in range(min_len)]
        total = sum(np.linalg.norm(a[i] - b[i]) for i in range(min_len))
        return total / min_len, path


def _dtw_distance(seq_a: list[np.ndarray], seq_b: list[np.ndarray]) -> float:
    dist, _ = _dtw_align(seq_a, seq_b)
    return dist


def _distance_to_match_pct(dist: float, sharpness: float = _DISTANCE_SHARPNESS) -> float:
    """Convert normalized pose distance to 0-100 match (calibrated sharpness)."""
    return round(max(0.0, 100.0 * math.exp(-sharpness * dist)), 1)


def _frame_match_scores(
    user_norm: list[np.ndarray],
    ref_norm: list[np.ndarray],
    alignment: list[tuple[int, int]],
    user_poses: list[PoseFrame] | None = None,
    ref_poses: list[PoseFrame] | None = None,
) -> list[dict[str, Any]]:
    """Per DTW-aligned frame: progress 0-1, times, and match score 0-100."""
    if not alignment:
        return []
    scores: list[dict[str, Any]] = []
    u_dur = 1.0
    r_dur = 1.0
    u0 = 0.0
    r0 = 0.0
    if user_poses and len(user_poses) > 1:
        u0 = user_poses[0].timestamp
        u_dur = max(0.001, user_poses[-1].timestamp - u0)
    if ref_poses and len(ref_poses) > 1:
        r0 = ref_poses[0].timestamp
        r_dur = max(0.001, ref_poses[-1].timestamp - r0)

    for i, (ui, ri) in enumerate(alignment):
        if ui >= len(user_norm) or ri >= len(ref_norm):
            continue
        dist = float(np.linalg.norm(user_norm[ui] - ref_norm[ri]))
        match_pct = _distance_to_match_pct(dist)
        path_progress = round(i / max(len(alignment) - 1, 1), 4)
        user_time = float(user_poses[ui].timestamp) if user_poses and ui < len(user_poses) else None
        ref_time = float(ref_poses[ri].timestamp) if ref_poses and ri < len(ref_poses) else None
        user_progress = round((user_time - u0) / u_dur, 4) if user_time is not None else path_progress
        ref_progress = round((ref_time - r0) / r_dur, 4) if ref_time is not None else path_progress
        scores.append({
            "progress": path_progress,
            "user_idx": ui,
            "ref_idx": ri,
            "match_pct": match_pct,
            "distance": round(dist, 4),
            "user_time_sec": round(user_time, 3) if user_time is not None else None,
            "ref_time_sec": round(ref_time, 3) if ref_time is not None else None,
            "user_progress": user_progress,
            "ref_progress": ref_progress,
        })
    return scores


def _aggregate_frame_match(frame_scores: list[dict[str, Any]]) -> float:
    """Summary of how closely aligned pose frames actually match."""
    if not frame_scores:
        return 0.0
    pcts = [float(s["match_pct"]) for s in frame_scores]
    median = float(np.median(pcts))
    mean = float(np.mean(pcts))
    p25 = float(np.percentile(pcts, 25))
    return round(0.45 * median + 0.35 * mean + 0.20 * p25, 1)


def _linear_pose_match(user_norm: list[np.ndarray], ref_norm: list[np.ndarray], target_len: int = 60) -> float:
    """Same-time pose comparison (no DTW warping) — unrelated clips score low."""
    n = min(len(user_norm), len(ref_norm))
    if n < 5:
        return 0.0
    u = _resample_seq(user_norm, target_len)
    r = _resample_seq(ref_norm, target_len)
    dists = [float(np.linalg.norm(u[i] - r[i])) for i in range(len(u))]
    mean_d = float(np.mean(dists))
    p75_d = float(np.percentile(dists, 75))
    combined = 0.6 * mean_d + 0.4 * p75_d
    return _distance_to_match_pct(combined, sharpness=12.0)


def _pose_match_score(
    frame_scores: list[dict[str, Any]],
    user_norm: list[np.ndarray],
    ref_norm: list[np.ndarray],
) -> tuple[float, float, float]:
    """Return (combined, aligned, linear) pose match scores from real frame comparison."""
    aligned = _aggregate_frame_match(frame_scores)
    linear = _linear_pose_match(user_norm, ref_norm)
    combined = round(0.72 * aligned + 0.28 * linear, 1)
    return combined, aligned, linear


def _worst_moments(frame_scores: list[dict[str, Any]], limit: int = 8) -> list[dict[str, Any]]:
    if not frame_scores:
        return []
    ranked = sorted(frame_scores, key=lambda x: x["match_pct"])
    seen: set[float] = set()
    worst: list[dict[str, Any]] = []
    for item in ranked:
        p = item["progress"]
        if p in seen:
            continue
        seen.add(p)
        worst.append(item)
        if len(worst) >= limit:
            break
    return worst


def _sample_alignment(alignment: list[tuple[int, int]], max_points: int = 120) -> list[dict[str, int]]:
    if not alignment:
        return []
    if len(alignment) <= max_points:
        return [{"user_idx": u, "ref_idx": r} for u, r in alignment]
    step = len(alignment) / max_points
    return [{"user_idx": alignment[int(i * step)][0], "ref_idx": alignment[int(i * step)][1]} for i in range(max_points)]


def _similarity_score(dtw_dist: float, mean_aligned_dist: float = 0.0, lam: float = 5.5) -> float:
    """Map DTW distance to 0-100; unrelated clips should score well below 50."""
    combined = 0.7 * dtw_dist + 0.3 * mean_aligned_dist
    return round(100 * math.exp(-lam * combined), 1)


def _mean_aligned_distance(user_norm: list[np.ndarray], ref_norm: list[np.ndarray], alignment: list[tuple[int, int]]) -> float:
    if not alignment:
        return 1.0
    dists = []
    for ui, ri in alignment:
        if ui < len(user_norm) and ri < len(ref_norm):
            dists.append(float(np.linalg.norm(user_norm[ui] - ref_norm[ri])))
    return float(np.mean(dists)) if dists else 1.0


def _footwork_score(
    user_poses: list[PoseFrame],
    ref_poses: list[PoseFrame],
    alignment: list[tuple[int, int]] | None = None,
    joint_tolerances: dict | None = None,
) -> float:
    tolerances = {
        "left_knee": 20,
        "right_knee": 20,
        "left_hip": 15,
        "right_hip": 15,
    }
    if joint_tolerances:
        # Map config keys like "knee"/"hip"/"elbow" onto left/right joints.
        for key, val in joint_tolerances.items():
            try:
                tol = float(val)
            except (TypeError, ValueError):
                continue
            k = str(key).lower()
            if k in tolerances:
                tolerances[k] = tol
            elif k in ("knee", "elbow", "hip", "ankle", "shoulder", "wrist"):
                tolerances[f"left_{k}"] = tol
                tolerances[f"right_{k}"] = tol
    scores = []
    pairs = alignment if alignment else [
        (int(i * len(user_poses) / max(min(len(user_poses), len(ref_poses), 30), 1)),
         int(i * len(ref_poses) / max(min(len(user_poses), len(ref_poses), 30), 1)))
        for i in range(min(len(user_poses), len(ref_poses), 30))
    ]
    for ui, ri in pairs[:40]:
        if ui >= len(user_poses) or ri >= len(ref_poses):
            continue
        ua = _pose_joint_angles(user_poses[ui])
        ra = _pose_joint_angles(ref_poses[ri])
        for joint, tol in tolerances.items():
            if joint not in ua or joint not in ra:
                continue
            diff = abs(ua.get(joint, 0) - ra.get(joint, 0))
            scores.append(max(0, 100 - diff / tol * 100))
    return round(float(np.mean(scores)) if scores else 0.0, 1)


def _balance_score(user_poses: list[PoseFrame], ref_poses: list[PoseFrame]) -> float:
    def sway(poses: list[PoseFrame]) -> float:
        xs = [(p.landmarks[JOINT_INDICES["left_shoulder"]][0] + p.landmarks[JOINT_INDICES["right_shoulder"]][0]) / 2 for p in poses]
        return float(np.std(xs)) if xs else 0.0

    user_sway = sway(user_poses)
    ref_sway = sway(ref_poses)
    diff = abs(user_sway - ref_sway)
    return round(max(0, 100 - diff * 500), 1)


def _alignment_score(user_poses: list[PoseFrame], ref_poses: list[PoseFrame], alignment: list[tuple[int, int]] | None = None) -> float:
    scores = []
    pairs = alignment if alignment else [
        (int(i * len(user_poses) / max(min(len(user_poses), len(ref_poses), 20), 1)),
         int(i * len(ref_poses) / max(min(len(user_poses), len(ref_poses), 20), 1)))
        for i in range(min(len(user_poses), len(ref_poses), 20))
    ]
    for ui, ri in pairs[:30]:
        if ui >= len(user_poses) or ri >= len(ref_poses):
            continue
        u_lm = user_poses[ui].landmarks
        r_lm = ref_poses[ri].landmarks
        u_vec = u_lm[JOINT_INDICES["left_shoulder"]][:2] - u_lm[JOINT_INDICES["left_hip"]][:2]
        r_vec = r_lm[JOINT_INDICES["left_shoulder"]][:2] - r_lm[JOINT_INDICES["left_hip"]][:2]
        cos = np.dot(u_vec, r_vec) / (np.linalg.norm(u_vec) * np.linalg.norm(r_vec) + 1e-8)
        scores.append(max(0, float(cos) * 100))
    return round(float(np.mean(scores)) if scores else 0.0, 1)


def _timing_score(user_norm: list[np.ndarray], ref_norm: list[np.ndarray]) -> float:
    min_len = min(len(user_norm), len(ref_norm), 50)
    if min_len < 5:
        return 0.0
    u_vel = [np.linalg.norm(user_norm[i] - user_norm[i - 1]) for i in range(1, min_len)]
    r_vel = [np.linalg.norm(ref_norm[i] - ref_norm[i - 1]) for i in range(1, min_len)]
    corr = float(np.corrcoef(u_vel, r_vel)[0, 1])
    if math.isnan(corr):
        corr = 0.0
    return round(max(0, corr * 100), 1)


def _motion_quality_score(user_norm: list[np.ndarray], ref_norm: list[np.ndarray]) -> float:
    def jerk(seq: list[np.ndarray]) -> float:
        if len(seq) < 3:
            return 0.0
        acc = [np.linalg.norm(seq[i] - 2 * seq[i - 1] + seq[i - 2]) for i in range(2, len(seq))]
        return float(np.mean(acc)) if acc else 0.0

    uj = jerk(user_norm)
    rj = jerk(ref_norm)
    diff = abs(uj - rj)
    return round(max(0, 100 - diff * 1000), 1)


def _technique_score(footwork: float, alignment: float, timing: float) -> float:
    return round(0.4 * footwork + 0.35 * alignment + 0.25 * timing, 1)


def _build_comparison_detail(
    user_poses: list[PoseFrame],
    ref_poses: list[PoseFrame],
    user_norm: list[np.ndarray],
    ref_norm: list[np.ndarray],
    dtw: float,
    timing_score: float,
    dtw_path: list[tuple[int, int]] | None = None,
) -> dict[str, Any]:
    """Detailed joint-angle and timing breakdown using DTW-aligned frame pairs."""
    if not user_poses or not ref_poses:
        return {
            "joint_angles": [],
            "timing": {
                "user_duration_sec": 0,
                "reference_duration_sec": 0,
                "duration_difference_sec": 0,
                "user_peak_time_sec": 0,
                "reference_peak_time_sec": 0,
                "peak_timing_difference_sec": 0,
                "timing_sync_score": timing_score,
                "dtw_distance": round(dtw, 4),
            },
            "timeline_samples": [],
            "key_insights": ["Insufficient pose data for detailed joint comparison."],
        }

    joint_keys = ["left_elbow", "right_elbow", "left_knee", "right_knee", "left_hip", "right_hip"]
    joint_labels = {
        "left_elbow": "Left Elbow",
        "right_elbow": "Right Elbow",
        "left_knee": "Left Knee",
        "right_knee": "Right Knee",
        "left_hip": "Left Hip",
        "right_hip": "Right Hip",
    }
    min_len = max(1, min(len(user_poses), len(ref_poses), 40))

    if dtw_path:
        step = max(1, len(dtw_path) // min_len)
        aligned_pairs = dtw_path[::step][:min_len]
    else:
        aligned_pairs = [
            (int(i * len(user_poses) / min_len), int(i * len(ref_poses) / min_len))
            for i in range(min_len)
        ]

    joint_comparisons: list[dict] = []

    for joint in joint_keys:
        user_angles: list[float] = []
        ref_angles: list[float] = []
        for ui, ri in aligned_pairs:
            if ui >= len(user_poses) or ri >= len(ref_poses):
                continue
            ua = _pose_joint_angles(user_poses[ui])
            ra = _pose_joint_angles(ref_poses[ri])
            user_angles.append(ua.get(joint, 0))
            ref_angles.append(ra.get(joint, 0))
        u_avg = round(float(np.mean(user_angles)), 1)
        r_avg = round(float(np.mean(ref_angles)), 1)
        u_max = round(float(np.max(user_angles)), 1)
        r_max = round(float(np.max(ref_angles)), 1)
        diff = round(u_avg - r_avg, 1)
        tol = 15 if "hip" in joint else 20
        match_pct = round(max(0, 100 - abs(diff) / tol * 100), 1)
        verdict = "matched"
        if abs(diff) >= tol:
            verdict = "too_closed" if diff < 0 else "too_open"
        joint_comparisons.append({
            "joint": joint_labels[joint],
            "user_avg_deg": u_avg,
            "user_peak_deg": u_max,
            "reference_avg_deg": r_avg,
            "reference_peak_deg": r_max,
            "difference_deg": diff,
            "match_pct": match_pct,
            "verdict": verdict,
        })

    user_duration = round(user_poses[-1].timestamp, 2) if user_poses else 0
    ref_duration = round(ref_poses[-1].timestamp, 2) if ref_poses else 0
    duration_diff = round(user_duration - ref_duration, 2)

    def peak_velocity_frame(norm_seq: list[np.ndarray], poses: list[PoseFrame]) -> int:
        if len(norm_seq) < 2 or not poses:
            return 0
        vels = [np.linalg.norm(norm_seq[i] - norm_seq[i - 1]) for i in range(1, len(norm_seq))]
        peak_i = int(np.argmax(vels)) + 1
        frame_ratio = peak_i / max(1, len(norm_seq) - 1)
        return min(len(poses) - 1, int(frame_ratio * (len(poses) - 1)))

    user_peak = peak_velocity_frame(user_norm, user_poses)
    ref_peak = peak_velocity_frame(ref_norm, ref_poses)
    user_peak_time = round(user_poses[user_peak].timestamp, 2) if user_poses else 0
    ref_peak_time = round(ref_poses[ref_peak].timestamp, 2) if ref_poses else 0
    peak_time_diff = round(user_peak_time - ref_peak_time, 2)

    # Sample timeline along DTW-aligned path
    timeline: list[dict] = []
    samples = min(8, len(aligned_pairs))
    for i in range(samples):
        idx = int(i * (len(aligned_pairs) - 1) / max(1, samples - 1)) if samples > 1 else 0
        ui, ri = aligned_pairs[idx]
        if ui >= len(user_poses) or ri >= len(ref_poses):
            continue
        ua = _pose_joint_angles(user_poses[ui])
        ra = _pose_joint_angles(ref_poses[ri])
        timeline.append({
            "phase_pct": round(i / max(1, samples - 1) * 100),
            "user_time_sec": round(user_poses[ui].timestamp, 2),
            "reference_time_sec": round(ref_poses[ri].timestamp, 2),
            "left_knee_user": round(ua.get("left_knee", 0), 1),
            "left_knee_ref": round(ra.get("left_knee", 0), 1),
            "right_knee_user": round(ua.get("right_knee", 0), 1),
            "right_knee_ref": round(ra.get("right_knee", 0), 1),
        })

    insights: list[str] = []
    # Prefer largest movement differences (top diffs for Ekko report).
    ranked = sorted(joint_comparisons, key=lambda x: abs(x["difference_deg"]), reverse=True)
    top_diffs = [jc for jc in ranked if abs(jc["difference_deg"]) >= 5][:5]
    if len(top_diffs) < 3:
        top_diffs = ranked[:5]

    for jc in top_diffs:
        diff = float(jc["difference_deg"])
        joint = jc["joint"]
        you = jc["user_avg_deg"]
        player = jc["reference_avg_deg"]
        if abs(diff) < 5:
            insights.append(
                f"{joint}: almost the same as the player ({you}° vs {player}°)."
            )
        elif diff < 0:
            insights.append(
                f"{joint}: you bend {abs(diff):.0f}° less than the player "
                f"(you {you}° · player {player}°). Try matching their bend."
            )
        else:
            insights.append(
                f"{joint}: you bend {abs(diff):.0f}° more than the player "
                f"(you {you}° · player {player}°). Soften that joint a little."
            )

    if abs(duration_diff) > 0.3:
        insights.append(
            f"Your move lasts {abs(duration_diff):.1f}s "
            f"{'longer' if duration_diff > 0 else 'shorter'} than the player "
            f"({user_duration}s vs {ref_duration}s)."
        )
    if abs(peak_time_diff) > 0.2:
        insights.append(
            f"Your strongest moment is {abs(peak_time_diff):.1f}s "
            f"{'later' if peak_time_diff > 0 else 'earlier'} than the player's "
            f"(yours {user_peak_time}s · player {ref_peak_time}s)."
        )

    return {
        "joint_angles": joint_comparisons,
        "timing": {
            "user_duration_sec": user_duration,
            "reference_duration_sec": ref_duration,
            "duration_difference_sec": duration_diff,
            "user_peak_time_sec": user_peak_time,
            "reference_peak_time_sec": ref_peak_time,
            "peak_timing_difference_sec": peak_time_diff,
            "timing_sync_score": timing_score,
            "dtw_distance": round(dtw, 4),
        },
        "timeline_samples": timeline,
        "key_insights": insights[:5],
    }


def _poses_from_json(raw: list[dict]) -> list[PoseFrame]:
    out: list[PoseFrame] = []
    for item in raw:
        lm = np.array(item.get("landmarks") or [], dtype=float)
        if lm.ndim != 2 or lm.shape[0] < 33:
            continue
        if lm.shape[1] == 2:
            vis = np.ones((lm.shape[0], 1))
            lm = np.hstack([lm, vis])
        out.append(PoseFrame(landmarks=lm[:33], timestamp=float(item.get("timestamp") or 0)))
    return out


def _json_safe(value: Any) -> Any:
    """Convert numpy / Path values so JSON DB columns and file dumps never blow up."""
    if value is None or isinstance(value, str):
        return value
    if isinstance(value, Path):
        return str(value)
    if isinstance(value, dict):
        return {str(k): _json_safe(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [_json_safe(v) for v in value]
    if isinstance(value, np.ndarray):
        return value.tolist()
    if isinstance(value, (np.bool_,)):
        return bool(value)
    if isinstance(value, (np.floating, np.integer)):
        return value.item()
    if isinstance(value, (bool, int, float)):
        return value
    if hasattr(value, "item") and callable(value.item):
        try:
            return value.item()
        except Exception:
            pass
    return str(value)


def _poses_to_json(poses: list[PoseFrame]) -> list[dict]:
    return [
        {
            "timestamp": float(p.timestamp),
            "landmarks": np.asarray(p.landmarks, dtype=float).tolist(),
        }
        for p in poses
    ]


def run_analysis(
    user_video: Path,
    ref_video: Path,
    weights: dict | None = None,
    on_progress: Callable[[int, str], None] | None = None,
    keyframes: dict | None = None,
    joint_tolerances: dict | None = None,
    cached_reference_poses: list[dict] | None = None,
) -> AnalysisResult:
    w = {**DEFAULT_WEIGHTS, **(weights or {})}

    def _prog(pct: int, stage: str = "") -> None:
        if on_progress:
            on_progress(pct, stage)

    def _boost_windows_from_keyframes(side_key: str) -> list[tuple[float, float]]:
        if not keyframes or not isinstance(keyframes, dict):
            return []
        side = keyframes.get(side_key) or {}
        impact = side.get("impact")
        if impact is None:
            return []
        try:
            t = float(impact)
        except (TypeError, ValueError):
            return []
        return [(max(0.0, t - 0.5), t + 0.5)]

    _prog(2, "loading_videos")
    last_user_pct = [0]

    def user_pose_progress(p: int) -> None:
        mapped = 5 + int(p * 0.35)
        if mapped > last_user_pct[0]:
            last_user_pct[0] = mapped
            _prog(mapped, "extracting_user_poses")

    user_poses = extract_poses(
        user_video,
        on_progress=user_pose_progress if on_progress else None,
        boost_windows=_boost_windows_from_keyframes("user"),
    )
    _prog(42, "extracting_reference_poses")
    last_ref_pct = [0]
    cached_loaded = False
    if cached_reference_poses:
        cached = _poses_from_json(cached_reference_poses)
        if len(cached) >= 5:
            ref_poses = cached
            cached_loaded = True
            _prog(75, "cached_reference_poses")

    if not cached_loaded:
        def ref_pose_progress(p: int) -> None:
            mapped = 42 + int(p * 0.33)
            if mapped > last_ref_pct[0]:
                last_ref_pct[0] = mapped
                _prog(mapped, "extracting_reference_poses")

        ref_poses = extract_poses(
            ref_video,
            on_progress=ref_pose_progress if on_progress else None,
            boost_windows=_boost_windows_from_keyframes("reference"),
        )
    _prog(78, "comparing_movement")

    user_frames = len(user_poses)
    ref_frames = len(ref_poses)

    if user_frames < 5 or ref_frames < 5:
        hint = "Could not detect enough body movement. Use a video with your full body visible, good lighting, and a stable camera."
        if user_frames == 0 or ref_frames == 0:
            hint = "Pose detection failed — install MediaPipe/OpenCV with FFmpeg, or use videos where a person is clearly visible."
        return AnalysisResult(
            overall_score=0,
            similarity_score=0,
            footwork_score=0,
            timing_score=0,
            balance_score=0,
            body_alignment_score=0,
            technique_score=0,
            motion_quality_score=0,
            user_poses=_poses_to_json(user_poses),
            reference_poses=_poses_to_json(ref_poses),
            frame_markers={
                "error": "Could not detect enough body movement in one or both videos",
                "user_pose_frames": user_frames,
                "reference_pose_frames": ref_frames,
                "pose_extraction": "mediapipe",
                "hint": hint,
                "pose_coverage": 0,
            },
        )

    # Keep originals for video overlay; score in a shared viewpoint so left-side
    # vs right-side / opposite-facing clips compare as the same action.
    user_poses_display = user_poses
    ref_poses_display = ref_poses
    user_poses, ref_poses, user_mirrored, ref_mirrored, facing_meta = _align_facing(
        user_poses, ref_poses
    )

    user_norm = _normalize_poses(user_poses)
    ref_norm = _normalize_poses(ref_poses)

    alignment_meta: dict[str, Any] = {"alignment_mode": "dtw_full", **facing_meta}
    if keyframes and isinstance(keyframes, dict) and keyframes.get("user") and keyframes.get("reference"):
        try:
            (
                user_poses,
                ref_poses,
                user_norm,
                ref_norm,
                dtw,
                dtw_path,
                keyframe_meta,
            ) = _align_with_keyframes(user_poses, ref_poses, user_norm, ref_norm, keyframes)
            alignment_meta = {**alignment_meta, **keyframe_meta}
            # Crop display poses to the same windows when keyframes were applied.
            uw = keyframe_meta.get("user_window") or {}
            rw = keyframe_meta.get("reference_window") or {}
            if "start_idx" in uw and "end_idx" in uw:
                user_poses_display = user_poses_display[uw["start_idx"] : uw["end_idx"] + 1]
            if "start_idx" in rw and "end_idx" in rw:
                ref_poses_display = ref_poses_display[rw["start_idx"] : rw["end_idx"] + 1]
        except Exception:
            dtw, dtw_path = _dtw_align(user_norm, ref_norm)
            alignment_meta = {
                **alignment_meta,
                "alignment_mode": "dtw_full",
                "keyframes": keyframes,
                "keyframe_fallback": "align_error",
            }
    else:
        dtw, dtw_path = _dtw_align(user_norm, ref_norm)

    user_frames = len(user_poses)
    ref_frames = len(ref_poses)

    mean_aligned = _mean_aligned_distance(user_norm, ref_norm, dtw_path)
    frame_scores = _frame_match_scores(user_norm, ref_norm, dtw_path, user_poses, ref_poses)
    worst_moments = _worst_moments(frame_scores)
    landmark_match, aligned_match, linear_match = _pose_match_score(frame_scores, user_norm, ref_norm)
    angle_match = _joint_angle_match(user_poses, ref_poses, dtw_path)
    # Blend landmark paths with joint angles so form still matches when filming side differs.
    pose_match = round(0.62 * landmark_match + 0.38 * angle_match, 1)
    frame_match_median = round(float(np.median([s["match_pct"] for s in frame_scores])), 1) if frame_scores else 0.0
    frame_match_p25 = round(float(np.percentile([s["match_pct"] for s in frame_scores], 25)), 1) if frame_scores else 0.0

    pose_ratio = min(user_frames, ref_frames) / max(user_frames, ref_frames)
    dtw_lam = 6.5 + (1.0 - pose_ratio) * 2.5
    dtw_similarity = _similarity_score(dtw, mean_aligned, lam=dtw_lam)
    footwork = _footwork_score(user_poses, ref_poses, dtw_path, joint_tolerances=joint_tolerances)
    balance = _balance_score(user_poses, ref_poses)
    alignment = _alignment_score(user_poses, ref_poses, dtw_path)
    timing = _timing_score(user_norm, ref_norm)
    motion_quality = _motion_quality_score(user_norm, ref_norm)
    technique = _technique_score(footwork, alignment, timing)

    user_dur = user_poses[-1].timestamp - user_poses[0].timestamp if len(user_poses) > 1 else 1.0
    ref_dur = ref_poses[-1].timestamp - ref_poses[0].timestamp if len(ref_poses) > 1 else 1.0
    duration_ratio = min(user_dur, ref_dur) / max(user_dur, ref_dur, 0.1)
    duration_penalty = 0.55 + 0.45 * duration_ratio

    coverage = min(user_frames / 15, ref_frames / 15, 1.0)
    coverage_factor = 0.35 + 0.65 * coverage

    _prog(88, "scoring")

    # Sport weights from SportScoringConfig drive Ekko Score (with safe defaults).
    similarity = pose_match
    weight_sum = (
        float(w.get("similarity", 0.25))
        + float(w.get("footwork", 0.15))
        + float(w.get("timing", 0.15))
        + float(w.get("alignment", 0.10))
        + float(w.get("motion_quality", 0.10))
        + float(w.get("balance", 0.10))
        + float(w.get("technique", 0.15))
    )
    if weight_sum <= 0:
        weight_sum = 1.0
    overall_raw = (
        float(w.get("similarity", 0.25)) * pose_match
        + float(w.get("footwork", 0.15)) * footwork
        + float(w.get("timing", 0.15)) * timing
        + float(w.get("alignment", 0.10)) * alignment
        + float(w.get("motion_quality", 0.10)) * motion_quality
        + float(w.get("balance", 0.10)) * balance
        + float(w.get("technique", 0.15)) * technique
    ) / weight_sum
    overall = round(overall_raw * coverage_factor * duration_penalty, 1)

    _prog(92, "building_report")

    peak_frame = int(np.argmax([
        np.linalg.norm(user_poses[i].landmarks[JOINT_INDICES["left_wrist"]][:2] - user_poses[i].landmarks[JOINT_INDICES["right_wrist"]][:2])
        for i in range(len(user_poses))
    ])) if user_poses else 0

    comparison_detail: dict[str, Any] = {}
    try:
        comparison_detail = _build_comparison_detail(
            user_poses, ref_poses, user_norm, ref_norm, dtw, timing, dtw_path=dtw_path
        )
    except Exception:
        comparison_detail = {
            "joint_angles": [],
            "timing": {"timing_sync_score": timing, "dtw_distance": round(dtw, 4)},
            "timeline_samples": [],
            "key_insights": [],
        }

    return AnalysisResult(
        overall_score=overall,
        similarity_score=similarity,
        footwork_score=footwork,
        timing_score=timing,
        balance_score=balance,
        body_alignment_score=alignment,
        technique_score=technique,
        motion_quality_score=motion_quality,
        user_poses=_poses_to_json(user_poses_display),
        reference_poses=_poses_to_json(ref_poses_display),
        frame_markers=_json_safe({
            "peak_movement_frame": peak_frame,
            "total_frames": user_frames,
            "user_pose_frames": user_frames,
            "reference_pose_frames": ref_frames,
            "dtw_distance": round(dtw, 4),
            "mean_aligned_distance": round(mean_aligned, 4),
            "dtw_similarity": dtw_similarity,
            "pose_match_score": pose_match,
            "landmark_match_score": landmark_match,
            "joint_angle_match_score": angle_match,
            "aligned_frame_match": aligned_match,
            "linear_frame_match": linear_match,
            "frame_match_median": frame_match_median,
            "frame_match_p25": frame_match_p25,
            "pose_coverage": round(coverage_factor, 2),
            "duration_penalty": round(duration_penalty, 2),
            "scoring_weights": {k: float(w.get(k, 0)) for k in DEFAULT_WEIGHTS},
            "used_world_landmarks": any(p.world_landmarks is not None for p in user_poses[:5]),
            "pose_extraction": "mediapipe",
            "ekko_score": overall,
            "dtw_alignment": _sample_alignment(dtw_path),
            "frame_match_scores": frame_scores[:: max(1, len(frame_scores) // 60)] if frame_scores else [],
            "worst_moments": worst_moments,
            "comparison_detail": comparison_detail,
            **alignment_meta,
        }),
    )


async def generate_coaching_narrative(
    result: AnalysisResult, sport_name: str, skill_name: str
) -> dict[str, Any]:
    import asyncio

    from app.core.config import settings

    scores = {
        "overall": result.overall_score,
        "similarity": result.similarity_score,
        "footwork": result.footwork_score,
        "timing": result.timing_score,
        "balance": result.balance_score,
        "body_alignment": result.body_alignment_score,
        "technique": result.technique_score,
        "motion_quality": result.motion_quality_score,
    }
    detail = (result.frame_markers or {}).get("comparison_detail") or {}

    if not settings.openai_api_key:
        return _fallback_narrative(scores, sport_name, skill_name, detail)

    async def _call_openai() -> dict[str, Any]:
        from openai import AsyncOpenAI

        client = AsyncOpenAI(api_key=settings.openai_api_key, timeout=8.0)
        prompt = f"""You are a friendly youth sports coach comparing a young athlete to a player reference video.
Sport: {sport_name}. Skill: {skill_name}.
Scores (0-100, higher = closer to the player): {json.dumps(scores)}
Measured differences from the videos (use ONLY these facts): {json.dumps(detail, default=str)[:3500]}

Write simple coaching advice a kid and parent can understand.
Return JSON with keys:
- strengths (3 short sentences about what already looks good vs the player)
- weaknesses (3 short sentences naming the real joint/timing gaps vs the player)
- improvement_areas (3 concrete next actions)
- practice_recommendations (3 tips)
- training_drills (3 objects with name and description)
- weekly_plan (7 objects with day and activity)
Never invent joints that are not in the measured differences. Say "you" and "the player"."""

        response = await client.chat.completions.create(
            model="gpt-4o-mini",
            messages=[{"role": "user", "content": prompt}],
            response_format={"type": "json_object"},
        )
        return json.loads(response.choices[0].message.content or "{}")

    try:
        return await asyncio.wait_for(_call_openai(), timeout=10)
    except Exception:
        return _fallback_narrative(scores, sport_name, skill_name, detail)


def _fallback_narrative(
    scores: dict,
    sport_name: str,
    skill_name: str,
    comparison_detail: dict | None = None,
) -> dict[str, Any]:
    metric_labels = {
        "overall": "overall form",
        "similarity": "matching the player",
        "footwork": "footwork",
        "timing": "timing",
        "balance": "balance",
        "body_alignment": "body position",
        "technique": "technique",
        "motion_quality": "smoothness",
    }
    scored = {k: v for k, v in scores.items() if k in metric_labels and isinstance(v, (int, float))}
    weak = min(scored, key=scored.get) if scored else "timing"
    strong = max(scored, key=scored.get) if scored else "similarity"
    overall = scores.get("overall", 0)
    detail = comparison_detail or {}
    insights = [str(x) for x in (detail.get("key_insights") or []) if x][:5]
    joints = detail.get("joint_angles") or []
    top_joints = sorted(
        [j for j in joints if isinstance(j, dict)],
        key=lambda j: abs(float(j.get("difference_deg") or 0)),
        reverse=True,
    )[:3]
    timing = detail.get("timing") or {}

    strengths: list[str] = []
    if scored.get(strong, 0) >= 55:
        strengths.append(
            f"Closest to the player on {metric_labels.get(strong, strong)} "
            f"({scored.get(strong, 0):.0f}/100)."
        )
    else:
        strengths.append(
            f"You completed a full {skill_name} attempt — great base to build on."
        )
    close_joints = [
        j for j in joints
        if isinstance(j, dict) and abs(float(j.get("difference_deg") or 0)) < 8
    ][:2]
    for j in close_joints:
        strengths.append(
            f"Your {j.get('joint')} already looks similar to the player "
            f"({j.get('user_avg_deg')}° vs {j.get('reference_avg_deg')}°)."
        )
    while len(strengths) < 3:
        strengths.append(f"Keep filming full-body so we can coach your {sport_name} form clearly.")

    weaknesses: list[str] = []
    for j in top_joints:
        diff = float(j.get("difference_deg") or 0)
        if abs(diff) < 5:
            continue
        direction = "less" if diff < 0 else "more"
        weaknesses.append(
            f"Biggest gap: {j.get('joint')} — you bend {abs(diff):.0f}° {direction} "
            f"than the player (you {j.get('user_avg_deg')}° · player {j.get('reference_avg_deg')}°)."
        )
    weaknesses.extend(insights[:2])
    weaknesses.append(
        f"Weakest score vs the player: {metric_labels.get(weak, weak)} "
        f"({scored.get(weak, 0):.0f}/100)."
    )
    # de-dupe while keeping order
    seen: set[str] = set()
    unique_weak: list[str] = []
    for w in weaknesses:
        if w not in seen:
            seen.add(w)
            unique_weak.append(w)
    weaknesses = unique_weak[:4]
    while len(weaknesses) < 3:
        weaknesses.append("Stand farther back so your full body stays in the camera.")

    improvement: list[str] = []
    if top_joints:
        j0 = top_joints[0]
        improvement.append(
            f"In slow motion, pause when the player hits peak {j0.get('joint')} "
            f"and copy that angle ({j0.get('reference_avg_deg')}°)."
        )
    peak_gap = timing.get("peak_timing_difference_sec")
    if peak_gap is not None and abs(float(peak_gap)) > 0.15:
        later = float(peak_gap) > 0
        improvement.append(
            f"Hit your strongest move {'earlier' if later else 'a bit later'} "
            f"to match the player's timing (gap {abs(float(peak_gap)):.1f}s)."
        )
    improvement.append(f"Do 10 slow reps focusing only on {metric_labels.get(weak, weak)}.")
    while len(improvement) < 3:
        improvement.append("Watch your clip next to the player and freeze at 3 key positions.")

    drills = [
        {
            "name": "Shadow the player",
            "description": "Play the player video at 0.5x and copy each position with your body.",
        },
        {
            "name": "Freeze-frame match",
            "description": (
                f"Pause the player at their best {top_joints[0].get('joint') if top_joints else 'position'} "
                "and hold that shape for 5 seconds."
            ),
        },
        {
            "name": "Gap closer",
            "description": f"20 easy reps only fixing {metric_labels.get(weak, weak)}.",
        },
    ]

    return {
        "strengths": strengths[:3],
        "weaknesses": weaknesses[:3],
        "improvement_areas": improvement[:3],
        "practice_recommendations": [
            "Watch the player clip once before every practice set.",
            "Film yourself again after 20 focused reps and compare side by side.",
            "Ask a coach/parent to check the joint gaps listed above.",
        ],
        "training_drills": drills,
        "weekly_plan": [
            {"day": "Day 1", "activity": f"Slow {skill_name} shadowing the player (10 mins)"},
            {"day": "Day 2", "activity": f"Focus reps on {metric_labels.get(weak, weak)}"},
            {"day": "Day 3", "activity": "Rest + rewatch you vs player video"},
            {"day": "Day 4", "activity": "Timing drills — match the player's rhythm"},
            {"day": "Day 5", "activity": "Full-speed practice with good form"},
            {"day": "Day 6", "activity": "Record a new clip and re-analyze"},
            {"day": "Day 7", "activity": "Light review and rest"},
        ],
    }
