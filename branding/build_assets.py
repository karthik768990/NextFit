"""Makes every logo file of the app from branding/kit/svg. Never edit the results by hand: change the kit and run this again.

    branding/.venv/bin/python branding/build_assets.py
"""
import io
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
from importlib.metadata import version
from pathlib import Path

import numpy as np
import resvg_py
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
KIT, ANDROID, FLUTTER, STORE = HERE / "kit/svg", HERE / "android", HERE / "flutter/assets/brand", HERE / "store"
APP = HERE.parent / "app"
PLUGIN = APP / "packages/nextfit_brand/android/src/main/res"  # the app's own plugin holds every branded Android file
GRADLE = HERE.parent / ".toolchain/gradle/caches/modules-2/files-2.1"
VARIANTS = ("classic", "casual", "dayoff")
CANVAS, SEEN, SAFE = 108, 72, 66  # dp: whole adaptive layer, the part a launcher shows, and the part no mask may cut
SDK_COMMON, GUAVA, KOTLIN = "32.3.1", "33.3.1-jre", "2.2.10"
S = "{http://www.w3.org/2000/svg}"
NOTE = "<!-- Made by branding/build_assets.py from branding/kit/svg. Do not edit. -->\n"


# ---------------------------------------------------------------- reading the kit
def num(x):
    return f"{float(x):.4f}".rstrip("0").rstrip(".")


def mark_of(name):
    """The one group that holds a mark, as (its attributes, its children)."""
    root = ET.parse(KIT / f"{name}.svg").getroot()
    g = root.find(f"{S}g")
    if "stroke-width" not in g.attrib:
        g = g.find(f"{S}g")
    return g


def palette(v):
    return ET.parse(KIT / f"app-icon_{v}.svg").getroot().find(f"{S}rect").get("fill"), mark_of(f"mark_{v}").get("stroke")


def kit_place(v):
    """Scale and offset of the mark on the kit's app icon, in dp on the 108 dp canvas."""
    root = ET.parse(KIT / f"app-icon_{v}.svg").getroot()
    side = float(root.get("width"))
    x, y, s = map(float, re.fullmatch(r"translate\((\S+) (\S+)\) scale\((\S+)\)", root.find(f"{S}g").get("transform")).groups())
    return s * CANVAS / side, x * CANVAS / side, y * CANVAS / side


# ---------------------------------------------------------------- SVG to VectorDrawable
def vector(g, dp, box, colour=None, place=None):
    """Strict on purpose: anything in the kit that is not understood stops the script instead of being drawn wrong."""
    (dw, dh), (bw, bh) = (x if isinstance(x, tuple) else (x, x) for x in (dp, box))
    out = [f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="{num(dw)}dp" android:height="{num(dh)}dp" android:viewportWidth="{num(bw)}" android:viewportHeight="{num(bh)}">']

    def walk(e, style, depth):
        pad = "    " * depth
        unknown = set(e.attrib) - {"fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "transform", "d", "cx", "cy", "r"}
        assert not unknown, unknown
        style = {**style, **{k: x for k, x in e.attrib.items() if k.startswith(("fill", "stroke"))}}
        if e.tag == f"{S}g":
            turn = e.get("transform")
            if turn and turn.startswith("rotate"):
                a, x, y = re.fullmatch(r"rotate\((\S+) (\S+) (\S+)\)", turn).groups()
                out.append(f'{pad}<group android:rotation="{num(a)}" android:pivotX="{num(x)}" android:pivotY="{num(y)}">')
            elif turn:
                x, y, k = re.fullmatch(r"translate\((\S+) (\S+)\)(?: scale\((\S+)\))?", turn).groups()
                out.append(f'{pad}<group android:scaleX="{num(k or 1)}" android:scaleY="{num(k or 1)}" android:translateX="{num(x)}" android:translateY="{num(y)}">')
            for c in e:
                walk(c, style, depth + bool(turn))
            if turn:
                out.append(f"{pad}</group>")
            return
        if e.tag == f"{S}circle":
            x, y, r = (float(e.get(k)) for k in ("cx", "cy", "r"))
            d = f"M{num(x - r)},{num(y)} a{num(r)},{num(r)} 0 1,0 {num(2 * r)},0 a{num(r)},{num(r)} 0 1,0 {num(-2 * r)},0 Z"
        else:
            assert e.tag == f"{S}path", e.tag
            d = e.get("d")
        a = [f'android:pathData="{d}"']
        if style.get("fill", "none") != "none":
            a.append(f'android:fillColor="{colour or style["fill"]}"')
        if style.get("stroke", "none") != "none":
            a += [f'android:strokeColor="{colour or style["stroke"]}"', f'android:strokeWidth="{style["stroke-width"]}"',
                  f'android:strokeLineCap="{style["stroke-linecap"]}"', f'android:strokeLineJoin="{style["stroke-linejoin"]}"']
        out.append(f"{pad}<path {' '.join(a)} />")

    if place:
        s, x, y = place
        out.append(f'    <group android:scaleX="{num(s)}" android:scaleY="{num(s)}" android:translateX="{num(x)}" android:translateY="{num(y)}">')
    walk(g, {}, 2 if place else 1)
    return "\n".join([NOTE + out[0], *out[1:], *(["    </group>"] if place else []), "</vector>", ""])


# ---------------------------------------------------------------- drawing
def draw(svg, size):
    return Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_string=svg, width=size, skip_system_fonts=True)))).convert("RGBA")


