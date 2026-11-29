#!/usr/bin/env python3
"""يجهّز مجلدات الرفع إلى Hugging Face لمحتوى D:/coding/Lib الذي لم يُرفع بعد.

    python tools/content_builder/stage_uploads.py

الملفات تُربط بروابط صلبة (hard links) لا تُنسخ — لا تشغل مساحة إضافية — وبأسماء
ASCII مرقّمة تعمل في الروابط على أي جهاز، مع info.json لكل مجموعة بالعناوين
العربية (نفس بنية «تلاوات نادرة» الموجودة على HF). الناتج في D:/coding/Lib/hf_upload:

- yousuf-quran-audio-new: مصحف يوسف الدغوش كاملاً (youssef_edghouch/NNN.mp3)،
  و«قراء المهجر» و«تلاوات عراقية» مجموعاتٍ.
- yousuf-kids-new: كتب الأطفال (PDF + أغلفة + books.json) وفيديوهات الأطفال الثلاثة.
- yousuf-library-mutoon: قاعدة متون التجويد.
- yousuf-library-kutub: كتب مكتبة «كتب» (ملك عام) + catalog.json الكامل،
  وyousuf-library-kutub-permission: كتبها لمؤلفين معاصرين (تُرفع بعد التحقق من الإذن).
  تُبنى أولاً بـ library_books.py.
- yousuf-library-fiqh: مكتبة الفقه (PDF لكل مجلد) + fiqh/catalog.json.

    python tools/content_builder/stage_uploads.py [audio kids mutoon kutub fiqh]

لا يُرفع شيء من هنا: الرفع يدوي بأوامر `hf upload` (انظر آخر المخرجات).
"""
from __future__ import annotations

import json
import os
import re
import sqlite3
import subprocess
import sys
from pathlib import Path

LIB = Path("D:/coding/Lib")
STAGE = LIB / "hf_upload"
FFPROBE = Path(os.environ.get("LOCALAPPDATA", "C:/Users/Ahmed/AppData/Local")) / (
    "Microsoft/WinGet/Packages/Gyan.FFmpeg_Microsoft.Winget.Source_8wekyb3d8bbwe/"
    "ffmpeg-9.0.1-full_build/bin/ffprobe.exe")

DIASPORA = LIB / "قران/قراء المهجر"
IRAQ = LIB / "قران/القراء العراقيين"
KIDS = LIB / "كتب أطفال"

# القراء العراقيون: (مجلد المصدر، المعرّف، الاسم بالعربية، الاسم بالإنجليزية)
IRAQ_SETS = [
    ("الحافظ خليل اسماعيل/01 - الختمة الكاملة (٣٠ جزءاً)", "khalil_ismail_khatma",
     "الحافظ خليل إسماعيل — الختمة الكاملة (٣٠ جزءاً)", "Hafiz Khalil Ismail — complete khatma (30 juz)"),
    ("الحافظ خليل اسماعيل/02 - تسجيلات نادرة ومقاطع", "khalil_ismail_rare",
     "الحافظ خليل إسماعيل — تسجيلات نادرة", "Hafiz Khalil Ismail — rare recordings"),
    ("الحافظ عبد المجيد الشيخلي/01 - تلاوات مختارة", "abdulmajeed_shaikhli",
     "الحافظ عبد المجيد الشيخلي", "Hafiz Abdulmajeed al-Shaikhli"),
    ("الحافظ مهدي العزاوي/01 - تسجيلات نادرة", "mahdi_azzawi",
     "الحافظ مهدي العزاوي", "Hafiz Mahdi al-Azzawi"),
    ("الحاج عبد المعز شاكر", "abdulmuizz_shakir",
     "الحاج عبد المعز شاكر", "Hajj Abdulmuizz Shakir"),
]
AUDIO_EXT = {".mp3", ".m4a"}

# «أذكار الطفل المسلم» مولّد آلياً من adhkar.json (وإن وُسم archive.org في القاعدة):
# لا يُنشر قبل مراجعته شرعياً على حصن المسلم.
GENERATED = {"adhkar-001"}


