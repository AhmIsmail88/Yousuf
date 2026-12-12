#!/usr/bin/env python3
"""ضبط تشكيل أذكار «حصن المسلم» في content.sqlite بالنص الرسمي للكتاب.

    python tools/content_builder/adhkar_tashkeel.py --official hisn_official.json [--dry-run]

المرجع: واجهة hisnmuslim.com الرسمية (نص الكتاب مشكولاً). لا يُكتب تشكيل من
عندنا: لكل كلمة يطابق هيكلها (حروفها بلا حركات) الكلمةَ المقابلة في النص الرسمي
تُختار إحدى الصيغتين المنشورتين:

0. الفروق الإملائية المتكافئة لا تُعدّ فرقاً: موضع تنوين الفتح (نُورًا/نُوراً)،
   وترتيب الشدّة مع الحركة، وحركة اللام مع الألف (لَا/لاَ).
1. تُستبعد الصيغة التي فيها نمط تشكيل غير صحيح: حركة على ألف مدّ وسط الكلمة
   أو على ألف مقصورة (لَاَ، عَلَىَ)، أو حركتان على حرف واحد.
2. من الصحيحتين تُختار الأكمل تشكيلاً (أكثر علامات)، وعند التساوي الرسمية
   (نص الكتاب: كُلَّ/كُلِّ، اغْفِرْ/اغْفِرِ…).

القرآن لا يُمسّ: الأدعية القرآنية (رسم عثماني من تنزيل، فيها «ٱ») تُتجاوز كاملة،
وما بين ﴿ ﴾ في أي ذكر يبقى كما هو. ما لا يطابق هيكله يبقى كما هو. يُكتب كل تغيير في
docs/adhkar-tashkeel-changes.csv للمراجعة الشرعية.
"""
from __future__ import annotations

import argparse
import csv
import difflib
import json
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DB = ROOT / "assets/db/content.sqlite"
REPORT = ROOT.parent / "docs/adhkar-tashkeel-changes.csv"

MARKS = "ًٌٍَُِّْٰ"
HARAKAT = re.compile(f"[{MARKS}ـ]")
SHORT = "ًٌٍَُِْ"  # التنوين والحركات والسكون
LETTER = r"[ء-يٱ]"

INVALID = [
    re.compile(rf"(?<=\S)ا[َُِْ]"),     # حركة على ألف مدّ
    re.compile("ى[َُِْ]"),             # حركة على ألف مقصورة
    re.compile(f"[{SHORT}][{SHORT}]"),                       # حركتان على حرف
]


def canonical(word: str) -> str:
    """صيغة موحّدة للفروق الإملائية المتكافئة."""
    w = word.replace("\u0640", "")
    w = w.replace("\u064B\u0627", "\u0627\u064B")                        # ًا ← اً
    w = re.sub("([\u064B-\u0650\u0652])\u0651", "\u0651\\1", w)          # حركة+شدة ← شدة+حركة
    w = re.sub("\u0644\u0627(\u0651?)(\u064E)", "\u0644\\1\\2\u0627", w)  # لاَ ← لَا، لاَّ ← لَّا
    return w


def skeleton(t: str) -> str:
    t = HARAKAT.sub("", t)
    t = re.sub(r"[أإآٱ]", "ا", t).replace("ى", "ي").replace("ة", "ه")
    t = re.sub(r"[^ء-ي ]+", " ", t)
    return re.sub(r"\s+", " ", t).strip()


def valid(word: str) -> bool:
    w = canonical(word)
    return not any(p.search(w) for p in INVALID)


def marks(word: str) -> int:
    return sum(1 for c in word if c in MARKS)


def clusters(word: str) -> list[tuple[str, str]]:
    """الكلمة حروفاً، لكل حرف علاماته مرتبةً (الشدة أولاً)."""
    out: list[tuple[str, str]] = []
    for ch in canonical(word):
        if ch in MARKS and out:
            out[-1] = (out[-1][0], out[-1][1] + ch)
        elif ch not in MARKS:
            out.append((ch, ""))
    return [(c, "".join(sorted(m, key=lambda x: (x != "\u0651", x)))) for c, m in out]


