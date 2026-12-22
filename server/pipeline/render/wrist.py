"""The real watch photo, wrapped around the wrist of the close-up. FLUX Fill then only blends it in (light, shadow, edges).

OmniTry drew each watch anew: links melted into a lump, a dial with the colours swapped, a different size every seed.
Here the dial, bezel and links come from the owner's own photo, so they cannot change shape.

Geometry: the arm hangs down, so the band goes round the wrist from side to side and the dial sits on the outer
side of the wrist, turned a little away from the camera. The wrist is taken as a cylinder; the flat dial as a plane
touching it."""
import cv2
import numpy as np
from PIL import Image

from . import regions as R

DIAL = 0.8   # dial width as a share of the wrist width seen in the photo
TURN = 20    # degrees the dial faces away from the camera, toward the outside of the arm (40 stood out past the wrist)
LOOK = 18    # degrees the camera looks down on the wrist (photo taken at chest height)
CASE = 0.08  # how far the dial stands off the skin, as a share of its radius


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
    cy = top - 0.3 * DIAL * width  # the wrist bone, just above the hand
    return {"centre": np.array([np.polyval(line, cy), cy]), "tilt": tilt, "width": width}


def strip(clean_png):
    """The watch photo turned so the band runs across: 12 o'clock to the right, 3 o'clock down. Returns RGBA and the dial's place on it."""
    a = np.asarray(Image.open(clean_png).convert("RGBA"))
    ys, xs = np.where(a[..., 3] > 128)
    a = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    wide = (a[..., 3] > 128).sum(1)
    dial_row = float(np.mean(np.where(wide >= 0.95 * wide.max())[0]))  # the bezel is the widest part of the watch
    return np.ascontiguousarray(np.rot90(a, -1)), a.shape[0] - 1 - dial_row, a.shape[1]


def wrap(close, labels, clean_png, outside=1):
    """close: the RGB close-up; outside: +1 when the outer side of the arm is to the right in the photo.
    Returns (picture with the watch on, alpha 0-1) or None when no wrist is found.

    The camera is above the wrist (photo taken at chest height), so a band round the wrist shows as an arc whose middle
    hangs lower than its ends, and the dial is tilted the same way. Without that the band was a flat strip in front of the arm."""
    wr = find(labels)
    if wr is None:
        return None
    band, dial_u, dial_w = strip(clean_png)
    if outside < 0:  # the other arm: turned round (not mirrored, so the writing on the dial stays readable)
        band, dial_u = np.ascontiguousarray(band[::-1, ::-1]), band.shape[1] - 1 - dial_u
    r = wr["width"] / 2
    scale = DIAL * wr["width"] / dial_w
    band = cv2.resize(band, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
    dial_u, dial_r = dial_u * scale, dial_w * scale / 2
    bh, bw = band.shape[:2]
    h, w = labels.shape
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    dx, dy = x - wr["centre"][0], y - wr["centre"][1]
    c, s = np.cos(-wr["tilt"]), np.sin(-wr["tilt"])
    X, Y = c * dx - s * dy, s * dx + c * dy   # across the arm, along the arm (down), in the photo
    look, turn = np.radians(LOOK), np.radians(TURN) * outside
    cl, sl = np.cos(look), np.sin(look)
    # the band on the wrist (radius r): X = r sin(t), Y = v cos(look) + r cos(t) sin(look)
    t = np.arcsin(np.clip(X / r, -1, 1))
    u_band = (t - turn) * r + dial_u
    v_band = (Y - r * np.cos(t) * sl) / cl
    band_seen = (np.abs(X) <= r) & (np.cos(t) > 0.08)
    # the dial: a flat disc resting on the wrist at angle turn, raised by the case
    R0 = r + CASE * dial_r
    cx, cz = R0 * np.sin(turn), R0 * np.cos(turn)
    a = (X - cx) / np.cos(turn)
    b = (Y - (cz - a * np.sin(turn)) * sl) / cl
    dial_seen = a ** 2 + b ** 2 <= dial_r ** 2
    u = np.where(dial_seen, dial_u + a, u_band)
    v = np.where(dial_seen, b, v_band) + bh / 2
    seen = (dial_seen | band_seen) & (u >= 0) & (u < bw) & (v >= 0) & (v < bh)
    warped = cv2.remap(band, np.where(seen, u, -1).astype(np.float32), np.where(seen, v, -1).astype(np.float32),
                       cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    alpha = warped[..., 3].astype(np.float32) / 255 * seen
    # light from the front and a little from the outside; the band darkens as it turns away round the wrist
    shade = np.where(dial_seen, 0.95, 0.45 + 0.55 * np.clip(np.cos(t - np.radians(15) * outside), 0, 1))
    out = close.astype(np.float32)
    # a soft contact shadow on the skin just round the watch
    ring = cv2.GaussianBlur(alpha, (0, 0), max(2.0, r * 0.06)) * (1 - alpha)
    out *= 1 - 0.35 * ring[..., None]
    out = out * (1 - alpha[..., None]) + np.clip(warped[..., :3] * shade[..., None], 0, 255) * alpha[..., None]
    return out.astype(np.uint8), alpha
