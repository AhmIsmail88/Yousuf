#!/usr/bin/env python3
"""ترقيم صفحات مصاحف الروايات (٦٠٤ صفحة كمطبوعات المجمع).

    python -X utf8 tools/content_builder/riwayat_pages.py

المصدر: بيانات المجمع (github.com/thetruetruth/quran-data-kfgqpc) وفيها رقم
صفحة كل آية في مصحف الرواية المطبوع. الآية الممتدة على صفحتين («٣٤-٣٥») تُعدّ
في صفحة بدايتها. يُتحقق أن السور وعدد آياتها يطابقان حزمة الرواية.

الناتج: assets/mushaf/riwayat_pages.json — لكل رواية: فهرس أول آية (في الحزمة)
لكل صفحة، وجزء كل صفحة.
"""
from __future__ import annotations

import gzip
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / "out/raw/riwayat"
PACKS = HERE / "out/mushaf_qpc"
OUT = HERE.parents[1] / "assets/mushaf/riwayat_pages.json"

SOURCES = {
    "warsh": ("WarshData_v10.json", "warsh_v21"),
    "qaloun": ("QaloonData_v10.json", "qaloun_v21"),
    "douri": ("DooriData_v09.json", "douri_v20"),
    "sousi": ("SoosiData09.json", "sousi_v20"),
    "shuba": ("ShoubaData08.json", "shuba_v20"),
    "bazzi": ("BazziData_v07.json", "bazzi_v30"),
}


def main() -> int:
    out = {}
    for rid, (src, pack) in SOURCES.items():
        data = json.loads((RAW / src).read_text(encoding="utf-8"))
        counts = json.loads(gzip.open(PACKS / f"{pack}.json.gz").read())["counts"]
        old = [0] * 114
        for a in data:
            old[a["sura_no"] - 1] += 1
        if old != counts:
            print(f"{rid}: عدد الآيات يختلف عن الحزمة", file=sys.stderr)
            return 1
        pages = [int(str(a["page"]).split("-")[0]) for a in data]
        if pages != sorted(pages) or pages[-1] != 604:
            print(f"{rid}: ترقيم غير مرتب", file=sys.stderr)
            return 1
        starts, juz = [], []
        for p in range(1, 605):
            i = next((k for k, v in enumerate(pages) if v >= p), len(pages))
            starts.append(i)
            juz.append(data[min(i, len(data) - 1)]["jozz"])
        out[rid] = {"starts": starts, "juz": juz}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
    print(f"{OUT} · {OUT.stat().st_size} بايت")
    return 0


if __name__ == "__main__":
    sys.exit(main())
