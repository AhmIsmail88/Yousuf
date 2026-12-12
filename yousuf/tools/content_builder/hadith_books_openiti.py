#!/usr/bin/env python3
"""مسند أحمد وسنن الدارمي ومشكاة المصابيح وبلوغ المرام بصيغة hadith_books.

    python -X utf8 tools/content_builder/hadith_books_openiti.py

المصدر: نصوص المكتبة الشاملة كما في مشروع OpenITI (CC BY-NC-SA 4.0)، من
إيداعات مثبّتة ببصماتها (SOURCES). يؤخذ المتن وترقيم الطبعة فقط؛ لا تُؤخذ
تعليقات المحققين ولا أحكامهم (الدارمي: «تعليق المحقق»، المشكاة: «(صحيح)»…).

التنظيف آلي ولا يمسّ الكلام: حذف علامات OpenITI (ms… و PageV…)، ووصل الحديث
الذي قسمه رقم صفحة، وحذف أرقام الحواشي «(1)» في بلوغ المرام (الحواشي نفسها
ليست في المصدر). في مسند أحمد سقط رقم بعض الأحاديث في المصدر فالتصقت بما
قبلها؛ تُفصل وتُرقّم إن طابق عددُ الأحاديث الملتصقة عددَ الأرقام الساقطة
بالضبط، وإلا بقيت كما هي.
"""

from __future__ import annotations

import gzip
import hashlib
import json
import re
import sqlite3
import urllib.request
from pathlib import Path

from hadith_books import FORMAT_VERSION, SCHEMA, search_body

HERE = Path(__file__).resolve().parent
RAW = HERE / "out" / "raw" / "openiti"
OUT = HERE / "out" / "hadith_books"
SECTIONS_AR = HERE.parents[1] / "assets" / "hadith" / "sections_ar.json"
GH = "https://raw.githubusercontent.com/OpenITI/"

# (المعرّف، الاسم العربي، الاسم الإنجليزي، المسار في OpenITI، البصمة، بداية القسم)
BOOKS = [
    ("ahmad", "مسند أحمد", "Musnad Ahmad",
     "0250AH/0cc00c0646c81988c75a3815fe6d9a5fa65ce592/data/0241IbnHanbal/0241IbnHanbal.Musnad/0241IbnHanbal.Musnad.Shamela0013157-ara1",
     "888450dca26f07e26cd095f1123efd7b3911acab07ff584db64227631d547964", r"مسند"),
    ("darimi", "سنن الدارمي", "Sunan ad-Darimi",
     "0275AH/44e1c36738a2bf5c14dafa232a6ae1891e6171cd/data/0255CabdAllahDarimi/0255CabdAllahDarimi.Sunan/0255CabdAllahDarimi.Sunan.Shamela0021795-ara3",
     "d069cc7479eada66986d971ed6860787a7829a6a8bbe95f299c1ef8c129858b3", r"\$"),
    ("mishkat", "مشكاة المصابيح", "Mishkat al-Masabih",
     "0750AH/3a235a291ba442ce3795048254675dc0a2361f52/data/0741KhatibTabrizi/0741KhatibTabrizi.MishkatMasabih/0741KhatibTabrizi.MishkatMasabih.Shamela0008360-ara1",
     "cc1e80b9332477bc5e8e2f14e1c679eafa4ba5ce92cbc88a7e1476467d6cfa40", r"كتاب"),
    ("bulugh", "بلوغ المرام", "Bulugh al-Maram",
     "0875AH/60c4742b5d77bee2058148bf0f22125727a338a6/data/0852IbnHajarCasqalani/0852IbnHajarCasqalani.BulughMaram/0852IbnHajarCasqalani.BulughMaram.Shamela0009111-ara1",
     "07ead668673e2e0d2d6a17afb01717e4805daf5beeb98cc53840b9f0cad8f45f", r"كتاب"),
]

# عناوين في بلوغ المرام وُسمت خطأً عنواناً وهي وسط الحديث.
SECTION_WORDS = re.compile(r"^(باب|كتاب|فصل|الفصل|أبواب|مسند|حديث|بقية|تمام|ومن|من|\$|\[)")


def load(path: str, digest: str) -> str:
    file = RAW / path.rsplit("/", 1)[1]
    if not file.exists():
        RAW.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(GH + path, timeout=600) as r:
            file.write_bytes(r.read())
    data = file.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise SystemExit(f"بصمة {file.name} غير مطابقة")
    return data.decode("utf-8")


