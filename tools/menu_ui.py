# Рисует кнопки, значки и украшения главного меню в godot/assets/ui/menu/.
import pathlib, numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
OUT = pathlib.Path(__file__).resolve().parent.parent / "godot" / "assets" / "ui" / "menu"
rng = np.random.default_rng(11)
SS = 3   # сглаживание

def rrect_mask(size, box, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, r, fill=255)
    return m

def vgrad(w, h, stops):
    ys = np.linspace(0, 1, h)
    xs = [s[0] for s in stops]
    cols = np.stack([np.interp(ys, xs, [s[1][i] for s in stops]) for i in range(4)], axis=1)
    return Image.fromarray(np.repeat(cols[:, None, :], w, axis=1).astype(np.uint8), "RGBA")

def flake(d, cx, cy, r, fill, width):
    import math
    for i in range(6):
        a = math.pi / 3 * i + math.pi / 6
        ex, ey = cx + math.cos(a) * r, cy + math.sin(a) * r
        d.line([(cx, cy), (ex, ey)], fill=fill, width=width)
        for t, l in ((0.55, 0.34), (0.8, 0.22)):
            bx, by = cx + math.cos(a) * r * t, cy + math.sin(a) * r * t
            for s in (-1, 1):
                b = a + s * math.pi / 4
                d.line([(bx, by), (bx + math.cos(b) * r * l, by + math.sin(b) * r * l)], fill=fill, width=max(1, width * 2 // 3))

def button(name, w, h, r, fill, edge, frost_amt=1.0):
    # w, h — размер кнопки в точках макета; вокруг поле 8 под тень; в файле вдвое крупнее
    w, h = w + 16, h + 16
    W, H = w * SS, h * SS
    pad = 8 * SS
    box = [pad, pad, W - pad - 1, H - pad - 1]
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sh = rrect_mask((W, H), [box[0], box[1] + 3 * SS, box[2], box[3] + 3 * SS], r * SS).filter(ImageFilter.GaussianBlur(4 * SS))
    img.paste((0, 6, 24, 255), (0, 0), sh.point(lambda v: v * 6 // 10))
    m = rrect_mask((W, H), box, r * SS)
    body = vgrad(W, H, fill)
    img.paste(body, (0, 0), ImageChops.multiply(m, body.getchannel("A")))
    # иней: зернистый белый по краям
    inner = rrect_mask((W, H), [box[0] + 9 * SS, box[1] + 9 * SS, box[2] - 9 * SS, box[3] - 9 * SS], r * SS)
    ring = ImageChops.subtract(m, inner.filter(ImageFilter.GaussianBlur(5 * SS)))
    noise = Image.fromarray((rng.random((H // SS // 2, W // SS // 2)) ** 3 * 255).astype(np.uint8), "L").resize((W, H), Image.BICUBIC)
    frost = ImageChops.multiply(ring, noise).point(lambda v: int(min(255, v * 0.9 * frost_amt)))
    img.alpha_composite(Image.composite(Image.new("RGBA", (W, H), (235, 246, 255, 255)), Image.new("RGBA", (W, H), (235, 246, 255, 0)), frost))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(box, r * SS, outline=edge, width=2 * SS)
    d.rounded_rectangle([box[0] + 3 * SS, box[1] + 3 * SS, box[2] - 3 * SS, box[3] - 3 * SS], (r - 3) * SS, outline=(255, 255, 255, 45), width=SS)
    img.resize((w * 2, h * 2), Image.LANCZOS).save(OUT / f"{name}.png")

button("btn_gold", 538, 107, 18, [(0, (246, 190, 84, 248)), (0.5, (205, 134, 36, 246)), (1, (146, 88, 22, 248))], (255, 226, 150, 255))
button("btn_red", 538, 96, 18, [(0, (188, 40, 52, 246)), (0.55, (139, 18, 34, 246)), (1, (102, 10, 26, 248))], (255, 190, 170, 255), 0.8)
button("btn_blue", 306, 62, 14, [(0, (84, 112, 156, 208)), (0.5, (42, 66, 108, 212)), (1, (30, 50, 88, 224))], (186, 212, 246, 220), 0.8)
button("btn_card", 406, 72, 16, [(0, (30, 52, 94, 200)), (1, (14, 28, 58, 215))], (160, 190, 232, 170), 0.55)
button("btn_pill", 96, 44, 12, [(0, (60, 86, 130, 220)), (1, (24, 42, 76, 232))], (176, 204, 242, 210), 0.45)
button("btn_green", 538, 46, 14, [(0, (40, 150, 90, 235)), (1, (16, 92, 56, 240))], (170, 255, 200, 230), 0.4)

def snow_cap(name, w, h):
    # снежная шапка с сосульками для верхней кромки кнопки
    W, H = w * SS, h * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    base = 7 * SS
    x = 0
    while x < W:
        rr = int(rng.integers(2, 7)) * SS
        edge = min(1.0, x / (W * 0.25), (W - x) / (W * 0.25))
        rr = max(2 * SS, int(rr * (0.5 + 0.5 * edge)))
        d.ellipse([x - rr, base - rr * 0.55, x + rr, base + rr * 0.55], fill=(240, 248, 255, 235))
        if rng.random() < 0.15:
            ln = int(rng.integers(5, 13)) * SS
            d.polygon([(x - 2 * SS, base), (x + 2 * SS, base), (x, base + ln)], fill=(205, 232, 255, 215))
        x += int(rng.integers(4, 9)) * SS
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.6))
    img.resize((w * 2, h * 2), Image.LANCZOS).save(OUT / f"{name}.png")

snow_cap("cap_wide", 520, 24)
snow_cap("cap_small", 280, 24)

def canvas(n=128):
    img = Image.new("RGBA", (n * 4, n * 4), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)

def save_icon(img, name, c0, c1):
    # вертикальный градиент по форме + мягкая тень
    n = img.width // 4
    a = img.getchannel("A")
    g = vgrad(img.width, img.height, [(0, c0), (1, c1)])
    g.putalpha(a)
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh = a.filter(ImageFilter.GaussianBlur(9))
    out.paste((10, 14, 30, 255), (0, 10), sh.point(lambda v: v // 2))
    out.alpha_composite(g)
    out.resize((n, n), Image.LANCZOS).save(OUT / f"{name}.png")

K = 4   # координаты значков — в сетке 128
def P(*pts): return [(x * K, y * K) for x, y in pts]
def B(x0, y0, x1, y1): return [x0 * K, y0 * K, x1 * K, y1 * K]
GOLD = ((255, 236, 170, 255), (244, 176, 52, 255))
ICE = ((255, 250, 225, 255), (246, 205, 110, 255))
CLEAR = (0, 0, 0, 0); ON = (255, 255, 255, 255)

img, d = canvas()      # самолёт, нос вправо-вверх
d.rounded_rectangle(B(58, 8, 72, 120), 7 * K, fill=ON)
d.polygon(P((62, 46), (10, 78), (10, 90), (62, 74)), fill=ON); d.polygon(P((68, 46), (120, 78), (120, 90), (68, 74)), fill=ON)
d.polygon(P((62, 96), (42, 112), (42, 120), (65, 112), (88, 120), (88, 112), (68, 96)), fill=ON)
save_icon(img.rotate(-45, Image.BICUBIC), "i_plane", *GOLD)

img, d = canvas()      # карта с меткой
d.polygon(P((10, 30), (44, 18), (84, 32), (118, 20), (118, 100), (84, 112), (44, 98), (10, 110)), fill=ON)
d.line(P((44, 18), (44, 98)), fill=CLEAR, width=5 * K); d.line(P((84, 32), (84, 112)), fill=CLEAR, width=5 * K)
d.ellipse(B(48, 36, 80, 68), fill=CLEAR); d.polygon(P((50, 58), (78, 58), (64, 86)), fill=CLEAR)
d.ellipse(B(56, 44, 72, 60), fill=ON)
save_icon(img, "i_map", *GOLD)

img, d = canvas()      # топливная колонка
d.rounded_rectangle(B(18, 14, 82, 114), 9 * K, fill=ON); d.rectangle(B(10, 108, 90, 118), fill=ON)
d.rounded_rectangle(B(30, 26, 70, 56), 4 * K, fill=CLEAR)
d.line(P((82, 52), (100, 62), (100, 96), (108, 102), (116, 94), (116, 44), (100, 28)), fill=ON, width=8 * K, joint="curve")
d.polygon(P((94, 26), (108, 22), (118, 40), (104, 46)), fill=ON)
save_icon(img, "i_fuel", *GOLD)

img, d = canvas()      # академическая шапочка
d.polygon(P((64, 22), (124, 50), (64, 78), (4, 50)), fill=ON)
d.polygon(P((30, 70), (64, 86), (98, 70), (98, 96), (84, 108), (64, 112), (44, 108), (30, 96)), fill=ON)
d.line(P((110, 54), (110, 92)), fill=ON, width=5 * K); d.ellipse(B(102, 88, 118, 106), fill=ON)
save_icon(img, "i_school", *GOLD)

img, d = canvas()      # часы
d.ellipse(B(10, 10, 118, 118), fill=ON); d.ellipse(B(23, 23, 105, 105), fill=CLEAR)
d.line(P((64, 34), (64, 66), (86, 80)), fill=ON, width=10 * K, joint="curve")
save_icon(img, "i_clock", *GOLD)

img, d = canvas()      # конверт
d.rounded_rectangle(B(8, 28, 120, 102), 9 * K, fill=ON)
d.line(P((12, 34), (64, 72), (116, 34)), fill=CLEAR, width=8 * K, joint="curve")
save_icon(img, "i_mail", *GOLD)

img, d = canvas()      # люди
for cx, cy, r in ((64, 34, 20), (26, 50, 14), (102, 50, 14)):
    d.ellipse(B(cx - r, cy - r, cx + r, cy + r), fill=ON)
d.pieslice(B(30, 60, 98, 148), 180, 360, fill=ON); d.pieslice(B(2, 70, 50, 130), 180, 360, fill=ON); d.pieslice(B(78, 70, 126, 130), 180, 360, fill=ON)
save_icon(img, "i_people", *GOLD)

img, d = canvas()      # ещё
for x in (26, 64, 102):
    d.ellipse(B(x - 14, 50, x + 14, 78), fill=ON)
save_icon(img, "i_dots", *GOLD)

import math
img, d = canvas()      # звезда
pts = []
for i in range(10):
    a = -math.pi / 2 + i * math.pi / 5
    r = 60 if i % 2 == 0 else 27
    pts.append((64 + math.cos(a) * r, 68 + math.sin(a) * r))
d.polygon(P(*pts), fill=ON)
save_icon(img, "i_star", (255, 242, 150, 255), (247, 172, 30, 255))

img, d = canvas()      # шестерёнка
for i in range(8):
    a = i * math.pi / 4
    c, s = math.cos(a), math.sin(a)
    d.polygon(P(*[(64 + c * u - s * v, 64 + s * u + c * v) for u, v in ((30, -13), (60, -9), (60, 9), (30, 13))]), fill=ON)
d.ellipse(B(22, 22, 106, 106), fill=ON); d.ellipse(B(46, 46, 82, 82), fill=CLEAR)
save_icon(img, "i_gear", (255, 255, 255, 255), (196, 214, 244, 255))

img, d = canvas()      # подарок
d.rounded_rectangle(B(16, 56, 112, 116), 6 * K, fill=(222, 160, 40, 255)); d.rounded_rectangle(B(10, 40, 118, 62), 5 * K, fill=(245, 186, 56, 255))
d.rectangle(B(56, 40, 72, 116), fill=(204, 30, 42, 255))
d.polygon(P((62, 40), (30, 12), (22, 30), (40, 42)), fill=(220, 40, 50, 255)); d.polygon(P((66, 40), (98, 12), (106, 30), (88, 42)), fill=(220, 40, 50, 255))
d.ellipse(B(56, 30, 72, 46), fill=(240, 70, 70, 255))
img.resize((128, 128), Image.LANCZOS).save(OUT / "i_gift.png")

img, d = canvas()      # нота (музыка)
d.ellipse(B(20, 86, 54, 114), fill=ON); d.ellipse(B(74, 76, 108, 104), fill=ON)
d.polygon(P((44, 26), (108, 12), (108, 32), (44, 46)), fill=ON)
d.rectangle(B(44, 30, 54, 100), fill=ON); d.rectangle(B(98, 18, 108, 90), fill=ON)
save_icon(img, "i_music", (255, 255, 255, 255), (196, 214, 244, 255))

img, d = canvas()      # шеврон
d.line(P((48, 24), (88, 64), (48, 104)), fill=ON, width=15 * K, joint="curve")
save_icon(img, "i_chevron", *ICE)

img, d = canvas()      # снежинка
flake(d, 64 * K, 64 * K, 58 * K, (245, 250, 255, 255), 7 * K)
img.resize((128, 128), Image.LANCZOS).save(OUT / "i_flake.png")

img, d = canvas()      # мягкий комочек снега для снегопада
d.ellipse(B(34, 34, 94, 94), fill=(255, 255, 255, 255))
img.filter(ImageFilter.GaussianBlur(30)).resize((24, 24), Image.LANCZOS).save(OUT / "dot.png")

img, d = canvas()      # бант на красную кнопку
RED, DARK = (212, 34, 46, 255), (146, 12, 28, 255)
d.polygon(P((60, 46), (44, 116), (58, 104), (66, 120), (70, 48)), fill=DARK)
d.polygon(P((68, 46), (100, 108), (100, 90), (116, 92), (76, 40)), fill=DARK)
d.polygon(P((64, 44), (10, 14), (4, 34), (14, 66), (64, 54)), fill=RED); d.polygon(P((64, 44), (112, 10), (124, 36), (110, 64), (64, 54)), fill=RED)
d.polygon(P((58, 46), (24, 30), (22, 46), (58, 52)), fill=DARK); d.polygon(P((70, 46), (104, 28), (106, 46), (70, 52)), fill=DARK)
d.rounded_rectangle(B(52, 34, 76, 62), 9 * K, fill=(232, 56, 62, 255))
img.filter(ImageFilter.GaussianBlur(2)).resize((128, 128), Image.LANCZOS).save(OUT / "bow.png")
print(len(list(OUT.glob("*.png"))), "png")
