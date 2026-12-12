#!/usr/bin/env python3
"""ترجمة أذكار «حصن المسلم» بالإنجليزية من النسخة الرسمية للكتاب.

    python tools/content_builder/adhkar_translations.py --official hisn_official.json
    python tools/content_builder/finalize.py

المصدر: واجهة hisnmuslim.com الرسمية (الإنجليزية: ``TRANSLATED_TEXT`` ترجمة المعنى،
و``LANGUAGE_ARABIC_TRANSLATED_TEXT`` النطق بالحروف اللاتينية). لا يُترجم شيء آلياً:
كل ذكر يُطابَق بالنص العربي الرسمي (تشابه الهيكل ≥ ٠٫٨٥) فتُنقل ترجمته كما هي.
الأدعية القرآنية (رسم عثماني) لا تُترجم هنا — ترجمة القرآن لها مصدرها في التطبيق.

يضيف إلى جدول dhikr عمودين: ``translation_en`` و``transliteration_en``.
"""
from __future__ import annotations

import argparse
import difflib
import json
import re
import sqlite3
import sys
from pathlib import Path

from adhkar_tashkeel import skeleton

ROOT = Path(__file__).resolve().parents[2]
DB = ROOT / "assets/db/content.sqlite"


def clean(text: str) -> str:
    t = (text or "").replace("\r", " ").replace("\n", " ")
    t = re.sub(r"\s+", " ", t).strip()
    return t


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--official", type=Path, required=True)
    ap.add_argument("--db", type=Path, default=DB)
    args = ap.parse_args()

    data = json.loads(args.official.read_text(encoding="utf-8"))
    english = {it["ID"]: it for ch in data["en"] for it in ch["items"]}
    official = [
        {"id": it["ID"], "sk": skeleton(it["ARABIC_TEXT"])}
        for ch in data["ar"] for it in ch["items"] if it["ID"] in english
    ]
    db = sqlite3.connect(args.db)
    columns = {r[1] for r in db.execute("PRAGMA table_info(dhikr)")}
    for col in ("translation_en", "transliteration_en"):
        if col not in columns:
            db.execute(f"ALTER TABLE dhikr ADD COLUMN {col} TEXT")
    filled = 0
    for did, text in db.execute("SELECT id, text FROM dhikr ORDER BY id").fetchall():
        translation = transliteration = None
        if "ٱ" not in text:
            sk = skeleton(text)
            best, score = None, 0.0
            for o in official:
                sm = difflib.SequenceMatcher(None, sk, o["sk"], autojunk=False)
                if sm.quick_ratio() <= score:
                    continue
                r = sm.ratio()
                if r > score:
                    best, score = o, r
            if best is None or score < 0.85:
                # الصباح والمساء في الكتاب ذكر واحد بتنبيه («وإذا أمسى قال…»)
                # والتطبيق يفصلهما: نقبل ذكراً نصُّه محتوى في نص الكتاب.
                best, score = None, 0.0
                for o in official:
                    sm = difflib.SequenceMatcher(None, sk, o["sk"], autojunk=False)
                    covered = sum(b.size for b in sm.get_matching_blocks()) / max(len(sk), 1)
                    # الذكر نصف نص الكتاب على الأقل: لا يُطابَق مقطع قصير
                    # («يستعيذ بالله») بذكر طويل يحويه عرضاً.
                    if len(sk) < 0.5 * len(o["sk"]):
                        continue
                    if covered > score:
                        best, score = o, covered
                if score < 0.9:
                    best = None
            if best is not None and score >= 0.85:
                item = english[best["id"]]
                translation = clean(item.get("TRANSLATED_TEXT", "")) or None
                transliteration = clean(item.get("LANGUAGE_ARABIC_TRANSLATED_TEXT", "")) or None
        db.execute(
            "UPDATE dhikr SET translation_en = ?, transliteration_en = ? WHERE id = ?",
            (translation, transliteration, did),
        )
        filled += translation is not None
    db.commit()
    total = db.execute("SELECT COUNT(*) FROM dhikr").fetchone()[0]
    print(f"{filled} من {total} ذكراً بترجمة إنجليزية (الباقي أدعية قرآنية أو بلا مقابل)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
