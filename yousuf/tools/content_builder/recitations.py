#!/usr/bin/env python3
"""فهرس التلاوات داخل التطبيق: assets/audio/recitations.json.

    python tools/content_builder/recitations.py [--src D:/coding/Lib/Quran/Audio]

المصدر: المكتبة الصوتية `D:/coding/Lib/Quran/Audio` مرفوعة كما هي إلى
`datasets/Ahm20/yousuf-quran-audio` على Hugging Face:
- مصاحف كاملة (114 سورة): `<slug>/NNN.mp3` في الجذر (حفص)، و`ورش/<slug>/…`.
- «تلاوات نادرة»: `تلاوات نادرة/<slug>/NNN.mp3` — تسجيلات إذاعية وحفلات
  (archive.org)، ليست مصاحف كاملة؛ لكل ملف عنوانه في info.json.
- «روايات متواترة»: `روايات متواترة/NNN.mp3` — حلقات برنامج قناة المجد
  بروايات مختلفة.
- الدفعة الثانية (`--extra`، مجلد الرفع yousuf-quran-audio-new): مصحف يوسف
  الدغوش كاملاً، و«قراء المهجر» و«تلاوات عراقية» مجموعاتٍ، لكلٍّ info.json.

الناتج: لكل مصحف المعرّف والاسمان ونوع الأداء والرواية ومساره وحجم كل سورة
ومدتها؛ ولكل مجموعة ملفاتها بعناوين منظّفة للعرض. يتحقق أن حجم كل ملف على
القرص يطابق الفهرس — فهرس خاطئ يجعل التنزيل يفشل أو يقف قبل الاكتمال.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio" / "recitations.json"

# ترتيب العرض داخل كل نوع: الأشهر أولاً (والباقي بترتيب المصدر).
FIRST = [
    "minshawi_murattal", "husary_murattal", "abdulbasit_murattal", "afasy_murattal",
    "sudais_murattal", "shuraim_murattal", "muaiqly_murattal", "ghamdi_murattal",
    "minshawi_mujawwad", "abdulbasit_mujawwad", "husary_mujawwad",
    "mustafa_ismail_mujawwad", "minshawi_muallim", "husary_muallim",
    "warsh_husary",
]
STYLE_AR = {"Murattal": "مرتل", "Mujawwad": "مجود", "Muallim": "معلم"}
STYLE_ORDER = ["مرتل", "مجود", "معلم"]

RARE = "تلاوات نادرة"
MUTAWATIR = "روايات متواترة"
DIASPORA = "قراء المهجر"
IRAQ = "تلاوات عراقية"
EXTRA = Path("D:/coding/Lib/hf_upload/yousuf-quran-audio-new")


def clean_extra_title(title: str, index: int) -> str:
    """«رقم 90 الانبياء من30 86» ← «الانبياء من الآية 30 إلى 86»."""
    t = re.sub(r"^رقم\s*\d+\s*", "", title)
    t = re.sub(r"من\s*(\d+)\s+(\d+)\s*$", r"من الآية \1 إلى \2", t)
    t = re.sub(r"\s+", " ", t).strip()
    return t or f"تلاوة {index}"


def clean_rare_title(title: str, index: int) -> str:
    """«001 s 2 3 لا اخر البقرة واول ال عمران HD» ← «لا اخر البقرة واول ال عمران»."""
    t = re.sub(r"^\s*\d+\s*", "", title)
    t = re.sub(r"^s\s*(\d+\s*)+", "", t)
    t = re.sub(r"\bHD\b|_+", " ", t)
    t = re.sub(r"\s+", " ", t).strip(" -_.")
    return t or f"تلاوة {index}"


def clean_episode_title(title: str, index: int) -> str:
    t = re.sub(r"\[[^\]]*\]|¦.*$|\*\d+\*", " ", title)
    for noise in ("الروايات المتواترة", "روايات متواترة", "قناة المجد",
                  "المجد للقرآن الكريم", "القرآن الكريم"):
        t = t.replace(noise, " ")
    t = t.replace(":-(", "(")
    t = re.sub(r"\bHD\b", " ", t)
    # الرموز التعبيرية والزخارف: تبقى الحروف والأرقام وعلامات الترقيم المعتادة.
    t = re.sub(r"[^\w\s؀-ۿ\-\"()،.:]", " ", t)
    t = re.sub(r"\(\s*", "(", t)
    t = re.sub(r"\s+", " ", t).strip(" -_.|:")
    return t or f"الحلقة {index}"


def check(path: Path, size: int, label: str) -> int:
    if not path.exists() or path.stat().st_size != size:
        print(f"✗ {label}: الحجم لا يطابق الفهرس")
        return 1
    return 0


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--src", type=Path, default=Path("D:/coding/Lib/Quran/Audio"))
    parser.add_argument("--extra", type=Path, default=EXTRA)
    args = parser.parse_args()

    index = json.loads((args.src / "index.json").read_text(encoding="utf-8"))
    problems = 0

    reciters = []
    for item in index["reciters"]:
        slug = item["id"]
        path = item["folder"].removeprefix("audio/")
        surahs = sorted(item["surahs"], key=lambda s: s["surah"])
        if [s["surah"] for s in surahs] != list(range(1, 115)):
            print(f"✗ {slug}: السور ناقصة")
            problems += 1
            continue
        for s in surahs:
            problems += check(args.src / path / s["file"], s["bytes"], f"{slug}/{s['file']}")
        style = item.get("style_ar") or STYLE_AR.get(item.get("style", ""), "مرتل")
        reciters.append({
            "id": slug,
            "ar": item["name_ar"].strip(),
            "en": " ".join(item["name_en"].split()),
            "style": style,
            "rewaya": item.get("rewaya", "حفص عن عاصم"),
            "path": path,
            "bytes": [s["bytes"] for s in surahs],
            "secs": [round(s.get("duration_s") or 0) for s in surahs],
        })

    # الدفعة الثانية: مصحف كامل بلا ملف index (info.json في مجلده).
    edghouch = args.extra / "youssef_edghouch/info.json"
    if edghouch.exists():
        info = json.loads(edghouch.read_text(encoding="utf-8"))
        surahs = sorted(info["surahs"], key=lambda x: x["surah"])
        assert [x["surah"] for x in surahs] == list(range(1, 115))
        for x in surahs:
            problems += check(args.extra / "youssef_edghouch" / x["file"], x["bytes"],
                              f"youssef_edghouch/{x['file']}")
        reciters.append({
            "id": "youssef_edghouch", "ar": info["name_ar"], "en": info["name_en"],
            "style": STYLE_AR.get(info.get("style", ""), "مرتل"),
            "rewaya": info.get("rewaya", "حفص عن عاصم"), "path": "youssef_edghouch",
            "bytes": [x["bytes"] for x in surahs],
            "secs": [round(x.get("duration_s") or 0) for x in surahs],
        })

    def key(r: dict) -> tuple:
        rank = FIRST.index(r["id"]) if r["id"] in FIRST else len(FIRST)
        style = STYLE_ORDER.index(r["style"]) if r["style"] in STYLE_ORDER else 9
        return (style, rank)

    reciters.sort(key=key)

    collections = []
    for item in index.get("rare_collections", []):
        path = item["folder"].removeprefix("audio/")
        info = json.loads((args.src / path / "info.json").read_text(encoding="utf-8"))
        files = []
        for f in sorted(info["files"], key=lambda f: f["index"]):
            problems += check(args.src / path / f["file"], f["bytes"], f"{path}/{f['file']}")
            files.append({"f": f["file"], "t": clean_rare_title(f["title"], f["index"]),
                          "b": f["bytes"], "s": round(f.get("duration_s") or 0)})
        collections.append({"id": f"rare_{item['id']}", "group": RARE,
                            "ar": item["name_ar"].strip(), "en": item["name_en"].strip(),
                            "path": path, "items": files})

    episodes = index.get("mutawatir_episodes")
    if episodes:
        path = episodes["folder"].removeprefix("audio/")
        info = json.loads((args.src / path / "info.json").read_text(encoding="utf-8"))
        files = []
        for e in sorted(info["episodes"], key=lambda e: e["index"]):
            if e.get("status") != "ok":
                continue  # حلقة غير متاحة في المصدر
            problems += check(args.src / path / e["file"], e["bytes"], f"{path}/{e['file']}")
            files.append({"f": e["file"], "t": clean_episode_title(e["title"], e["index"]),
                          "b": e["bytes"], "s": round(e.get("duration_s") or 0)})
        # الاسم المعروض بلا اسم القناة (طلب مالك التطبيق).
        collections.append({"id": episodes["id"], "group": MUTAWATIR,
                            "ar": MUTAWATIR, "en": "Mutawatir Riwayat",
                            "path": path, "items": files})

    for group in (DIASPORA, IRAQ):
        base = args.extra / group
        if not base.is_dir():
            continue
        for folder in sorted(p for p in base.iterdir() if p.is_dir()):
            info = json.loads((folder / "info.json").read_text(encoding="utf-8"))
            files = []
            for f in info["files"]:
                problems += check(folder / f["file"], f["bytes"], f"{group}/{folder.name}/{f['file']}")
                files.append({"f": f["file"], "t": clean_extra_title(f["title"], f["index"]),
                              "b": f["bytes"], "s": round(f.get("duration_s") or 0)})
            name = info["name_ar"].strip()
            rewaya = (info.get("rewaya") or "").split("—")[0].strip()
            if "عن" in rewaya and not rewaya.startswith("حفص"):
                name = f"{name} · {rewaya}"
            collections.append({"id": f"{'diaspora' if group == DIASPORA else 'iraq'}_{folder.name}",
                                "group": group, "ar": name, "en": info["name_en"],
                                "path": f"{group}/{folder.name}", "items": files})

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(
        json.dumps({"format": 2, "reciters": reciters, "collections": collections},
                   ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    total = sum(sum(r["bytes"]) for r in reciters) + sum(
        f["b"] for c in collections for f in c["items"])
    print(f"{len(reciters)} مصحفاً · {len(collections)} مجموعة · {total / 1e9:.1f} GB · "
          f"{OUT.stat().st_size // 1024} ك.ب ← {OUT}")
    if problems:
        print(f"⚠ {problems} مشكلة — راجعها قبل الرفع")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
