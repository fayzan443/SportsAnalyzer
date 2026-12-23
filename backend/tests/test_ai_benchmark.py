"""AI benchmark regression tests."""

import json
import math
from pathlib import Path

import numpy as np
import pytest

from ai.pipeline import run_analysis

BENCHMARK_DIR = Path(__file__).parent.parent.parent / "benchmark" / "dataset"
MANIFEST_PATH = BENCHMARK_DIR / "manifest.json"


@pytest.fixture
def manifest():
    if not MANIFEST_PATH.exists():
        pytest.skip("Benchmark manifest not generated. Run: python benchmark/scripts/generate_manifest.py")
    return json.loads(MANIFEST_PATH.read_text())


def test_manifest_has_150_pairs(manifest):
    assert manifest["total_pairs"] == 150
    assert len(manifest["pairs"]) == 150


def test_manifest_covers_three_sports(manifest):
    sports = {p["sport"] for p in manifest["pairs"]}
    assert sports == {"cricket", "football", "tennis"}


def test_pose_match_scores_different_sequences_lower():
    """Unrelated pose sequences must score lower than near-identical ones."""
    from ai.pipeline import PoseFrame, _normalize_poses, _pose_match_score, _frame_match_scores, _dtw_align

    def make_seq(phase: float, n: int = 40) -> list[PoseFrame]:
        poses: list[PoseFrame] = []
        for i in range(n):
            t = i / 30.0
            lm = np.zeros((33, 3))
            for j in range(33):
                lm[j, 0] = 0.45 + 0.12 * math.sin(t * 2 + j * 0.08 + phase)
                lm[j, 1] = 0.55 + 0.10 * math.cos(t * 1.5 + j * 0.06)
                lm[j, 2] = 0.9
            poses.append(PoseFrame(lm, t))
        return poses

    similar_a = _normalize_poses(make_seq(0.0))
    similar_b = _normalize_poses(make_seq(0.05))
    different_a = _normalize_poses(make_seq(0.0))
    different_b = _normalize_poses(make_seq(2.4))

    _, path_sim, = _dtw_align(similar_a, similar_b)
    _, path_diff, = _dtw_align(different_a, different_b)
    sim_scores = _frame_match_scores(similar_a, similar_b, path_sim)
    diff_scores = _frame_match_scores(different_a, different_b, path_diff)
    sim_match, _, _ = _pose_match_score(sim_scores, similar_a, similar_b)
    diff_match, _, _ = _pose_match_score(diff_scores, different_a, different_b)

    assert sim_match > diff_match + 10
    assert diff_match < 15
    assert sim_match > 12


def _make_pose_seq(n: int = 60, fps: float = 30.0, phase: float = 0.0) -> list:
    from ai.pipeline import PoseFrame

    poses = []
    for i in range(n):
        t = i / fps
        lm = np.zeros((33, 3))
        for j in range(33):
            lm[j, 0] = 0.45 + 0.12 * math.sin(t * 2 + j * 0.08 + phase)
            lm[j, 1] = 0.55 + 0.10 * math.cos(t * 1.5 + j * 0.06)
            lm[j, 2] = 0.9
        # Realistic hip/shoulder spacing for normalization
        lm[23, :2] = [0.4, 0.6]
        lm[24, :2] = [0.5, 0.6]
        lm[11, :2] = [0.4, 0.3]
        lm[12, :2] = [0.5, 0.3]
        poses.append(PoseFrame(lm, t))
    return poses


def test_timestamp_to_index_nearest_frame():
    from ai.pipeline import _timestamp_to_index

    poses = _make_pose_seq(30, fps=10.0)
    assert _timestamp_to_index(poses, 0.0) == 0
    assert _timestamp_to_index(poses, 1.05) == 10
    assert _timestamp_to_index(poses, 100.0) == 29


def test_align_with_keyframes_crops_and_segments():
    from ai.pipeline import _align_with_keyframes, _normalize_poses

    user = _make_pose_seq(60, fps=30.0, phase=0.0)
    ref = _make_pose_seq(60, fps=30.0, phase=0.1)
    user_norm = _normalize_poses(user)
    ref_norm = _normalize_poses(ref)

    keyframes = {
        "user": {"start": 0.3, "impact": 1.0, "end": 1.6},
        "reference": {"start": 0.4, "impact": 1.1, "end": 1.7},
    }
    u_c, r_c, un, rn, dtw, path, meta = _align_with_keyframes(
        user, ref, user_norm, ref_norm, keyframes
    )

    assert meta["alignment_mode"] == "keyframe_dtw"
    assert len(meta["segments"]) == 2
    assert meta["segments"][0]["from"] == "start"
    assert meta["segments"][0]["to"] == "impact"
    assert meta["segments"][1]["from"] == "impact"
    assert meta["segments"][1]["to"] == "end"
    assert len(u_c) < len(user)
    assert len(r_c) < len(ref)
    assert len(path) > 0
    assert all(0 <= ui < len(un) and 0 <= ri < len(rn) for ui, ri in path)
    assert dtw >= 0


