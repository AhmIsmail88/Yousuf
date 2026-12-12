#!/usr/bin/env python3
"""حزمة رواية ورش عن نافع: النص الرسمي لمجمع الملك فهد (KFGQPC Uthmanic Warsh V21)
وخطه — github.com/nuqayah/qpc-fonts (text-mushafs/UthmanicWarsh_V21).

    python tools/content_builder/warsh_mushaf.py --json "UthmanicWarsh V21.json" \\
        --docx "UthmanicWarsh V21.docx" --font "UthmanicWarsh V21.ttf"

- النص من ملف JSON الرسمي حرفاً بحرف.
- حدود السور وعدد آياتها (العدّ المدني الأخير، ٦٢١٤ آية) من ملف docx الرسمي
  نفسه: عناوين السور وأرقام الآيات فيه.
- خلل وحيد في JSON: الآيتان ١٢٣ و١٢٤ من النحل في عنصر واحد بينهما «١٢٣»؛
  تُفصلان عند الرقم كما في docx. ثم يُطابَق كل نص بنظيره في docx (بلا مسافات
  ولا تطويل) وأي اختلاف يوقف البناء.

الناتج (يُرفع إلى Hugging Face مع حزمة حفص):
    out/mushaf_qpc/warsh_v21.json.gz
    out/mushaf_qpc/uthmanic_warsh_v21.ttf
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import re
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tools/content_builder/out/mushaf_qpc"
DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")


def docx_surahs(docx: Path) -> tuple[list[str], list[list[str]], str, list[bool]]:
    xml = zipfile.ZipFile(docx).read("word/document.xml").decode("utf-8")
    paras = [re.sub(r"<[^>]+>", "", p).strip() for p in re.findall(r"<w:p[ >].*?</w:p>", xml, re.S)]
    paras = [p for p in paras if p]
    heads = [k for k, p in enumerate(paras) if p.startswith("سُورَةُ")] + [len(paras)]
    names, ayat, basmala, with_basmala = [], [], None, []
    for s in range(len(heads) - 1):
        names.append(paras[heads[s]])
        body = []
        has = False
        for p in paras[heads[s] + 1:heads[s + 1]]:
            if p.startswith("بِسْمِ") and not re.search("[٠-٩]", p):
                basmala = basmala or p.rstrip("ۖ ").strip()
                has = True
                continue
            body.append(p)
        parts = re.split(r"\s*([٠-٩]+)\s*", " ".join(body))
        items = [(parts[k].strip(), int(parts[k + 1].translate(DIGITS))) for k in range(0, len(parts) - 1, 2)]
        if [n for _, n in items] != list(range(1, len(items) + 1)):
            raise SystemExit(f"surah {s + 1}: numbering broken")
        ayat.append([t for t, _ in items])
        with_basmala.append(has)
    return names, ayat, basmala, with_basmala


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--json", type=Path, required=True)
    ap.add_argument("--docx", type=Path, required=True)
    ap.add_argument("--font", type=Path, required=True)
    a = ap.parse_args()

    names, docx_ayat, basmala, with_basmala = docx_surahs(a.docx)
    official = [t for t, _ in sorted(json.loads(a.json.read_text(encoding="utf-8")), key=lambda x: x[1])]
    ayat: list[str] = []
    for t in official:
        # النحل ١٢٣–١٢٤ في عنصر واحد.
        # أي رقم آية داخل النص فاصلٌ سقط (لا يقع إلا هنا؛ يُتحقق بالمطابقة أدناه).
        parts = re.split(r"\s*[٠-٩]+\s*", t)
        if len(parts) > 1:
            ayat += [p.strip() for p in parts]
        else:
            ayat.append(t)
    counts = [len(x) for x in docx_ayat]
    if len(names) != 114 or sum(counts) != len(ayat) or len(ayat) != 6214:
        raise SystemExit(f"counts: surahs={len(names)} docx={sum(counts)} json={len(ayat)}")
    norm = lambda t: re.sub(r"[\s ـ]", "", t)  # noqa: E731
    flat = [t for x in docx_ayat for t in x]
    bad = [i for i, (x, y) in enumerate(zip(flat, ayat)) if norm(x) != norm(y)]
    if bad:
        raise SystemExit(f"{len(bad)} ayat differ from docx, first {bad[:5]}")

    OUT.mkdir(parents=True, exist_ok=True)
    pack = {
        "version": 1,
        "source": "KFGQPC Uthmanic Warsh V21 (King Fahd Glorious Qur'an Printing Complex)",
        "riwaya": "warsh",
        "basmala": basmala,
        "surahNames": names,
        "counts": counts,
        "withBasmala": with_basmala,
        "ayat": ayat,
    }
    raw = json.dumps(pack, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    gz = OUT / "warsh_v21.json.gz"
    gz.write_bytes(gzip.compress(raw, 9, mtime=0))
    font = OUT / "uthmanic_warsh_v21.ttf"
    shutil.copy(a.font, font)
    for f in (gz, font):
        print(f.name, f.stat().st_size, hashlib.sha256(f.read_bytes()).hexdigest())
    return 0


if __name__ == "__main__":
    sys.exit(main())
