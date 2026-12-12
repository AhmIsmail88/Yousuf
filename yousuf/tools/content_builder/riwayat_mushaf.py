#!/usr/bin/env python3
"""حزم الروايات: قالون والدوري والسوسي وشعبة والبزي وقنبل — بصيغة warsh_mushaf.

    python -X utf8 tools/content_builder/riwayat_mushaf.py

- النص والخط: إصدارات مجمع الملك فهد من github.com/nuqayah/qpc-fonts
  (text-mushafs/Uthmanic*_V20/V21)، حرفاً بحرف من JSON.
- حدود السور والآيات: بيانات المجمع الأقدم (github.com/thetruetruth/
  quran-data-kfgqpc) وفيها رقم السورة والآية لكل نص.
- تحقّق يوقف البناء: تسلسل أرقام الآيات في docx الرسمي يطابق العدّ، ونص كل
  آية في JSON يطابق docx (بلا مسافات ولا تطويل)، والخط فيه كل الحروف، وكل آية
  تشبه نظيرتها في البيانات الأقدم (فلا انزياح).
- JSON البزي وقنبل يقسم الجن ٢٣ عنصرين؛ توصل كما في docx والبيانات الأقدم.

البزي من إصداره الحالي ٣٫٠ على موقع المجمع (docx وخطه)، إذ اختلف JSON وdocx
إصدار ٢٠ في ٢١ آية. نصه يطابق تحويلاً مستقلاً لـ docx نفسه حرفاً بحرف.

قنبل لا يُبنى: ليس له إصدار على موقع المجمع، وJSON وdocx إصدار ٢٠ يختلفان في
٢٤ آية بعضها يغيّر القراءة (النساء ١٣٥، العلق ٧…)، وطبعة PDF «النسخ الحاسوبي»
لا تصلح حَكَماً (فيها «ولا أدراكم» في يونس ١٦ لقنبل والبزي معاً).

الناتج: out/mushaf_qpc/<id>.json.gz و <id>.ttf + riwayat.json (بصمات).
"""
from __future__ import annotations

import difflib
import gzip
import hashlib
import json
import re
import shutil
import sys
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
RAW = HERE / "out" / "raw" / "riwayat"
OUT = HERE / "out" / "mushaf_qpc"
QPC = "https://raw.githubusercontent.com/nuqayah/qpc-fonts/master/text-mushafs/"
OLD = "https://raw.githubusercontent.com/thetruetruth/quran-data-kfgqpc/main/"
DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")

# المعرّف، اسم الحزمة الرسمية، إصدارها، البيانات الأقدم، عدد الآيات
RIWAYAT = [
    ("qaloun", "Qaloun", 21, "qaloon/data/QaloonData_v10.json", 6214),
    ("douri", "Douri", 20, "doori/data/DooriData_v09.json", 6217),
    ("sousi", "Sousi", 20, "soosi/data/SoosiData09.json", 6217),
    ("shuba", "Shuba", 20, "shouba/data/ShoubaData08.json", 6236),
    # البزي من إصداره الحالي على موقع المجمع (٣٫٠): docx وخطه، بلا JSON.
    ("bazzi", "Bazzi", 30, "bazzi/data/BazziData_v07.json", 6220),
    ("qunbul", "Qunbul", 20, "qumbul/data/QumbulData_v07.json", 6220),
]


def fetch(url: str, path: Path) -> Path:
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(urllib.parse.quote(url, safe=":/"), timeout=120) as r:
            path.write_bytes(r.read())
    return path


def norm(t: str) -> str:
    return re.sub(r"[\s ـ]", "", t)


