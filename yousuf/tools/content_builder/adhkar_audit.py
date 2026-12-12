#!/usr/bin/env python3
"""مراجعة تشكيل الأذكار كلمةً كلمة وحركةً حركة، بمقارنتها بالمصادر.

    python -X utf8 tools/content_builder/adhkar_audit.py

لا يعدّل شيئاً: يكتب تقريراً فقط (docs/adhkar-audit.csv و docs/adhkar-audit.md).

المراجع:
1. نص الكتاب الرسمي (واجهة hisnmuslim.com، مخزّن في out/raw/hisn/chapter_*.json).
2. نصوص الحديث المشكولة في out/hadith_books/*.sqlite (البخاري، مسلم، السنن،
   الموطأ، رياض الصالحين، الأدب المفرد…). لكل ذكر يُختار أقرب حديثين (بهيكل
   الكلمات بلا حركات)، ثم تُقارن الكلمات المتطابقة حروفاً فقط.

تُعدّ «مخالفة» حين يحمل حرفٌ في التطبيق حركةً (فتحة/ضمة/كسرة/سكون/تنوين) غير
حركته في المرجع، أو تختلف الشدة. نقص العلامة ليس مخالفة. السكون مقابل حركة على
آخر حرف من الكلمة لا يُعدّ (وقف). النص القرآني (ما فيه ٱ أو بين ﴿ ﴾) لا يُفحص هنا.

الحكم:
- «مؤكد»: مرجعان أو أكثر يتفقان على صيغة تخالف التطبيق ولا مرجع يوافقه.
- «للمراجعة»: مرجع واحد يخالف، أو المراجع مختلفة فيما بينها.
"""
from __future__ import annotations

import csv
import difflib
import json
import re
import sqlite3
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
DB = ROOT / "assets/db/content.sqlite"
OFFICIAL = HERE / "out/raw/hisn"
HADITH = HERE / "out/hadith_books"
OUT_CSV = ROOT.parent / "docs/adhkar-audit.csv"
OUT_MD = ROOT.parent / "docs/adhkar-audit.md"

BOOKS = {
    "bukhari": "البخاري", "muslim": "مسلم", "abudawud": "أبو داود",
    "tirmidhi": "الترمذي", "nasai": "النسائي", "ibnmajah": "ابن ماجه",
    "malik": "الموطأ", "riyad": "رياض الصالحين", "adab_mufrad": "الأدب المفرد",
    "shamail": "الشمائل", "darimi": "الدارمي", "ahmad": "أحمد",
}

MARKS = "ًٌٍَُِّْ"
VOWELS = set("ًٌٍَُِْ")
ALL_MARKS = re.compile("[ً-ٰٟـ]")


def canonical(word: str) -> str:
    w = word.replace("ـ", "").replace("ٰ", "")
    w = w.replace("ًا", "اً")
    w = re.sub("([ً-ِْ])ّ", "ّ\\1", w)
    w = re.sub("لا(ّ?)(َ)", "ل\\1\\2ا", w)
    return w


def skel_word(w: str) -> str:
    w = ALL_MARKS.sub("", w)
    w = re.sub("[أإآٱ]", "ا", w).replace("ى", "ي").replace("ة", "ه")
    return re.sub("[^ء-ي]", "", w)


def words(text: str) -> list[str]:
    return [w for w in re.split(r"[\s،,.:;!؟?«»()\"\[\]{}ـ\-–]+", text) if skel_word(w)]


def clusters(word: str) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    for ch in canonical(word):
        if ch in MARKS:
            if out:
                out[-1] = (out[-1][0], out[-1][1] + ch)
        elif re.match("[ء-يٱ]", ch):
            out.append((ch, ""))
    letter = {"ى": "ي", "ٱ": "ا", "أ": "ا", "إ": "ا", "آ": "ا"}
    return [(letter.get(c, c), "".join(sorted(m))) for c, m in out]


def conflict(app: str, ref: str) -> bool:
    ca, cr = clusters(app), clusters(ref)
    if [c for c, _ in ca] != [c for c, _ in cr]:
        return False
    last = len(ca) - 1
    for i, ((_, ma), (_, mr)) in enumerate(zip(ca, cr)):
        if not ma or not mr:
            continue
        if ("ّ" in ma) != ("ّ" in mr):
            return True
        va, vr = set(ma) & VOWELS, set(mr) & VOWELS
        if va and vr and va != vr:
            if i == last and ("ْ" in va or "ْ" in vr):
                continue  # وقف
            return True
    return False


def quran_word(w: str) -> bool:
    return "ٱ" in w or "۟" in w or "ۡ" in w


def load_official() -> list[tuple[str, str]]:
    out = []
    for f in sorted(OFFICIAL.glob("chapter_*.json")):
        d = json.loads(f.read_text(encoding="utf-8-sig"))
        for items in d.values():
            for it in items:
                out.append((f"الكتاب #{it['ID']}", it.get("ARABIC_TEXT", "")))
    return out


