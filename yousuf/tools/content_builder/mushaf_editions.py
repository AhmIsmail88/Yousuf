"""يجهّز حزمة «المصاحف المطبوعة» للرفع على Hugging Face.

المصدر: مجلد فيه لكل طبعة manifest.json و pages/NNN.webp (صور الطبعات).
الناتج: <out>/editions/<id>/NNN.webp و <out>/editions/<id>/index.json
(حجم كل صفحة وبصمتها). لا يُضمَّن شيء من الصور في التطبيق.

الاستعمال:
  python -X utf8 tools/content_builder/mushaf_editions.py "D:/coding/Lib/New folder" D:/coding/Lib/yousuf-mushaf-pages
"""
import hashlib, io, json, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from PIL import Image

# المجلد، المعرّف، إعادة الضغط؟ (الثلاثة الخفيفة تُنسخ كما هي بلا أي فقد)
EDITIONS = [
    ("Madinah_Green_1441_Hafs_WebP", "madinah1441", False),
    ("Egypt_Amiri_Hafs_WebP", "amiri", False),
    ("Shamarli-Egypt-v4-Hafs-WebP", "shamarly", False),
    ("Tajwid_Hafs_WebP", "tajweed", True),
    ("Qatar_Hafs_WebP", "qatar", True),
    ("Kuwait_Haddad_Hafs_WebP", "kuwait", True),
    ("Oman_Hafs_Web", "oman", True),
    ("Morocco_Mohammadi_Warsh_WebP", "morocco", True),
    ("Tunisia_Muallim_Qalun_WebP", "tunisia", True),
    ("Sudan_Douri_WebP", "sudan", True),
]
# صفحات سقطت من التحويل: (المعرّف، رقم الملف) ← (ملف PDF، صفحته)
MISSING = {("oman", 604): ("pdf/mushaf-oman-hafs.pdf", 607)}


def sha(b):
    return hashlib.sha256(b).hexdigest()


def one(job):
    src, dst, want, recode, pdf_page = job
    if pdf_page:
        from pypdf import PdfReader
        im = PdfReader(src).pages[pdf_page - 1].images[0].image
    else:
        data = Path(src).read_bytes()
        if sha(data) != want:
            raise SystemExit(f"بصمة المصدر غير مطابقة: {src}")
        if not recode:
            Path(dst).write_bytes(data)
            return len(data), sha(data)
        im = Image.open(io.BytesIO(data))
    if not Path(dst).exists():
        tmp = Path(dst + ".tmp")
        im.convert("RGB").save(tmp, "WEBP", quality=85, method=6)
        tmp.replace(dst)
    out = Path(dst).read_bytes()
    return len(out), sha(out)


def main(src, out):
    src, out = Path(src), Path(out)
    summary = {}
    with ProcessPoolExecutor(14) as pool:
        for folder, eid, recode in EDITIONS:
            d = out / "editions" / eid
            d.mkdir(parents=True, exist_ok=True)
            m = json.loads((src / folder / "manifest.json").read_text("utf-8"))
            jobs = [
                (str(src / folder / p["file"]), str(d / f"{i:03d}.webp"),
                 p["sha256"], recode, None)
                for i, p in enumerate(m["pages"], 1)
            ]
            for (e, n), (pdf, pg) in MISSING.items():
                if e == eid:
                    assert n == len(jobs) + 1
                    jobs.append((str(src / pdf), str(d / f"{n:03d}.webp"), None, True, pg))
            res = list(pool.map(one, jobs, chunksize=4))
            text = json.dumps({"pages": [[b, h] for b, h in res]}, separators=(",", ":"))
            (d / "index.json").write_text(text, "utf-8", newline="\n")
            summary[eid] = dict(pages=len(res), bytes=sum(b for b, _ in res),
                                indexSha256=sha(text.encode()))
            print(eid, summary[eid], flush=True)
    (out / "summary.json").write_text(json.dumps(summary, indent=1), "utf-8")


if __name__ == "__main__":
    main(*sys.argv[1:3])
