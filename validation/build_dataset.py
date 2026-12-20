#!/usr/bin/env python3
"""Build validation/dataset from pinned, openly licensed sources. Safe to re-run: finished files are skipped.

  ~/project_playground/NextFit/server/envs/tools/.venv/bin/python ~/project_playground/NextFit/validation/build_dataset.py

Writes dataset/garments/ (clean), dataset/degraded/<kind>/, manifest.csv, degraded.csv, outfits.yaml, sheets/dataset_*.png.
"""
import csv, gzip, hashlib, io, json, shutil, sys, time, urllib.parse, urllib.request, zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import yaml
from PIL import Image, ImageCms, ImageDraw, ImageFont, ImageOps

V = Path(__file__).resolve().parent
D = V / "dataset"
OLD = Path.home() / "fitcall-tryon-test/input"
CAP_GB, MIN_FREE_GB = 5, 40
UA = {"User-Agent": "dataset-build-script/1.0"}
WARGON = ("https://zenodo.org/records/13788681", "CC BY 4.0", "Nauman, F. (Wargon Innovation), Clothing Dataset for Second-Hand Fashion v3")
ZIP = "https://zenodo.org/api/records/13788681/files/clothing_v3.zip/content"
ABO = "https://amazon-berkeley-objects.s3.amazonaws.com/images/original/"

