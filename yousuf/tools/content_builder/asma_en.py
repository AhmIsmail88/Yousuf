#!/usr/bin/env python3
"""المعاني الإنجليزية لأسماء الله الحسنى من كتيّب IslamHouse:
«The Beautiful Names of Allah» — Muhammad Mustafa Bakri Assayyid
(Academic Committee, allahsnames.net; Riyadh 2014, ISBN 978-603-01-5940-6)
https://islamhouse.com/en/books/2790122/

    python tools/content_builder/asma_en.py --pdf en_The_Beautiful_Names_of_Allah.pdf
    python tools/content_builder/finalize.py

- يُشغَّل بعد asma_husna.py (يضيف أعمدة إلى جدول asma_husna).
- اسم كل صفحة في الكتيّب صورة؛ نُقل نصها (النطق واللقب الإنجليزي) يدوياً في
  PAGES أدناه حرفاً بحرف من الصورة. «Meaning:» يؤخذ نصاً من الكتيّب بلا تعديل.
- الأسماء المجموعة في صفحة واحدة (كالرحمن الرحيم) تشترك في الشرح، ولكلٍّ لقبه.
- ما ليس في الكتيّب يبقى بلا ترجمة (لا نترجم من عندنا).
"""
from __future__ import annotations

import argparse
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DB = ROOT / "assets/db/content.sqlite"

