#!/usr/bin/env python3
"""«المكتبة الإسلامية + مسار الأسبوع الأول» من قاعدة مالك التطبيق.

    python -X utf8 tools/content_builder/islamic_library_first_week.py

المصدر: D:/coding/Lib/new/Islamic-Library-First-Week/Islamic-Library-First-Week.sqlite
(انظر FIRST-WEEK-GUIDE-AR.md بجانبها). فيها:
- كتب سيرة وكتب للمسلمين الجدد بلغات عدة (أغلبها IslamHouse) بنصها كاملاً:
  تُبنى ملفات مكتبة (library_books.build) في قسم «المسلمون الجدد».
- كتابان «رابط فقط» ومرئيات IslamHouse: روابط إلى صفحات الناشر، لا تُنسخ.
- مسار «أول أسبوع بعد الشهادة» (٧ أيام × ٨ لغات): نص تعليمي جديد عليه
  release_status = editorial_review_required، يُعرض مع تنبيه بذلك.

التنظيف آلي ولا يمسّ الكلام: وصل أسطر الفقرة في النصوص المأخوذة من PDF
(new_muslims_books.reflow)، وحذف رموز الخطوط الخاصة وبقايا العربية المشوّهة
وعلامات الاتجاه داخل الكتب غير العربية. الناتج:
out/library_books/<slug>.sqlite.gz و out/library_books/first_week_books.json
و assets/new_muslims/first_week.json.
"""
from __future__ import annotations

import json
import re
import sqlite3
import sys
from pathlib import Path

from library_books import build
from new_muslims_books import ARABIC_RUN, PRIVATE, RTL, reflow

HERE = Path(__file__).resolve().parent
SOURCE = Path("D:/coding/Lib/new/Islamic-Library-First-Week/Islamic-Library-First-Week.sqlite")
OUT = HERE / "out" / "library_books"
ASSET = HERE.parents[1] / "assets" / "new_muslims" / "first_week.json"

TOPICS = {
    "faith_and_five_pillars": "أساسيات الإيمان",
    "reference_belief_worship_manners": "دليل عملي",
    "prayer": "وضوء وصلاة",
    "ablution": "وضوء وصلاة",
    "faith_and_daily_practice": "دليل عملي",
}
PAGE_CHARS = 6000
CHAPTER_PAGES = 20


def slug_of(book_id: str) -> str:
    return "il_" + book_id.replace("-", "_")


def clean(text: str, language: str, from_pdf: bool) -> str:
    text = PRIVATE.sub("", text)
    text = re.sub("[\u202a-\u202e\u200e\u200f]", "", text)
    if language not in RTL:
        text = ARABIC_RUN.sub("", text)
    if from_pdf:
        return reflow(text, language)
    paragraphs = [re.sub(r"[ \t]+", " ", p).strip() for p in re.split(r"\n\s*\n", text)]
    return "\n\n".join(p for p in paragraphs if p)


def split(text: str) -> list[str]:
    """صفحات بحجم معقول عند حدود الفقرات."""
    pages, current = [], ""
    for para in text.split("\n\n"):
        if current and len(current) + len(para) > PAGE_CHARS:
            pages.append(current)
            current = ""
        current = f"{current}\n\n{para}" if current else para
    if current:
        pages.append(current)
    return pages


def pages_of(rows: list, title: str, language: str, from_pdf: bool) -> list[tuple]:
    out = []
    for heading, locator, body in rows:
        text = clean(body or "", language, from_pdf)
        if len(text) < 3:
            continue
        chapter = None if from_pdf else re.sub(r"\s+", " ", heading or title).strip()
        for part in split(text):
            out.append([None, str(locator or ""), chapter, part])
    if from_pdf:  # لا عناوين فصول: نطاقات صفحات للتنقل.
        for i, row in enumerate(out):
            first = i // CHAPTER_PAGES * CHAPTER_PAGES
            row[2] = f"{first + 1}–{min(first + CHAPTER_PAGES, len(out))}"
    return [tuple(r) for r in out]


def main() -> int:
    src = sqlite3.connect(f"file:{SOURCE.as_posix()}?mode=ro", uri=True)
    OUT.mkdir(parents=True, exist_ok=True)
    catalog, links = [], []
    books = [
        (b, "seerah_books", "seerah_sections", "السيرة") for b in src.execute(
            "SELECT book_id, title, language_code, author, attribution, reuse_terms,"
            " source_url, text_status, 'full_text' FROM seerah_books ORDER BY rowid")
    ] + [
        (b, "new_muslim_books", "new_muslim_sections", None) for b in src.execute(
            "SELECT book_id, title, language_code, attribution, attribution, reuse_terms,"
            " source_url, notes, availability, topic FROM new_muslim_books"
            " ORDER BY reading_order, rowid")
    ]
    for row, _, sections, topic in books:
        book_id, title, language, author, attribution, terms, url, status, availability = row[:9]
        topic = topic or TOPICS[row[9]]
        if book_id == "en-suyuti-jarrett":
            topic = "التاريخ"
        if availability != "full_text":
            links.append({"id": book_id, "title": title.strip(), "language": language,
                          "topic": topic, "author": author, "url": url})
            continue
        rows = src.execute(f"SELECT heading, source_locator, body FROM {sections}"
                           " WHERE book_id = ? ORDER BY sequence", (book_id,)).fetchall()
        from_pdf = bool(re.search(r"PDF|OCR|scan", status or ""))
        pages = pages_of(rows, title, language, from_pdf)
        entry = build(OUT, slug_of(book_id), title.strip(), author.strip(),
                      "المسلمون الجدد", pages, {
                          "language": language, "topic": topic, "source": url,
                          "attribution": attribution, "license": terms,
                          "note": status or "",
                      })
        entry.update(language=language, topic=topic,
                     ocr=bool(re.search(r"OCR|scan", status or "")))
        catalog.append(entry)

    videos = [dict(zip(("id", "language", "topic", "title", "url", "credit"), r)) for r in src.execute(
        "SELECT video_id, language_code, topic, title, watch_url, credit FROM new_muslim_videos"
        " ORDER BY watch_order, rowid")]
    tracks = {}
    for track, lang, title, intro, status in src.execute("SELECT * FROM week_tracks"):
        tracks[lang] = {"title": title, "introduction": intro, "review": status, "days": []}
    for _, lang, day, title, summary, exercise in src.execute(
            "SELECT * FROM week_lessons ORDER BY language_code, day_number"):
        tracks[lang]["days"].append({"day": day, "title": title, "summary": summary,
                                     "exercise": exercise, "resources": []})
    for _, lang, day, _, label, video, intro, seerah, url in src.execute(
            "SELECT * FROM week_resources ORDER BY language_code, day_number, position"):
        res = ({"video": video} if video else {"book": slug_of(intro or seerah)}
               if (intro or seerah) else {"url": url})
        if label:
            res["label"] = label
        if "book" in res and res["book"] not in {e["slug"] for e in catalog}:
            res = {"link": (intro or seerah)}  # كتاب «رابط فقط»
        tracks[lang]["days"][day - 1]["resources"].append(res)
    ASSET.parent.mkdir(parents=True, exist_ok=True)
    ASSET.write_text(json.dumps({"tracks": tracks, "videos": videos, "links": links},
                                ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (OUT / "first_week_books.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=1),
                                              encoding="utf-8")
    print(f"{len(catalog)} كتاباً، {len(links)} رابط كتاب، {len(videos)} مرئياً، {len(tracks)} مسارات")
    return 0


if __name__ == "__main__":
    sys.exit(main())
