"""Primary-athlete pose selection (prefer bowler/player over umpire)."""

import numpy as np

from ai.pipeline import JOINT_INDICES, _pose_athlete_score


def _fake_pose(*, cx: float, cy: float, scale: float, jitter: float = 0.0) -> np.ndarray:
    lm = np.zeros((33, 3), dtype=float)
    lm[:, 2] = 0.9
    # Rough standing figure around (cx, cy)
    lm[JOINT_INDICES["nose"]] = [cx, cy - 0.22 * scale, 0.9]
    lm[JOINT_INDICES["left_shoulder"]] = [cx - 0.08 * scale, cy - 0.12 * scale, 0.9]
    lm[JOINT_INDICES["right_shoulder"]] = [cx + 0.08 * scale, cy - 0.12 * scale, 0.9]
    lm[JOINT_INDICES["left_hip"]] = [cx - 0.06 * scale, cy + 0.02 * scale, 0.9]
    lm[JOINT_INDICES["right_hip"]] = [cx + 0.06 * scale, cy + 0.02 * scale, 0.9]
    lm[JOINT_INDICES["left_knee"]] = [cx - 0.06 * scale, cy + 0.14 * scale, 0.9]
    lm[JOINT_INDICES["right_knee"]] = [cx + 0.06 * scale, cy + 0.14 * scale, 0.9]
    lm[JOINT_INDICES["left_ankle"]] = [cx - 0.06 * scale, cy + 0.26 * scale, 0.9]
    lm[JOINT_INDICES["right_ankle"]] = [cx + 0.06 * scale, cy + 0.26 * scale, 0.9]
    lm[JOINT_INDICES["left_wrist"]] = [cx - 0.14 * scale, cy - 0.02 * scale, 0.9]
    lm[JOINT_INDICES["right_wrist"]] = [cx + 0.14 * scale, cy - 0.02 * scale, 0.9]
    if jitter:
        lm[:, :2] += jitter
    return lm


def test_moving_central_athlete_beats_static_edge_umpire():
    umpire_prev = _fake_pose(cx=0.12, cy=0.45, scale=0.55)
    umpire_now = _fake_pose(cx=0.12, cy=0.45, scale=0.55, jitter=0.002)  # almost still

    bowler_prev = _fake_pose(cx=0.50, cy=0.52, scale=1.0)
    bowler_now = _fake_pose(cx=0.54, cy=0.50, scale=1.05, jitter=0.04)  # moving + large

    umpire_score = _pose_athlete_score(umpire_now, prev_lm=umpire_prev)
    bowler_score = _pose_athlete_score(bowler_now, prev_lm=bowler_prev)

    assert bowler_score > umpire_score
