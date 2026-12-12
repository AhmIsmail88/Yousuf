"""يبني assets/mushaf_editions/catalog.json وصور المعاينة المصغّرة للمصاحف المطبوعة.

صفحات بدايات السور:
 - طبعات مصحف المدينة القياسي (٦٠٤): من قاعدة المحتوى (راجعتُها على الصور).
 - الشمرلي والكويت والمغرب: من فهرس ملف PDF الأصلي.
 - الأميرية: من عناوين السور المرقّمة في الصور نفسها.
"""
import json, re, sqlite3, sys
from pathlib import Path
from PIL import Image
from pypdf import PdfReader

ROOT = Path(__file__).resolve().parents[2]
AMIRI = {1:1,2:2,3:61,4:96,5:133,6:161,7:191,8:225,9:238,10:264,11:282,12:301,13:319,14:328,15:336,16:344,17:363,18:379,19:395,20:405,21:419,22:431,23:444,24:455,25:469,26:478,27:493,28:505,29:519,30:529,31:538,32:543,33:547,34:561,35:570,36:578,37:586,38:596,39:604,40:616,41:628,42:637,43:646,44:655,45:659,46:664,47:671,48:677,49:683,50:687,51:691,52:695,53:699,54:703,55:707,56:712,57:717,58:723,59:728,60:733,61:737,62:739,63:741,64:744,65:747,66:750,67:753,68:756,69:760,70:763,71:766,72:769,73:772,74:774,75:777,76:780,77:783,78:785,79:788,80:790,81:792,82:794,83:795,84:798,85:799,86:801,87:802,88:803,89:805,90:807,91:808,92:809,93:810,94:811,95:812,96:813,97:814,98:815,99:816,100:817,101:818,102:819,103:819,104:820,105:821,106:821,107:822,108:823,109:823,110:824,111:824,112:825,113:825,114:826}
HAFS = ("حفص عن عاصم", "Hafs ‘an ‘Asim")
META = [  # المعرّف، الاسم، الرواية، المطبوع = الملف + كذا
    ("madinah1441", "مصحف المدينة ١٤٤١هـ", "Madinah mushaf 1441 AH", HAFS, 0),
    ("shamarly", "مصحف الشمرلي — مصر", "Shamarly mushaf — Egypt", HAFS, 1),
    ("amiri", "المصحف الأميري — مصر", "Amiri mushaf — Egypt", HAFS, 1),
    ("tajweed", "مصحف التجويد الملوّن", "Colour-coded tajweed mushaf", HAFS, 0),
    ("qatar", "مصحف قطر", "Qatar mushaf", HAFS, 0),
    ("kuwait", "مصحف الكويت", "Kuwait mushaf", HAFS, 1),
    ("oman", "مصحف عُمان", "Oman mushaf", HAFS, 0),
    ("morocco", "المصحف المحمدي — المغرب", "Mohammadi mushaf — Morocco", ("ورش عن نافع", "Warsh ‘an Nafi‘"), 1),
    ("tunisia", "مصحف تونس", "Tunisia mushaf", ("قالون عن نافع", "Qalun ‘an Nafi‘"), 1),
    ("sudan", "مصحف السودان", "Sudan mushaf", ("الدوري عن أبي عمرو", "Al-Duri ‘an Abi ‘Amr"), 0),
]


def outline(pdf, shift):
    r, out = PdfReader(str(pdf)), []

    def walk(items):
        for x in items:
            if isinstance(x, list):
                walk(x)
            elif re.search(r"س[وة]و?رة|صورة|سوة", x.title):
                out.append(r.get_destination_page_number(x) + 1 - shift)

    walk(r.outline)
    return out[:114]


def main(src, pack):
    src, pack = Path(src), Path(pack)
    summary = json.loads((pack / "summary.json").read_text("utf-8"))
    db = sqlite3.connect(f"file:{(ROOT / 'assets/db/content.sqlite').as_posix()}?mode=ro", uri=True)
    std = [p for (p,) in db.execute("select start_page from surah order by id")]
    maps = {
        "amiri": [AMIRI[s] for s in range(1, 115)],
        "shamarly": outline(src / "pdf/shamarly-v4.pdf", 1),
        "kuwait": outline(src / "pdf/mushaf-koweit-hafs.pdf", 3),
        "morocco": outline(src / "pdf/mushaf-mohammadi-warsh.pdf", 6),
        "tunisia": [max(1, p - 1) for p in std],
    }
    out = ROOT / "assets/mushaf_editions"
    out.mkdir(exist_ok=True)
    cat = []
    for eid, ar, en, (rar, ren), off in META:
        m, s = maps.get(eid, std), summary[eid]
        assert len(m) == 114 and m == sorted(m) and m[0] == 1 and m[-1] == s["pages"], (eid, m)
        im = Image.open(pack / f"editions/{eid}/{m[17] + 1:03d}.webp").convert("RGB")
        r, g, b = im.crop((0, 0, im.width, 12)).resize((1, 1), Image.BOX).getpixel((0, 0))
        im.resize((240, round(240 * im.height / im.width)), Image.LANCZOS).save(out / f"{eid}.webp", quality=70, method=6)
        cat.append(dict(id=eid, name=ar, nameEn=en, riwaya=rar, riwayaEn=ren,
                        printedOffset=off, paper=r << 16 | g << 8 | b, surahs=m, **s))
    (out / "catalog.json").write_text(json.dumps(cat, ensure_ascii=False, separators=(",", ":")), "utf-8", newline="\n")


if __name__ == "__main__":
    main(*sys.argv[1:3])
