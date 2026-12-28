# Готовит фон и логотип главного меню из assets/ui/pilot_menu_newyear.jpg.
# Убирает вшитые в картинку надписи (их рисует игра) и вырезает логотип с прозрачностью.
import cv2, numpy as np, pathlib
ROOT = pathlib.Path(__file__).resolve().parent.parent / "godot" / "assets" / "ui"
OUT = ROOT / "menu"
W, H = 2048, 1152
full = cv2.imread(str(ROOT / "pilot_menu_newyear.jpg"))
img = cv2.resize(full, (W, H), interpolation=cv2.INTER_AREA)

def box(x0, y0, x1, y1, k):           # координаты заданы для ширины 1344
    return slice(int(y0 * k), int(y1 * k)), slice(int(x0 * k), int(x1 * k))

def content_mask(src, region, k, thr):
    # всё, что заметно отличается от ночного неба / снега внутри прямоугольника
    ys, xs = box(*region, k)
    patch = src[ys, xs]
    r = int(61 * k) | 1
    sky = cv2.medianBlur(patch, min(r, 201))
    diff = np.abs(patch.astype(np.int16) - sky.astype(np.int16)).max(axis=2)
    m = np.zeros(src.shape[:2], np.uint8)
    m[ys, xs] = (diff > thr).astype(np.uint8) * 255
    return m

HAT = [(114, 112), (130, 100), (139, 64), (158, 44), (180, 33), (214, 41), (229, 54), (242, 58),
       (249, 78), (245, 89), (228, 86), (204, 93), (190, 100), (176, 114), (170, 124), (156, 120), (146, 112), (146, 140), (114, 142)]

def hat_poly(k, x0=0, y0=0):
    return np.array([[(x - x0) * k, (y - y0) * k] for x, y in HAT], np.int32)

k = W / 1344
mask = np.zeros((H, W), np.uint8)
ys, xs = box(112, 36, 668, 236, k); mask[ys, xs] = content_mask(img, (112, 36, 668, 236), k, 22)[ys, xs]
ys, xs = box(978, 26, 1320, 134, k); mask[ys, xs] = 255
ys, xs = box(24, 684, 274, 738, k); mask[ys, xs] = 255
cv2.fillPoly(mask, [hat_poly(k)], 255)   # внутри шапки ровный цвет, порог его пропускает
mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8))
mask = cv2.dilate(mask, np.ones((11, 11), np.uint8))
clean = cv2.inpaint(img, mask, 9, cv2.INPAINT_TELEA)
# лёгкое зерно и снежинки на закрашенных местах, чтобы не было «мыла»
rng = np.random.default_rng(7)
soft = cv2.GaussianBlur(clean, (0, 0), 5)
m3 = (cv2.GaussianBlur(mask, (0, 0), 6).astype(np.float32) / 255.0)[..., None]
clean = (clean * (1 - m3) + soft * m3)
clean += rng.normal(0, 1.6, (H, W, 1)) * m3
clean = np.clip(clean, 0, 255).astype(np.uint8)
ys_, xs_ = np.nonzero(mask[: int(250 * k)])
for i in rng.choice(len(xs_), 150, replace=False):
    cv2.circle(clean, (int(xs_[i]), int(ys_[i])), int(rng.integers(1, 3)), (235, 220, 205), -1, cv2.LINE_AA)
cv2.imwrite(str(OUT / "bg.jpg"), clean, [cv2.IMWRITE_JPEG_QUALITY, 88])

# --- логотип из исходника в полном разрешении ---
fk = full.shape[1] / 1344
ys, xs = box(108, 34, 672, 238, fk)
patch = full[ys, xs].astype(np.float32)
small = cv2.resize(full[ys, xs], None, fx=0.25, fy=0.25, interpolation=cv2.INTER_AREA)
pm = cv2.resize(mask, (int(W), int(H)))
sy, sx = box(108, 34, 672, 238, k)
sky = cv2.resize(clean[sy, sx], (patch.shape[1], patch.shape[0])).astype(np.float32)
diff = np.abs(patch - sky).max(axis=2)
alpha = np.clip((diff - 34) / 40.0, 0, 1)
# убираем снежинки и ветки: оставляем только крупные связные части
n, lab, st, _ = cv2.connectedComponentsWithStats((alpha > 0.5).astype(np.uint8), 8)
keep = np.zeros_like(alpha, np.uint8)
for i in range(1, n):
    if st[i, cv2.CC_STAT_AREA] > 1500 * (fk / 4) ** 2:
        keep[lab == i] = 1
holes = cv2.morphologyEx(keep, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
alpha *= cv2.dilate(holes, np.ones((7, 7), np.uint8))
alpha = np.maximum(alpha, cv2.GaussianBlur(holes.astype(np.float32), (0, 0), 1.0) * (diff > 20))
hat = np.zeros(alpha.shape, np.uint8)
cv2.fillPoly(hat, [hat_poly(fk, 108, 34)], 255)
rgb = full[ys, xs].astype(np.float32)
# «PILOT» — золотой, как на макете (шапку и самолёт не трогаем)
hsv = cv2.cvtColor(full[ys, xs], cv2.COLOR_BGR2HSV)
h, w = alpha.shape
yy, xx = np.mgrid[0:h, 0:w]
ux, uy = xx / fk + 108, yy / fk + 34
white = (hsv[..., 1] < 75) & (hsv[..., 2] > 120) & (ux > 168) & ((ux < 432) | ((ux < 458) & (uy < 114))) & (uy > 82) & (uy < 160) & (hat == 0)
alpha[(ux < 138) & (uy > 146)] = 0          # ветки ёлки
t = np.clip((uy - 98) / 56.0, 0, 1)[..., None]
gold = np.array([150, 232, 255], np.float32) * (1 - t) + np.array([40, 170, 245], np.float32) * t
wm = cv2.GaussianBlur(white.astype(np.float32), (0, 0), 1.2)[..., None]
rgb = rgb * (1 - wm) + rgb / 255.0 * gold * wm
# мягкая тёмная тень
sh = cv2.GaussianBlur(cv2.dilate(alpha, np.ones((15, 15), np.uint8)), (0, 0), 7) * 0.7
a = alpha + sh * (1 - alpha)
col = (rgb * alpha[..., None] + np.array([50, 24, 8], np.float32) * (sh * (1 - alpha))[..., None]) / np.maximum(a, 1e-4)[..., None]
logo = np.dstack([np.clip(col, 0, 255), a * 255]).astype(np.uint8)
ys2, xs2 = np.nonzero(a > 0.08)
logo = logo[ys2.min(): ys2.max() + 1, xs2.min(): xs2.max() + 1]
s = 620 / logo.shape[1]
logo = cv2.resize(logo, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
cv2.imwrite(str(OUT / "logo.png"), logo)
# шапка отдельно — для карточки приветствия
ha = alpha * (cv2.GaussianBlur(hat, (0, 0), 1.5) / 255.0)
hc = np.dstack([full[ys, xs], np.clip(ha * 255, 0, 255)]).astype(np.uint8)
ys3, xs3 = np.nonzero(ha > 0.08)
hc = hc[ys3.min(): ys3.max() + 1, xs3.min(): xs3.max() + 1]
hc = cv2.resize(hc, (160, int(160 * hc.shape[0] / hc.shape[1])), interpolation=cv2.INTER_AREA)
cv2.imwrite(str(OUT / "hat.png"), hc)
print("bg", clean.shape, "logo", logo.shape)