def tidy(text: str, slug: str) -> str:
    text = re.sub(r"\s*\bms\d+\b\s*", " ", text)
    text = re.sub(r"\s*\bPageV\d+P\d+\b\s*", " ", text)
    if slug == "bulugh":
        text = re.sub(r"\s*\(\d{1,2}\)", "", text)
    if slug == "mishkat":
        # \u0631\u0645\u0632 \u062e\u0637 \u0627\u0644\u0634\u0627\u0645\u0644\u0629 \u0644\u0640\u00ab\u0631\u062d\u0645\u0647 \u0627\u0644\u0644\u0647\u00bb (\u064a\u0634\u0647\u062f \u0644\u0647: \u00ab\u0641\u0642\u0627\u0644 C \u0623\u0631\u0627\u062f \u0623\u0646 \u0644\u0627 \u064a\u062a\u0643\u0644
        # \u0627\u0644\u0646\u0627\u0633\u00bb = \u00ab\u0641\u0642\u0627\u0644: \u0631\u062d\u0645\u0647 \u0627\u0644\u0644\u0647\u060c \u0623\u0631\u0627\u062f\u2026\u00bb \u0641\u064a \u0635\u062d\u064a\u062d \u0645\u0633\u0644\u0645). \u0648\u0631\u0645\u0632 \u00abE\u00bb \u0627\u0644\u0648\u062d\u064a\u062f
        # \u063a\u064a\u0631 \u0645\u0639\u0631\u0648\u0641 \u0627\u0644\u0645\u0639\u0646\u0649 \u0641\u064a\u064f\u062d\u0630\u0641.
        text = re.sub(r"(?<![A-Za-z])C(?![A-Za-z])", "\u0631\u062d\u0645\u0647 \u0627\u0644\u0644\u0647", text)
        text = re.sub(r"\s*(?<![A-Za-z])E(?![A-Za-z])", "", text)
    text = re.sub(r"</?span[^>]*>", "", text)
    text = re.sub(r"^\d+\s*-\s*", "", text)  # رقم الحديث مكرّراً أوله
    text = text.replace("\u200f", "").replace("\ufeff", "")
    return re.sub(r"\s+", " ", text).strip()


def parse(text: str, slug: str, top: str):
    """[(الرقم، [فقرات]، القسم)]، [أسماء الأقسام]."""
    body = text.split("#META#Header#End#", 1)[1]
    body = re.sub(r"\s*\bms\d+\b", "", body)
    recs: list = []
    sections = ["المقدمة"]
    cur = None
    mode = None  # h: داخل حديث، cont: بعد رقم صفحة، skip: تعليق، head: عنوان
    for line in body.splitlines():
        if line.startswith("### "):
            head = line[4:].lstrip("|").strip()
            number = re.fullmatch(r"(\d+)\s*-?\s*(.*)", head)
            if number and (number[2] == "" or not SECTION_WORDS.match(number[2])):
                cur = [int(number[1]), [], len(sections) - 1, []]
                if number[2]:
                    cur[1].append(number[2])
                recs.append(cur)
                mode = "h"
            elif re.fullmatch(r"\[ص: ?\d+\]", head) or not head:
                if mode == "h":
                    mode = "cont"
            elif head.startswith("[تعليق"):
                mode = "skip"
            elif slug == "bulugh" and not SECTION_WORDS.match(head) and mode in ("h", "cont"):
                cur[1][-1] += " " + head  # تكملة الحديث
                mode = "cont"
            else:
                if re.match(top, head.lstrip("$ ").lstrip("0123456789 -")) or re.match(top, head):
                    name = re.sub(r"^\$\s*\d+\s*-\s*", "", head)
                    sections.append(name)
                mode = "head"
        elif line.startswith("# PageV"):
            if mode in ("h", "cont") and cur and cur[1]:
                cur[3].append(len(cur[1]))  # حدّ حديث محتمل
            continue
        elif line.startswith(("# ", "~~")):
            part = line[2:].strip()
            if mode in ("h", "cont") and cur is not None:
                if (line.startswith("~~") or mode == "cont") and cur[1]:
                    cur[1][-1] += " " + part
                else:
                    cur[1].append(part)
                mode = "h"
    return recs, sections


def fix_typos(recs: list) -> None:
    """رقم شاذّ بين رقمين بينهما رقم واحد ساقط (مثل «0» بين 20316 و20318)."""
    for i in range(1, len(recs) - 1):
        prev, nxt = recs[i - 1][0], recs[i + 1][0]
        if nxt == prev + 2 and recs[i][0] != prev + 1:
            recs[i][0] = prev + 1