def svg_layer(g, place=(1, 0, 0), box=120):
    s, x, y = place
    w, h = box if isinstance(box, tuple) else (box, box)
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}"><g transform="translate({x} {y}) scale({s})">{ET.tostring(g, encoding="unicode")}</g></svg>'


def reach(g):
    """Smallest circle around the drawn mark, in mark units: centre x, centre y, radius."""
    k = 8
    a = np.asarray(draw(svg_layer(g), 120 * k))[..., 3] > 8
    y, x = np.nonzero(a & ~(np.roll(a, 1, 0) & np.roll(a, -1, 0) & np.roll(a, 1, 1) & np.roll(a, -1, 1)))
    p, c = np.stack([x, y], 1) + 0.5, np.array([480.0, 480.0])
    for i in range(1, 20000):  # Badoiu-Clarkson: walk towards the farthest point in ever smaller steps
        c += (p[np.argmax(((p - c) ** 2).sum(1))] - c) / (i + 1)
    return c[0] / k, c[1] / k, float(np.sqrt(((p - c) ** 2).sum(1).max())) / k


def placed(v):
    """The kit's own placement. Only when a mask could cut the mark is it moved, and made smaller if moving is not enough."""
    g, (s, x, y), limit = mark_of(f"mark_{v}"), kit_place(v), SAFE / 2
    cx, cy, r = reach(g)
    layer = np.asarray(draw(svg_layer(g, (s, x, y), CANVAS), 1080))[..., 3] > 8
    py, px = np.nonzero(layer)
    far = float(np.hypot(px + 0.5 - 540, py + 0.5 - 540).max()) / 10
    if far <= limit:
        return (s, x, y), f"kit placement, reaches {far:.1f} of {limit:.0f} dp"
    t = min(s, (limit - 0.3) / r)
    return (t, CANVAS / 2 - cx * t, CANVAS / 2 - cy * t), f"kit placement reached {far:.1f} of {limit:.0f} dp, so it was centred" + (f" and scaled to {t / s:.0%}" if t < s else "") + f"; reaches {r * t:.1f} dp now"


def group(*children):
    g = ET.Element(f"{S}g")
    g.extend(children)
    return g


def lockup(v):
    """Mark and wordmark without the empty edge around them: the drawing, how to place it, and its size."""
    g = group(*ET.parse(KIT / f"lockup_{v}_transparent.svg").getroot().findall(f"{S}g"))
    # Cropped to all three together, so that the name has the same size on every day.
    return g, *trimmed(group(*[x for w in VARIANTS for x in ET.parse(KIT / f"lockup_{w}_transparent.svg").getroot().findall(f"{S}g")]), 912, 360)


def wordmark():
    g = group(ET.parse(KIT / "lockup_classic_transparent.svg").getroot().findall(f"{S}g")[1])
    return g, *trimmed(g, 912, 360)


def trimmed(g, w, h):
    a = np.asarray(draw(svg_layer(g, box=(w, h)), w * 2))[..., 3] > 8
    y, x = np.nonzero(a.any(1))[0], np.nonzero(a.any(0))[0]
    x0, y0, x1, y1 = x[0] // 2 - 2, y[0] // 2 - 2, x[-1] // 2 + 3, y[-1] // 2 + 3
    return (1, int(-x0), int(-y0)), (int(x1 - x0), int(y1 - y0))


