"""A shirt photo with its sleeves rolled up: the sleeves end a little below the elbow, with the shirt's own cuff at the new end.

The try-on model is then given this photo instead of the long-sleeved one. It draws bare forearms below a short sleeve as it
does for a T-shirt, which works far more often than painting skin over a finished long sleeve afterwards (22 Dec: 1 in 4).

Made for photos with the sleeves hanging down beside the body, as most shop and "ghost mannequin" photos show them. When the
sleeves cannot be told apart from the body of the shirt, nothing is made and the render keeps the old way."""
import cv2
import numpy as np
from PIL import Image

W, H = 768, 1024
FOLD = 0.78  # where the sleeve now ends, from the shoulder (0) to the old cuff (1): on the lower forearm, as the owner rolls them
CUFF = 0.11  # the height of the folded cuff, as a share of the old sleeve


def outline(folder):
    """The shirt's own outline in prepared.png, placed the way clean_garment placed it."""
    cut = Image.open(folder / "clean.png")
    f = min(W * 0.9 / cut.width, H * 0.9 / cut.height)
    cut = cut.resize((max(1, round(cut.width * f)), max(1, round(cut.height * f))), Image.LANCZOS)
    a = np.zeros((H, W), np.uint8)
    x, y = (W - cut.width) // 2, (H - cut.height) // 2
    a[y:y + cut.height, x:x + cut.width] = np.asarray(cut)[..., 3]
    return a > 128


def _edge(shirt, side):
    """The shirt's outer edge in every row, on one side (outward = smaller numbers)."""
    rows = shirt if side == "left" else shirt[:, ::-1]
    e = np.where(rows.any(1), np.argmax(rows, 1), W).astype(int)
    return e


def sleeves(shirt):
    """[(side, mask of the sleeve's lower part outside the body, top row, bottom row)] or [] when not found.

    Going up the outer edge from the hem, the edge jumps outward where the hanging cuff is: just below that jump is the side
    of the body, and its line is where the sleeve is cut away from it."""
    rows = np.where(shirt.any(1))[0]
    if rows.size < 100:
        return []
    top, bottom = rows[0], rows[-1]
    out = []
    for side in ("left", "right"):
        e = _edge(shirt, side)
        cuff_end = None
        for y in range(int(bottom - 0.02 * (bottom - top)), int(top + 0.3 * (bottom - top)), -1):
            if e[y] < e[y + 1] - 0.02 * W:
                cuff_end = y
                break
        if cuff_end is None:
            return []
        below = e[cuff_end + 3: min(bottom, cuff_end + 25)]
        if not below.size:
            return []
        body = int(np.median(below)) + int(0.01 * W)  # the side of the body, a little inside
        cols = np.arange(W) < body
        m = shirt & (cols if side == "left" else cols[::-1])[None, :]
        m[cuff_end + 1:] = False
        n, comp, stats, _ = cv2.connectedComponentsWithStats(m.astype(np.uint8))
        if n < 2:
            return []
        m = comp == 1 + int(np.argmax(stats[1:, cv2.CC_STAT_AREA]))
        ys = np.where(m.any(1))[0]
        if ys[-1] - ys[0] < 0.45 * (bottom - top):  # not a long sleeve hanging down
            return []
        out.append((side, m, ys[0], ys[-1]))
    return out


def roll(folder, out_png):
    """Writes the rolled photo to out_png. Returns a note on what was done, or None when the sleeves were not found."""
    shirt = outline(folder)
    found = sleeves(shirt)
    if len(found) != 2:
        return None
    img = np.asarray(Image.open(folder / "prepared.png").convert("RGB")).copy()
    new = img.copy()
    for side, m, y0, y1 in found:
        length = y1 - y0
        cut, cuff = int(y0 + FOLD * length), max(6, int(CUFF * length))
        band = m.copy()
        band[: y1 - cuff] = False  # the old cuff: the last rows of the sleeve
        gone = m.copy()
        gone[:cut] = False
        near = cv2.dilate(gone.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        new[near & ~(shirt & ~gone)] = 255  # with the soft edge around it, but not into the shirt that stays
        # The old cuff moves up to the new end of the sleeve, centred under it.
        by, bx = np.where(band)
        at = np.where(m[cut])[0]
        if not by.size or not at.size:
            return None
        dy, dx = cut - (y1 - cuff), int(at.mean() - bx.mean())
        ty, tx = np.clip(by + dy, 0, H - 1), np.clip(bx + dx, 0, W - 1)
        new[ty, tx] = img[by, bx]
    Image.fromarray(new).save(out_png)
    return {"fold": FOLD, "sleeves": [(s, int(a), int(b)) for s, _, a, b in found]}