# صفحة الكتيّب (ترقيم PDF) ← [(الاسم بلا تشكيل، النطق، اللقب)] كما في صورة الصفحة.
PAGES: dict[int, list[tuple[str, str, str]]] = {
    4: [("الله", "Allah", "Allah, Glorified and Exalted Be He")],
    5: [("الرب", "Ar-Rabb", "The Lord")],
    6: [("الواحد", "Al-Waahid", "The Only One"), ("الأحد", "Al-Ahad", "The One and Only")],
    7: [("الرحمن", "Ar-Rahmaan", "The Most Gracious"), ("الرحيم", "Ar-Raheem", "The Most Merciful")],
    8: [("الحي", "Al-Hayy", "The Ever-Living")],
    9: [("القيوم", "Al-Qayoom", "The All-Sustainer")],
    10: [("الأول", "Al-Awwal", "The First"), ("الآخر", "Al-Aakhir", "The Last")],
    11: [("الظاهر", "Adh-Dhaahir", "The Outward"), ("الباطن", "Al-Baatin", "The Inward")],
    12: [("الوارث", "Al-Waarith", "The Inheritor")],
    13: [("القدوس", "Al-Quddoos", "The Holy")],
    14: [("السبوح", "As-Subbooh", "The Supremely Glorified")],
    15: [("السلام", "As-Salaam", "The Flawless, the Source of Peace")],
    16: [("المؤمن", "Al-Mu’min", "The Granter of Security")],
    17: [("الحق", "Al-Haqq", "The Truth")],
    18: [("المتكبر", "Al-Mutakabbir", "The Supremely Proud")],
    19: [("العظيم", "Al-‘Adheem", "The Tremendous, the Supreme in Glory")],
    20: [("الكبير", "Al-Kabeer", "The Most Great")],
    21: [("العلي", "Al-‘Aliyy", "The High"), ("الأعلى", "Al-A’laa", "The Most High"),
         ("المتعال", "Al-Muta’aal", "The Exalted")],
    22: [("اللطيف", "Al-Lateef", "The All-Subtle")],
    23: [("الحكيم", "Al-Hakeem", "The All-Wise")],
    24: [("الواسع", "Al-Waasi’", "The Boundless, the All-Embracing")],
    25: [("العليم", "Al-‘Aleem", "The All-Knowing"), ("العالم", "Al-‘Aalim", "The Omniscient"),
         ("علام الغيوب", "‘Allaam-ul-Ghuyoob", "The Knower of the Unseen")],
    26: [("الملك", "Al-Malik", "The Sovereign"), ("المليك", "Al-Maleek", "The King"),
         ("المالك", "Al-Maalik", "The Possessor")],
    27: [("الحميد", "Al-Hameed", "The Praiseworthy")],
    28: [("المجيد", "Al-Majeed", "The All-Glorious")],
    29: [("الخبير", "Al-Khabeer", "The All-Aware")],
    30: [("القوي", "Al-Qawiyy", "The All-Strong")],
    31: [("المتين", "Al-Mateen", "The Powerful")],
    32: [("العزيز", "Al-‘Azeez", "The All-Mighty")],
    33: [("القاهر", "Al-Qaahir", "The All-Dominant"), ("القهار", "Al-Qahhaar", "The Irresistible")],
    34: [("القادر", "Al-Qaadir", "The Able"), ("القدير", "Al-Qadeer", "The Ever Able"),
         ("المقتدر", "Al-Muqtadir", "The Perfect in Ability")],
    35: [("الجبار", "Al-Jabbaar", "The Compeller")],
    36: [("الخالق", "Al-Khaaliq", "The Creator"), ("الخلاق", "Al-Khallaaq", "The All-Creator")],
    37: [("البارئ", "Al-Baari’", "The Originator")],
    38: [("المصور", "Al-Musawwir", "The Fashioner")],
    39: [("المهيمن", "Al-Muhaymin", "The Ever Watchful")],
    40: [("الحافظ", "Al-Haafidh", "The Protector"), ("الحفيظ", "Al-Hafeedh", "The Guardian")],
    41: [("الولي", "Al-Waliyy", "The Protector"), ("المولى", "Al-Mawlaa", "The Guardian")],
    42: [("النصير", "An-Naseer", "The Helper"),
         ("خير الناصرين", "Khayr-un-Naasireen", "The Best of Helpers")],
    43: [("الوكيل", "Al-Wakeel", "The Disposer of Affairs"), ("الكفيل", "Al-Kafeel", "The Guarantor")],
    44: [("الكافي", "Al-Kaafee", "The All-Sufficient")],
    45: [("الصمد", "As-Samad", "The Eternal One")],
    46: [("الرازق", "Ar-Raaziq", "The Provider"), ("الرزاق", "Ar-Razzaaq", "The Sustainer")],
    47: [("الفتاح", "Al-Fattaah", "The Superb Arbiter, the Opener")],
    48: [("المبين", "Al-Mubeen", "The Evident")],
    49: [("الهادي", "Al-Haadee", "The Guide")],
    50: [("الحكم", "Al-Hakam", "The Judge"),
         ("خير الحاكمين", "Khayr-ul-Haakimeen", "The Best of Judges")],
    51: [("الرءوف", "Ar-Ra’oof", "The Most Compassionate")],
    52: [("الودود", "Al-Wadood", "The Most Loving")],
    53: [("البر", "Al-Barr", "The Source of All Goodness")],
    54: [("الحليم", "Al-Haleem", "The All-Forbearing")],
    55: [("الغفور", "Al-Ghafoor", "The Ever Forgiving"), ("الغفار", "Al-Ghaffaar", "The Most Forgiving"),
         ("غافر الذنب", "Ghaafir-udh-Dhanb", "The Forgiver of Sins")],
    56: [("العفو", "Al-‘Afuww", "The Ever-Pardoning")],
    57: [("التواب", "At-Tawwaab", "The Acceptor of Repentance")],
    58: [("الكريم", "Al-Kareem", "The Most Gracious"), ("الأكرم", "Al-Akram", "The Most Bountiful")],
    59: [("الشاكر", "Ash-Shaakir", "The Thankful"), ("الشكور", "Ash-Shakoor", "The Grateful")],
    60: [("السميع", "As-Samee’", "The All-Hearing")],
    61: [("البصير", "Al-Baseer", "The All-Seeing")],
    62: [("الشهيد", "Ash-Shaheed", "The Witness")],
    63: [("الرقيب", "Ar-Raqeeb", "The Ever Watchful")],
    64: [("القريب", "Al-Qareeb", "The One Who Is Ever Near")],
    65: [("المجيب", "Al-Mujeeb", "The Ever Responsive")],
    66: [("المحيط", "Al-Muheet", "The All-Encompassing")],
    67: [("الحسيب", "Al-Haseeb", "The Reckoner")],
    68: [("الغني", "Al-Ghaniyy", "The Self-Sufficient")],
    69: [("الوهاب", "Al-Wahhaab", "The Ever Giving")],
    70: [("المقيت", "Al-Muqeet", "The Maintainer, the One who has Power over Everything")],
    71: [("القابض", "Al-Qaabidh", "The Withholder"), ("الباسط", "Al-Baasit", "The Expander")],
    72: [("المقدم", "Al-Muqaddim", "The Advancer"), ("المؤخر", "Al-Mu’akh-khir", "The Delayer")],
    73: [("الرفيق", "Ar-Rafeeq", "The Most Gentle")],
    74: [("المنان", "Al-Mannaan", "The Bestower")],
    75: [("الجواد", "Al-Jawwaad", "The Most Generous")],
    76: [("المحسن", "Al-Muhsin", "The Benefactor, the Doer of Good")],
    77: [("الستير", "As-Sitteer", "The Concealer of Sins")],
    78: [("الديان", "Ad-Dayyaan", "The Supreme Judge")],
    79: [("الشافي", "Ash-Shaafee", "The Curer")],
    80: [("السيد", "As-Sayyid", "The Master")],
    81: [("الوتر", "Al-Witr", "The One Who Has No Equal")],
    82: [("الحيي", "Al-Hayiyy", "The All-Modest")],
    83: [("الطيب", "At-Tayyib", "The Good and Pure One")],
    84: [("المعطي", "Al-Mu’tee", "The Giver")],
    85: [("الجميل", "Al-Jameel", "The Beautiful")],
}