def link(src: Path, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    if dst.exists():
        if dst.stat().st_size == src.stat().st_size:
            return
        dst.unlink()
    os.link(src, dst)


def duration(path: Path) -> int:
    out = subprocess.run([str(FFPROBE), "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", str(path)], capture_output=True, text=True)
    try:
        return round(float(out.stdout.strip()))
    except ValueError:
        return 0


def clean_title(stem: str) -> str:
    t = re.sub(r"^\d+[ _\-–]*", "", stem).replace("_", " ")
    return re.sub(r"\s+", " ", t).strip(" -–") or stem


def stage_collection(files: list[Path], out: Path, name_ar: str, name_en: str,
                     extra: dict) -> dict:
    items = []
    for i, src in enumerate(files, 1):
        name = f"{i:03d}{src.suffix.lower()}"
        link(src, out / name)
        items.append({"index": i, "file": name, "title": clean_title(src.stem),
                      "bytes": src.stat().st_size, "duration_s": duration(src)})
    info = {"name_ar": name_ar, "name_en": name_en, **extra, "files": items}
    (out / "info.json").write_text(json.dumps(info, ensure_ascii=False, indent=1), encoding="utf-8")
    return info


def stage_audio() -> list[str]:
    root = STAGE / "yousuf-quran-audio-new"
    report = []
    reciters = json.loads((DIASPORA / "data/reciters.json").read_text(encoding="utf-8"))
    reciters = reciters if isinstance(reciters, list) else reciters.get("reciters", [])
    by_folder = {r["folder"]: r for r in reciters}

    # مصحف كامل: بنية المصاحف (<slug>/NNN.mp3) ليُضاف إلى قائمة القراء.
    edghouch = sorted((DIASPORA / "audio/youssef-edghouch").glob("*.mp3"))
    assert len(edghouch) == 114, len(edghouch)
    surahs = []
    for src in edghouch:
        n = int(src.name[:3])
        link(src, root / "youssef_edghouch" / f"{n:03d}.mp3")
        surahs.append({"surah": n, "file": f"{n:03d}.mp3", "bytes": src.stat().st_size,
                       "duration_s": duration(src)})
    meta = by_folder.get("youssef-edghouch", {})
    (root / "youssef_edghouch/info.json").write_text(json.dumps({
        "name_ar": "يوسف الدغوش", "name_en": "Youssef Edghouch", "style": "Murattal",
        "rewaya": "حفص عن عاصم", "source": meta.get("source", "mp3quran.net"),
        "surahs": surahs}, ensure_ascii=False, indent=1), encoding="utf-8")
    report.append(f"youssef_edghouch: 114 سورة")

    for folder in sorted(p for p in (DIASPORA / "audio").iterdir() if p.is_dir()):
        if folder.name == "youssef-edghouch":
            continue
        files = sorted(f for f in folder.iterdir() if f.suffix.lower() in AUDIO_EXT)
        meta = by_folder.get(folder.name, {})
        slug = folder.name.replace("-", "_")
        info = stage_collection(files, root / "قراء المهجر" / slug,
                                meta.get("name", folder.name), folder.name.replace("-", " ").title(),
                                {"rewaya": meta.get("rewaya", ""), "country": meta.get("country", ""),
                                 "source": meta.get("source", "")})
        report.append(f"قراء المهجر/{slug}: {len(info['files'])}")

    for rel, slug, ar, en in IRAQ_SETS:
        src_dir = IRAQ / rel
        files = sorted(f for f in src_dir.rglob("*") if f.suffix.lower() in AUDIO_EXT)
        info = stage_collection(files, root / "تلاوات عراقية" / slug, ar, en,
                                {"source": "quraniq.net"})
        report.append(f"تلاوات عراقية/{slug}: {len(info['files'])}")
    return report


def stage_kids() -> list[str]:
    root = STAGE / "yousuf-kids-new"
    db = sqlite3.connect(f"file:{(KIDS / 'data/library.db').as_posix()}?mode=ro", uri=True)
    db.row_factory = sqlite3.Row
    books = []
    for r in db.execute(
        "SELECT b.*, c.title AS category, c.slug AS category_slug, a.name AS author "
        "FROM books b JOIN categories c ON c.id = b.category_id "
        "LEFT JOIN authors a ON a.id = b.author_id "
        "WHERE b.pdf_asset IS NOT NULL AND b.pdf_asset != '' ORDER BY c.sort_order, b.id"
    ):
        pdf = KIDS / "assets" / r["pdf_asset"]
        if r["slug"] in GENERATED:
            continue
        assert pdf.exists() and pdf.stat().st_size == r["pdf_bytes"], r["slug"]
        link(pdf, root / "books" / f"{r['slug']}.pdf")
        cover = KIDS / "assets/covers" / (r["cover_asset"] or "")
        if r["cover_asset"] and cover.exists():
            link(cover, root / "covers" / f"{r['slug']}.jpg")
        books.append({
            "slug": r["slug"], "title": r["title"], "series": r["series"] or "",
            "author": r["author"] or "", "category": r["category"],
            "category_slug": r["category_slug"], "pages": r["pages"],
            "age_min": r["age_min"], "age_max": r["age_max"],
            "bytes": r["pdf_bytes"], "sha256": r["sha256"],
            "cover": f"covers/{r['slug']}.jpg" if r["cover_asset"] else None,
            "scan_quality": r["scan_quality"], "source": r["source_name"],
            "source_url": r["source_url"], "rights": r["rights_status"],
        })
    (root / "books.json").write_text(json.dumps({"format": 1, "books": books},
                                                ensure_ascii=False, indent=1), encoding="utf-8")
    report = [f"كتب الأطفال: {len(books)} ملف PDF · "
              f"{sum(b['bytes'] for b in books) / 1e6:.0f} MB"]

    vids = LIB / "Quran/kids-videos"
    for f in sorted((vids / "videos").iterdir()):
        link(f, root / "videos" / f.name)
    link(vids / "manifest.json", root / "videos/manifest.json")
    report.append(f"فيديوهات الأطفال: {len(list((vids / 'videos').glob('*.mp4')))}")
    return report


def stage_mutoon() -> list[str]:
    root = STAGE / "yousuf-library-mutoon"
    src = LIB / "المتون"
    for name in ["mutoon_tajweed.sqlite", "LICENSE.md", "NOTICE.md"]:
        link(src / name, root / "mutoon" / name)
    return ["متون التجويد: قاعدة واحدة (٨ متون)"]


LIBRARY_OUT = Path(__file__).resolve().parent / "out" / "library_books"
FIQH = LIB / "فقة"


def stage_kutub() -> list[str]:
    import kutub_books

    catalog = json.loads((LIBRARY_OUT / "catalog.json").read_text(encoding="utf-8"))["books"]
    slugs = {b["slug"] for b in kutub_books.books()}
    public = STAGE / "yousuf-library-kutub"
    held = STAGE / "yousuf-library-kutub-permission"
    counts = [0, 0]
    for book in catalog:
        if book["slug"] not in slugs:
            continue
        target = held if book.get("permission") else public
        link(LIBRARY_OUT / book["file"], target / book["file"])
        counts[1 if book.get("permission") else 0] += 1
    # الفهرس الكامل (كل كتب المكتبة) — يحل محل catalog.json على HF.
    (public / "catalog.json").write_bytes((LIBRARY_OUT / "catalog.json").read_bytes())
    return [f"كتب (ملك عام): {counts[0]}", f"كتب (تحتاج إذناً): {counts[1]}"]


def stage_fiqh() -> list[str]:
    root = STAGE / "yousuf-library-fiqh" / "fiqh"
    db = sqlite3.connect(f"file:{(FIQH / 'كتالوج-الفقه.db').as_posix()}?mode=ro", uri=True)
    db.row_factory = sqlite3.Row
    works = []
    for w in db.execute(
        "SELECT w.id, w.title_ar, w.shafii_layer, a.name_ar AS author, a.death_hijri, "
        "m.name_ar AS madhab, e.id AS edition_id, e.editor, e.publisher, e.volumes, "
        "e.pages, e.source, e.source_url, e.archive_identifier "
        "FROM work w JOIN author a ON a.id = w.author_id JOIN madhhab m ON m.id = w.madhab_id "
        "JOIN edition e ON e.work_id = w.id WHERE w.availability = 'available' ORDER BY m.id, w.id"
    ):
        slug = f"w{w['id']:03d}"
        files = []
        for i, f in enumerate(db.execute(
            "SELECT rel_path, volume_label, volume_no, bytes, sha256 FROM file "
            "WHERE edition_id = ? AND kind = 'pdf' ORDER BY volume_no, rel_path",
            (w["edition_id"],)), 1):
            src = FIQH / f["rel_path"]
            assert src.exists() and src.stat().st_size == f["bytes"], f["rel_path"]
            name = f"{slug}/{i:02d}.pdf"
            link(src, root / name)
            files.append({"file": name, "volume": f["volume_no"], "label": f["volume_label"],
                          "bytes": f["bytes"], "sha256": f["sha256"]})
        works.append({
            "slug": slug, "title": w["title_ar"], "author": w["author"],
            "death_hijri": w["death_hijri"], "madhab": w["madhab"],
            "shafii_layer": w["shafii_layer"], "editor": w["editor"], "publisher": w["publisher"],
            "volumes": w["volumes"], "pages": w["pages"], "source": w["source"],
            "source_url": w["source_url"], "archive_identifier": w["archive_identifier"],
            "files": files,
        })
    (root / "catalog.json").write_text(json.dumps({"format": 1, "works": works},
                                                  ensure_ascii=False, indent=1), encoding="utf-8")
    n = sum(len(w["files"]) for w in works)
    size = sum(f["bytes"] for w in works for f in w["files"])
    return [f"الفقه: {len(works)} كتاباً · {n} ملف PDF · {size / 1e9:.2f} GB"]


PARTS = {"audio": (stage_audio, "yousuf-quran-audio-new"),
         "kids": (stage_kids, "yousuf-kids-new"),
         "mutoon": (stage_mutoon, "yousuf-library-mutoon"),
         "kutub": (stage_kutub, "yousuf-library-kutub"),
         "fiqh": (stage_fiqh, "yousuf-library-fiqh")}


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    chosen = sys.argv[1:] or list(PARTS)
    names = []
    for key in chosen:
        part, name = PARTS[key]
        for line in part():
            print(line)
        names.append(name)
        if key == "kutub":
            names.append("yousuf-library-kutub-permission")
    for name in names:
        size = sum(f.stat().st_size for f in (STAGE / name).rglob("*") if f.is_file())
        count = sum(1 for f in (STAGE / name).rglob("*") if f.is_file())
        print(f"{name}: {count} ملف · {size / 1e9:.2f} GB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
