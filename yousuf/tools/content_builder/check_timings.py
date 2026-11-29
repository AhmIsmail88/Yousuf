#!/usr/bin/env python3
"""فحص عيّنة عشوائية من توقيتات الآيات على الملفات الصوتية نفسها.

    python tools/content_builder/check_timings.py [--samples 60] [--seed 1]

الفكرة: قبل بداية كل آية وقفة، فمتوسط مستوى الصوت في آخر ٣٠٠ م.ث قبل
بداية الآية في التوقيت يجب أن يكون أخفض بوضوح (١٢ ديسيبل فأكثر) من وسط
الآية السابقة. «--shift» تزيح الحدود عمداً للتحكّم السلبي: النسبة يجب أن
تنهار، وإلا فالفحص لا يميّز.

الناتج: نسبة الحدود السليمة لكل قارئ — نسبة منخفضة تعني توقيتاً منزاحاً.
"""

from __future__ import annotations

import argparse
import json
import random
import subprocess
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
SRC = Path("D:/coding/Lib/Quran/Audio")
RATE = 8000


def decode(path: Path, start: float, length: float) -> np.ndarray:
    out = subprocess.run(
        ["ffmpeg", "-v", "quiet", "-ss", f"{max(0.0, start):.3f}", "-t", f"{length:.3f}",
         "-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "s16le", "-"],
        capture_output=True, check=True,
    ).stdout
    return np.frombuffer(out, dtype=np.int16).astype(np.float32)


def db_frames(x: np.ndarray, frame: int = RATE // 50) -> np.ndarray:
    n = len(x) // frame
    if n == 0:
        return np.array([-90.0])
    f = x[: n * frame].reshape(n, frame)
    rms = np.sqrt((f ** 2).mean(axis=1)) + 1e-9
    return 20 * np.log10(rms / 32768)


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--samples", type=int, default=60)
    parser.add_argument("--seed", type=int, default=1)
    # تحكّم سلبي: إزاحة الحدود عمداً (ثوانٍ) — يجب أن تهبط النسبة بوضوح.
    parser.add_argument("--shift", type=float, default=0.0)
    args = parser.parse_args()
    rng = random.Random(args.seed)

    data = json.loads((ROOT / "assets/audio/recitation_timings.json").read_text(encoding="utf-8"))
    results: dict[str, list[bool]] = {}
    for slug, surahs in data["timings"].items():
        good = []
        for _ in range(args.samples // len(data["timings"]) + 2):
            surah = rng.randint(1, 114)
            deltas = surahs[surah - 1]
            points = list(np.cumsum(deltas))
            if len(points) < 3:
                continue
            ayah = rng.randint(2, len(points) - 1)  # حدّ بين الآية ayah-1 وayah
            boundary = points[ayah - 1] / 1000 + args.shift
            prev_start = points[ayah - 2] / 1000
            path = SRC / slug / f"{surah:03d}.mp3"
            # الوقفة تسبق بداية الآية مباشرة: متوسط آخر ٣٠٠ م.ث قبل الحدّ.
            before = db_frames(decode(path, boundary - 0.35, 0.3))
            middle_at = (prev_start + boundary) / 2
            middle = db_frames(decode(path, middle_at - 1.0, 2.0))
            pause = float(np.mean(before))
            speech = float(np.median(middle))
            good.append(speech - pause >= 12)
        results[slug] = good
        ok = sum(good)
        print(f"{'✓' if ok >= 0.8 * len(good) else '⚠'} {slug}: {ok}/{len(good)} حدود فيها وقفة")
    total = sum(len(v) for v in results.values())
    passed = sum(sum(v) for v in results.values())
    print(f"المجموع: {passed}/{total} ({100 * passed / max(1, total):.0f}٪)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
