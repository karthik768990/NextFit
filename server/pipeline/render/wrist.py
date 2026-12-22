"""Where the wrist is in a close-up: its centre (the wrist bone, just above the hand), tilt and width, from the parse labels."""
import cv2
import numpy as np

from . import regions as R


def find(labels):
    """The wrist in the close-up: {centre (x, y), tilt (radians), width}; None when no hand is there."""
    h, w = labels.shape
    n, comp, st, cen = cv2.connectedComponentsWithStats(R.has(labels, ("hands",)).astype(np.uint8))
    hands = [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] >= 2e-4 * h * w]
    if not hands:
        return None
    k = min(hands, key=lambda i: np.hypot(*(cen[i] - (w / 2, h * 0.55))))  # the close-up is centred just above the hand
    top, hand_w = int(st[k, cv2.CC_STAT_TOP]), int(st[k, cv2.CC_STAT_WIDTH])
    arm = R.has(labels, ("arms",))
    rows = [(y, xs) for y in range(max(0, top - 2 * hand_w), top) if (xs := np.where(arm[y])[0]).size > 0.3 * hand_w]
    if len(rows) >= 20:  # bare forearm above the hand: its line and width
        ys = np.array([y for y, _ in rows], float)
        mids = np.array([(xs.min() + xs.max()) / 2 for _, xs in rows])
        line = np.polyfit(ys, mids, 1)
        tilt = float(np.arctan(line[0]))
        width = float(np.median([xs.max() - xs.min() for _, xs in rows[-60:]])) * np.cos(tilt)
    else:  # a sleeve down to the hand: the top of the hand instead
        xs = np.where(comp[top:top + max(3, hand_w // 6)] == k)[1]
        line, tilt, width = np.array([0.0, (xs.min() + xs.max()) / 2]), 0.0, 0.85 * float(xs.max() - xs.min())
    cy = top - 0.24 * width  # the wrist bone, just above the hand
    return {"centre": np.array([np.polyval(line, cy), cy]), "tilt": tilt, "width": width}
