#!/usr/bin/env python3
"""آيات الأذكار من نص مصحف المجمع (KFGQPC Uthmanic Hafs v22) — وفصل المعوذات.

    python -X utf8 tools/content_builder/adhkar_qpc.py
    python -X utf8 tools/content_builder/finalize.py

1. كل آية في ذكر (كانت من Tanzil ومعها ﴿رقم﴾) تُستبدل بنصها من مصحف المجمع
   (out/mushaf_qpc/mushaf_qpc_v1.json — النص الذي يعرضه مصحف التطبيق)، ورقمها
   بأرقام عربية يرسمها خط المجمع داخل علامة الآية. تُعرف الآية بمطابقة نصها
   حرفاً بحرف لجدول ayah، فلا تخمين.
   - سطر البسملة قبل السورة يصير بسملة المصحف.
   - كلام الذكر قبل الآية في السطر نفسه («يقرأ قوله تعالى:») يُفصل في سطر.
   - سورة الناس في معوذات المساء كانت بنص إملائي بين قوسين: تُستبدل بآياتها.
   السطر الذي فيه «ٱ» سطر قرآني، ويرسمه التطبيق بخط المجمع.
2. المعوذات في أذكار الصباح والمساء (كل سورة ثلاث مرات) تصير ثلاث بطاقات:
   الإخلاص في الذكر نفسه، والفلق والناس ذكران جديدان بعده (عمود position
   للترتيب، فلا تتغير أرقام الأذكار الموجودة).
"""
from __future__ import annotations

import json
import re
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
DB = ROOT / "assets/db/content.sqlite"
QPC = HERE / "out/mushaf_qpc/mushaf_qpc_v1.json"

AYAH_END = re.compile(r"﴿([٠-٩]+)﴾")
BASMALA_SKEL = "بسم الله الرحمن الرحيم"
MUAWWIDHAT = (119, 142)  # الصباح والمساء
NAS_SKEL = "قل اعوذ برب الناس"


def skel(t: str) -> str:
    t = re.sub("[ً-ٰٟـۖ-ۭ]", "", t)
    t = re.sub("[أإآٱ]", "ا", t)
    return re.sub(r"\s+", " ", re.sub("[^ء-ي ]", " ", t)).strip()


def nas_plain(line: str) -> bool:
    return line.strip().startswith("(") and skel(line).startswith(NAS_SKEL)


def digits(n: int) -> str:
    return "".join(chr(0x0660 + int(d)) for d in str(n))


def from_digits(s: str) -> int:
    return int("".join(str(ord(c) - 0x0660) for c in s))


def main() -> int:
    qpc = json.loads(QPC.read_text(encoding="utf-8"))["ayat"]
    db = sqlite3.connect(DB)
    rows = db.execute("SELECT id, surah_id, number, text_uthmani FROM ayah ORDER BY id").fetchall()
    assert len(rows) == len(qpc) == 6236
    by_text: dict[str, list[tuple[int, int, int]]] = {}
    basmala = rows[0][3].strip()
    ayah_len: dict[int, int] = {}
    for gid, s, n, t in rows:
        t = t.strip()
        # Tanzil يُلصق البسملة بأول آية من كل سورة (عدا الفاتحة والتوبة).
        if n == 1 and s not in (1, 9) and t.startswith(basmala + " "):
            t = t[len(basmala) + 1:]
        ayah_len[gid] = len(t)
        by_text.setdefault(t, []).append((gid, s, n))
    index = {(s, n): gid for gid, s, n, _ in rows}

    def qpc_ayah(s: int, n: int) -> str:
        return f"{qpc[index[(s, n)] - 1]} {digits(n)}"

    cols = [r[1] for r in db.execute("PRAGMA table_info(dhikr)")]
    if "position" not in cols:
        db.execute("ALTER TABLE dhikr ADD COLUMN position REAL")
        db.execute("UPDATE dhikr SET position = id")

    changed = 0
    for did, text in db.execute("SELECT id, text FROM dhikr").fetchall():
        if not AYAH_END.search(text) and not any(map(nas_plain, text.splitlines())):
            continue
        out_lines = []
        for line in text.split("\n"):
            if skel(line) == BASMALA_SKEL:
                out_lines.append(qpc[0])
                continue
            if nas_plain(line):
                out_lines.append(" ".join(qpc_ayah(114, n) for n in range(1, 7)))
                continue
            if not AYAH_END.search(line):
                out_lines.append(line)
                continue
            parts = AYAH_END.split(line)  # [نص، رقم، نص، رقم، …، ذيل]
            ayat, prefix = [], ""
            for i in range(0, len(parts) - 1, 2):
                chunk, num = parts[i].strip(), from_digits(parts[i + 1])
                hit = None
                # المطابقة: نص الآية كاملاً في آخر المقطع.
                for (gid, s, n) in _candidates(by_text, chunk, num):
                    hit = (s, n, chunk[: len(chunk) - ayah_len[gid]].strip())
                    break
                if hit is None:
                    print(f"ذكر {did}: لم تُعرف الآية ﴿{parts[i + 1]}﴾: …{chunk[-40:]}", file=sys.stderr)
                    return 1
                s, n, before = hit
                if before:
                    if ayat:
                        print(f"ذكر {did}: كلام بين آيتين: {before}", file=sys.stderr)
                        return 1
                    prefix = before
                ayat.append(qpc_ayah(s, n))
            tail = parts[-1].strip()
            if prefix:
                out_lines.append(prefix)
            out_lines.append(" ".join(ayat))
            if tail:
                out_lines.append(tail)
        new = "\n".join(out_lines)
        if new != text:
            db.execute("UPDATE dhikr SET text = ? WHERE id = ?", (new, did))
            changed += 1

    # فصل المعوذات: ثلاث بطاقات.
    split = 0
    for did in MUAWWIDHAT:
        row = db.execute("SELECT * FROM dhikr WHERE id = ?", (did,)).fetchone()
        names = [c[0] for c in db.execute("SELECT * FROM dhikr LIMIT 0").description]
        rec = dict(zip(names, row))
        surahs = [p.strip() for p in rec["text"].split("\n\n") if p.strip()]
        if len(surahs) != 3:
            continue  # فُصلت من قبل
        db.execute("UPDATE dhikr SET text = ? WHERE id = ?", (surahs[0], did))
        next_id = db.execute("SELECT MAX(id) FROM dhikr").fetchone()[0] + 1
        for k, part in enumerate(surahs[1:], 1):
            new = dict(rec, id=next_id, text=part, position=did + k / 10)
            db.execute(f"INSERT INTO dhikr ({', '.join(names)}) VALUES ({', '.join('?' * len(names))})",
                       [new[n] for n in names])
            next_id += 1
        split += 1
    db.commit()
    print(f"آيات من مصحف المجمع في {changed} ذكراً؛ المعوذات فُصلت في {split}")
    return 0


def _candidates(by_text, chunk: str, num: int):
    """الآيات رقمها [num] ونصها في آخر [chunk] (الأطول أولاً)."""
    found = []
    for t, cands in by_text.items():
        if chunk.endswith(t):
            for c in cands:
                if c[2] == num:
                    found.append((len(t), c))
    found.sort(reverse=True)
    return [c for _, c in found]


if __name__ == "__main__":
    sys.exit(main())