def choose(app: str, off: str) -> tuple[str, str | None]:
    """إكمال حرفاً بحرف: علامة ناقصة في أحد المصدرين تؤخذ من الآخر (أو
    علامات أحدهما جزء من علامات الآخر فتؤخذ الأكمل). عند اختلاف الحركة نفسها في
    حرف يبقى نص التطبيق، وتُعاد صيغة الكتاب للمراجعة الشرعية.
    يعيد (الكلمة بعد الإكمال، صيغة الكتاب إن وُجد اختلاف حركة وإلا None)."""
    ca, co = clusters(app), clusters(off)
    if [c for c, _ in ca] != [c for c, _ in co]:
        return app, None
    merged, conflict = [], False
    for (c, ma), (_, mo) in zip(ca, co):
        if ma and mo and (("ّ" in ma) != ("ّ" in mo)):
            pick, conflict = ma, True  # الشدة فرق في اللفظ لا نقص علامة
        elif set(mo) <= set(ma):
            pick = ma
        elif set(ma) <= set(mo):
            pick = mo
        else:
            pick, conflict = ma, True
        merged.append(c + pick)
    word = "".join(merged)
    if not valid(word):
        word = app
    return word, (off if conflict else None)


def reconcile(app: str, off: str) -> tuple[str, list[tuple[str, str]]]:
    wa, wo = app.split(" "), off.split()
    # كلمات القرآن بين ﴿ ﴾ في نص التطبيق لا تُمسّ.
    protected, inside = set(), False
    for i, w in enumerate(wa):
        if "﴿" in w:
            inside = True
        if inside:
            protected.add(i)
        if "﴾" in w:
            inside = False
    sm = difflib.SequenceMatcher(None, [skeleton(w) for w in wa],
                                 [skeleton(w) for w in wo], autojunk=False)
    out, changes = list(wa), []
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag != "equal":
            continue
        for k, (x, y) in enumerate(zip(wa[i1:i2], wo[j1:j2])):
            # الكلمة نفسها حرفاً بحرف (بالهمزات والتاء المربوطة) — لا نغيّر الإملاء.
            if HARAKAT.sub("", x) != HARAKAT.sub("", y) or canonical(x) == canonical(y):
                continue
            if (i1 + k) in protected:
                continue
            pick, book = choose(x, y)
            if canonical(pick) != canonical(x):
                out[i1 + k] = pick
                changes.append((x, pick, "إكمال تشكيل"))
            if book is not None:
                changes.append((pick, book, "اختلاف حركة — للمراجعة (لم يُطبَّق)"))
    return " ".join(out), changes


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--official", type=Path, required=True)
    ap.add_argument("--db", type=Path, default=DB)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    official = [
        {"id": it["ID"], "text": it["ARABIC_TEXT"], "sk": skeleton(it["ARABIC_TEXT"])}
        for ch in json.loads(args.official.read_text(encoding="utf-8"))["ar"]
        for it in ch["items"]
    ]
    db = sqlite3.connect(args.db)
    rows = db.execute("SELECT id, text FROM dhikr ORDER BY id").fetchall()
    report, updated, unmatched, invalid_left = [], 0, 0, []
    for did, text in rows:
        if "ٱ" in text:
            continue  # دعاء قرآني بالرسم العثماني — لا يُمسّ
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
            unmatched += 1
        else:
            new, changes = reconcile(text, best["text"])
            if changes:
                updated += 1
                report += [(did, best["id"], a, b, kind) for a, b, kind in changes]
                if not args.dry_run:
                    db.execute("UPDATE dhikr SET text = ? WHERE id = ?", (new, did))
                text = new
        bad = [w for w in text.split() if not valid(w)]
        if bad:
            invalid_left.append((did, bad))
    if not args.dry_run:
        db.commit()
        db.execute("VACUUM")
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    with REPORT.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(["dhikr_id", "official_id", "قبل", "بعد", "النوع"])
        w.writerows(report)
        for did, bad in invalid_left:
            for word in bad:
                w.writerow([did, "", word, "", "⚠ يحتاج مراجعة يدوية"])
    print(f"{len(rows)} ذكراً · عُدّل {updated} · {len(report)} كلمة · بلا مقابل {unmatched}"
          f" · كلمات بنمط غير صحيح متبقية {sum(len(b) for _, b in invalid_left)}")
    print("التقرير ←", REPORT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
