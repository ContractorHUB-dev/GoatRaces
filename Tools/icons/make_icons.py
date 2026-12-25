#!/usr/bin/env python3
"""Builds the tvOS app icon layers and Top Shelf images into the asset catalog.

    python3 Tools/icons/make_icons.py            # with the venue logo badge
    python3 Tools/icons/make_icons.py --no-logo  # the game on its own

Needs Pillow. The goats in Tools/icons/art come from Tools/blender/render_icon_goat.py.
"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ART = os.path.join(ROOT, "Tools", "icons", "art")
CATALOG = os.path.join(ROOT, "GoatRaces", "Assets.xcassets")
BRAND = os.path.join(CATALOG, "App Icon & Top Shelf Image.brandassets")
LOGO = os.path.join(CATALOG, "BoonStreetLogo.imageset", "BoonStreetLogo.png")
FONT = "/System/Library/Fonts/Supplemental/Impact.ttf"
WITH_LOGO = "--no-logo" not in sys.argv

CREAM, ORANGE, GOLD = (245, 237, 219), (232, 97, 36), (255, 184, 71)
TOP, BOTTOM = (36, 32, 40), (12, 12, 15)
TURF, TURF_DEEP = (30, 84, 56), (13, 40, 27)
LANES = ["#E03838", "#ED8F2E", "#F2CC47", "#61B857", "#3885E0", "#9457D1", "#EB6BA8", "#94613D"]


def goat(tag, height):
    im = Image.open(os.path.join(ART, "goat_%s.png" % tag)).convert("RGBA")
    return im.resize((round(im.width * height / im.height), height), Image.LANCZOS)


def vertical(size, top, bottom):
    w, h = size
    column = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        column.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return column.resize((w, h))


def glow(size, centre, radius, color, strength):
    """A soft light behind the subject."""
    w, h = size
    mask = Image.new("L", (w // 8, h // 8), 0)
    cx, cy, r = centre[0] // 8, centre[1] // 8, radius // 8
    ImageDraw.Draw(mask).ellipse((cx - r // 2, cy - r // 2, cx + r // 2, cy + r // 2), fill=round(255 * strength))
    mask = mask.filter(ImageFilter.GaussianBlur(r * 0.42)).resize((w, h), Image.BICUBIC)
    layer = Image.new("RGBA", (w, h), color + (0,))
    layer.putalpha(mask)
    return layer


def backdrop(size, horizon, glow_at, glow_radius):
    """Night sky, a glow, and the turf with its rail and the eight lane colours."""
    w, h = size
    im = vertical(size, TOP, BOTTOM).convert("RGBA")
    im.alpha_composite(glow(size, glow_at, glow_radius, ORANGE, 0.62))
    y0 = round(h * horizon)
    im.paste(vertical((w, h - y0), TURF, TURF_DEEP), (0, y0))
    d = ImageDraw.Draw(im)
    rail = max(2, round(h * 0.010))
    d.rectangle((0, y0 - rail, w, y0), fill=CREAM)
    band = max(3, round(h * 0.022))
    for i, color in enumerate(LANES):
        d.rectangle((round(w * i / 8), h - band, round(w * (i + 1) / 8), h), fill=color)
    return im.convert("RGB")


def shadow(size, centre, rx, ry, strength=0.55):
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).ellipse((centre[0] - rx, centre[1] - ry, centre[0] + rx, centre[1] + ry), fill=round(255 * strength))
    layer.putalpha(mask.filter(ImageFilter.GaussianBlur(ry * 0.6)))
    return layer


def wordmark(height, stacked):
    """GOAT RACES in the brand face, cream over an orange rule, on a clear background."""
    font = ImageFont.truetype(FONT, height)
    lines = ["GOAT", "RACES"] if stacked else ["GOAT RACES"]
    boxes = [font.getbbox(t) for t in lines]
    width = max(b[2] - b[0] for b in boxes)
    line_h = max(b[3] - b[1] for b in boxes)
    gap, rule = round(height * 0.14), max(4, round(height * 0.085))
    pad = round(height * 0.12)
    total = line_h * len(lines) + gap * (len(lines) - 1) + gap + rule
    im = Image.new("RGBA", (width + pad * 2, total + pad * 2), (0, 0, 0, 0))
    soft = Image.new("RGBA", im.size, (0, 0, 0, 0))
    for canvas, fill, offset in ((soft, (0, 0, 0, 170), round(height * 0.035)), (im, CREAM + (255,), 0)):
        d = ImageDraw.Draw(canvas)
        y = pad
        for text, box in zip(lines, boxes):
            d.text((pad - box[0], y - box[1] + offset), text, font=font, fill=fill)
            y += line_h + gap
        if canvas is im:
            d.rectangle((pad, y, pad + width, y + rule), fill=ORANGE + (255,))
    out = soft.filter(ImageFilter.GaussianBlur(height * 0.04))
    out.alpha_composite(im)
    return out


def badge(side):
    """The venue's logo as a small plate."""
    logo = Image.open(LOGO).convert("RGBA").resize((side, side), Image.LANCZOS)
    plate = Image.new("RGBA", (side, side), (255, 255, 255, 255))
    plate.alpha_composite(logo)
    return plate


