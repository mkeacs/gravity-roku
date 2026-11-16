"""
Gera as imagens placeholder do app Gravity (ícones, splash, gradientes e ícones de UI).

Uso:  python tools/generate_images.py
Requer Pillow (pip install pillow). Pode substituir os PNGs por artes definitivas
mantendo os mesmos nomes e tamanhos.
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "images")
RED = (229, 9, 20, 255)
BG = (11, 11, 11, 255)
FONT_CANDIDATES = [
    "C:/Windows/Fonts/arialbd.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/Library/Fonts/Arial Bold.ttf",
]


def font(size):
    for path in FONT_CANDIDATES:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def wordmark(img, text, max_width_ratio, color=RED):
    """Desenha o texto centralizado ocupando ~max_width_ratio da largura."""
    w, h = img.size
    draw = ImageDraw.Draw(img)
    size = 10
    while True:
        f = font(size + 4)
        box = draw.textbbox((0, 0), text, font=f)
        if box[2] - box[0] > w * max_width_ratio or box[3] - box[1] > h * 0.6:
            break
        size += 4
    f = font(size)
    box = draw.textbbox((0, 0), text, font=f)
    tw, th = box[2] - box[0], box[3] - box[1]
    draw.text(((w - tw) / 2 - box[0], (h - th) / 2 - box[1]), text, font=f, fill=color)


def save(img, name):
    path = os.path.join(OUT, name)
    img.save(path, optimize=True)
    print("ok", name, img.size)


def radial(size, center, radius, inner, outer, power=1.0):
    """Gradiente radial de inner (centro) para outer (borda do raio)."""
    w, h = size
    img = Image.new("RGBA", size)
    px = img.load()
    cx, cy = center
    for y in range(h):
        for x in range(w):
            t = min(1.0, math.hypot(x - cx, y - cy) / radius) ** power
            px[x, y] = tuple(int(inner[i] + (outer[i] - inner[i]) * t) for i in range(4))
    return img


def emblem(d):
    """Planeta vermelho com anel em órbita e o símbolo de play. d = lado em pixels."""
    S = 4  # supersampling
    D = d * S
    c = D / 2
    r = D * 0.30
    tilt = -18

    # Planeta: esfera com luz no canto superior esquerdo
    sphere = radial((D, D), (c - r * 0.45, c - r * 0.5), r * 1.9,
                    (255, 92, 82, 255), (120, 0, 8, 255), power=0.9)
    mask = Image.new("L", (D, D), 0)
    ImageDraw.Draw(mask).ellipse([c - r, c - r, c + r, c + r], fill=255)
    planet = Image.new("RGBA", (D, D))
    planet.paste(sphere, (0, 0), mask)

    # Play branco no centro do planeta
    pd = ImageDraw.Draw(planet)
    t = r * 0.42
    pd.polygon([(c - t * 0.62, c - t), (c - t * 0.62, c + t), (c + t * 0.95, c)], fill=(255, 255, 255, 255))

    # Anel (elipse inclinada); a metade de baixo passa na frente do planeta
    ring = Image.new("RGBA", (D, D))
    rd = ImageDraw.Draw(ring)
    rx, ry = D * 0.47, D * 0.13
    rd.ellipse([c - rx, c - ry, c + rx, c + ry], outline=(255, 255, 255, 235), width=int(D * 0.022))
    # Lua no anel
    mx, my = c + rx * math.cos(math.radians(30)), c + ry * math.sin(math.radians(30))
    mr = D * 0.035
    rd.ellipse([mx - mr, my - mr, mx + mr, my + mr], fill=(255, 255, 255, 255))
    front_mask = Image.new("L", (D, D), 0)
    ImageDraw.Draw(front_mask).rectangle([0, c, D, D], fill=255)
    ring = ring.rotate(tilt, resample=Image.BICUBIC, center=(c, c))
    front_mask = front_mask.rotate(tilt, resample=Image.BICUBIC, center=(c, c))
    back = ring.copy()
    back.putalpha(Image.eval(ring.getchannel("A"), lambda a: int(a * 0.55)))
    front = Image.new("RGBA", (D, D))
    front.paste(ring, (0, 0), front_mask)

    # Brilho suave atrás de tudo
    glow = radial((D, D), (c, c), D * 0.5, (229, 9, 20, 90), (229, 9, 20, 0), power=1.4)

    out = glow
    out = Image.alpha_composite(out, back)
    out = Image.alpha_composite(out, planet)
    out = Image.alpha_composite(out, front)
    return out.resize((d, d), Image.LANCZOS)


def text_fit(img, text, box_w, box_h, top, color):
    draw = ImageDraw.Draw(img)
    size = 8
    while True:
        b = draw.textbbox((0, 0), text, font=font(size + 2))
        if b[2] - b[0] > box_w or b[3] - b[1] > box_h:
            break
        size += 2
    f = font(size)
    b = draw.textbbox((0, 0), text, font=f)
    w = img.size[0]
    draw.text(((w - (b[2] - b[0])) / 2 - b[0], top - b[1]), text, font=f, fill=color)


def background(w, h):
    return radial((w, h), (w / 2, h * 0.42), max(w, h) * 0.75,
                  (52, 8, 12, 255), (8, 8, 8, 255), power=0.8)


def channel_icon(w, h, name):
    """Ícone da tela inicial da Roku: emblema + nome."""
    img = background(w, h)
    side = int(h * 0.66)
    img.alpha_composite(emblem(side), (int((w - side) / 2), int(h * 0.04)))
    text_fit(img, "GRAVITY", w * 0.62, h * 0.17, h * 0.73, (255, 255, 255, 255))
    save(img.convert("RGB"), name)


def splash(w, h, name):
    img = background(w, h)
    side = int(h * 0.42)
    img.alpha_composite(emblem(side), (int((w - side) / 2), int(h * 0.20)))
    text_fit(img, "GRAVITY", w * 0.30, h * 0.09, h * 0.66, (255, 255, 255, 255))
    save(img.convert("RGB"), name)


def gradient(w, h, direction, max_alpha, name, power=1.6):
    """direction: 'left' (opaco à esquerda), 'bottom' (opaco embaixo), 'top' (opaco em cima)."""
    img = Image.new("RGBA", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            if direction == "left":
                t = 1.0 - x / (w - 1)
            elif direction == "bottom":
                t = y / (h - 1)
            else:
                t = 1.0 - y / (h - 1)
            a = int(max_alpha * (t ** power))
            px[x, y] = (11, 11, 11, a)
    save(img, name)


def supersampled(size, painter, name, scale=4):
    big = Image.new("RGBA", (size[0] * scale, size[1] * scale), (0, 0, 0, 0))
    painter(ImageDraw.Draw(big), big.size)
    img = big.resize(size, Image.LANCZOS)
    save(img, name)


def star(draw, size):
    w, h = size
    cx, cy, r_out, r_in = w / 2, h / 2 + h * 0.03, w * 0.48, w * 0.2
    pts = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5
        r = r_out if i % 2 == 0 else r_in
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    draw.polygon(pts, fill=(245, 197, 24, 255))


def play(draw, size):
    w, h = size
    draw.polygon([(w * 0.2, h * 0.1), (w * 0.2, h * 0.9), (w * 0.9, h * 0.5)], fill=(255, 255, 255, 255))


def info(draw, size):
    w, h = size
    s = w * 0.08
    draw.ellipse([s, s, w - s, h - s], outline=(255, 255, 255, 255), width=int(w * 0.09))
    draw.rectangle([w * 0.45, h * 0.42, w * 0.55, h * 0.76], fill=(255, 255, 255, 255))
    draw.ellipse([w * 0.44, h * 0.22, w * 0.56, h * 0.34], fill=(255, 255, 255, 255))


def dot(draw, size):
    w, h = size
    draw.ellipse([0, 0, w - 1, h - 1], fill=(255, 255, 255, 255))


def spinner(draw, size):
    w, h = size
    pad = w * 0.08
    width = int(w * 0.09)
    draw.arc([pad, pad, w - pad, h - pad], 0, 360, fill=(255, 255, 255, 40), width=width)
    draw.arc([pad, pad, w - pad, h - pad], -90, 30, fill=RED, width=width)


def main():
    os.makedirs(OUT, exist_ok=True)
    # Ícones do menu principal da Roku (manifest)
    channel_icon(540, 405, "icon_focus_fhd.png")
    channel_icon(290, 218, "icon_focus_hd.png")
    channel_icon(214, 144, "icon_focus_sd.png")
    # Splash
    splash(1920, 1080, "splash_fhd.png")
    splash(1280, 720, "splash_hd.png")
    splash(720, 480, "splash_sd.png")
    # Gradientes (pequenos; o Poster estica para o tamanho final)
    gradient(256, 8, "left", 245, "gradient_left.png", power=1.3)
    gradient(8, 256, "bottom", 255, "gradient_bottom.png", power=1.5)
    gradient(8, 128, "top", 230, "gradient_top.png", power=1.2)
    # Ícones de interface
    supersampled((32, 32), star, "star.png")
    supersampled((48, 48), play, "play.png")
    supersampled((48, 48), info, "info.png")
    supersampled((24, 24), dot, "dot.png")
    supersampled((96, 96), spinner, "spinner.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