# id: category, subtype, colour_note, source kind, source reference, note
ITEMS = {
 "t01": ("top", "formal shirt, plain", "white", "wargon", "station1/apr2024/front_2024_04_23_06_17_52.jpg", ""),
 "t02": ("top", "formal shirt, visible buttons", "mid blue", "wargon", "station1/mar2024/front_2024_03_28_10_42_50.jpg", ""),
 "t03": ("top", "formal shirt, striped", "light blue / white", "wargon", "station1/apr2024/front_2024_04_26_08_32_22.jpg", ""),
 "t04": ("top", "shirt, checked", "red / navy / white", "wargon", "station1/may2024/front_2024_05_14_06_57_25.jpg", ""),
 "t05": ("top", "T-shirt, plain", "white", "commons", "Young North Indian man with beard in white t-shirt.jpg", "on-model"),
 "t06": ("top", "T-shirt, small logo", "dark heather grey", "commons", "BlueIEditShirt-plainBackground.jpeg", ""),
 "t07": ("top", "T-shirt, printed", "charcoal, red / mint print", "wargon", "station1/mar2024/front_2024_03_06_10_54_59.jpg", ""),
 "t08": ("top", "hoodie, zipped", "white", "commons", "Nexo white sweatshirt - 2022-07-25.jpg", ""),
 "t09": ("top", "sweatshirt, printed", "green", "commons", "Relikt der ehemaligen KGS Adelby, Bild 01.jpg", ""),
 "t10": ("top", "casual shirt, buttons", "olive green", "commons", "Man wearing green shirt-jacket, blue jeans and desert boots 01.jpg", "on-model"),
 "t11": ("top", "T-shirt, logo", "black", "commons", "Rare By Circle Classic Logo T-Shirt.jpg", ""),
 "t12": ("top", "hoodie", "olive", "wargon", "station1/apr2024/front_2024_04_30_06_44_14.jpg", ""),
 "b01": ("bottom", "jeans", "dark blue", "wargon", "station2/may2024/front_2024_05_28_08_52_59.jpg", ""),
 "b02": ("bottom", "jeans", "light blue", "wargon", "station2/apr2024/front_2024_04_11_07_41_17.jpg", ""),
 "b03": ("bottom", "jeans", "black", "wargon", "station1/may2024/front_2024_05_22_09_17_06.jpg", ""),
 "b04": ("bottom", "cargo", "olive green", "commons", "Cargo pants 001.jpg", ""),
 "b05": ("bottom", "cargo", "khaki", "commons", "Khaki Cargo Pants Front.jpg", ""),
 "b06": ("bottom", "cotton trousers", "beige", "wargon", "station1/apr2024/front_2024_04_22_08_20_56.jpg", ""),
 "b07": ("bottom", "trousers", "charcoal", "wargon", "station1/apr2024/front_2024_04_29_06_45_08.jpg", ""),
 "b08": ("bottom", "cotton trousers", "navy", "wargon", "station2/mar2024/front_2024_03_06_08_49_49.jpg", ""),
 "b09": ("bottom", "work trousers", "black, white piping", "commons", "Zwarte werkbroek met witte bies, van Bulgaarse bouwvakker, objectnr 91220-3.JPG", "1920 px wide rendition of a 2848x4288 original"),
 "b10": ("bottom", "cotton trousers", "tan", "wargon", "station2/mar2024/front_2024_03_15_12_48_33.jpg", ""),
 "b11": ("bottom", "jeans", "mid blue", "commons", "Man wearing green shirt-jacket, blue jeans and desert boots 01.jpg", "on-model, same photo as t10"),
 "s01": ("footwear", "sneakers", "white", "abo", "25/25a2aa44.jpg", "B085J6X264"),
 "s02": ("footwear", "sneakers", "white, black trim", "abo", "34/3460364a.jpg", "B083C7DC88"),
 "s03": ("footwear", "sneakers", "black, white sole", "abo", "53/533cc535.jpg", "B083C7DC77"),
 "s04": ("footwear", "canvas sneakers", "black, white toe", "abo", "7e/7e7dd497.jpg", "B083C76GY5"),
 "s05": ("footwear", "lace-up boots", "black", "abo", "98/986f85c0.jpg", "B08GYDZPJ9"),
 "s06": ("footwear", "Chelsea boots", "dark brown", "abo", "de/de85052d.jpg", "B086KD9GYQ"),
 "s07": ("footwear", "leather loafers", "tan", "abo", "32/32bdf6ea.jpg", "B0846C4TZY"),
 "s08": ("footwear", "leather loafers", "brown", "abo", "e9/e92399f1.jpg", "B0846C3V5S"),
 "s09": ("footwear", "open slippers", "brown", "abo", "ca/ca2c7d9e.jpg", "B08CHVFQX6; bare-foot case, not in the 12 outfits"),
 "l01": ("layer", "overshirt", "grey", "wargon", "station1/mar2024/front_2024_03_15_11_49_10.jpg", ""),
 "l02": ("layer", "open denim shirt", "light blue", "wargon", "station1/apr2024/front_2024_04_29_08_59_19.jpg", ""),
 "u_person": ("person", "full body", "", "user", "person.webp", "base photo"),
 "u_top": ("top", "shirt, buttons", "burgundy", "user", "top.avif", ""),
 "u_bottom": ("bottom", "trousers", "charcoal", "user", "bottom.jpg", "on-model"),
 "u_shoe": ("footwear", "lace-up boots", "brown suede", "user", "shoe.jpg", "props in frame, small"),
}
RENDITION = {"b09": 1920}  # standard width; the 2848x4288 original is rate limited
KINDS = ("small", "jpeg", "small_jpeg")
# bottom, top, footwear, layer as "id:input" (input is clean or one of KINDS)
OUTFITS = [
 ("o01", "light trousers + buttoned shirt + white sneakers, all clean", "b06:clean", "t02:clean", "s01:clean", None),
 ("o02", "dark trousers + plain white shirt + brown loafers", "b07:jpeg", "t01:clean", "s08:clean", None),
 ("o03", "printed tee + dark jeans + black sneakers", "b01:clean", "t07:small", "s03:clean", None),
 ("o04", "the original test outfit, for comparison with the old result", "u_bottom:clean", "u_top:clean", "u_shoe:clean", None),
 ("o05", "striped shirt + navy trousers + tan loafers, degraded inputs", "b08:small_jpeg", "t03:small_jpeg", "s07:small", None),
 ("o06", "hoodie + light jeans + white sneakers", "b02:clean", "t08:clean", "s02:small_jpeg", None),
 ("o07", "checked shirt + black jeans + black boots", "b03:clean", "t04:jpeg", "s05:clean", None),
 ("o08", "sweatshirt + khaki cargo + canvas sneakers", "b05:small", "t09:clean", "s04:jpeg", None),
 ("o09", "on-model shirt and on-model jeans + Chelsea boots", "b11:clean", "t10:clean", "s06:clean", None),
 ("o10", "logo tee + green cargo + white sneakers", "b04:clean", "t06:small_jpeg", "s01:jpeg", None),
 ("o11", "layer: grey overshirt over on-model white tee, tan trousers, brown boots", "b10:clean", "t05:clean", "s06:small", "l01:clean"),
 ("o12", "layer: open denim shirt over black logo tee, black trousers, white sneakers", "b09:jpeg", "t11:clean", "s02:clean", "l02:small"),
]


