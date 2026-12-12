#!/usr/bin/env python3
"""خرائط الأدوار والأبواب والخدمات من الخريطة التفاعلية للهيئة العامة للعناية بشؤون
المسجد الحرام والمسجد النبوي (maps.alharamain.gov.sa).

    python tools/content_builder/haramain_official.py --src DIR

DIR يحوي ما صُدِّر من الخريطة الرسمية:
    geo/<floorId>.txt            خرائط أدوار المسجد الحرام (GeoJSON كما على الموقع)
    geo_madinah/<floorId>.txt    خرائط أدوار المسجد النبوي
    makkah_pois.json             الأبواب والخدمات: [فئة، دور، lat، lon، ar، en، ur، fr، tr]
    madinah_pois.json            {g28, g11, rest, wc}

يُخرج assets/haramain/official.json: لكل حرم أدواره (مضلعات مبسّطة بألوانها
الأصلية) ونقاطه. البيانات ملك الهيئة — لا تُوزَّع النسخة العامة بها قبل إذنها.
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/haramain/official.json"

# الأدوار المنطقية: (المفتاح، الاسم العربي، الإنجليزي، المستوى، [أرقام ملفات الأدوار]).
FLOORS = {
    "makkah": [
        ("b1", "البدروم", "Basement", -1, [42, 44, 50]),
        ("gf", "الدور الأرضي", "Ground floor", 0, [40, 37, 36, 41]),
        ("gm", "ميزانين الأرضي", "Ground mezzanine", 0.5, [70]),
        ("m1", "الميزانين الأول", "First mezzanine", 1.5, [51, 72, 53]),
        ("f1", "الدور الأول", "First floor", 1, [46, 59, 58, 48]),
        ("m2", "الميزانين الثاني", "Second mezzanine", 2.5, [55, 73, 54]),
        ("f2", "الدور الثاني", "Second floor", 2, [38, 91, 39]),
        ("f3", "الدور الثالث", "Third floor", 3, [71]),
        ("rf", "السطح", "Roof", 4, [33, 35, 34, 85]),
    ],
    "madinah": [
        ("p2", "المواقف السفلية", "Lower parking", -2, [95]),
        ("p1", "المواقف العلوية", "Upper parking", -1, [94]),
        ("gf", "الدور الأرضي", "Ground floor", 0, [12]),
        ("rf", "السطح", "Roof", 1, [24]),
    ],
}
CENTER = {"makkah": (21.4225, 39.8262), "madinah": (24.4685, 39.6105)}
SCALE = 1e6  # الإحداثيات أعداد صحيحة بوحدة ١٠⁻⁶ درجة (~١١ سم).
TOLERANCE_M = 0.35  # تبسيط Douglas–Peucker.
MIN_AREA_M2 = 0.12


def rdp(points, eps):
    if len(points) < 4:
        return points
    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        ax, ay = points[a]
        bx, by = points[b]
        dx, dy = bx - ax, by - ay
        norm = math.hypot(dx, dy) or 1e-9
        best, idx = 0.0, -1
        for i in range(a + 1, b):
            px, py = points[i]
            d = abs(dy * (px - ax) - dx * (py - ay)) / norm
            if d > best:
                best, idx = d, i
        if best > eps and idx > 0:
            keep[idx] = True
            stack += [(a, idx), (idx, b)]
    return [p for p, k in zip(points, keep) if k]


def simplify_ring(pts, eps):
    """تبسيط حلقة مغلقة: تُقسم عند أبعد نقطة عن البداية ثم يبسَّط كل نصف."""
    if pts and pts[0] == pts[-1]:
        pts = pts[:-1]
    if len(pts) < 4:
        return pts
    x0, y0 = pts[0]
    far = max(range(len(pts)), key=lambda i: (pts[i][0] - x0) ** 2 + (pts[i][1] - y0) ** 2)
    a = rdp(pts[: far + 1], eps)
    b = rdp(pts[far:] + [pts[0]], eps)
    return a[:-1] + b[:-1]


def build_floor(key, files, src_dir, center):
    lat0, lon0 = center
    mx = 111320.0 * math.cos(math.radians(lat0))
    my = 110574.0
    layers: dict[tuple, list] = {}
    lines: dict[tuple, list] = {}

    def encode(pts):
        ints, px, py = [], 0, 0
        for x, y in pts:
            ix = round((x / mx) * SCALE)
            iy = round((y / my) * SCALE)
            ints += [ix - px, iy - py]
            px, py = ix, iy
        return ints

    for fid in files:
        path = src_dir / f"{fid}.txt"
        data = json.loads(path.read_text(encoding="utf-8"))
        for feat in data["features"]:
            g = feat.get("geometry") or {}
            p = feat.get("properties") or {}
            if g.get("type") in ("LineString", "MultiLineString") and g.get("coordinates"):
                parts = g["coordinates"] if g["type"] == "MultiLineString" else [g["coordinates"]]
                color = (p.get("stroke") or "#6f7376").lower()
                width = float(p.get("stroke-width") or 1)
                for part in parts:
                    pts = [((lon - lon0) * mx, (lat - lat0) * my) for lon, lat, *_ in part]
                    pts = rdp(pts, TOLERANCE_M)
                    if len(pts) >= 2:
                        lines.setdefault((color, width), []).append(encode(pts))
                continue
            if g.get("type") not in ("Polygon", "MultiPolygon") or not g.get("coordinates"):
                continue
            fill = (p.get("fill") or "#cccccc").lower()
            height = float(p.get("height") or 0)
            ext = (p.get("extrusion-color") or fill).lower()
            polys = g["coordinates"] if g["type"] == "MultiPolygon" else [g["coordinates"]]
            for poly in polys:
                rings_out = []
                for ring in poly:
                    pts = [((lon - lon0) * mx, (lat - lat0) * my) for lon, lat, *_ in ring]
                    area = 0.5 * abs(sum(x1 * y2 - x2 * y1 for (x1, y1), (x2, y2)
                                         in zip(pts, pts[1:] + pts[:1])))
                    if area < MIN_AREA_M2:
                        continue
                    pts = simplify_ring(pts, TOLERANCE_M)
                    if len(pts) < 3:
                        continue
                    rings_out.append(encode(pts))
                if rings_out:
                    layers.setdefault((height, fill, ext), []).append(rings_out)
    # الأرضية أولاً ثم الأعلى (الأعمدة والجدران فوقها).
    out = [
        {"h": h, "c": c, "e": e, "p": polys}
        for (h, c, e), polys in sorted(layers.items(), key=lambda kv: kv[0])
    ]
    return out, [{"c": c, "w": w, "l": ls} for (c, w), ls in lines.items()]


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--src", type=Path, required=True)
    args = ap.parse_args()
    out = {
        "source": "الهيئة العامة للعناية بشؤون المسجد الحرام والمسجد النبوي — maps.alharamain.gov.sa",
        "scale": SCALE,
        "mosques": {},
    }
    for mosque, floors in FLOORS.items():
        src = args.src / ("geo" if mosque == "makkah" else "geo_madinah")
        center = CENTER[mosque]
        fl = []
        for key, ar, en, level, files in floors:
            layers, lines = build_floor(key, files, src, center)
            fl.append({"key": key, "ar": ar, "en": en, "level": level,
                       "layers": layers, "lines": lines})
            print(mosque, key, sum(len(l["p"]) for l in layers), "polygons")
        out["mosques"][mosque] = {"origin": [round(c * SCALE) for c in center], "floors": fl}

    # النقاط: [فئة، lat، lon، ar، en، ur، fr، tr]
    mk = json.loads((args.src / "makkah_pois.json").read_text(encoding="utf-8"))
    out["mosques"]["makkah"]["pois"] = [
        [p[0], p[2], p[3], *[s.strip() for s in p[4:]]] for p in mk
    ]
    md = json.loads((args.src / "madinah_pois.json").read_text(encoding="utf-8"))
    pois = []
    for n, la, lo in md["g28"]:
        pois.append([28, la, lo, f"بوابة {n}", f"Gate {n}"])
    for g in md["g11"]:
        n, la, lo = g[:3]
        ar = f"{g[3]} - {n}" if len(g) > 3 else f"باب {n}"
        pois.append([11, la, lo, ar, f"Gate {n}"])
    pois += [[p[0], p[1], p[2], *[s.strip() for s in p[3:]]] for p in md["rest"]]
    for n, la, lo, sex in md["wc"]:
        ar = {"m": f"دورة مياه رجال {n}", "w": f"دورة مياه نساء {n}"}.get(sex, f"دورة مياه {n}")
        en = {"m": f"Men's toilets {n}", "w": f"Women's toilets {n}"}.get(sex, f"Toilets {n}")
        pois.append([1, la, lo, ar, en])
    prayer = args.src / "madinah_prayer.json"
    if prayer.exists():
        for la, lo, ar in json.loads(prayer.read_text(encoding="utf-8")):
            code = ar.rsplit("-", 1)[-1].strip()
            kind = "Women's" if "نساء" in ar else "Men's"
            pois.append([3, la, lo, ar, f"{kind} prayer area – {code}"])
    out["mosques"]["madinah"]["pois"] = pois
    OUT.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(OUT, round(OUT.stat().st_size / 1e6, 2), "MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