def docx_paras(path: Path) -> list[str]:
    xml = zipfile.ZipFile(path).read("word/document.xml").decode("utf-8")
    paras = [re.sub(r"<[^>]+>", "", p).strip()
             for p in re.findall(r"<w:p[ >].*?</w:p>", xml, re.S)]
    # إصدار ٣: علامة نهاية الآية قبل رقمها، وبقايا تنسيق لاتينية من مراسي
    # الرسوم («center000»، أرقام المواضع) داخل النص. أرقام الآيات هندية.
    paras = [re.sub(r"[A-Za-z0-9\-]+", "", p).replace("۝", "") for p in paras]
    # عنوان البقرة في docx قالون ملتصق بآخر الفاتحة.
    out = []
    for p in paras:
        m = re.match(r"^(.*[٠-٩])[\s ]*(سُورَةُ \S+)$", p, re.S)
        out += [m[1], m[2]] if m else [p]
    return [p for p in out if p]


def official(pkg: str, ver: int) -> dict[str, Path]:
    """docx والخط من صفحة الخطوط في موقع المجمع (qurancomplex.gov.sa/fonts)."""
    name = f"{pkg.lower()}-{ver // 10}.{ver % 10}"
    archive = fetch(f"https://qurancomplex.gov.sa/files/fonts/{name}.zip", RAW / "qc" / f"{name}.zip")
    files = {}
    with zipfile.ZipFile(archive) as z:
        for info in z.infolist():
            ext = info.filename.rsplit(".", 1)[-1].lower()
            if ext in ("docx", "ttf"):
                files[ext] = RAW / "qc" / f"{pkg}_V{ver}.{ext}"
                files[ext].write_bytes(z.read(info))
    return files


