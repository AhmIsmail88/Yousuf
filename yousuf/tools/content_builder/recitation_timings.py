#!/usr/bin/env python3
"""توقيتات الآيات للتلاوات الكاملة: assets/audio/recitation_timings.json.

    python tools/content_builder/recitation_timings.py [--src D:/coding/Lib/Quran/Audio]

المصدر: واجهة mp3quran.net (`/api/v3/ayat_timing?surah=&read=`) — بداية كل آية
ونهايتها بالملّي ثانية داخل ملف السورة، لنفس التسجيلات التي في مكتبتنا (تُطابق
بمجلد الخادم في info.json). تُحفظ الاستجابات في out/raw/timings فلا يُعاد
طلبها، ويُطلب واحد كل ~0.35 ث احتراماً للخادم.

الناتج لكل قارئ ولكل سورة قائمة أعداد: [بداية الآية ١، بداية ٢، …، بداية ن،
نهاية ن] بالملّي ثانية — وما قبل الآية ١ (الاستعاذة/البسملة) يبدأ من صفر.
تُخزَّن فروقاً متتالية لتصغير الملف.

التحقق لكل سورة: عدد الآيات = عددها في المصحف، والتوقيتات متزايدة، ونهاية
آخر آية لا تتجاوز مدة الملف إلا قليلاً. السورة التي لا يصحّ توقيتها تُخزَّن
فارغة (تُتلى دون تظليل)، والقارئ الذي يكثر فيه ذلك يُستبعد من المصحف.
"""

from __future__ import annotations

import argparse
import json
import sqlite3
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio" / "recitation_timings.json"
CACHE = Path(__file__).resolve().parent / "out" / "raw" / "timings"
API = "https://www.mp3quran.net/api/v3/ayat_timing"
UA = {"User-Agent": "yousuf-content-builder/1.0"}

# نهاية آخر آية قد تتجاوز مدة الملف قليلاً (اختلاف حساب المدة)، لا أكثر.
END_SLACK_MS = 3000
# القارئ يُضمَّن في المصحف إن صحّ توقيت هذا العدد من السور على الأقل؛ السورة
# التي لم يصحّ توقيتها تُتلى دون تظليل.
MIN_VALID_SURAHS = 108


def get_json(url: str, cache: Path):
    if cache.exists():
        return json.loads(cache.read_text(encoding="utf-8"))
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=30) as r:
                data = json.loads(r.read().decode("utf-8"))
            cache.parent.mkdir(parents=True, exist_ok=True)
            cache.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
            time.sleep(0.35)
            return data
        except Exception as error:  # noqa: BLE001
            print(f"  محاولة {attempt + 1}: {error}")
            time.sleep(2 + attempt * 3)
    raise RuntimeError(f"تعذر جلب {url}")


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", type=Path, default=Path("D:/coding/Lib/Quran/Audio"))
    args = parser.parse_args()

    db = sqlite3.connect(ROOT / "assets" / "db" / "content.sqlite")
    ayah_counts = {sid: n for sid, n in db.execute("SELECT surah_id, COUNT(*) FROM ayah GROUP BY surah_id")}
    index = json.loads((args.src / "index.json").read_text(encoding="utf-8"))
    durations = {r["id"]: [s["duration_s"] for s in sorted(r["surahs"], key=lambda s: s["surah"])]
                 for r in index["reciters"]}

    reads = get_json(f"{API}/reads", CACHE / "reads.json")
    by_folder = {r["folder_url"].rstrip("/"): r["id"] for r in reads}

    # المصاحف الكاملة بحفص في جذر المكتبة فقط (ورش والتلاوات النادرة
    # والروايات المتواترة لا تُتلى في مصحف حفص).
    infos = []
    for info_path in sorted(args.src.glob("*/info.json")):
        info = json.loads(info_path.read_text(encoding="utf-8"))
        if "slug" not in info or "حفص" not in info.get("rewaya", ""):
            continue
        infos.append(info)

    # جلب ما ينقص بطلبين متوازيين (أخف على الخادم من أكثر).
    todo = []
    for info in infos:
        read = by_folder.get((info.get("server") or "").rstrip("/"))
        if read is None:
            continue
        for surah in range(1, 115):
            cache = CACHE / str(read) / f"{surah:03d}.json"
            if not cache.exists():
                todo.append((f"{API}?surah={surah}&read={read}", cache))
    if todo:
        from concurrent.futures import ThreadPoolExecutor
        print(f"جلب {len(todo)} سورة…")
        with ThreadPoolExecutor(max_workers=2) as pool:
            list(pool.map(lambda job: get_json(*job), todo))

    result: dict[str, list[list[int]]] = {}
    for info in infos:
        slug = info["slug"]
        read = by_folder.get((info.get("server") or "").rstrip("/"))
        if read is None:
            print(f"— {slug}: لا توقيتات")
            continue
        surahs: list[list[int]] = []
        bad: list[str] = []
        for surah in range(1, 115):
            rows = get_json(f"{API}?surah={surah}&read={read}", CACHE / str(read) / f"{surah:03d}.json")
            count = ayah_counts[surah]
            rows = sorted(rows, key=lambda r: r["ayah"])
            numbers = [r["ayah"] for r in rows]
            # الفاتحة: بعض التوقيتات تعدّ البسملة «آية ٠» فتنزاح الأرقام بواحد.
            if surah == 1 and numbers == list(range(0, count)):
                ayat = rows
            else:
                ayat = [r for r in rows if r["ayah"] >= 1]
            file_ms = durations[slug][surah - 1] * 1000
            # الآية الأخيرة وحدها ناقصة من البيانات (الحذيفي، التوبة ١٢٩ عند
            # بعضهم): هي ما بعد نهاية السابقة حتى آخر الملف — تُكمَّل بدقة.
            if (
                [r["ayah"] for r in ayat] == list(range(1, count))
                and file_ms - ayat[-1]["end_time"] >= 1500
            ):
                ayat = ayat + [{
                    "ayah": count,
                    "start_time": ayat[-1]["end_time"],
                    "end_time": int(file_ms),
                }]
            problem = None
            if len(ayat) != count or (surah != 1 and [r["ayah"] for r in ayat] != list(range(1, count + 1))):
                problem = f"{len(ayat)} آية بدل {count}"
            else:
                points = [r["start_time"] for r in ayat] + [ayat[-1]["end_time"]]
                if any(b < a for a, b in zip(points, points[1:])):
                    problem = "توقيتات غير متزايدة"
                elif points[-1] > file_ms + END_SLACK_MS:
                    problem = f"نهاية {points[-1] / 1000:.0f}ث بعد الملف {file_ms / 1000:.0f}ث"
            if problem:
                bad.append(f"{surah}: {problem}")
                surahs.append([])  # سورة بلا توقيت: تُتلى دون تظليل
            else:
                surahs.append([points[0]] + [b - a for a, b in zip(points, points[1:])])
        valid = sum(1 for x in surahs if x)
        if valid >= MIN_VALID_SURAHS:
            result[slug] = surahs
            print(f"✓ {slug} (read={read}) {valid}/114" + (f" — بلا توقيت: {'; '.join(bad)}" if bad else ""))
        else:
            print(f"✗ {slug}: {valid}/114 فقط — {'; '.join(bad[:4])}…")

    OUT.write_text(json.dumps({"format": 1, "timings": result}, separators=(",", ":")), encoding="utf-8")
    print(f"{len(result)} قارئاً · {OUT.stat().st_size // 1024} ك.ب ← {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
