"""Play Store phone screenshots for عمّالي.

1080x1920, the size Google Play recommends for phone.
Each frame leads with one search phrase, then a large crop of a real screen.
No logo, no waves: the first three frames are what a search result can show.
"""

from pathlib import Path

import arabic_reshaper
from bidi.algorithm import get_display
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent
RAW = ROOT / "extracted_screens"
OUT = ROOT / "play_store"
FONTS = ROOT / "fonts"

W, H = 1080, 1920
BG_TOP = (17, 24, 39)
BG_BOTTOM = (11, 16, 28)
INK = (248, 250, 252)
AMBER = (251, 146, 60)
MUTED = (203, 213, 225)
FRAME = (2, 6, 16)
CONTENT_TOP = 108
CONTENT_BOT = 2290

# Order is the store order: attendance, money, speed, site, projects, export.
SLIDES = [
    {
        "file": "10_attendance_summary.png",
        "out": "01_attendance.png",
        "kicker": "حضور يومي",
        "title": ["حضور عمالك", "من أول نظرة"],
        "sub": "حاضر، غائب، وغير مسجّل",
        "focus": 0.0,
    },
    {
        "file": "09_attendance_record.png",
        "out": "02_wages.png",
        "kicker": "الأجور والسلف",
        "title": ["اليومية والسلف", "والمتبقي"],
        "sub": "كشف حساب واضح لكل عامل",
        "focus": 0.78,
    },
    {
        "file": "06_bulk_attendance.png",
        "out": "03_bulk.png",
        "kicker": "تسجيل جماعي",
        "title": ["كل العمال", "بضغطة واحدة"],
        "sub": "اختر المكان وثبّت الحضور معاً",
        "focus": 0.22,
    },
    {
        "file": "03_worker_attendance_and_worksite.png",
        "out": "04_worksite.png",
        "kicker": "مواقع العمل",
        "title": ["الموقع والسهرة", "في نفس اليوم"],
        "sub": "سجّل مكان العمل مع الوقت الإضافي",
        "focus": 0.0,
        "crop_top": 330,
    },
    {
        "file": "08_projects_and_worksites.png",
        "out": "05_projects.png",
        "kicker": "المشاريع",
        "title": ["ميزانية كل", "موقع عمل"],
        "sub": "أيام العمل والأجور والسلف",
        "focus": 0.0,
    },
    {
        "file": "07_monthly_reports.png",
        "out": "06_reports.png",
        "kicker": "التقارير",
        "title": ["تقرير PDF", "وتنبيه يومي"],
        "sub": "صدّر الشهر واحفظ نسخة احتياطية",
        "focus": 0.0,
    },
]


def shape(text: str) -> str:
    return get_display(arabic_reshaper.reshape(text))


def font(weight: str, size: int) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONTS / f"Tajawal-{weight}.ttf"), size)


def fit(lines, weight, start, max_width, minimum):
    size = start
    while size > minimum:
        face = font(weight, size)
        if all(face.getlength(shape(line)) <= max_width for line in lines):
            return face, size
        size -= 2
    return font(weight, minimum), minimum


def background() -> Image.Image:
    column = Image.new("RGB", (1, H))
    span = H - 1
    for y in range(H):
        t = y / span
        column.putpixel(
            (0, y),
            tuple(int(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM)),
        )
    canvas = column.resize((W, H), Image.Resampling.BILINEAR).convert("RGBA")
    return canvas