def test_align_with_keyframes_start_end_only():
    from ai.pipeline import _align_with_keyframes, _normalize_poses

    user = _make_pose_seq(45, fps=30.0)
    ref = _make_pose_seq(50, fps=30.0, phase=0.2)
    keyframes = {
        "user": {"start": 0.2, "end": 1.2},
        "reference": {"start": 0.3, "end": 1.4},
    }
    _, _, _, _, _, path, meta = _align_with_keyframes(
        user, ref, _normalize_poses(user), _normalize_poses(ref), keyframes
    )
    assert meta["alignment_mode"] == "keyframe_dtw"
    assert len(meta["segments"]) == 1
    assert len(path) > 0


def test_mirror_swaps_left_right_and_flips_x():
    from ai.pipeline import JOINT_INDICES, PoseFrame, _mirror_landmarks

    lm = np.zeros((33, 3))
    lm[:, 2] = 0.9
    lm[JOINT_INDICES["left_shoulder"]] = [0.3, 0.4, 0.9]
    lm[JOINT_INDICES["right_shoulder"]] = [0.7, 0.4, 0.9]
    mirrored = _mirror_landmarks(lm)
    # x flipped then L/R swapped → anatomical left should now sit near former right x
    assert mirrored[JOINT_INDICES["left_shoulder"]][0] == pytest.approx(0.3, abs=1e-6)
    assert mirrored[JOINT_INDICES["right_shoulder"]][0] == pytest.approx(0.7, abs=1e-6)
    # After flip 0.3→0.7 and 0.7→0.3, then swap: left gets flipped-right (0.3), right gets flipped-left (0.7)
    # Wait: flip first: left 0.3→0.7, right 0.7→0.3; swap: left=0.3, right=0.7. Same positions?
    # That's correct for shoulders that were symmetric about 0.5 — use asymmetric y to verify swap.
    lm2 = np.zeros((33, 3))
    lm2[JOINT_INDICES["left_elbow"]] = [0.2, 0.5, 0.9]
    lm2[JOINT_INDICES["right_elbow"]] = [0.8, 0.2, 0.9]
    m2 = _mirror_landmarks(lm2)
    assert m2[JOINT_INDICES["left_elbow"]][1] == pytest.approx(0.2)
    assert m2[JOINT_INDICES["right_elbow"]][1] == pytest.approx(0.5)
    assert m2[JOINT_INDICES["left_elbow"]][0] == pytest.approx(0.2)  # 1-0.8
    assert m2[JOINT_INDICES["right_elbow"]][0] == pytest.approx(0.8)  # 1-0.2


def test_align_facing_mirrors_opposite_profile():
    """Left-facing vs right-facing clips should auto-align for a better match."""
    from ai.pipeline import _align_facing, _mirror_pose_frames, _pose_probe_distance

    user = _make_pose_seq(40, fps=30.0, phase=0.0)
    for p in user:
        p.landmarks[11, 0] = 0.35
        p.landmarks[12, 0] = 0.55
        p.landmarks[0, 0] = 0.40  # nose
    ref = _mirror_pose_frames(user)

    d_before = _pose_probe_distance(user, ref)
    user_a, ref_a, user_mirrored, _ref_mirrored, meta = _align_facing(user, ref)
    d_after = _pose_probe_distance(user_a, ref_a)

    assert meta.get("side_invariant") is True
    assert d_after <= d_before * 0.98 + 1e-6
    # After viewpoint alignment, opposite-side clips should match closely
    assert d_after < d_before


def test_side_invariant_same_action_similar_score():
    """Same action filmed mirrored should score nearly as well as identical facing."""
    from ai.pipeline import _align_facing, _mirror_pose_frames, _normalize_poses, _dtw_align, _pose_match_score, _frame_match_scores

    base = _make_pose_seq(48, fps=30.0, phase=0.0)
    for p in base:
        p.landmarks[11, 0] = 0.38
        p.landmarks[12, 0] = 0.58
        p.landmarks[0, 0] = 0.42

    same_side_user, same_side_ref, *_ = _align_facing(base, base)
    opp_user, opp_ref, *_ = _align_facing(base, _mirror_pose_frames(base))

    def match(u, r):
        un, rn = _normalize_poses(u), _normalize_poses(r)
        _, path = _dtw_align(un, rn)
        scores = _frame_match_scores(un, rn, path)
        m, _, _ = _pose_match_score(scores, un, rn)
        return m

    assert match(opp_user, opp_ref) >= match(same_side_user, same_side_ref) - 8


def test_scoring_engine_returns_zero_without_poses():
    """Invalid/empty videos must not produce fake high scores."""
    import tempfile

    with tempfile.NamedTemporaryFile(suffix=".mp4", delete=False) as f:
        f.write(b"\x00")
        user_path = Path(f.name)
        ref_path = Path(f.name)

    result = run_analysis(user_path, ref_path)
    assert result.overall_score == 0
    assert result.similarity_score == 0
    assert "hint" in (result.frame_markers or {})


def test_benchmark_pair_structure(manifest):
    for pair in manifest["pairs"][:10]:
        assert "id" in pair
        assert "sport" in pair
        assert "skill" in pair
        assert "coach_overall_score" in pair
        assert 0 <= pair["coach_overall_score"] <= 100
