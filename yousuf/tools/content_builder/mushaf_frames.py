"""يقصّ إطارات صفحات الطبعات المصوّرة إلى assets/mushaf_frames/<id>.webp.

كل ملف: ركن علوي أيسر + وحدة زخرفة أفقية عن يمينه + وحدة رأسية تحته؛ والباقي
شفاف. يركّبها PrintedFrame (بقية الأركان انعكاس). الصفحات نفسها تختلف والإطار
ثابت، فوسيط صفحات كثيرة يمحو الكلام ويُبقي الإطار.

  python -X utf8 tools/content_builder/mushaf_frames.py D:/coding/Lib/yousuf-mushaf-pages/editions
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter, ImageOps

OUT = Path(__file__).resolve().parents[2] / "assets/mushaf_frames"
# المعرّف: (الطبعة، قلب رأسي؟، صفحات الوسيط) ← يسار، أعلى، نهاية الشريط س/ص،
# نهاية الركن س/ص (مركز تناظر)، طول الوحدة س/ص
SPEC = {
    "madinah": ("madinah1441", False, 51, 270, 190, 347, 271, 498, 431, 180, 189),
    "oman": ("oman", True, 51, 113, 69, 219, 174, 313, 218, 206, 211),
    "qatar": ("qatar", False, 1, 134, 130, 251, 243, 356, 346, 141, 140),
}


def median(d, e, n):
    if n == 1:
        return Image.open(d / e / "300.webp").convert("RGB")
    pages = range(60, 468, 8)
    a = np.stack([np.asarray(Image.open(d / e / f"{p:03d}.webp").convert("RGB")) for p in pages])
    return Image.fromarray(np.median(a, axis=0).astype("uint8"))


def to_alpha(rgb, where):
    """الأبيض ← شفاف في المنطقة where (يطابق الأصل على الأبيض وبلا هالة على الداكن)."""
    a = np.where(where, 1 - rgb.min(2) / 255, 1.0)
    a[a < 0.06] = 0
    safe = np.maximum(a, 1e-3)[..., None]
    c = np.where(where[..., None], (rgb - 255 * (1 - a[..., None])) / safe, rgb)
    return np.dstack([np.clip(c, 0, 255), a * 255]).astype("uint8")


def exterior(rgb):
    """البياض المتصل بالحافتين اليسرى والعليا."""
    white = rgb.min(2) > 205
    ext = np.zeros_like(white)
    ext[0, :] = white[0, :]
    ext[:, 0] = white[:, 0]
    while True:
        g = np.asarray(Image.fromarray(ext).convert("L").filter(ImageFilter.MaxFilter(3))) > 0
        g &= white
        if (g == ext).all():
            break
        ext = g
    return np.asarray(Image.fromarray(ext).convert("L").filter(ImageFilter.MaxFilter(5))) > 0


def repeating(d):
    for fid, (e, flip, n, x0, y0, xb, yb, cx, cy, px, py) in SPEC.items():
        im = median(d, e, n)
        if flip:
            im = ImageOps.flip(im)
        rgb = np.asarray(im.crop((x0, y0, cx + px, cy + py))).astype(float)
        out = to_alpha(rgb, exterior(rgb))
        out[yb - y0:, xb - x0:] = 0
        Image.fromarray(out).save(OUT / f"{fid}.webp", lossless=True, method=6)
        print(fid, dict(cornerW=cx - x0, cornerH=cy - y0, bandX=xb - x0, bandY=yb - y0, tileW=px, tileH=py))


def shamarly(d):
    """خطّان وخرطوشتان بحبر واحد: قناع شفافية يُلوَّن في التطبيق."""
    im = np.asarray(median(d, "shamarly", 51)).astype(float)
    im[82:137, 560:745] = 255  # اسم السورة
    im[1644:1678, 598:690] = 255  # رقم الصفحة
    a = np.clip((255 - im[..., 1]) / (255 - 82), 0, 1)
    a[a < 0.2] = 0
    ink = np.dstack([np.full(a.shape, 161), np.full(a.shape, 82), np.full(a.shape, 64), a * 255]).astype("uint8")
    for name, (l, t, r, b) in dict(top=(380, 58, 907, 152), bottom=(478, 1626, 809, 1702)).items():
        p = ink[t:b, l:r]
        # ما تحت الخط الداخلي نصّ لا إطار.
        Image.fromarray(p).save(OUT / f"shamarly_{name}.webp", lossless=True, method=6)
        rows = [int(y) + t for y in np.where((a[:, l + 2:l + 8] > .6).all(1))[0] if t <= y < b]
        print(name, p.shape, "line rows", rows)
    print("cols", np.where((a[700:1000] > .6).mean(0) > .9)[0])


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    repeating(Path(sys.argv[1]))
    shamarly(Path(sys.argv[1]))
