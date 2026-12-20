"""LAB colour statistics, correction and CIEDE2000."""
import cv2
import numpy as np


def to_lab(rgb):
    return cv2.cvtColor(rgb.astype(np.float32) / 255, cv2.COLOR_RGB2LAB)  # L 0-100, a and b about -100..100


def to_rgb(lab):
    return (cv2.cvtColor(lab.astype(np.float32), cv2.COLOR_LAB2RGB).clip(0, 1) * 255).round().astype(np.uint8)


def stats(rgb, mask):
    """Robust mean and spread of the garment's interior."""
    m = (mask > 0).astype(np.uint8)
    r = max(1, int(np.sqrt(m.sum()) / 60))
    inner = cv2.erode(m, np.ones((2 * r + 1, 2 * r + 1), np.uint8)) > 0
    px = to_lab(rgb)[inner if inner.sum() > 200 else m > 0]
    if not len(px):
        return None
    return {"mean": px.mean(0).round(2).tolist(), "std": px.std(0).round(2).tolist(), "median": np.median(px, 0).round(2).tolist()}


def delta_e(a, b):
    from skimage.color import deltaE_ciede2000
    return float(deltaE_ciede2000(np.array(a, float), np.array(b, float)))


def correct(rgb, mask, ref, strength_l, strength_ab, max_shift=25):
    """Shift the garment's mean toward the reference. Shading (the spread of L) is kept as it is."""
    cur = stats(rgb, mask)
    if cur is None:
        return rgb, None
    before = delta_e(cur["mean"], ref["mean"])
    if before < 2:
        return rgb, {"delta_e_before": round(before, 2), "delta_e_after": round(before, 2), "applied": False}
    shift = np.clip((np.array(ref["mean"]) - cur["mean"]) * [strength_l, strength_ab, strength_ab], -max_shift, max_shift)
    scale = np.clip(np.array(ref["std"]) / np.maximum(cur["std"], 0.5), 0.85, 1.15)
    scale[0] = 1.0
    lab = to_lab(rgb)
    fixed = (lab - cur["mean"]) * scale + cur["mean"] + shift
    # Full-strength shifts would lift the deepest folds to grey or burn highlights: fade L changes at both ends.
    fade = np.clip(np.minimum(lab[..., 0] / 8, (100 - lab[..., 0]) / 4), 0, 1)
    fixed[..., 0] = lab[..., 0] + (fixed[..., 0] - lab[..., 0]) * fade
    # Fade out inside the garment, never past its edge: otherwise the wall next to it gets a pale outline.
    m, r = (mask > 0).astype(np.uint8), max(1, rgb.shape[0] // 500)
    soft = (cv2.GaussianBlur(cv2.erode(m, np.ones((2 * r + 1, 2 * r + 1), np.uint8)).astype(np.float32), (0, 0), r) * m)[..., None]
    out = rgb * (1 - soft) + to_rgb(fixed) * soft
    out = out.round().clip(0, 255).astype(np.uint8)
    after = stats(out, mask)
    return out, {"delta_e_before": round(before, 2), "delta_e_after": round(delta_e(after["mean"], ref["mean"]), 2), "applied": True}