def draw_header(canvas: Image.Image, slide: dict) -> int:
    draw = ImageDraw.Draw(canvas)
    margin = 72
    max_text = W - margin * 2
    right = W - margin

    # Short brand rule on the reading edge. No logo, no wave.
    draw.rounded_rectangle((right - 84, 64, right, 72), radius=4, fill=AMBER)

    kicker_font = font("Bold", 32)
    title_font, title_size = fit(slide["title"], "ExtraBold", 92, max_text, 64)
    sub_font, _ = fit([slide["sub"]], "Medium", 34, max_text, 26)

    y = 88
    draw.text((right, y), shape(slide["kicker"]), font=kicker_font, fill=AMBER, anchor="rt")
    y += 64
    line_gap = int(title_size * 1.16)
    for index, line in enumerate(slide["title"]):
        draw.text(
            (right, y),
            shape(line),
            font=title_font,
            fill=AMBER if index == 1 else INK,
            anchor="rt",
        )
        y += line_gap
    y += 8
    draw.text((right, y), shape(slide["sub"]), font=sub_font, fill=MUTED, anchor="rt")
    y += sub_font.getbbox(shape(slide["sub"]))[3] + 8
    return y


def place_phone(canvas: Image.Image, slide: dict, header_bottom: int) -> None:
    side = 48
    top = max(header_bottom + 44, 520)
    bottom = H - 28
    box = (side, top, W - side, bottom)
    radius = 58
    bezel = 16

    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).rounded_rectangle(
        (box[0] - 6, box[1] + 10, box[2] + 6, box[3] + 16),
        radius=radius,
        fill=(251, 146, 60, 28),
    )
    canvas.alpha_composite(glow.filter(ImageFilter.GaussianBlur(22)))

    frame = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(frame).rounded_rectangle(
        box, radius=radius, fill=FRAME + (255,), outline=(71, 85, 105, 255), width=3
    )
    canvas.alpha_composite(frame)

    inner = (box[0] + bezel, box[1] + bezel, box[2] - bezel, box[3] - bezel)
    inner_w = inner[2] - inner[0]
    inner_h = inner[3] - inner[1]
    src = Image.open(RAW / slide["file"]).convert("RGB")
    scale = inner_w / src.width
    window = int(round(inner_h / scale))
    content_h = CONTENT_BOT - CONTENT_TOP
    if slide.get("crop_top") is not None:
        crop_top = slide["crop_top"]
    elif window >= content_h:
        crop_top = CONTENT_TOP
    else:
        room = content_h - window
        crop_top = CONTENT_TOP + int(round(room * slide["focus"]))
    crop_bot = min(src.height, crop_top + window)
    shot = src.crop((0, crop_top, src.width, crop_bot)).resize(
        (inner_w, inner_h), Image.Resampling.LANCZOS
    )

    screen_radius = radius - 8
    mask = Image.new("L", (inner_w, inner_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, inner_w - 1, inner_h - 1), radius=screen_radius, fill=255
    )
    shot_rgba = shot.convert("RGBA")
    shot_rgba.putalpha(mask)
    canvas.alpha_composite(shot_rgba, (inner[0], inner[1]))


def build(slide: dict) -> None:
    canvas = background()
    header_bottom = draw_header(canvas, slide)
    place_phone(canvas, slide, header_bottom)
    OUT.mkdir(parents=True, exist_ok=True)
    rgb = Image.new("RGB", (W, H), BG_TOP)
    rgb.paste(canvas, mask=canvas.split()[-1])
    rgb.save(OUT / slide["out"], "PNG", optimize=True)
    print(slide["out"], "header", header_bottom)


def contact_sheet() -> None:
    files = [OUT / slide["out"] for slide in SLIDES]
    thumb_w, thumb_h = 270, 480
    pad = 28
    sheet = Image.new(
        "RGB",
        (thumb_w * 3 + pad * 4, thumb_h * 2 + pad * 3),
        (255, 255, 255),
    )
    for i, path in enumerate(files):
        im = Image.open(path).resize((thumb_w, thumb_h), Image.Resampling.LANCZOS)
        col, row = i % 3, i // 3
        sheet.paste(im, (pad + col * (thumb_w + pad), pad + row * (thumb_h + pad)))
    sheet.save(OUT / "00_preview.png", "PNG", optimize=True)


if __name__ == "__main__":
    for slide in SLIDES:
        build(slide)
    contact_sheet()