def meanings(pdf: Path) -> dict[int, str]:
    from pypdf import PdfReader  # pip install pypdf

    out = {}
    reader = PdfReader(pdf)
    for page in PAGES:
        text = reader.pages[page - 1].extract_text() or ""
        # صفحة الكريم/الأكرم بلا عنوان «Meaning:»: الشرح بعد رقم الصفحة مباشرة.
        m = re.search(r"Meaning:\s*(.+?)\s*Occurrence:", text, re.S) or re.search(
            r"^\s*\d+\s*\n(.+?)\s*Occurrence:", text, re.S
        )
        if not m:
            raise SystemExit(f"page {page}: no Meaning")
        meaning = re.sub(r"\s+", " ", m.group(1)).strip()
        # خطأ استخراج وحيد: الفاصلة العليا في «ra’fah» تُقرأ « ,» من ملف PDF.
        out[page] = meaning.replace("ra ,fah", "ra’fah")
    return out


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--pdf", type=Path, required=True)
    ap.add_argument("--db", type=Path, default=DB)
    a = ap.parse_args()
    text = meanings(a.pdf)
    by_name = {ar: (page, tr, title) for page, names in PAGES.items() for ar, tr, title in names}
    db = sqlite3.connect(a.db)
    cols = {r[1] for r in db.execute("PRAGMA table_info(asma_husna)")}
    for col in ("translit_en", "title_en", "meaning_en", "en_page"):
        if col not in cols:
            db.execute(f"ALTER TABLE asma_husna ADD COLUMN {col} {'INTEGER' if col == 'en_page' else 'TEXT'}")
    missing = []
    for nid, name in db.execute("SELECT id, name FROM asma_husna ORDER BY id").fetchall():
        hit = by_name.get(name)
        if hit is None:
            missing.append((nid, name))
            db.execute("UPDATE asma_husna SET translit_en=NULL, title_en=NULL, meaning_en=NULL, en_page=NULL WHERE id=?", (nid,))
            continue
        page, tr, title = hit
        db.execute("UPDATE asma_husna SET translit_en=?, title_en=?, meaning_en=?, en_page=? WHERE id=?",
                   (tr, title, text[page], page, nid))
    db.commit()
    print("بلا ترجمة في الكتيّب:", missing)
    return 0


if __name__ == "__main__":
    sys.exit(main())
