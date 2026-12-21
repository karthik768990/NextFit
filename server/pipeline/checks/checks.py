"""Automatic checks after each rendered step."""
import cv2
import numpy as np

from ..render.regions import GARMENT, has


def dark_share(rgb, mask=None, median=None):
    """Returns (median lightness, share of the garment clearly darker than median). Without a median the garment's own is used.
    Finds black patches, and light shoes that were drawn black: the similarity score alone hardly notices those."""
    s = min(1.0, 400 / max(rgb.shape[:2]))
    small = cv2.resize(rgb, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
    m = (small < 250).any(2) if mask is None else cv2.resize(mask.astype(np.uint8), small.shape[1::-1], interpolation=cv2.INTER_NEAREST) > 0
    light = cv2.GaussianBlur(cv2.cvtColor(small, cv2.COLOR_RGB2LAB)[..., 0].astype(np.float32) * 100 / 255, (0, 0), 3)
    inner = cv2.erode(m.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    light = light[inner if inner.any() else m]
    if not light.size:
        return median or 0.0, 0.0
    median = float(np.median(light)) if median is None else median
    return median, float((light < 0.6 * median).mean())


def best_try(good, weight):
    """good: [(similarity, dark share, ...)]. The most similar one wins, unless it is clearly darker than another try."""
    least = min(g[1] for g in good)
    return max(good, key=lambda g: g[0] - weight * max(0.0, g[1] - least - 0.03))


def check_step(slot, before, after, alpha, old, new, cfg, paste_back, opening=None):
    """before/after/labels/alpha all cover the step's box. Returns (problems, numbers)."""
    c = cfg["checks"]
    diff = np.abs(before.astype(np.int16) - after.astype(np.int16)).mean(2)
    garment = has(new, GARMENT[slot]) & (alpha > 0.5)
    if opening is not None:
        garment &= opening == 0
    old_area = max(1, int(has(old, GARMENT[slot]).sum()))
    change = float(diff[garment].mean()) if garment.any() else 0.0
    outside = diff[alpha == 0]
    numbers = {"change_inside": round(change, 2), "change_outside": round(float(outside.mean()), 3) if outside.size else 0.0,
               "area_ratio": round(float(garment.sum()) / old_area, 3)}
    problems = []
    if numbers["area_ratio"] < c["min_area"]:
        problems.append("garment missing")
    elif change < c["min_change"]:
        problems.append("garment not changed")
    if paste_back and numbers["change_outside"] > c["max_outside_change"]:
        problems.append("area outside the garment changed")
    return problems, numbers
