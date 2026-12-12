#!/usr/bin/env python3
"""ترجمات معاني القرآن من QuranEnc.com (الفرنسية والألمانية) بصيغة quran_extras.

    python -X utf8 tools/content_builder/quranenc_translations.py

المصدر: ملفات CSV من https://quranenc.com في sources/quranenc/.
شروط النشر: بلا تعديل ولا إضافة ولا حذف، مع ذكر الناشر والمصدر ورقم الإصدار،
والإبقاء على بيانات الملف (محفوظة في meta.source_info). لذلك يُنسخ النص
والحواشي حرفياً؛ الحواشي تحت الترجمة.
"""

from __future__ import annotations

import csv
import gzip
import hashlib
import io
import json
import sqlite3
from pathlib import Path

from quran_extras import FORMAT_VERSION, SCHEMA

HERE = Path(__file__).resolve().parent
OUT = HERE / "out" / "quran_extras"

# (المعرّف، ملف المصدر، الاسم العربي، الاسم الإنجليزي، اللغة، المؤلف والمصدر)
SOURCES = [
    ("fr_maach", "french_rashid_v1.0.3", "الفرنسية — رشيد معاش", "French — Rachid Maach",
     "fr", "Rachid Maach · QuranEnc.com v1.0.3"),
    ("de_bubenheim", "german_bubenheim_v1.1.5", "الألمانية — بوبنهايم وإلياس",
     "German — Bubenheim & Elyas", "de",
     "Frank Bubenheim & Nadeem Elyas · QuranEnc.com v1.1.5"),
]


def build(spec: tuple, ayat: set) -> dict:
    slug, source, name_ar, name_en, lang, author = spec
    raw = (HERE / "sources" / "quranenc" / f"{source}.csv").read_text(encoding="utf-8-sig")
    start = raw.index("id,sura,aya,translation,footnotes")
    rows = list(csv.DictReader(io.StringIO(raw[start:], newline="")))
    if len(rows) != 6236 or {(int(r["sura"]), int(r["aya"])) for r in rows} != ayat:
        raise SystemExit(f"{slug}: الآيات لا تطابق المصحف")

    path = OUT / f"{slug}.sqlite"
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.executescript(SCHEMA)
    bodies: dict[str, int] = {}
    for r in rows:
        if not r["translation"].strip():
            raise SystemExit(f"{slug}: ترجمة فارغة {r['sura']}:{r['aya']}")
        text = "\n\n".join(p.strip() for p in (r["translation"], r["footnotes"]) if p.strip())
        if text not in bodies:
            bodies[text] = len(bodies) + 1
            db.execute("INSERT INTO body VALUES (?, ?)", (bodies[text], text))
        db.execute("INSERT INTO ayah VALUES (?, ?)",
                   (int(r["sura"]) * 1000 + int(r["aya"]), bodies[text]))
    for k, v in {
        "slug": slug, "kind": "translation", "name_ar": name_ar, "name_en": name_en,
        "language": lang, "author": author, "format": str(FORMAT_VERSION),
        "source": "https://quranenc.com", "source_info": raw[:start].strip(),
    }.items():
        db.execute("INSERT INTO meta VALUES (?, ?)", (k, v))
    db.commit()
    db.execute("VACUUM")
    db.close()

    data = gzip.compress(path.read_bytes(), 9, mtime=0)
    (OUT / f"{slug}.sqlite.gz").write_bytes(data)
    entry = {"slug": slug, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
    (OUT / f"{slug}.json").write_text(json.dumps(entry, indent=2), encoding="utf-8")
    return entry


if __name__ == "__main__":
    content = sqlite3.connect(HERE.parents[1] / "assets" / "db" / "content.sqlite")
    ayat = set(content.execute("SELECT surah_id, number FROM ayah"))
    OUT.mkdir(parents=True, exist_ok=True)
    for spec in SOURCES:
        print(build(spec, ayat))