def log(m):
    print(time.strftime("%H:%M:%S"), m, flush=True)


def fetch(url, headers=None, tries=6):
    for t in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={**UA, **(headers or {})}), timeout=180) as r:
                return r.read(), r
        except Exception as e:
            if t == tries - 1:
                raise
            wait = int(getattr(e, "headers", None) and e.headers.get("Retry-After") or 0) or 5 * (t + 1)
            time.sleep(min(wait, 60))


class RemoteZip(io.RawIOBase):
    def __init__(self):
        _, r = fetch(ZIP, {"Range": "bytes=0-0"})
        if r.status != 206:
            raise RuntimeError("Zenodo no longer supports partial downloads")
        self.n, self.p = int(r.headers["Content-Range"].split("/")[1]), 0

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.p

    def seek(self, o, w=0):
        self.p = [0, self.p, self.n][w] + o
        return self.p

    def readinto(self, b):
        if self.p >= self.n:
            return 0
        data, _ = fetch(ZIP, {"Range": f"bytes={self.p}-{min(self.p + len(b), self.n) - 1}"})
        b[:len(data)] = data
        self.p += len(data)
        return len(data)


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def save(path, data):
    tmp = path.with_name(path.name + ".part")
    tmp.write_bytes(data)
    Image.open(tmp).load()  # refuse truncated or non-image data
    tmp.replace(path)


def get_wargon(todo):
    z = None
    for i, ref, info in todo:
        raw, out = D / "originals" / f"{i}.jpg", D / "garments" / f"{i}.png"
        if not raw.exists():
            z = z or zipfile.ZipFile(io.BufferedReader(RemoteZip(), 1 << 20))
            save(raw, z.read(ref))  # zipfile checks the CRC
        if not out.exists():  # the camera is mounted sideways and writes no EXIF flag: lossless quarter turn
            buf = io.BytesIO()
            Image.open(raw).convert("RGB").transpose(Image.ROTATE_90).save(buf, "PNG")
            save(out, buf.getvalue())
        info[i] = dict(url=f"{WARGON[0]} :: clothing_v3.zip/{ref}", lic=WARGON[1], author=WARGON[2], file=out, native=raw)
        log(f"OK {i}")


def get_abo(todo):
    for i, ref, info in todo:
        out = D / "garments" / f"{i}.jpg"
        if not out.exists():
            save(out, fetch(ABO + ref)[0])
        info[i] = dict(url=ABO + ref, lic="CC BY 4.0", author="Amazon.com, Amazon Berkeley Objects", file=out, native=out)
        log(f"OK {i}")


def rendition(url, width):
    """Wikimedia's own standard-size rendition, which it asks scripts to use for very large originals."""
    u = url.split("?")[0]
    return u.replace("/commons/", "/commons/thumb/") + f"/{width}px-{u.rsplit('/', 1)[1]}"


