#!/usr/bin/env python3
"""حزمة المصحف برسم مجمع الملك فهد: النص الرسمي (KFGQPC Uthmanic Hafs v22)
مرتّباً على سطور مصحف المدينة (١٥ سطراً، ٦٠٤ صفحات).

    python tools/content_builder/qpc_mushaf.py fetch  --cache DIR
    python tools/content_builder/qpc_mushaf.py build  --cache DIR --v22 "UthmanicHafs v22.json" --font uthmanic_hafs_v22.ttf

- النص: ملف المجمع الرسمي (github.com/nuqayah/qpc-fonts — text-mushafs/UthmanicHafs_V22).
  هو المرجع؛ لا يُعدَّل حرف.
- السطور: أرقام السطر لكل كلمة من واجهة Quran.com (مصحف المدينة v2) — تُطابَق
  كلماتها بنص المجمع حرفاً حرفاً، وأي اختلاف يوقف البناء.

الناتج (يُرفع إلى Hugging Face ويُنزَّل في التطبيق أول مرة):
    out/mushaf_qpc/mushaf_qpc_v1.json   الصفحات: لكل سطر نوعه وكلماته
    out/mushaf_qpc/uthmanic_hafs_v22.ttf
    out/mushaf_qpc/manifest.json         الحجم وبصمة SHA-256
"""
from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "tools/content_builder/out/mushaf_qpc"
API = ("https://api.quran.com/api/v4/verses/by_page/{page}?words=true"
       "&word_fields=line_number,text_qpc_hafs&per_page=50")


def fetch(cache: Path) -> None:
    cache.mkdir(parents=True, exist_ok=True)
    for page in range(1, 605):
        path = cache / f"{page:03d}.json"
        if path.exists() and path.stat().st_size > 1000:
            continue
        for attempt in range(5):
            try:
                req = urllib.request.Request(API.format(page=page),
                                             headers={"User-Agent": "mushaf-layout-builder"})
                with urllib.request.urlopen(req, timeout=60) as r:
                    data = r.read()
                json.loads(data)
                path.write_bytes(data)
                break
            except Exception as e:  # noqa: BLE001
                print(f"page {page}: {e} — retry", file=sys.stderr)
                time.sleep(3 * (attempt + 1))
        else:
            raise SystemExit(f"page {page} failed")
        time.sleep(0.35)
        if page % 50 == 0:
            print("fetched", page, flush=True)
    print("done")


def norm(text: str) -> str:
    """للمطابقة فقط: بلا مسافات ولا تطويل."""
    return text.replace(" ", "").replace("ـ", "")


def split_words(text: str) -> list[str]:
    """كلمات الآية؛ علامة ربع الحزب «۞» تلحق الكلمة التي تليها (كما في سطور المصحف)."""
    out: list[str] = []
    pending = ""
    for w in text.split():
        if w == "۞":
            pending = w + " "
            continue
        out.append(pending + w)
        pending = ""
    return out


def build(cache: Path, v22: Path, font: Path) -> None:
    official = json.loads(v22.read_text(encoding="utf-8"))  # [[نص الآية، الرقم العام]] × ٦٢٣٦
    words_of = {n: split_words(t) for t, n in official}
    pages = []
    mismatches = []
    used = {n: 0 for n in words_of}
    for page in range(1, 605):
        data = json.loads((cache / f"{page:03d}.json").read_text(encoding="utf-8"))
        lines: dict[int, list] = {}
        for verse in data["verses"]:
            gid = verse["id"]  # الرقم العام للآية ١..٦٢٣٦
            api = [(w["text_qpc_hafs"], w["line_number"]) for w in verse["words"]
                   if w["char_type_name"] != "end"]
            ends = [w["line_number"] for w in verse["words"] if w["char_type_name"] == "end"]
            words = words_of[gid]
            a = b = 0
            ok = True
            # مطابقة بالحروف (بلا مسافات ولا تطويل): الكلمة من نص المجمع، والسطر
            # من سطور المصحف — حتى لو اختلف تقسيم الكلمات بين المصدرين.
            while a < len(api) and b < len(words):
                x, y = norm(api[a][0]), norm(words[b])
                if x == y:
                    lines.setdefault(api[a][1], []).append([gid, b + 1])
                    a += 1
                    b += 1
                elif y.startswith(x):  # كلمة المجمع تجمع أكثر من موضع («لَّوۡمَا»)
                    k, acc = a, ""
                    while k < len(api) and len(acc) < len(y):
                        acc += norm(api[k][0])
                        k += 1
                    if acc != y:
                        ok = False
                        break
                    lines.setdefault(api[a][1], []).append([gid, b + 1])
                    a, b = k, b + 1
                elif x.startswith(y):  # موضع واحد يجمع كلمات من المجمع («بَعۡدَ مَا»)
                    k, acc = b, ""
                    while k < len(words) and len(acc) < len(x):
                        acc += norm(words[k])
                        k += 1
                    if acc != x:
                        ok = False
                        break
                    lines.setdefault(api[a][1], []).append([gid, b + 1, k - b])
                    a, b = a + 1, k
                else:
                    ok = False
                    break
            if not ok or a != len(api) or b != len(words):
                mismatches.append((page, verse["verse_key"], a, b,
                                   api[a][0] if a < len(api) else None,
                                   words[b] if b < len(words) else None))
            used[gid] = b if ok else 0
            for ln in ends:
                lines.setdefault(ln, []).append([gid, 0])  # ٠ = علامة نهاية الآية
        # السطور الغائبة (١..١٥) رؤوس سور أو بسملة — يحدد التطبيق نوعها.
        out_lines = []
        last = 15 if page > 2 else max(lines)
        for ln in range(1, last + 1):
            out_lines.append(lines.get(ln, []))
        pages.append(out_lines)
    leftover = [(n, used[n], len(w)) for n, w in words_of.items() if used[n] != len(w)]
    if mismatches or leftover:
        print("MISMATCHES", len(mismatches), "LEFTOVER", len(leftover))
        for m in mismatches[:20]:
            print(m)
        for m in leftover[:20]:
            print("left", m)
        raise SystemExit(1)
    OUT.mkdir(parents=True, exist_ok=True)
    pack = {
        "version": 1,
        "source": "KFGQPC Uthmanic Hafs v22 (King Fahd Glorious Qur'an Printing Complex); "
                  "Madinah mushaf line layout via Quran.com",
        "ayat": [t for t, n in sorted(official, key=lambda x: x[1])],
        "pages": pages,
    }
    target = OUT / "mushaf_qpc_v1.json"
    target.write_text(json.dumps(pack, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    shutil.copy(font, OUT / "uthmanic_hafs_v22.ttf")
    manifest = {}
    for f in (target, OUT / "uthmanic_hafs_v22.ttf"):
        manifest[f.name] = {"bytes": f.stat().st_size,
                            "sha256": hashlib.sha256(f.read_bytes()).hexdigest()}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print("ok", {k: v["bytes"] for k, v in manifest.items()})


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("cmd", choices=["fetch", "build"])
    ap.add_argument("--cache", type=Path, required=True)
    ap.add_argument("--v22", type=Path)
    ap.add_argument("--font", type=Path)
    a = ap.parse_args()
    if a.cmd == "fetch":
        fetch(a.cache)
    else:
        build(a.cache, a.v22, a.font)
    return 0


if __name__ == "__main__":
    sys.exit(main())