def build(spec: tuple, names: list[str] | None) -> tuple[dict, list[str]]:
    rid, pkg, ver, old_path, total = spec
    if ver >= 30:
        files = official(pkg, ver)
    else:
        base = f"{QPC}Uthmanic{pkg}_V{ver}/Uthmanic{pkg} V{ver}"
        files = {e: fetch(f"{base}.{e}", RAW / "qpc" / f"{pkg}.{e}") for e in ("json", "docx", "ttf")}
    old = json.loads(fetch(OLD + old_path, RAW / Path(old_path).name).read_text(encoding="utf-8-sig"))
    old.sort(key=lambda x: x["id"])
    old_ayat = [re.sub(r"[\s ]*[٠-٩]+\s*$", "", x["aya_text"]) for x in old]
    counts = [sum(x["sura_no"] == s for x in old) for s in range(1, 115)]

    # docx: البسملة غير المرقّمة سطر وحدها، وكذلك عنوان السورة.
    # «بِّسۡمِ» مشدّدة في التين والقدر (إدغام آخر ما قبلها) كما في المطبوع.
    is_basmala = lambda p: re.match("ب[ِّ]+س[ْۡ]مِ", norm(p)) and len(norm(p)) < 70  # noqa: E731
    paras = docx_paras(files["docx"])
    heads = [p for p in paras if p.startswith("سُورَةُ") and not re.search("[٠-٩]", p)]
    order = [p for p in paras if is_basmala(p) and not re.search("[٠-٩]", p)]
    basmalas = set(order)
    basmala = max(basmalas, key=order.count)
    print(f"   {rid}: بسملات {[(b, order.count(b)) for b in basmalas]}")
    body = " ".join(p for p in paras if p not in heads and p not in basmalas)
    parts = re.split(r"[\s ]*([٠-٩]+)[\s ]*", body)
    docx = [parts[k] for k in range(0, len(parts) - 1, 2)]
    numbers = [int(parts[k + 1].translate(DIGITS)) for k in range(0, len(parts) - 1, 2)]
    if numbers != [n for c in counts for n in range(1, c + 1)]:
        bad = next(i for i, (a, b) in enumerate(zip(numbers, [n for c in counts for n in range(1, c + 1)])) if a != b)
        raise SystemExit(f"{rid}: docx numbering at {bad}: {docx[bad][:60]} {numbers[bad]}")

    raw = ([t.strip() for t, _ in sorted(json.loads(files["json"].read_text(encoding="utf-8-sig")), key=lambda x: x[1])]
           if "json" in files else list(docx))
    ayat: list[str] = []
    queue = list(raw)
    while queue:
        t = queue.pop(0)
        if queue and len(ayat) < len(docx):
            want = norm(docx[len(ayat)])
            if norm(t) != want and norm(t + queue[0]) == want:
                t = f"{t} {queue.pop(0)}"
                print(f"   {rid}: آية مقسومة في JSON وُصلت كما في docx: {t[:60]}")
        ayat.append(t)
    if not len(ayat) == len(docx) == len(old) == sum(counts) == total:
        raise SystemExit(f"{rid}: {len(ayat)} {len(docx)} {len(old)} {total}")
    differ = [i for i in range(total) if norm(ayat[i]) != norm(docx[i])]
    for i in differ:
        a, d, o = norm(ayat[i]), norm(docx[i]), norm(old_ayat[i])
        words = [(x, y) for x, y in zip(ayat[i].split(), docx[i].replace("۞ ", "۞").split()) if x != y]
        verdict = "docx=old" if d == o else "json=old" if a == o else "الثلاثة مختلفة"
        print(f"   ≠ {old[i]['sura_no']}:{old[i]['aya_no']} {verdict} {words[:3]}")
    if differ:
        raise ValueError(f"{rid}: {len(differ)} آية تختلف فيها ملفات المجمع — لا تُبنى")
    far = []
    changed = 0
    for i in range(total):
        a, b = norm(ayat[i]), norm(old_ayat[i])
        if a != b:
            changed += 1
            if difflib.SequenceMatcher(None, a, b, autojunk=False).ratio() < 0.85:
                far.append((old[i]["sura_no"], old[i]["aya_no"]))
    if far:
        raise SystemExit(f"{rid}: آيات بعيدة عن البيانات الأقدم {far[:8]}")

    from fontTools.ttLib import TTFont
    cmap = TTFont(files["ttf"]).getBestCmap()
    missing = {c for t in ayat for c in t if ord(c) not in cmap and not c.isspace()}
    if missing or not all(0x660 + d in cmap for d in range(10)):
        raise SystemExit(f"{rid}: حروف ليست في الخط {missing}")

    if len(heads) == 114:
        names = heads
    if not names:
        raise SystemExit(f"{rid}: عناوين السور {len(heads)}")
    starts = [sum(counts[:s]) for s in range(114)]
    # الفاتحة: البسملة آية مرقّمة في عدّ الكوفيين والمكيين.
    with_basmala = [s != 8 and norm(ayat[starts[s]]) != norm(basmala) for s in range(114)]
    surahs = [s + 1 for s in range(114) if with_basmala[s]]
    if len(order) != len(surahs):
        raise SystemExit(f"{rid}: {len(order)} بسملة لـ {len(surahs)} سورة")
    pack = {
        "version": 1,
        "source": f"KFGQPC Uthmanic {pkg} V{ver} (King Fahd Glorious Qur'an Printing Complex)",
        "riwaya": rid,
        "basmala": basmala,
        "surahNames": names,
        "counts": counts,
        "withBasmala": with_basmala,
        "basmalaOf": {str(s): b for s, b in zip(surahs, order) if b != basmala},
        "ayat": ayat,
    }
    packed = gzip.compress(json.dumps(pack, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0)
    gz, font = OUT / f"{rid}_v{ver}.json.gz", OUT / f"uthmanic_{rid}_v{ver}.ttf"
    gz.write_bytes(packed)
    shutil.copy(files["ttf"], font)
    print("   بسملات خاصة:", pack["basmalaOf"])
    print(f"{rid}: {total} آية، مطابق docx، يختلف عن الإصدار الأقدم في {changed} آية")
    return {"id": rid, "version": ver, "ayat": total, "files": [
        {"name": f.name, "bytes": f.stat().st_size, "sha256": hashlib.sha256(f.read_bytes()).hexdigest()}
        for f in (gz, font)]}, names


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    entries, names = [], None
    # الدوري أولاً: docx قالون تنقصه عناوين.
    for spec in sorted(RIWAYAT, key=lambda r: r[0] != "douri"):
        try:
            entry, names = build(spec, names)
        except ValueError as e:
            print(e)
            continue
        entries.append(entry)
    (OUT / "riwayat.json").write_text(json.dumps(entries, indent=1), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
