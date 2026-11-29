"""مكتبة «كتب» (D:/coding/Lib/كتب/مكتبة_الكتب.sqlite) — كتب ابن تيمية وابن القيم
وصحيح البخاري وسير أعلام النبلاء وغيرها، نصاً من ملفات Word والمكتبة الشاملة.

يُقبل ما نصه كامل (`text_status = 'full'`) فقط. الكتب المصوّرة التي استُخرج
نصها بالتعرف الضوئي مستبعدة: درجة جودتها ضعيفة (ocr_score ≈ ٠٫٢) ونصها مشوّه
(فتاوى ابن باز، كتب ديدات المصوّرة، تلبيس إبليس، تمام المنة، بذل الإحسان…).

يُنقل النص كما هو (مقاطع بترتيب أجزاء الكتاب)؛ ولا عناوين فصول موثوقة الربط
بالمقاطع، فالفهرس بالأجزاء (المجلدات) ثم بنطاقات صفحات ثابتة.

الحقوق: المؤلفون المتقدمون (ابن تيمية ت ٧٢٨هـ، ابن القيم ت ٧٥١هـ، الذهبي،
البخاري…) نصوصهم ملك عام. ما ألّفه أو ترجمه معاصرون في PERMISSION — يُبنى
لكنه يُجهَّز للرفع في مجلد منفصل حتى يُتحقق من إذن النشر.
"""

from __future__ import annotations

import sqlite3
from pathlib import Path

SOURCE = Path("D:/coding/Lib/كتب/مكتبة_الكتب.sqlite")

# موجود في التطبيق من نسخة الشاملة، أو ليس بالعربية.
SKIP = {
    "zad_almaad": "موجود في المكتبة (zad_almaad)",
    "minhaj_hausa": "ترجمة بلغة الهوسا — ليست للقسم العربي",
}

# مؤلفون/مترجمون معاصرون: يحتاج النشر إذناً.
PERMISSION = {
    "fiqh_sunna": "سيد سابق (ت ١٤٢٠هـ)",
    "mufassal_arab": "جواد علي (ت ١٤٠٨هـ)",
    "dar_mulakhkhas": "محمد السيد الجليند (معاصر)",
    "qadim_alam": "مؤلف معاصر غير محدد",
    "deedat_greatest": "أحمد ديدات، ترجمة علي عثمان (معاصران)",
}

# موضوع المصدر ← تبويب المكتبة في التطبيق.
TOPIC_SECTION = {
    "العقيدة والتوحيد": "العقيدة",
    "التوحيد والأسماء والصفات": "العقيدة",
    "الفرق والملل والنحل": "العقيدة",
    "المناظرات ومقارنة الأديان": "العقيدة",
    "الفقه": "الفقه وأصوله",
    "العبادات (طهارة وصلاة وزكاة وصيام وحج)": "الفقه وأصوله",
    "المعاملات والأموال": "الفقه وأصوله",
    "الأحوال الشخصية والمواريث": "الفقه وأصوله",
    "الجنايات والحدود": "الفقه وأصوله",
    "فقه عام وأحكام": "الفقه وأصوله",
    "الفتاوى": "الفقه وأصوله",
    "أصول الفقه والقواعد": "الفقه وأصوله",
    "السياسة الشرعية والأحكام السلطانية": "الفقه وأصوله",
    "دواوين الحديث": "الحديث",
    "شروح الحديث": "الحديث",
    "مصطلح الحديث والتخريج": "الحديث",
    "الرقائق والسلوك والتزكية": "الرقائق والتزكية",
    "الطب النبوي": "الرقائق والتزكية",
    "السيرة النبوية": "السيرة والتاريخ",
    "التراجم والطبقات": "السيرة والتاريخ",
    "التاريخ والحضارات": "السيرة والتاريخ",
    "التفسير": "علوم القرآن",
    "علوم القرآن": "علوم القرآن",
}

CHAPTER_PAGES = 20


def _arabic_digits(n: int) -> str:
    return str(n).translate(str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩"))


def books() -> list[dict]:
    src = sqlite3.connect(f"file:{SOURCE.as_posix()}?mode=ro", uri=True)
    out = []
    rows = src.execute(
        "SELECT b.id, b.key, b.title, a.name, a.death_hijri, t.name_ar "
        "FROM books b LEFT JOIN authors a ON a.id = b.author_id "
        "LEFT JOIN topics t ON t.id = b.primary_topic_id "
        "WHERE b.text_status = 'full' ORDER BY b.id"
    ).fetchall()
    for book_id, key, title, author, death, topic in rows:
        if key in SKIP:
            continue
        parts = src.execute(
            "SELECT id, ordinal FROM parts WHERE book_id = ? ORDER BY ordinal", (book_id,)
        ).fetchall()
        multi = len(parts) > 1
        pages = []
        for part_id, ordinal in parts:
            volume = _arabic_digits(ordinal) if multi else None
            texts = [t for (t,) in src.execute(
                "SELECT text FROM passages WHERE part_id = ? ORDER BY ordinal", (part_id,))
                if t and t.strip()]
            for i, text in enumerate(texts):
                first = i // CHAPTER_PAGES * CHAPTER_PAGES
                last = min(first + CHAPTER_PAGES, len(texts))
                chapter = f"{first + 1}–{last}"
                if multi:
                    chapter = f"الجزء {volume} · {chapter}"
                pages.append((volume, None, chapter, text.strip()))
        by = (author or "").strip()
        if by and by != "غير محدد" and death:
            by = f"{by} (ت {_arabic_digits(death)}هـ)"
        elif by == "غير محدد":
            by = ""
        out.append({
            "slug": key, "title": title.strip(), "author": by, "topic": topic,
            "section": TOPIC_SECTION[topic], "permission": key in PERMISSION,
            "license": f"حقوقه محفوظة لصاحبها — {PERMISSION[key]}"
            if key in PERMISSION else "متن في الملك العام",
            "pages": pages,
        })
    return out
