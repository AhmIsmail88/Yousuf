#!/usr/bin/env python3
"""أسماء الله الحسنى من كتاب «شرح أسماء الله الحسنى في ضوء الكتاب والسنة»
للدكتور سعيد بن علي بن وهف القحطاني (مؤلف حصن المسلم)، كما في مستودع
github.com/rn0x/Names_Of_Allah_Json (رخصة MIT).

    python tools/content_builder/asma_husna.py --src asma_allah_alhusna_saeed_alqahtani.json
    python tools/content_builder/finalize.py

- الاسم ومعناه وشرحه وأحاديثه كما في الكتاب، بلا تعديل.
- آيات الاستدلال: يؤخذ موضعها فقط (السورة ورقم الآية)، ويعرض التطبيق نصها من
  مصحف التطبيق (Tanzil) — لا من الملف.
"""
from __future__ import annotations

import argparse
import json
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DB = ROOT / "assets/db/content.sqlite"

DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")
HARAKAT = re.compile(r"[\u064B-\u065F\u0670\u0640\u06D6-\u06ED]")


def norm(name: str) -> str:
    n = HARAKAT.sub("", name).replace("سورة", "").strip()
    n = re.sub("[أإآٱ]", "ا", n).replace("ى", "ي").replace("ة", "ه")
    return re.sub(r"\s+", "", n)


def refs_of(source: str, surahs: dict[str, int]) -> list[list[int]]:
    """«سورة البقرة، الآية: ٢٥٥.» ← [[2, 255]]؛ «الآيات: ٢٢-٢٤» ← ثلاث آيات."""
    m = re.match(r"\s*(سورة\s+.+?)[،,]?\s*(?:ال)?[اآ]ي(?:ة|ات|تان)?\s*:?\s*([\d٠-٩\s\-–،,]+)", source)
    if not m:
        return []
    sid = surahs.get(norm(m.group(1)))
    if sid is None:
        return []
    nums = m.group(2).translate(DIGITS)
    out = []
    for part in re.split(r"[،,]", nums):
        part = part.strip().rstrip(".")
        if not part:
            continue
        if re.search(r"[-–]", part):
            a, b = [int(x) for x in re.split(r"\s*[-–]\s*", part)[:2]]
            out += [[sid, k] for k in range(a, b + 1)]
        elif part.isdigit():
            out.append([sid, int(part)])
    return out


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--src", type=Path, required=True)
    ap.add_argument("--db", type=Path, default=DB)
    a = ap.parse_args()
    data = json.loads(a.src.read_text(encoding="utf-8"))
    db = sqlite3.connect(a.db)
    surahs = {norm(n): i for i, n in db.execute("SELECT id, name_ar FROM surah")}
    counts = {i: c for i, c in db.execute("SELECT id, ayah_count FROM surah")}
    db.execute("DROP TABLE IF EXISTS asma_husna")
    db.execute(
        """CREATE TABLE asma_husna (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL,          -- بلا تشكيل (للبحث)
            name_ar TEXT NOT NULL,       -- بالتشكيل كما في الكتاب
            meaning TEXT,
            explanation TEXT,
            quran_refs TEXT,             -- JSON [[سورة، آية], …] — النص من مصحف التطبيق
            hadith TEXT,                 -- JSON [{text, source}]
            related TEXT,                -- JSON أسماء مقترنة
            book_page INTEGER
        )"""
    )
    unresolved = []
    for n in data:
        refs = []
        for q in n.get("quran_evidence") or []:
            r = refs_of(q.get("source") or "", surahs)
            if not r:
                unresolved.append((n["id"], q.get("source")))
            refs += [x for x in r if 1 <= x[1] <= counts.get(x[0], 0)]
        db.execute(
            "INSERT INTO asma_husna VALUES (?,?,?,?,?,?,?,?,?)",
            (
                n["id"],
                n["name"].strip(),
                (n.get("name_arabic") or n["name"]).strip(),
                (n.get("meaning") or "").strip() or None,
                (n.get("explanation") or "").strip() or None,
                json.dumps(refs) if refs else None,
                json.dumps(n.get("hadith_evidence") or [], ensure_ascii=False)
                if n.get("hadith_evidence") else None,
                json.dumps(n.get("related_names") or [], ensure_ascii=False)
                if n.get("related_names") else None,
                (n.get("book_reference") or {}).get("page"),
            ),
        )
    db.commit()
    total = db.execute("SELECT COUNT(*) FROM asma_husna").fetchone()[0]
    print(total, "اسماً؛ مواضع آيات لم تُحلّ:", len(unresolved))
    for u in unresolved[:15]:
        print("  ", u)
    return 0


if __name__ == "__main__":
    sys.exit(main())
