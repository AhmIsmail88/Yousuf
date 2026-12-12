#!/usr/bin/env python3
"""رياض الصالحين والأدب المفرد والشمائل: ملفات تُنزَّل بصيغة hadith_books.

    python -X utf8 tools/content_builder/hadith_books_extra.py

المصدر: النص العربي من AhmedBaset/hadith-json v1.2.0 (منقول عن sunnah.com، بلا
رخصة معلنة؛ المتون نفسها ملك عام، ولا نأخذ الترجمة الإنجليزية). بلا درجات.
يُنسخ النص حرفياً إلا علامات حواشٍ يتيمة مثل «(11)» ورمزاً تالفاً واحداً.

لم تُؤخذ من المصدر نفسه: مسند أحمد (ناقص الفصول ٨–٣٠)، المشكاة (ناقصة
الآخر)، بلوغ المرام (مدموج بحواشي محقق معاصر)، الدارمي (رموز تالفة في ١٨٥
حديثاً وكلمات ملتصقة).
"""

from __future__ import annotations

import gzip
import hashlib
import json
import re
import sqlite3
import urllib.request
from pathlib import Path

from hadith_books import FORMAT_VERSION, SCHEMA, clean, search_body

HERE = Path(__file__).resolve().parent
RAW = HERE / "out" / "raw" / "hadith_json"
OUT = HERE / "out" / "hadith_books"
SECTIONS_AR = HERE.parents[1] / "assets" / "hadith" / "sections_ar.json"
BASE = "https://raw.githubusercontent.com/AhmedBaset/hadith-json/v1.2.0/db/by_book/other_books/"

# (ملف المصدر، المعرّف، الاسم العربي، الاسم الإنجليزي، العدد)
BOOKS = [
    ("riyad_assalihin", "riyad", "رياض الصالحين", "Riyad as-Salihin", 1896),
    ("aladab_almufrad", "adab_mufrad", "الأدب المفرد", "Al-Adab al-Mufrad", 1326),
    ("shamail_muhammadiyah", "shamail", "الشمائل المحمدية", "Shamail Muhammadiyah", 402),
]


def load(name: str) -> dict:
    path = RAW / f"{name}.json"
    if not path.exists():
        RAW.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(f"{BASE}{name}.json", timeout=300) as r:
            path.write_bytes(r.read())
    return json.loads(path.read_text(encoding="utf-8"))


def title(text: str) -> str:
    text = re.sub("[\u0640\u200f]", "", text).strip().lstrip("-")
    return re.sub(r"\s+", " ", text).strip()


def body(text: str) -> str:
    text = clean(text)
    text = re.sub(r"(\(\( *)?\(\d{1,2}\)", "", text)  # علامة حاشية بلا حاشية
    text = text.replace("رسول الله 0:", "رسول الله:")
    return re.sub(r"[ \t]+", " ", text).strip()


def build(spec: tuple, names: dict) -> dict:
    source, slug, name_ar, name_en, expected = spec
    data = load(source)
    hadiths, chapters = data["hadiths"], {c["id"]: c for c in data["chapters"]}
    if len(hadiths) != expected:
        raise SystemExit(f"{slug}: {len(hadiths)} بدل {expected}")
    # مقدمات رياض الصالحين (0) أول الكتاب، فيطابق الترقيمُ المطبوع.
    if source == "riyad_assalihin":
        hadiths = sorted(hadiths, key=lambda h: h["chapterId"] != 0)

    path = OUT / f"{slug}.sqlite"
    path.unlink(missing_ok=True)
    db = sqlite3.connect(path)
    db.executescript(SCHEMA)
    sections: list = []
    ranges: dict = {}
    for number, h in enumerate(hadiths, 1):
        text = body(h["arabic"])
        if not text:
            raise SystemExit(f"{slug}: حديث فارغ {number}")
        if h["chapterId"] not in sections:
            sections.append(h["chapterId"])
        section = sections.index(h["chapterId"]) + 1
        ranges.setdefault(section, []).append(number)
        db.execute("INSERT INTO hadith VALUES (?, ?, ?, ?, ?)",
                   (number, str(number), str(number), section, text))
        db.execute("INSERT INTO hadith_fts (rowid, body) VALUES (?, ?)",
                   (number, search_body(text)))
    names[slug] = {}
    for section, numbers in ranges.items():
        if numbers != list(range(numbers[0], numbers[-1] + 1)):
            raise SystemExit(f"{slug}: قسم متقطع {section}")
        chapter = chapters[sections[section - 1]]
        names[slug][str(section)] = title(chapter["arabic"])
        db.execute("INSERT INTO section VALUES (?, ?, ?, ?, ?)",
                   (section, title(chapter["english"]), numbers[0], numbers[-1], len(numbers)))
    for k, v in {"slug": slug, "name_ar": name_ar, "name_en": name_en,
                 "format": str(FORMAT_VERSION), "count": str(len(hadiths)),
                 "source": "AhmedBaset/hadith-json v1.2.0 (sunnah.com), Arabic text"}.items():
        db.execute("INSERT INTO meta VALUES (?, ?)", (k, v))
    db.execute("INSERT INTO hadith_fts(hadith_fts) VALUES ('optimize')")
    db.commit()
    db.execute("VACUUM")
    db.close()
    packed = gzip.compress(path.read_bytes(), 9, mtime=0)
    (OUT / f"{slug}.sqlite.gz").write_bytes(packed)
    return {"slug": slug, "name_ar": name_ar, "name_en": name_en, "bytes": len(packed),
            "sha256": hashlib.sha256(packed).hexdigest(), "count": len(hadiths)}


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    raw = SECTIONS_AR.read_text(encoding="utf-8")
    names = json.loads(raw)
    entries = [build(spec, names) for spec in BOOKS]
    indent = 1 if "\n" in raw.strip() else None
    SECTIONS_AR.write_text(json.dumps(names, ensure_ascii=False, indent=indent), encoding="utf-8")
    (OUT / "extra.json").write_text(json.dumps(entries, ensure_ascii=False, indent=1), encoding="utf-8")
    for e in entries:
        print(e)