def split_lost(recs: list) -> tuple[list, int, list]:
    """يفصل الأحاديث التي سقط رقمها والتصقت بما قبلها. ما تعذّر فصله ومعه أكثر
    من رقم ساقط يُعرض رقمه مدى («15–33»)."""
    fix_typos(recs)
    out, fixed, left = [], 0, []
    for i, (n, paras, sec, cuts) in enumerate(recs):
        nxt = recs[i + 1][0] if i + 1 < len(recs) else n + 1
        missing = nxt - n - 1
        if missing > 100:  # ترقيم مستقل داخل الكتاب (أسماء أهل بدر في المشكاة)
            missing = 0
        bounds = sorted({c for c in cuts if 0 < c < len(paras)})
        if missing > 0 and len(bounds) == missing:
            edges = [0, *bounds, len(paras)]
            for k in range(missing + 1):
                out.append((n + k, paras[edges[k]:edges[k + 1]], sec))
            fixed += missing
        else:
            if missing > 0:
                left.append((n, missing, len(bounds)))
            out.append((f"{n}–{nxt - 1}" if missing > 1 else n, paras, sec))
    return out, fixed, left


def build(spec: tuple, names: dict) -> dict:
    slug, name_ar, name_en, path, digest, top = spec
    recs, sections = parse(load(path, digest), slug, top)
    items, fixed, left = split_lost(recs)
    path_db = OUT / f"{slug}.sqlite"
    path_db.unlink(missing_ok=True)
    db = sqlite3.connect(path_db)
    db.executescript(SCHEMA)
    used: dict = {}
    rid = 0
    for number, paras, sec in items:
        if slug == "mishkat" and paras:
            # رقمه في الباب وحكم المحقق.
            first = re.sub(r"^[،\s\d\[\]]*(\([^)]*\))?\s*", "", paras[0])
            paras = [first, *paras[1:]]
        text = "\n".join(tidy(p, slug) for p in paras if tidy(p, slug))
        if not text:
            continue
        rid += 1
        used.setdefault(sec, []).append((rid, number))
        db.execute("INSERT INTO hadith VALUES (?, ?, ?, ?, ?)",
                   (rid, str(number), str(number), sec + 1, text))
        db.execute("INSERT INTO hadith_fts (rowid, body) VALUES (?, ?)", (rid, search_body(text)))
    names[slug] = {}
    for sec, rows in sorted(used.items()):
        names[slug][str(sec + 1)] = sections[sec]
        nums = [int(str(n).split("–")[0]) for _, n in rows]
        db.execute("INSERT INTO section VALUES (?, ?, ?, ?, ?)",
                   (sec + 1, sections[sec], min(nums), max(nums), len(rows)))
    for k, v in {"slug": slug, "name_ar": name_ar, "name_en": name_en,
                 "format": str(FORMAT_VERSION), "count": str(rid),
                 "source": f"OpenITI {path.split('/')[-1]} (al-Maktaba al-Shamila), CC BY-NC-SA 4.0; text only"}.items():
        db.execute("INSERT INTO meta VALUES (?, ?)", (k, v))
    db.execute("INSERT INTO hadith_fts(hadith_fts) VALUES ('optimize')")
    db.commit()
    db.execute("VACUUM")
    db.close()
    packed = gzip.compress(path_db.read_bytes(), 9, mtime=0)
    (OUT / f"{slug}.sqlite.gz").write_bytes(packed)
    print(f"{slug}: {rid} حديثاً، آخر رقم {items[-1][0]}، {len(used)} قسماً، "
          f"فُصل {fixed}، بقي ملتصقاً {sum(m for _, m, _ in left)} في {len(left)} موضعاً")
    return {"slug": slug, "name_ar": name_ar, "name_en": name_en, "bytes": len(packed),
            "sha256": hashlib.sha256(packed).hexdigest(), "count": rid}


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    raw = SECTIONS_AR.read_text(encoding="utf-8")
    names = json.loads(raw)
    entries = [build(spec, names) for spec in BOOKS]
    indent = 1 if "\n" in raw.strip() else None
    SECTIONS_AR.write_text(json.dumps(names, ensure_ascii=False, indent=indent), encoding="utf-8")
    (OUT / "openiti.json").write_text(json.dumps(entries, ensure_ascii=False, indent=1), encoding="utf-8")
