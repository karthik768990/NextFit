"""Automatic checks after each rendered step."""
import numpy as np

from ..render.regions import GARMENT, has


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