def splash():
    """The plain hanger without a face, for Android's own start screen: 288 dp, of which the inner 192 dp circle is shown."""
    mark = mark_of("mark_classic")
    g = ET.Element(f"{S}g", {**mark.attrib, "stroke": palette("dayoff")[1]})
    g.extend(list(mark)[:2])  # hook and body
    assert [c.get("d")[:7] for c in g] == ["M60 40 ", "M60 40 "], "the kit's hanger has changed"
    cx, cy, _ = reach(g)
    return g, (1.4, 144 - cx * 1.4, 144 - cy * 1.4)


def shape(size, kind):
    k = 4
    m, n = Image.new("L", (size * k, size * k)), size * k - 1
    d = ImageDraw.Draw(m)
    if kind == "circle":
        d.ellipse((0, 0, n, n), fill=255)
    elif kind == "squircle":
        t = np.linspace(0, 2 * np.pi, 721)
        d.polygon([(n / 2 * (1 + np.sign(np.cos(a)) * abs(np.cos(a)) ** 0.5), n / 2 * (1 + np.sign(np.sin(a)) * abs(np.sin(a)) ** 0.5)) for a in t], fill=255)
    else:
        d.rounded_rectangle((0, 0, n, n), radius=n * 0.2, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def launcher(v, place, size, kind, back=None, line=None):
    """What a launcher shows: both layers, the middle 72 of 108 dp, cut to the mask."""
    whole, g = round(size * CANVAS / SEEN), mark_of(f"mark_{v}")
    top = draw(svg_layer(g, place, CANVAS), whole)
    im = Image.new("RGBA", (whole, whole), back or palette(v)[0])
    if line:
        flat = Image.new("RGBA", top.size, line)
        flat.putalpha(top.getchannel("A"))
        top = flat
    im.alpha_composite(top)
    o = (whole - size) // 2
    im = im.crop((o, o, o + size, o + size))
    im.putalpha(shape(size, kind))
    return im


# ---------------------------------------------------------------- check against Google's renderer
def jar(group, name, ver):
    return next((GRADLE / group / name / ver).glob(f"*/{name}-{ver}.jar"))


def near(a):
    """The drawn area and two pixels around it."""
    for _ in range(2):
        a = a | np.roll(a, 1, 0) | np.roll(a, -1, 0) | np.roll(a, 1, 1) | np.roll(a, -1, 1)
    return a


def check(pairs, size=1728):
    """Draws every VectorDrawable with Google's renderer and the same thing from the kit with resvg. Outlines may differ by two
    of 1728 pixels (0.12 dp on a launcher icon, 0.03 dp on a notification icon), because Google's renderer rounds lines to whole pixels."""
    cp = ":".join(map(str, [jar("com.android.tools", "sdk-common", SDK_COMMON), jar("com.android.tools", "common", SDK_COMMON), jar("com.google.guava", "guava", GUAVA), jar("org.jetbrains.kotlin", "kotlin-stdlib", KOTLIN)]))
    lines = []
    with tempfile.TemporaryDirectory() as t:
        out = [f"{t}/{i}.png" for i in range(len(pairs))]  # size is the longer side
        subprocess.run(["java", "-Djava.awt.headless=true", "-cp", cp, HERE / "tools/VdRender.java", str(size), *[x for (f, _, _), o in zip(pairs, out) for x in (str(f), o)]], check=True)
        for (f, svg, colour), o in zip(pairs, out):
            a, b = np.asarray(Image.open(o).convert("RGBA")).astype(int), np.asarray(draw(svg, size)).astype(int)
            assert abs(a.shape[0] - b.shape[0]) <= 1 and a.shape[1] == b.shape[1], (f, a.shape, b.shape)  # half a pixel may round either way
            a, b = (x[:min(a.shape[0], b.shape[0])] for x in (a, b))
            solid = (a[..., 3] > 250) & (b[..., 3] > 250)
            tint = int(np.abs(a[solid][:, :3] - np.array([int(colour[i:i + 2], 16) for i in (1, 3, 5)])).max())
            both = np.minimum(a[..., 3], b[..., 3]).sum() / np.maximum(a[..., 3], b[..., 3]).sum()
            p, q = a[..., 3] > 128, b[..., 3] > 128
            wrong = int((p & ~near(q)).sum() + (q & ~near(p)).sum())
            lines.append(f"{f.name:32} overlap {both:7.2%}   pixels in the wrong place {wrong}   colour off by {tint}")
            assert both > 0.98 and wrong == 0 and tint <= 1, lines[-1]
    return lines


# ---------------------------------------------------------------- contact sheet
def sheet(places):
    def f(n):
        font = ImageFont.truetype(str(HERE.parent / "app/assets/fonts/Outfit.ttf"), n)
        font.set_variation_by_axes([500])
        return font

    W, row = 2180, 560
    im = Image.new("RGB", (W, 100 + row * 3 + 40), "#E9EBEE")
    d = ImageDraw.Draw(im)
    d.text((40, 28), "NextFit logo assets", font=f(36), fill="#111")
    d.text((440, 40), "Sizes in dp are drawn at 3x, as on a normal phone. The ring is Android's 66 dp safe zone.", font=f(20), fill="#555")
    for n, v in enumerate(VARIANTS):
        y, (bg, line) = 100 + n * row, palette(v)
        d.rounded_rectangle((24, y, W - 24, y + row - 24), 24, fill="#FFFFFF")
        d.text((48, y + 18), {"classic": "Classic day", "casual": "Casual day", "dayoff": "Day off"}[v], font=f(28), fill="#111")
        say = lambda x, yy, s: d.text((x, yy), s, font=f(17), fill="#555")
        # The mark: 1x, then 24, 48 and 108 dp.
        x = 48
        for name, px in (("1x (120 px)", 120), ("24 dp", 72), ("48 dp", 144), ("108 dp", 324)):
            box = Image.new("RGBA", (px, px), bg)
            box.alpha_composite(draw(svg_layer(mark_of(f"mark_{v}")), px))
            im.paste(box, (x, y + 90), box)
            say(x, y + 64, name)
            x += px + 24
        # Launcher shapes with the safe zone, then the themed icon.
        x0 = x + 16
        for k, kind in enumerate(("circle", "squircle", "square")):
            ic = launcher(v, places[v], 168, kind)
            im.paste(ic, (x0 + k * 186, y + 90), ic)
            say(x0 + k * 186, y + 64, f"App icon, {kind}")
        r = 168 * SAFE / SEEN / 2
        d.ellipse((x0 + 84 - r, y + 174 - r, x0 + 84 + r, y + 174 + r), outline="#FF5A5A", width=1)
        for k, (back, ln, name) in enumerate((("#D8E2F4", "#223A66", "Themed, light"), ("#22304A", "#C6D6F7", "Themed, dark"))):
            ic = launcher(v, places[v], 144, "circle", back, ln)
            im.paste(ic, (x0 + k * 186, y + 304), ic)
            say(x0 + k * 186, y + 278, name)
        for k, d48 in enumerate((48, 72, 96)):  # what mdpi, hdpi and xhdpi phones get
            ic = Image.open(ANDROID / f"mipmap-{('mdpi', 'hdpi', 'xhdpi')[k]}/ic_launcher_{v}.png")
            im.paste(ic, (x0 + 372 + (0, 58, 0)[k], y + (304, 304, 386)[k]), ic)
        say(x0 + 372, y + 278, "Old phones, real size")
        # Status bar.
        x1 = x0 + 590
        say(x1, y + 64, "Notification: 24 dp at 1x, 2x, 3x, then 48 and 108 dp")
        xx = x1
        for px in (24, 48, 72, 144, 324):
            for back, tone, dy in (("#101216", "#FFFFFF", 0), ("#F4F5F7", "#33363B", 1)):
                if px > 72 and dy:
                    continue
                a = draw((KIT / f"notification_{v}.svg").read_text(), px).getchannel("A")
                yy = y + 90 + dy * 88
                d.rectangle((xx, yy, xx + px + 11, yy + px + 11), fill=back)
                im.paste(Image.new("RGB", (px, px), tone), (xx + 6, yy + 6), a)
            xx += px + 20
        # Wordmark.
        lk = draw((KIT / f"lockup_{v}_on-colour.svg").read_text(), 350)
        im.paste(lk, (x1, y + 370), lk)
    im.save(HERE / "preview.png", optimize=True)


# ---------------------------------------------------------------- everything
def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def install():
    """Copies the results into the app. The folders belong to this script, so a file that is no longer made disappears."""
    for d in (PLUGIN / "drawable", PLUGIN / "mipmap-anydpi-v26", APP / "assets/brand"):
        shutil.rmtree(d, ignore_errors=True)
    # The app needs Android 8, where the picture versions of the launcher icon are never used.
    for d in ("drawable", "mipmap-anydpi-v26"):
        shutil.copytree(ANDROID / d, PLUGIN / d)
    (PLUGIN / "values").mkdir(exist_ok=True)
    shutil.copyfile(ANDROID / "values/colors.xml", PLUGIN / "values/brand_colors.xml")
    shutil.copytree(FLUTTER, APP / "assets/brand")
    write(APP / "lib/brand/colours.g.dart", "// Made by branding/build_assets.py from branding/kit/svg. Do not edit.\n\n/// Background and line colour of each variant.\nconst brandColours = {\n"
          + "".join("  '%s': (0xFF%s, 0xFF%s),\n" % (v, *(c[1:] for c in palette(v))) for v in VARIANTS) + "};\n")


def main():
    for d in (ANDROID, HERE / "flutter", STORE):
        shutil.rmtree(d, ignore_errors=True)
    places, notes, pairs, wide = {}, [], [], []
    for v in VARIANTS:
        (bg, line), mark, stat = palette(v), mark_of(f"mark_{v}"), mark_of(f"notification_{v}")
        places[v], why = placed(v)
        notes.append(f"{v}: {why}")
        for name, colour in (("fg", None), ("mono", "#FFFFFF")):
            f = ANDROID / f"drawable/ic_launcher_{name}_{v}.xml"
            write(f, vector(mark, CANVAS, CANVAS, colour, places[v]))
            pairs.append((f, svg_layer(mark, places[v], CANVAS), colour or line))
        f = ANDROID / f"drawable/ic_stat_{v}.xml"
        write(f, vector(stat, 24, 120))
        pairs.append((f, (KIT / f"notification_{v}.svg").read_text(), "#FFFFFF"))
        for end, kind in (("", "square"), ("_round", "circle")):
            write(ANDROID / f"mipmap-anydpi-v26/ic_launcher_{v}{end}.xml", NOTE + f"""<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/brand_bg_{v}" />
    <foreground android:drawable="@drawable/ic_launcher_fg_{v}" />
    <monochrome android:drawable="@drawable/ic_launcher_mono_{v}" />
</adaptive-icon>
""")
            for dpi, px in (("m", 48), ("h", 72), ("xh", 96), ("xxh", 144), ("xxxh", 192)):
                p = ANDROID / f"mipmap-{dpi}dpi/ic_launcher_{v}{end}.png"
                p.parent.mkdir(parents=True, exist_ok=True)
                launcher(v, places[v], px, kind).save(p, optimize=True)
        g, place, size = lockup(v)
        f = ANDROID / f"drawable/brand_lockup_{v}.xml"
        write(f, vector(g, (40 * size[0] / size[1], 40), size, None, place))
        wide.append((f, svg_layer(g, place, size), line))
        f = ANDROID / f"drawable/brand_mark_{v}.xml"
        write(f, vector(mark, 40, 120))
        pairs.append((f, (KIT / f"mark_{v}.svg").read_text(), line))
        write(ANDROID / f"drawable/brand_card_{v}.xml", NOTE + f"""<shape xmlns:android="http://schemas.android.com/apk/res/android">
    <solid android:color="@color/brand_bg_{v}" />
    <corners android:radius="24dp" />
</shape>
""")
        FLUTTER.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(KIT / f"mark_{v}.svg", FLUTTER / f"mark_{v}.svg")
        shutil.copyfile(KIT / f"lockup_{v}_transparent.svg", FLUTTER / f"lockup_{v}.svg")
        STORE.mkdir(exist_ok=True)
        draw((KIT / f"app-icon_{v}.svg").read_text(), 512).convert("RGB").save(STORE / f"icon_{v}_512.png", optimize=True)
    write(ANDROID / "values/colors.xml", NOTE + "<resources>\n" + "".join(f'    <color name="brand_bg_{v}">{palette(v)[0]}</color>\n    <color name="brand_line_{v}">{palette(v)[1]}</color>\n' for v in VARIANTS) + "</resources>\n")
    g, place = splash()
    write(ANDROID / "drawable/ic_splash.xml", vector(g, 288, 288, None, place))
    pairs.append((ANDROID / "drawable/ic_splash.xml", svg_layer(g, place, 288), palette("dayoff")[1]))
    ET.register_namespace("", S[1:-1])
    write(FLUTTER / "wordmark.svg", svg_layer(*wordmark()))
    notes += check(pairs) + check(wide, 3456)  # wide logos hold smaller marks
    sheet(places)
    install()
    java = subprocess.run(["java", "-version"], capture_output=True, text=True).stderr.splitlines()[0]
    write(HERE / "BUILD.txt", "\n".join(["Tools: " + ", ".join(f"{p} {version(p)}" for p in ("resvg-py", "pillow", "numpy")) + f"; Google sdk-common {SDK_COMMON}; {java}", "", *notes, ""]))
    print((HERE / "BUILD.txt").read_text())


if __name__ == "__main__":
    main()
