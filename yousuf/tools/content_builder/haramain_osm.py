#!/usr/bin/env python3
"""بيانات الحرمين من OpenStreetMap (© مساهمو OpenStreetMap، رخصة ODbL).

    python tools/content_builder/haramain_osm.py [--cache DIR]

يُخرج ``assets/haramain/haramain.json``: الأبواب المرقّمة/المسمّاة، وحدود المسجد،
والكعبة والحجر الأسود وخط بداية الطواف، والمسعى والصفا والمروة. لا تُضاف
إحداثيات يدوياً — كل ما في الملف منقول من الخريطة كما هو.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/haramain/haramain.json"
API = "https://maps.mail.ru/osm/tools/overpass/api/interpreter"

MOSQUES = {
    "makkah": {"center": (21.4225, 39.8262), "radius": 500,
               "name_ar": "المسجد الحرام", "name_en": "Al-Masjid al-Haram"},
    "madinah": {"center": (24.4672, 39.6112), "radius": 650,
                "name_ar": "المسجد النبوي", "name_en": "Al-Masjid an-Nabawi"},
}


def fetch(key: str, cache: Path) -> list[dict]:
    path = cache / f"{key}.json"
    if not path.exists():
        lat, lon = MOSQUES[key]["center"]
        r = MOSQUES[key]["radius"]
        q = f"[out:json][timeout:180];nwr(around:{r},{lat},{lon});out geom;"
        url = API + "?" + urllib.parse.urlencode({"data": q})
        req = urllib.request.Request(url, headers={"User-Agent": "osm-data-builder"})
        with urllib.request.urlopen(req, timeout=300) as resp:
            path.write_bytes(resp.read())
    return json.loads(path.read_text(encoding="utf-8"))["elements"]


def point(e: dict) -> tuple[float, float] | None:
    if e["type"] == "node":
        return round(e["lat"], 7), round(e["lon"], 7)
    geom = e.get("geometry")
    if geom:
        return (round(sum(g["lat"] for g in geom) / len(geom), 7),
                round(sum(g["lon"] for g in geom) / len(geom), 7))
    b = e.get("bounds")
    if b:
        return (round((b["minlat"] + b["maxlat"]) / 2, 7),
                round((b["minlon"] + b["maxlon"]) / 2, 7))
    return None


def line(e: dict) -> list[list[float]]:
    return [[round(g["lat"], 7), round(g["lon"], 7)] for g in e.get("geometry") or []]


def outer(rel: dict, role: str = "outer") -> list[list[list[float]]]:
    """حلقات الحدود (الخارجية أو الداخلية): الأجزاء توصل طرفاً بطرف حتى تنغلق."""
    parts = [[[round(g["lat"], 7), round(g["lon"], 7)] for g in m["geometry"]]
             for m in rel.get("members", [])
             if m.get("role") == role and m.get("geometry")]
    rings = []
    while parts:
        ring = parts.pop(0)
        changed = True
        while ring[0] != ring[-1] and changed:
            changed = False
            for i, part in enumerate(parts):
                if part[0] == ring[-1]:
                    ring += part[1:]
                elif part[-1] == ring[-1]:
                    ring += part[::-1][1:]
                elif part[-1] == ring[0]:
                    ring = part[:-1] + ring
                elif part[0] == ring[0]:
                    ring = part[::-1][:-1] + ring
                else:
                    continue
                parts.pop(i)
                changed = True
                break
        rings.append(ring)
    return rings


def number(t: dict) -> str | None:
    """رقم الباب من ref أو من الاسم («باب الفتح 45»، «301»)."""
    ref = (t.get("ref") or "").strip()
    if ref:
        return ref
    for k in ("name", "name:en"):
        m = re.fullmatch(r"\D*?(\d{1,3}(?:\s*,\s*\d{1,3})*)\D*", t.get(k, ""))
        if m and not re.search(r"entrance\s+\d|tower|floor", t.get(k, ""), re.I):
            return re.sub(r"\s+", "", m.group(1))
    return None


def is_gate(t: dict) -> bool:
    return ("entrance" in t or "door" in t or t.get("barrier") == "gate"
            or t.get("indoor") == "door" or t.get("historic") == "city_gate")


def clean_name(name: str) -> str | None:
    """الاسم بلا أرقام الأبواب («باب قباء - 5» ← «باب قباء»)."""
    n = re.sub(r"\(?\s*\d[\d,\s]*\)?", " ", name or "")
    n = re.sub(r"\s*[-–]\s*(?=[-–]|$)", "", n)
    n = re.sub(r"^\s*[-–]\s*|\s*[-–]\s*$", "", re.sub(r"\s+", " ", n)).strip()
    n = re.sub(r"\s+[-–]\s+[-–]\s+", " - ", n)
    return n or None


HOTEL_WORDS = re.compile(r"hotel|tower|hilton|hyatt|conrad|food|فندق|برج|swiss|pullman|"
                         r"hospital|mall|parking|موقف|مركز|centre|center|library|مكتبة",
                         re.I)


def build(key: str, elements: list[dict]) -> dict:
    gates: dict[tuple, dict] = {}
    out: dict = {"gates": []}
    for e in elements:
        t = e.get("tags") or {}
        name, name_en = t.get("name", ""), t.get("name:en", "")
        if is_gate(t):
            num = number(t)
            label = clean_name(name) or ""
            if not num and not label:
                continue
            if HOTEL_WORDS.search(name + " " + name_en):
                continue
            p = point(e)
            if p is None:
                continue
            k = (num or "", label)
            # بوابات ساحات المسجد النبوي (٣٠١…) غير أبواب المبنى.
            kind = "plaza" if (key == "madinah" and t.get("barrier") == "gate"
                               and num and num[0] == "3" and len(num) >= 3) else "mosque"
            g = gates.setdefault(k, {"number": num, "name_ar": label or None,
                                     "name_en": clean_name(name_en), "kind": kind,
                                     "lat": p[0], "lon": p[1], "levels": []})
            lvl = t.get("level")
            if lvl and lvl not in g["levels"]:
                g["levels"].append(lvl)
        if key == "makkah":
            if e["type"] == "way" and name_en == "Kaaba":
                out["kaaba"] = line(e)
            elif e["type"] == "node" and name_en == "Black Stone":
                out["black_stone"] = [round(e["lat"], 7), round(e["lon"], 7)]
            elif e["type"] == "way" and "Start/End of Tawaf" in name_en:
                out["tawaf_line"] = line(e)
            elif e["type"] == "way" and name_en.startswith("Sa'i / Al Masa'a"):
                out["masa"] = line(e)
            elif e["type"] == "node" and name_en == "As Safa":
                out["safa"] = [round(e["lat"], 7), round(e["lon"], 7)]
            elif e["type"] == "node" and name_en == "Al Marwa":
                out["marwa"] = [round(e["lat"], 7), round(e["lon"], 7)]
            elif e["type"] == "way" and name_en == "Al-Hijr (Hateem)":
                out["hijr"] = line(e)
        if e["type"] == "relation" and t.get("amenity") == "place_of_worship" \
                and t.get("religion") == "muslim" and len(outer(e)) and \
                (name_en in ("Masjid al-Haram", "Al-Masjid an-Nabawi", "Prophet's Mosque")
                 or name in ("مبنى المسجد الحرام", "المسجد النبوي", "المسجد الحرام")):
            out.setdefault("outline", []).extend(outer(e))
            out.setdefault("courtyards", []).extend(outer(e, "inner"))
        if e["type"] == "way" and t.get("amenity") == "place_of_worship" and \
                name in ("المسجد النبوي", "المسجد الحرام") and "outline" not in out:
            out["outline"] = [line(e)]
        if key == "madinah" and e["type"] == "way" and "Rawda" in name_en:
            out["rawdah"] = line(e)
    def sort_key(g):
        n = re.match(r"\d+", g["number"] or "")
        return (0, int(n.group())) if n else (1, g["name_ar"] or "")
    out["gates"] = sorted(gates.values(), key=sort_key)
    m = MOSQUES[key]
    return {"name_ar": m["name_ar"], "name_en": m["name_en"],
            "center": list(m["center"]), **out}


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--cache", type=Path, default=Path("osm_cache"))
    args = ap.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    data = {"source": "© OpenStreetMap contributors (ODbL)", "mosques": {}}
    for key in MOSQUES:
        m = build(key, fetch(key, args.cache))
        data["mosques"][key] = m
        print(key, "gates:", len(m["gates"]), "| keys:",
              [k for k in m if k not in ("gates", "name_ar", "name_en", "center")])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(OUT, OUT.stat().st_size, "bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
