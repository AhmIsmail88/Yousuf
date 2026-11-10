#!/usr/bin/env python3
"""يستخرج أصول الهوية من لوحات التصميم في assets/ ويولّد أيقونات التطبيق.

المدخلات (لوحات تصميم، وليست أصول إنتاج):
  - assets/أيقونة التطبيق.png   → مربع فيروزي عميق بكلمة «يوسف» بيضاء
  - assets/الهوية والشعار.png    → نسخ الشعار

المخرجات (أصول إنتاج داخل assets/brand/):
  - icon_master_1024.png  : أيقونة كاملة (خلفية فيروزية + الشعار) — iOS/Android
  - icon_foreground.png   : الشعار الأبيض على شفاف — Adaptive foreground
  - icon_monochrome.png   : نسخة أحادية (أبيض على شفاف) — Themed icons
  - logo_white.png        : الشعار الأبيض مقصوصاً — للاستخدام داخل الواجهة

الاستخدام (من مجلد yousuf/):
    python ../tools/brand/extract_icons.py   (أو المسار المطلق)
"""

import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSETS = os.path.join(ROOT, "assets")
BRAND_OUT = os.path.join(ROOT, "yousuf", "assets", "brand")

DEEP_TEAL = (47, 111, 122)  # #2F6F7A
WHITE = (255, 255, 255)


def is_teal(pixel, tolerance=26):
    r, g, b = pixel[0], pixel[1], pixel[2]
    return (
        abs(r - DEEP_TEAL[0]) <= tolerance
        and abs(g - DEEP_TEAL[1]) <= tolerance
        and abs(b - DEEP_TEAL[2]) <= tolerance
    )


def find_largest_teal_box(image):
    """يبحث عن أكبر مربع فيروزي متصل (عمودياً ثم أفقياً)."""
    width, height = image.size
    pixels = image.load()

    # أعمدة تحتوي فيروزياً (بعينة كل 4 بكسل للسرعة)
    columns = []
    for x in range(0, width, 4):
        count = 0
        for y in range(0, height, 4):
            if is_teal(pixels[x, y]):
                count += 1
        columns.append((x, count))

    # أكبر تجمّع أعمدة متصل
    best_run = None
    run_start = None
    for index, (x, count) in enumerate(columns + [(width, 0)]):
        if count > 2:
            if run_start is None:
                run_start = x
        else:
            if run_start is not None and x - run_start > 40:
                if best_run is None or (x - run_start) > (best_run[1] - best_run[0]):
                    best_run = (run_start, x)
            run_start = None
    if best_run is None:
        raise SystemExit("لم يُعثر على مربع فيروزي في اللوحة")

    x0, x1 = best_run
    # الصفوف داخل هذا النطاق
    rows = []
    for y in range(0, height, 4):
        count = 0
        for x in range(x0, x1, 4):
            if is_teal(pixels[x, y]):
                count += 1
        rows.append((y, count))
    ys = [y for y, count in rows if count > 2]
    if not ys:
        raise SystemExit("لم يُعثر على صفوف فيروزية")
    return x0, min(ys), x1, max(ys)


def white_mask(image, suppress_corners: bool = False):
    """قناع الأبيض شبه الصرف (≥248) مع تدرّج للحواف."""
    image = image.convert("RGB")
    width, height = image.size
    mask = Image.new("L", (width, height), 0)
    mask_pixels = mask.load()
    pixels = image.load()
    for y in range(height):
        for x in range(width):
            r, g, b = pixels[x, y]
            brightness = min(r, g, b)
            if brightness >= 248:
                mask_pixels[x, y] = 255
            elif brightness > 225:
                mask_pixels[x, y] = int((brightness - 225) * 255 / 23)

    if suppress_corners:
        radius = int(width * 0.20)
        draw = ImageDraw.Draw(mask)
        for cx, cy in ((0, 0), (width, 0), (0, height), (width, height)):
            draw.ellipse(
                [cx - radius, cy - radius, cx + radius, cy + radius], fill=0
            )
    return mask


