#!/usr/bin/env python3
"""يستخرج نصوص الواجهة الإنجليزية من نداءات `context.tr('عربي', 'English')`.

    python tools/l10n/extract.py

الناتج `tools/l10n/keys.json`: كل نص إنجليزي (مفتاح الترجمة) مرة واحدة، والقوالب
ذات المتغيرات تُكتب بعلامات مرقّمة `{0}` `{1}` بترتيب ظهورها.

ملفات الترجمة `assets/l10n/ui_<lang>.json` (مفتاح إنجليزي ← ترجمة) هي المصدر
وتُحرَّر يدوياً؛ الأداة تطبع ما ينقص كل لغة وما قدُم وما اختلفت علاماته — بعد
إضافة نص جديد في الكود شغّلها وأضف ترجمته للغات الثلاث. ترجمة واجهة فقط:
القرآن والأذكار والأحاديث لا تُترجم هنا.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LANGS = ("tr", "ur", "de", "fr")

# زوج (عربي، إنجليزي) متجاور في الكود: موضعي ('أم القرى', 'Umm al-Qura')
# أو مسمّى (titleAr: 'تاسوعاء', titleEn: 'Tasua') — يمر بـ UiStrings.localize.
PAIR = re.compile(
    r"(?:\w+Ar:\s*)?'([^'\n]*[ء-ي][^'\n]*)'\s*,\s*(?:\w+En:\s*)?"
    r"'([^'\n]*[A-Za-z][^'\n]*)'"
)


def _string(src: str, i: int) -> tuple[str, int] | None:
    """يقرأ سلسلة Dart (مفردة/مزدوجة، متجاورة) تبدأ عند i؛ يعيد (المحتوى الخام، النهاية)."""
    parts = []
    while True:
        while i < len(src) and src[i] in " \t\r\n":
            i += 1
        if i >= len(src) or src[i] not in "'\"":
            break
        q = src[i]
        if src.startswith(q * 3, i):
            return None  # سلاسل ثلاثية: نادرة، تُترك
        j = i + 1
        buf = []
        depth = 0
        while j < len(src):
            c = src[j]
            if c == "\\":
                buf.append(src[j:j + 2]); j += 2; continue
            if c == "$" and src.startswith("${", j):
                depth += 1; buf.append("${"); j += 2; continue
            if depth and c == "}":
                depth -= 1; buf.append(c); j += 1; continue
            if c == q and not depth:
                break
            buf.append(c); j += 1
        parts.append("".join(buf))
        i = j + 1
    if not parts:
        return None
    return "".join(parts), i


def template(raw: str) -> str:
    """'${a} pages' ← '{0} pages' ؛ يفك الهروب البسيط."""
    n = 0
    out = []
    i = 0
    while i < len(raw):
        if raw.startswith("${", i):
            depth, j = 1, i + 2
            while j < len(raw) and depth:
                depth += {"{": 1, "}": -1}.get(raw[j], 0); j += 1
            out.append("{%d}" % n); n += 1; i = j; continue
        m = re.match(r"\$[A-Za-z_]\w*", raw[i:])
        if m:
            out.append("{%d}" % n); n += 1; i += m.end(); continue
        if raw[i] == "\\" and i + 1 < len(raw):
            out.append({"n": "\n", "t": "\t"}.get(raw[i + 1], raw[i + 1])); i += 2; continue
        out.append(raw[i]); i += 1
    return "".join(out)


def extract() -> list[str]:
    keys: dict[str, None] = {}
    for path in sorted((ROOT / "lib").rglob("*.dart")):
        if "generated" in path.parts:
            continue
        src = path.read_text(encoding="utf-8")
        for m in re.finditer(r"\btr\(", src):
            first = _string(src, m.end())
            if not first:
                continue
            i = first[1]
            while i < len(src) and src[i] in " \t\r\n":
                i += 1
            if i >= len(src) or src[i] != ",":
                continue
            second = _string(src, i + 1)
            if second:
                keys[template(second[0])] = None
        # أزواج (عربي، إنجليزي) في الجداول والتعدادات تُمرَّر إلى tr بمتغيرات:
        # ('full', 'أذان كامل', 'Full adhan')، CalculationMethod(… 'أم القرى', 'Umm al-Qura').
        for m in re.finditer(PAIR, src):
            en = m.group(2)
            # أجزاء نص مقسوم على أسطر أو قصير جداً (رموز لغات) ليست مفاتيح.
            tail = src[m.end():m.end() + 40].lstrip()
            if (re.search(r"[؀-ۿ]", en) or "$" in en or en.endswith(("\\", " "))
                    or len(en) < 3 or tail.startswith("'")):
                continue
            keys[template(en)] = None
    return list(keys)


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    keys = extract()
    (ROOT / "tools" / "l10n" / "keys.json").write_text(
        json.dumps(keys, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(keys)} نصاً ({sum('{0}' in k for k in keys)} قالباً)")
    for lang in LANGS:
        path = ROOT / "assets" / "l10n" / f"ui_{lang}.json"
        have = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
        missing = [k for k in keys if k not in have]
        stale = [k for k in have if k not in keys]
        bad = [k for k, v in have.items()
               if sorted(re.findall(r"\{\d+\}", k)) != sorted(re.findall(r"\{\d+\}", v))]
        print(f"{lang}: {len(have) - len(stale)}/{len(keys)} · ناقص {len(missing)}"
              f" · قديم {len(stale)} · علامات خاطئة {len(bad)}")
        for k in bad:
            print(f"  ✗ {k!r}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