def load_hadith() -> list[tuple[str, str]]:
    out = []
    for slug, name in BOOKS.items():
        p = HADITH / f"{slug}.sqlite"
        if not p.exists():
            continue
        db = sqlite3.connect(f"file:{p.as_posix()}?mode=ro", uri=True)
        for num, text in db.execute("SELECT number, text FROM hadith"):
            out.append((f"{name} {num}", text))
    return out


class Corpus:
    """فهرس كلمات لاختيار أقرب النصوص بسرعة."""

    def __init__(self, docs: list[tuple[str, str]]):
        self.docs = docs
        self.toks = [words(t) for _, t in docs]
        self.skels = [[skel_word(w) for w in ws] for ws in self.toks]
        self.df = Counter()
        self.index = defaultdict(set)
        for i, s in enumerate(self.skels):
            for w in set(s):
                self.df[w] += 1
                self.index[w].add(i)

    def best(self, skel: list[str], k: int) -> list[int]:
        rare = sorted(set(skel), key=lambda w: self.df.get(w, 0))[:8]
        cand = Counter()
        for w in rare:
            if 0 < self.df.get(w, 0) < 3000:
                for i in self.index[w]:
                    cand[i] += 1
        scored = []
        for i, _ in cand.most_common(60):
            sm = difflib.SequenceMatcher(None, skel, self.skels[i], autojunk=False)
            cover = sum(b.size for b in sm.get_matching_blocks()) / max(len(skel), 1)
            scored.append((cover, i))
        scored.sort(reverse=True)
        return [i for c, i in scored[:k] if c >= 0.5]


def compare(app_words, ref_words, ref_skel, app_skel):
    """أزواج (موضع كلمة التطبيق، كلمة المرجع) للكلمات المتطابقة حروفاً."""
    sm = difflib.SequenceMatcher(None, app_skel, ref_skel, autojunk=False)
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal":
            for k in range(i2 - i1):
                yield i1 + k, ref_words[j1 + k]


def main() -> int:
    db = sqlite3.connect(f"file:{DB.as_posix()}?mode=ro", uri=True)
    cats = dict(db.execute("SELECT id, name FROM dhikr_category"))
    adhkar = db.execute("SELECT id, category_id, text FROM dhikr ORDER BY id").fetchall()
    print("تحميل المراجع…", file=sys.stderr)
    official = Corpus(load_official())
    hadith = Corpus(load_hadith())
    rows, checked, words_checked = [], 0, 0
    for did, cat, text in adhkar:
        # النص القرآني يُستثنى.
        clean = re.sub(r"﴿[^﴾]*﴾", " ", text)
        aw = [w for w in words(clean) if not quran_word(w)]
        if len(aw) < 2:
            continue
        checked += 1
        words_checked += len(aw)
        askel = [skel_word(w) for w in aw]
        refs = [(official, i) for i in official.best(askel, 1)] + \
               [(hadith, i) for i in hadith.best(askel, 3)]
        votes: dict[int, list[tuple[str, str, bool]]] = defaultdict(list)
        for corpus, i in refs:
            name = corpus.docs[i][0]
            seen = set()
            for pos, rw in compare(aw, corpus.toks[i], corpus.skels[i], askel):
                if pos in seen:
                    continue
                seen.add(pos)
                if any(c in MARKS for c in rw):
                    votes[pos].append((name, rw, conflict(aw[pos], rw)))
        for pos, vs in sorted(votes.items()):
            against = [v for v in vs if v[2]]
            if not against:
                continue
            agree = [v for v in vs if not v[2]]
            forms = Counter(canonical(v[1]) for v in against)
            form, n = forms.most_common(1)[0]
            verdict = "مؤكد" if n >= 2 and not agree and len(forms) == 1 else "للمراجعة"
            rows.append({
                "الحكم": verdict,
                "رقم الذكر": did,
                "الباب": cats.get(cat, ""),
                "في التطبيق": aw[pos],
                "في المصادر": " / ".join(sorted({v[1] for v in against})),
                "المصادر المخالفة": "؛ ".join(v[0] for v in against),
                "المصادر الموافقة للتطبيق": "؛ ".join(v[0] for v in agree),
                "السياق": " ".join(aw[max(0, pos - 4):pos + 5]),
            })
    rows.sort(key=lambda r: (r["الحكم"] != "مؤكد", r["رقم الذكر"]))
    OUT_CSV.parent.mkdir(parents=True, exist_ok=True)
    with OUT_CSV.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]) if rows else ["الحكم"])
        w.writeheader()
        w.writerows(rows)
    c = Counter(r["الحكم"] for r in rows)
    print(f"فُحص {checked} ذكراً ({words_checked} كلمة): مؤكد {c['مؤكد']}، للمراجعة {c['للمراجعة']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