def square_pad(image, size):
    """يوسّط الصورة داخل مربع شفاف بحجم size."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    image = image.copy()
    image.thumbnail((size, size), Image.LANCZOS)
    offset = ((size - image.width) // 2, (size - image.height) // 2)
    canvas.paste(image, offset, image)
    return canvas


def main() -> int:
    os.makedirs(BRAND_OUT, exist_ok=True)

    # المصدر المفضّل: الأصل الجاهز 1024 (أو اللوحة كبديل)
    dedicated = os.path.join(ASSETS, "Yousuf-icon-1024.png")
    if os.path.exists(dedicated):
        master_source = Image.open(dedicated).convert("RGB")
        print("المصدر: assets/Yousuf-icon-1024.png", master_source.size)
        # الأيقونة كاملة الخلفية (بلا زوايا مدوّرة) → القناع يلتقط الشعار وحده
        mask = white_mask(master_source)
        glyph = Image.new("RGBA", master_source.size, WHITE + (0,))
        glyph.putalpha(mask)
        bbox = glyph.getbbox()
        if bbox is None:
            print("فشل استخراج الشعار من الأصل الجاهز")
            return 1
        glyph = glyph.crop(bbox)
        print("الشعار المستخرج:", glyph.size)
        # الشعار أكبر داخل الأيقونة: 86% من العرض بدل الأصل الأصغر
        master = Image.new("RGBA", (1024, 1024), DEEP_TEAL + (255,))
        bigger = glyph.copy()
        bigger.thumbnail((int(1024 * 0.86), int(1024 * 0.46)), Image.LANCZOS)
        master.paste(
            bigger,
            ((1024 - bigger.width) // 2, (1024 - bigger.height) // 2),
            bigger,
        )
        master.save(os.path.join(BRAND_OUT, "icon_master_1024.png"))
    else:
        sheet_path = os.path.join(ASSETS, "أيقونة التطبيق.png")
        if not os.path.exists(sheet_path):
            print("لا يوجد أصل أيقونة في assets/")
            return 1

        sheet = Image.open(sheet_path).convert("RGB")
        print("لوحة الأيقونة:", sheet.size)
        x0, y0, x1, y1 = find_largest_teal_box(sheet)
        print(f"مربع الأيقونة: ({x0},{y0}) → ({x1},{y1})")

        side = x1 - x0
        icon = sheet.crop((x0, y0, x0 + side, y0 + side))
        print("أيقونة مقصوصة:", icon.size)

        mask = white_mask(icon, suppress_corners=True)
        glyph = Image.new("RGBA", icon.size, WHITE + (0,))
        glyph.putalpha(mask)
        bbox = glyph.getbbox()
        if bbox is None:
            print("فشل استخراج الشعار — لم يُعثر على أبيض كافٍ")
            return 1
        glyph = glyph.crop(bbox)
        print("الشعار المستخرج:", glyph.size)

        master = Image.new("RGBA", (1024, 1024), DEEP_TEAL + (255,))
        scaled = glyph.copy()
        scaled.thumbnail((int(1024 * 0.70), int(1024 * 0.42)), Image.LANCZOS)
        master.paste(
            scaled,
            ((1024 - scaled.width) // 2, (1024 - scaled.height) // 2),
            scaled,
        )
        master.save(os.path.join(BRAND_OUT, "icon_master_1024.png"))

    # Adaptive foreground / Themed داخل المنطقة الآمنة (الشعار أكبر)
    foreground = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    safe = glyph.copy()
    safe.thumbnail((int(1024 * 0.88), int(1024 * 0.44)), Image.LANCZOS)
    foreground.paste(
        safe,
        ((1024 - safe.width) // 2, (1024 - safe.height) // 2),
        safe,
    )
    foreground.save(os.path.join(BRAND_OUT, "icon_foreground.png"))
    foreground.save(os.path.join(BRAND_OUT, "icon_monochrome.png"))

    # 3) شعار للاستخدام داخل الواجهة (أبيض على شفاف، بارتفاع محدود)
    logo = glyph.copy()
    logo.thumbnail((720, 360), Image.LANCZOS)
    logo.save(os.path.join(BRAND_OUT, "logo_white.png"))

    # 4) شعار فيروزي للخلفيات الفاتحة (نفس القناع بلون الهوية)
    teal_glyph = Image.new("RGBA", glyph.size, DEEP_TEAL + (0,))
    teal_glyph.putalpha(glyph.getchannel("A"))
    teal_logo = teal_glyph.copy()
    teal_logo.thumbnail((720, 360), Image.LANCZOS)
    teal_logo.save(os.path.join(BRAND_OUT, "logo_teal.png"))

    for name in (
        "icon_master_1024.png",
        "icon_foreground.png",
        "icon_monochrome.png",
        "logo_white.png",
        "logo_teal.png",
    ):
        path = os.path.join(BRAND_OUT, name)
        print(f"  ✓ {name} ({os.path.getsize(path):,} بايت)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
