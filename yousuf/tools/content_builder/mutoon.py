#!/usr/bin/env python3
"""متون التجويد للتبويب «المتون»: assets/library/mutoon.json.

    python tools/content_builder/mutoon.py

المصدر: D:/coding/Lib/المتون/mutoon_tajweed.sqlite (النص من دليل الإتقان
alitkaan.com، والحقوق لكل متن في الحقل license). «تحفة الأطفال» لها شاشتها
الخاصة بالصوت فلا تُكرر هنا. يُنقل البيت بشطريه كما هو.
"""
from __future__ import annotations

import json
import sqlite3
import sys
from pathlib import Path

SOURCE = Path("D:/coding/Lib/المتون/mutoon_tajweed.sqlite")
OUT = Path(__file__).resolve().parents[2] / "assets/library/mutoon.json"
SKIP = {"tuhfat_al_atfal"}


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    db = sqlite3.connect(f"file:{SOURCE.as_posix()}?mode=ro", uri=True)
    books = []
    for (bid, title, full, author, death, status, note, source_url) in db.execute(
        "SELECT id, title, full_title, author, death_year, license_status, license_note,"
        " source_url FROM books ORDER BY rowid"
    ):
        if bid in SKIP:
            continue
        sections = []
        for sid, stitle in db.execute(
            "SELECT id, title FROM sections WHERE book_id = ? ORDER BY position", (bid,)
        ):
            verses = [[n, l1.strip(), l2.strip()] for n, l1, l2 in db.execute(
                "SELECT number, line1, line2 FROM verses WHERE book_id = ? AND section_id = ?"
                " ORDER BY number", (bid, sid))]
            sections.append({"title": stitle.strip(), "verses": verses})
        books.append({"id": bid, "title": title, "full_title": full or "", "author": author,
                      "death": death or "", "license": status, "license_note": note or "",
                      "source": source_url, "sections": sections})
        print(title, sum(len(s["verses"]) for s in sections), "بيتاً")
    OUT.write_text(json.dumps({"books": books}, ensure_ascii=False, separators=(",", ":")),
                   encoding="utf-8")
    print(OUT, OUT.stat().st_size // 1024, "ك.ب")
    return 0


if __name__ == "__main__":
    sys.exit(main())