def get_commons(todo):
    import re
    for i, ref, info in todo:
        meta = D / "originals" / f"{i}.commons.json"
        if not meta.exists():
            q = urllib.parse.urlencode({"action": "query", "format": "json", "titles": "File:" + ref, "prop": "imageinfo", "iiprop": "url|sha1|extmetadata"})
            x = next(iter(json.loads(fetch("https://commons.wikimedia.org/w/api.php?" + q)[0])["query"]["pages"].values()))["imageinfo"][0]
            e = x["extmetadata"]
            meta.write_text(json.dumps({"url": x["url"], "page": x["descriptionurl"], "sha1": x["sha1"], "lic": e["LicenseShortName"]["value"],
                                        "author": re.sub(r"<[^>]+>|\s+", " ", e.get("Artist", {}).get("value", "")).strip()[:120]}, indent=1))
            time.sleep(1)
        m = json.loads(meta.read_text())
        if not (m["lic"].startswith("CC") or "ublic domain" in m["lic"]):
            raise RuntimeError(f"{i}: unexpected licence {m['lic']}")
        out = D / "garments" / f"{i}{Path(ref).suffix.lower()}"
        twin = next((info[j]["file"] for j in list(info) if j != i and ITEMS[j][4] == ref), None)
        if not out.exists():
            if twin and twin.exists():
                shutil.copy2(twin, out)  # two garments from one photo: download it once
            elif i in RENDITION:
                save(out, fetch(rendition(m["url"], RENDITION[i]))[0])
            else:
                data = fetch(m["url"])[0]
                if hashlib.sha1(data).hexdigest() != m["sha1"]:
                    raise RuntimeError(f"{i}: checksum mismatch")
                save(out, data)
                time.sleep(2)
        info[i] = dict(url=m["page"], lic=m["lic"], author=m["author"], file=out, native=out)
        log(f"OK {i}")


def get_user(todo):
    for i, ref, info in todo:
        out = (D / "person" / ref) if i == "u_person" else (D / "garments" / f"{i}{Path(ref).suffix}")
        if not out.exists():
            shutil.copy2(OLD / ref, out)
        info[i] = dict(url=f"own photo, ~/fitcall-tryon-test/input/{ref}", lic="supplied by the user", author="", file=out, native=out)


def upright_srgb(p):
    im = Image.open(p)
    icc = im.info.get("icc_profile")
    im = ImageOps.exif_transpose(im)
    if icc and im.mode == "RGB":
        im = ImageCms.profileToProfile(im, ImageCms.ImageCmsProfile(io.BytesIO(icc)), ImageCms.createProfile("sRGB"))
    if im.mode in ("RGBA", "LA", "P"):
        im = im.convert("RGBA")
        im = Image.alpha_composite(Image.new("RGBA", im.size, "white"), im)
    return im.convert("RGB")


def degrade(i, src):
    rows, im = [], None
    for kind in KINDS:
        out = D / "degraded" / kind / f"{i}.{'png' if kind == 'small' else 'jpg'}"
        if not out.exists():
            im = im or upright_srgb(src)
            x = im
            if "small" in kind and max(im.size) > 400:
                s = 400 / max(im.size)
                x = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
            buf = io.BytesIO()
            x.save(buf, **({"format": "JPEG", "quality": 30} if "jpeg" in kind else {"format": "PNG"}))
            save(out, buf.getvalue())
        with Image.open(out) as o:
            rows.append(dict(id=i, kind=kind, file=out.relative_to(D), size=f"{o.width}x{o.height}", sha256=sha(out)))
    return rows


FONT = {n: ImageFont.load_default(size=n) for n in (15, 18, 24)}