def save(im, folder, name, sizes):
    """Writes one image per size and lists them in the image set's Contents.json."""
    os.makedirs(folder, exist_ok=True)
    for old in os.listdir(folder):
        if old.lower().endswith((".png", ".jpg")):
            os.remove(os.path.join(folder, old))
    images = []
    for scale, size in sizes:
        filename = name + ("" if scale is None else "@" + scale) + ".png"
        im.resize(size, Image.LANCZOS).save(os.path.join(folder, filename), optimize=True)
        entry = {"filename": filename, "idiom": "tv"}
        if scale:
            entry["scale"] = scale
        images.append(entry)
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")


def app_icon():
    """Three layers at 2560x1536, kept inside the middle of the canvas so the focus effect never clips them."""
    W, H = 2560, 1536
    back = backdrop((W, H), 0.74, (1850, 800), 760)

    middle = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    g = goat("orange", 960)
    gx, gy = 1420, 350
    middle.alpha_composite(shadow((W, H), (gx + g.width // 2 - 20, gy + g.height - 10), 400, 46))
    middle.alpha_composite(g, (gx, gy))

    front = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    mark = wordmark(370, stacked=True)
    front.alpha_composite(mark, (210, 245))
    if WITH_LOGO:
        front.alpha_composite(badge(240), (254, 1180))

    layers = {"Front": front, "Middle": middle, "Back": back.convert("RGBA")}
    for stack, sizes in (("App Icon.imagestack", [("1x", (400, 240)), ("2x", (800, 480))]),
                         ("App Icon - App Store.imagestack", [(None, (1280, 768))])):
        for name, im in layers.items():
            out = im.convert("RGB") if name == "Back" else im
            save(out, os.path.join(BRAND, stack, name + ".imagestacklayer", "Content.imageset"), name.lower(), sizes)
    flat = back.convert("RGBA")
    flat.alpha_composite(middle)
    flat.alpha_composite(front)
    return flat.convert("RGB")


def top_shelf(width, folder, name):
    """One opaque banner at twice size: the title on the left, the field on the right."""
    W, H = width * 2, 1440
    im = backdrop((W, H), 0.72, (round(W * 0.64), 760), 900).convert("RGBA")
    # far to near: (blanket, centre across, height, where the hooves land, how far off the ground)
    field = [("tomato", 0.43, 640, 1150, 34), ("mustard", 0.57, 720, 1222, 0), ("cobalt", 0.715, 800, 1294, 44), ("orange", 0.865, 880, 1366, 0)]
    for tag, x, height, ground, lift in field:
        g = goat(tag, height)
        gx = round(W * x) - g.width // 2
        im.alpha_composite(shadow((W, H), (gx + g.width // 2 - 16, ground - 8), round(height * 0.40), round(height * 0.045)))
        im.alpha_composite(g, (gx, ground - lift - g.height))
    mark = wordmark(370, stacked=True)
    im.alpha_composite(mark, (200, 170))
    if WITH_LOGO:
        im.alpha_composite(badge(230), (244, 1120))
    im = im.convert("RGB")
    save(im, os.path.join(BRAND, folder), name, [("1x", (width, 720)), ("2x", (W, H))])
    return im


if __name__ == "__main__":
    preview = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else None
    made = {"icon": app_icon(), "shelf": top_shelf(1920, "Top Shelf Image.imageset", "top-shelf"),
            "shelf_wide": top_shelf(2320, "Top Shelf Image Wide.imageset", "top-shelf-wide")}
    if preview:
        os.makedirs(preview, exist_ok=True)
        for name, im in made.items():
            im.resize((im.width // 2, im.height // 2), Image.LANCZOS).save(os.path.join(preview, name + ".jpg"), quality=90)
        made["icon"].resize((400, 240), Image.LANCZOS).save(os.path.join(preview, "icon_small.png"))
    print("wrote the app icon layers and Top Shelf images" + ("" if WITH_LOGO else " (no venue logo)"))
