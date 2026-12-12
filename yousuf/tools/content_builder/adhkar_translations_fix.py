#!/usr/bin/env python3
"""تصحيح ترجمات الأذكار التي أخطأت فيها المطابقة التقريبية.

    python tools/content_builder/adhkar_translations_fix.py --official hisn_official.json
    python tools/content_builder/finalize.py

يُشغَّل بعد adhkar_translations.py: صيغتا الصباح والمساء متشابهتان فأخذت أذكار
المساء ترجمة الصباح («أمسينا» ← «We have reached the morning»).

لا ترجمة من عندنا، كلها منقولة:
- hisn: ترجمة «حصن المسلم» الرسمية؛ وما جمع الصيغتين يُقسَم عند «[… evening …]».
- seen: github.com/Seen-Arabic/Morning-And-Evening-Adhkar-DB (MIT) لصيغ المساء التي
  تكتفي الترجمة الرسمية فيها بحاشية.
- none: لا مقابل صحيحاً في المصدرين فتُحذف الترجمة الخاطئة.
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
from adhkar_translations import DB, clean

SEEN = Path(__file__).parent / "sources/seen_adhkar/en.json"
SEEN_LABEL = "Seen-Arabic, Morning & Evening Adhkar"

# (القسم، أول النص بلا تشكيل أو كله إن بدأ بـ«=»، التكرار أو None، المصدر، رقمه فيه، الجزء)
FIXES = [
    # خانة النطق الرسمية مختلطة («هذه الليلة» ونص إنجليزي).
    ("morning", "أصبحنا وأصبح الملك لله، والحمد", None, "seen", 7, None),
    ("morning", "اللهم بك أصبحنا", None, "hisn", 78, 0),
    ("morning", "أصبحنا وأصبح الملك لله رب العالمين", None, "hisn", 89, 0),
    ("morning", "لا إله إلا الله وحده", 10, "hisn", 92, None),
    ("evening", "أمسينا وأمسى الملك لله، والحمد", None, "seen", 8, None),
    ("evening", "اللهم بك أمسينا", None, "hisn", 78, 1),
    ("evening", "اللهم إني أمسيت", None, "seen", 13, None),
    ("evening", "اللهم ما أمسى بي", None, "seen", 15, None),
    ("evening", "أمسينا وأمسى الملك لله رب العالمين", None, "hisn", 89, 1),
    ("evening", "أمسينا على فطرة", None, "seen", 26, None),
    ("evening", "لا إله إلا الله وحده", 10, "hisn", 92, None),
    # تمام المائة دبر الصلاة: مرة واحدة، لا «مائة مرة كل يوم».
    ("after_prayer", "=لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير",
     1, "seen", 28, None),
    # كانت ترجمة دعاء السوق.
    ("after_prayer", "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد، يحيي", 10, "hisn", 72, None),
    # حديث «عشر مرار»؛ والترجمة الرسمية لحديث «مائة مرة».
    (None, "وقال صلى الله عليه وسلم: (من قال لا إله إلا الله وحده", 10, "none", 0, None),
]


def flat(t: str) -> str:
    return re.sub(r"[^ء-ي]", "", skeleton(t))


def half(t: str, part: int | None) -> str:
    t = clean(t)
    if part is None:
        return t
    parts = re.split(r"\[[^\]]*evening[^\]]*\]", t, flags=re.I)
    if len(parts) != 2:
        raise SystemExit(f"لا صيغتين في: {t[:60]}")
    return parts[part].strip()


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--official", type=Path, required=True)
    ap.add_argument("--db", type=Path, default=DB)
    a = ap.parse_args()
    data = json.loads(a.official.read_text(encoding="utf-8"))
    hisn = {it["ID"]: it for ch in data["en"] for it in ch["items"]}
    seen = {x["order"]: x for x in json.loads(SEEN.read_text(encoding="utf-8"))}
    db = sqlite3.connect(a.db)
    if "translation_src" not in {r[1] for r in db.execute("PRAGMA table_info(dhikr)")}:
        db.execute("ALTER TABLE dhikr ADD COLUMN translation_src TEXT")
    rows = db.execute("SELECT d.id, c.slug, d.text, d.repeat_count FROM dhikr d "
                      "JOIN dhikr_category c ON c.id = d.category_id").fetchall()
    for slug, start, count, kind, key, part in FIXES:
        hit = [r for r in rows if (slug is None or r[1] == slug) and (count is None or r[3] == count)
               and (flat(r[2]) == flat(start) if start[0] == "=" else flat(r[2]).startswith(flat(start)))]
        if len(hit) != 1:
            raise SystemExit(f"{slug} «{start}»: {len(hit)} نتيجة")
        did, _, text, _ = hit[0]
        en = tl = src = None
        if kind == "hisn":
            en = half(hisn[key]["TRANSLATED_TEXT"], part)
            tl = half(hisn[key]["LANGUAGE_ARABIC_TRANSLATED_TEXT"], part)
        elif kind == "seen":
            x = seen[key]
            r = difflib.SequenceMatcher(None, flat(text), flat(x["content"]), autojunk=False).ratio()
            if r < 0.9:
                raise SystemExit(f"{did}: النص العربي لا يطابق المصدر ({r:.2f})")
            en, tl, src = clean(x["translation"]), clean(x["transliteration"]), SEEN_LABEL
        db.execute("UPDATE dhikr SET translation_en=?, transliteration_en=?, translation_src=? WHERE id=?",
                   (en, tl, src, did))
        print(did, kind, key, (en or "—")[:70])
    # حارس: لا ذكر في المساء بصيغة الصباح ولا العكس.
    for slug, bad in (("evening", r"^\W*(asbahna|allahumma innee asbahtu|allahumma ma asbaha|allahumma bika asbahna)"),
                      ("morning", r"^\W*(amsayna|allahumma innee amsaytu|allahumma ma amsa|allahumma bika amsayna)")):
        for did, tl in db.execute("SELECT d.id, transliteration_en FROM dhikr d JOIN dhikr_category c "
                                  "ON c.id=d.category_id WHERE c.slug=? AND transliteration_en NOT NULL", (slug,)):
            if re.match(bad, tl, re.I):
                raise SystemExit(f"{did}: صيغة معكوسة في {slug}")
    db.commit()
    return 0


if __name__ == "__main__":
    sys.exit(main())