def tile(sheet, p, x, y, w, h):
    a = upright_srgb(p)
    a.thumbnail((w, h), Image.LANCZOS)
    sheet.paste(a, (x + (w - a.width) // 2, y + (h - a.height) // 2))


def sheets(info):
    cw, ch, cols = 230, 330, 8
    rows = []
    for cat in ("top", "bottom", "footwear", "layer"):
        ids = [i for i in ITEMS if ITEMS[i][0] == cat]
        rows += [(cat if k == 0 else "", ids[k:k + cols]) for k in range(0, len(ids), cols)]
    W = Image.new("RGB", (cols * cw + 10, len(rows) * ch + 10), "white")
    d = ImageDraw.Draw(W)
    for r, (_, ids) in enumerate(rows):
        for c, i in enumerate(ids):
            x, y, it = 5 + c * cw, 5 + r * ch, ITEMS[i]
            tile(W, info[i]["file"], x + 4, y + 4, cw - 8, ch - 76)
            with Image.open(info[i]["native"]) as n:
                size = f"{n.width}x{n.height}"
            d.text((x + 6, y + ch - 70), f"{i}  {it[1]}"[:27], fill="black", font=FONT[15])
            d.text((x + 6, y + ch - 51), it[2][:27], fill="#444", font=FONT[15])
            d.text((x + 6, y + ch - 32), f"{size}  {info[i]['lic'].replace('supplied by the user', 'yours')}", fill="#777", font=FONT[15])
    W.save(V / "sheets/dataset_contact.png")

    cw, ch = 300, 330
    W = Image.new("RGB", (4 * 4 * 150 + 10, 0 or 3 * 260 + 10), "white")
    d = ImageDraw.Draw(W)
    for k, (o, title, b, t, s, l) in enumerate(OUTFITS):
        x, y = 5 + k % 4 * 600, 5 + k // 4 * 260
        d.text((x, y), f"{o}  {title}"[:72], fill="black", font=FONT[15])
        for c, ref in enumerate([b, t, s] + ([l] if l else [])):
            i, kind = ref.split(":")
            p = info[i]["file"] if kind == "clean" else next((D / "degraded" / kind).glob(i + ".*"))
            tile(W, p, x + c * 146, y + 24, 140, 190)
            d.text((x + c * 146, y + 216), f"{i} {kind}", fill="#b00020" if kind != "clean" else "#444", font=FONT[15])
    W.save(V / "sheets/dataset_outfits.png")


def main():
    free = shutil.disk_usage(V).free / 1e9
    if free < MIN_FREE_GB:
        sys.exit(f"FAIL: only {free:.0f} GB free")
    for s in ("originals", "garments", "person", *(f"degraded/{k}" for k in KINDS)):
        (D / s).mkdir(parents=True, exist_ok=True)
    info, jobs = {}, {"wargon": get_wargon, "abo": get_abo, "commons": get_commons, "user": get_user}
    with ThreadPoolExecutor(4) as pool:  # one thread per host, one request at a time on each
        futures = [pool.submit(fn, [(i, it[4], info) for i, it in ITEMS.items() if it[3] == k]) for k, fn in jobs.items()]
        for f in futures:
            f.result()
    garments = [i for i in ITEMS if i != "u_person"]
    with ThreadPoolExecutor(8) as pool:
        degraded = [r for rows in pool.map(lambda i: degrade(i, info[i]["file"]), garments) for r in rows]
    with open(D / "manifest.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow("id category subtype colour_note source_url_or_dataset licence original_size sha256 file author note".split())
        for i, it in ITEMS.items():
            x = info[i]
            with Image.open(x["native"]) as n:
                w.writerow([i, *it[:3], x["url"], x["lic"], f"{n.width}x{n.height}", sha(x["file"]), x["file"].relative_to(D), x["author"], it[5]])
    with open(D / "degraded.csv", "w", newline="") as f:
        w = csv.DictWriter(f, ["id", "kind", "file", "size", "sha256"])
        w.writeheader()
        w.writerows(degraded)
    split = lambda r: dict(zip(("id", "input"), r.split(":")))
    data = {"person": "u_person", "outfits": [{"id": o, "note": n, "bottom": split(b), "top": split(t), **({"layer": split(l)} if l else {}), "footwear": split(s)}
                                              for o, n, b, t, s, l in OUTFITS]}
    (V / "outfits.yaml").write_text("# Written by build_dataset.py. input: clean, small, jpeg or small_jpeg\n" + yaml.safe_dump(data, sort_keys=False))
    sheets(info)
    size = sum(p.stat().st_size for p in D.rglob("*") if p.is_file()) / 1e9
    if size > CAP_GB:
        sys.exit(f"FAIL: dataset is {size:.1f} GB, cap {CAP_GB}")
    log(f"DONE {len(garments)} garments, {len(degraded)} degraded copies, {size * 1000:.0f} MB, {shutil.disk_usage(V).free / 1e9:.0f} GB free")


if __name__ == "__main__":
    main()
