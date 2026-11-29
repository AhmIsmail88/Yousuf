"""كتب «المسلمون الجدد» — من قاعدة `مكتبة المسلمين الجدد.sqlite` (D:/كتب).

المصدر: نسخ PDF مجانية التوزيع (archive.org) جمعها مالك التطبيق، ونصها مستخرج
آلياً من طبقة النص في الملف. يُقبل هنا فقط ما خرج نصه سليماً (فُحصت عينات من كل
كتاب): الكتب ذات النص المعكوس أو الرموز بدل الحروف أو أخطاء المسح الكثيرة
مستبعدة (انظر EXCLUDED) حتى تُعرض بصفحاتها الأصلية لاحقاً.

التنظيف آلي فقط ولا يُمسّ الكلام: وصل أسطر الفقرة الواحدة التي كسرها تنسيق
الصفحة، ووصل الكلمة المقسومة بشرطة آخر السطر، وحذف أرقام الصفحات المنفردة،
وحذف رموز الخطوط الخاصة التي لا تُعرض (وبعضها يُعاد إلى ﷺ والأقواس حيث عُرف
معناه من الكتاب نفسه)، وحذف بقايا عربية مشوّهة داخل الكتب غير العربية.
"""

from __future__ import annotations

import re
import sqlite3
from pathlib import Path

SOURCE = Path("D:/كتب/قسم المسلمين الجدد/مكتبة المسلمين الجدد.sqlite")

# (المعرّف في التطبيق، المعرّف في المصدر)
ACCEPTED = [
    ("nm_illustrated_guide_en", 1),
    ("nm_three_principles_en", 25),
    ("nm_kitab_tawheed_en", 26),
    ("nm_wudu_prayer_en", 23),
    ("nm_quran_abdel_haleem_en", 3),
    ("nm_petit_guide_fr", 4),
    ("nm_guide_nouveau_musulman_fr", 5),
    ("nm_obligations_fr", 6),
    ("nm_coran_es", 7),
    ("nm_alcorao_pt", 17),
    ("nm_qurani_sw", 18),
    ("nm_quran_zh", 15),
    ("nm_key_islam_ru", 11),
    ("nm_fiqh_tahara_ar", 24),
    ("nm_ahkam_new_muslim_ar", 29),
]

# نصها المستخرج غير صالح للعرض: (المعرّف في المصدر، السبب)
EXCLUDED = {
    2: "رموز خط بدل الحروف",
    8: "كلمات ملتصقة بلا مسافات",
    9: "عربية معكوسة",
    10: "عربية معكوسة",
    12: "رموز خط بدل الحروف",
    13: "أخطاء مسح كثيرة",
    14: "أخطاء مسح كثيرة",
    16: "أخطاء مسح كثيرة",
    19: "فارسية معكوسة",
    20: "أخطاء مسح كثيرة",
    21: "عربية مشوّهة مختلطة",
    22: "صفحات مصوّرة بلا نص",
    27: "تشكيل مشوّه في المتن العربي",
    28: "تشكيل مشوّه في آيات المتن",
}

# حقوق خاصة أفاد مالك التطبيق بأن لديه إذن نشرها (٢١ نوفمبر ٢٠٢٦).
PERMISSION = {3}

TITLES = {15: "古兰经 (中文译解)", 18: "Qurani Tukufu (Kiswahili)"}

RTL = {"ar", "fa", "ur"}
NO_SPACE = {"zh", "ja"}

# رموز خط «A Brief Illustrated Guide» كما يشرحها الكتاب نفسه.
GUIDE_GLYPHS = {"/c1141": "ﷺ", "/c114": "ﷺ", "/c40": "{", "/c41": "}", "/c167": "•"}

PAGE_NUMBER = re.compile(r"[\s\d٠-٩()\-–—.]*")
PRIVATE = re.compile(r"[\uE000-\uF8FF\uFFFD]")
ARABIC_RUN = re.compile(r"[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDF9\uFDFB-\uFDFF\uFE70-\uFEFF]+")
TERMINAL = tuple(".!?:;。！？」”\"»)")
# سطر يبدأ برقم آية أو بند («38 God will say», «2. …», «• …») يبدأ فقرة.
NEW_ITEM = re.compile(r"(\d{1,3}[.)]?\s+[A-ZÀ-ÝА-ЯЁ‘“\"«(\[¿¡]|[•●▪\-–]\s)")

CHAPTER_PAGES = 20


def _clean_glyphs(text: str, source_id: int, language: str) -> str:
    if source_id == 1:
        for code, value in GUIDE_GLYPHS.items():
            text = text.replace(code, value)
        text = re.sub(r"/c\d+", "", text)
    text = PRIVATE.sub("", text)
    if language not in RTL:
        text = ARABIC_RUN.sub("", text)
    return text


def reflow(text: str, language: str) -> str:
    """يصل أسطر الفقرة؛ الفقرة الجديدة عند سطر فارغ أو سطر قصير ينتهي بعلامة وقف."""
    lines = [re.sub(r"[ \t]+", " ", line).strip() for line in text.split("\n")]
    lengths = sorted(len(line) for line in lines if line)
    if not lengths:
        return ""
    typical = lengths[len(lengths) * 3 // 4]
    joiner = "" if language in NO_SPACE else " "
    paragraphs: list[str] = []
    current = ""
    for line in lines:
        if not line:
            if current:
                paragraphs.append(current)
                current = ""
            continue
        if PAGE_NUMBER.fullmatch(line) and any(c.isdigit() for c in line) and len(line) <= 8:
            continue
        if current and NEW_ITEM.match(line):
            paragraphs.append(current)
            current = ""
        if not current:
            current = line
        elif (current.endswith("-") and language not in RTL and line[:1].islower()
              and current[-2:-1].isalpha()):
            current = current[:-1] + line
        else:
            current = current + joiner + line
        if line.endswith(TERMINAL) and len(line) < typical * 0.75:
            paragraphs.append(current)
            current = ""
    if current:
        paragraphs.append(current)
    return "\n\n".join(p.strip() for p in paragraphs if p.strip())


def books() -> list[dict]:
    src = sqlite3.connect(f"file:{SOURCE.as_posix()}?mode=ro", uri=True)
    out = []
    for slug, source_id in ACCEPTED:
        assert source_id not in EXCLUDED
        title, author, language, topic = src.execute(
            "SELECT title, author, language, category FROM books WHERE id = ?", (source_id,)
        ).fetchone()
        rows = src.execute(
            "SELECT page, text FROM pages WHERE book_id = ? ORDER BY page", (source_id,)
        ).fetchall()
        pages = []
        for page, raw in rows:
            text = reflow(_clean_glyphs(raw or "", source_id, language), language)
            if len(text) < 3:
                continue
            pages.append([None, str(page), None, text])
        # لا عناوين فصول في المصدر: فهرس بنطاقات صفحات ثابتة للتنقل السريع.
        for i, row in enumerate(pages):
            first = i // CHAPTER_PAGES * CHAPTER_PAGES
            last = min(first + CHAPTER_PAGES, len(pages))
            row[2] = f"{first + 1}–{last}"
        title = TITLES.get(source_id, title)
        out.append({
            "slug": slug, "title": title.strip(), "author": (author or "").strip(),
            "language": language, "topic": topic,
            "license": "بإذن صاحب الحق لمالك التطبيق" if source_id in PERMISSION
            else "نسخة مجانية التوزيع (archive.org)",
            "pages": [tuple(r) for r in pages],
        })
    return out
