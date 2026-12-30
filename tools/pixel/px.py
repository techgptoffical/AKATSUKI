"""Pixel-art core: indexed materials with hue-shifted ramps, painted shade values, light-driven ramp stepping. No resampling anywhere."""
import numpy as np
from PIL import Image, ImageDraw
def H(s): return [tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) for c in s.split()]
RAMP = {k: np.array(H(v), float) for k, v in {
    "walnut": "0d0a0d 1a1115 2b1a1b 412621 5c372a 7c4f36 a06f47 c99a63", "oak": "0e0c10 191519 272024 392d2c 4e3d36 675145 866b57 ab8d70", "plaster": "0c0d12 14161c 1e2027 2a2c33 383a40 4a4a4d 625e59 827a6c",
    "steel": "08090c 111318 1c2026 2b3038 3f4650 5b6470 838d98 b6bec4", "paper": "2a1d1b 4b3329 76533b a67a52 cfa26d e9c590 f7e0b8 fff5dc", "crimson": "11070b 220b11 380f18 541822 72232d 91353c b0544c cf8370",
    "leaf": "070c0c 0d1714 15261d 20392a 305038 476c48 688c59 95ae74", "tatami": "12120f 1f1f19 303024 454330 5d593f 797351 988f66 b9ae82", "cool": "04070c 081220 0e2136 183857 2a5a80 4d87ab 85b8d0 c8e6ef",
    "amber": "271108 4f2208 834010 b8661d df9038 f3b860 fcdc98 fff5d6", "ceramic": "14141a 23232b 363640 4f4f59 6d6c74 918e90 b7b1ab dcd5c8", "slate": "0b0d14 141926 1f2839 2d3a52 40526f 5b7190 8298b2 b1c2d2",
    "ink": "060609 0a0a0f 101117 171920 20232b 2c3038 3c414a 525862", "night": "05060c 090c16 0e1322 151c30 1f2942 2f3b58 485674 6b7894", "day": "3a6fa8 4b83bd 6299ce 7fb0dc 9dc6e6 bcd9ee d8e9f4 f4f9fc", "dusk": "1c1a38 32274f 513763 7c4470 ae5768 d6765c eea55f f9d493", "haze": "3b5068 4d657f 637c96 7c95ad 97aec2 b3c6d5 ccdae5 e6eef3", "leather": "0f090a 1d1010 301916 48251c 643524 85492f a86742 cc9162"}.items()}
MATS = list(RAMP); MID = {k: i for i, k in enumerate(MATS)}; LUT = np.stack([RAMP[k] for k in MATS])
B4 = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) + .5) / 16 - .5
def rnd(seed): return np.random.default_rng(seed)
class Layer:
    def __init__(s, w, h): s.w, s.h = w, h; s.m = np.zeros((h, w), np.uint8); s.s = np.zeros((h, w), np.float32); s.a = np.zeros((h, w), bool); s.e = np.zeros((h, w), bool)
    def put(s, mask, mat, sh, em=False):
        s.m[mask] = MID[mat]; s.s[mask] = sh[mask] if isinstance(sh, np.ndarray) else sh; s.a[mask] = True; s.e[mask] = em
    def r(s, mat, x, y, w, h, sh=.5, em=False, edge=0.0):
        """Rectangle; edge adds a one-pixel lit top/left and dark bottom/right."""
        x0, y0, x1, y1 = max(0, int(x)), max(0, int(y)), min(s.w, int(x + w)), min(s.h, int(y + h))
        if x1 <= x0 or y1 <= y0: return
        q = np.s_[y0:y1, x0:x1]; s.m[q] = MID[mat]; s.s[q] = sh[:y1 - y0, :x1 - x0] if isinstance(sh, np.ndarray) else sh; s.a[q] = True; s.e[q] = em
        if edge: s.s[y0, x0:x1] += edge; s.s[y0:y1, x0] += edge * .5; s.s[y1 - 1, x0:x1] -= edge; s.s[y0:y1, x1 - 1] -= edge * .6
    def poly(s, mat, pts, sh=.5, em=False):
        xs = [p[0] for p in pts]; ys = [p[1] for p in pts]; x0, y0 = int(min(xs)) - 1, int(min(ys)) - 1; w, h = int(max(xs)) - x0 + 3, int(max(ys)) - y0 + 3; k = 4
        im = Image.new("L", (w * k, h * k)); ImageDraw.Draw(im).polygon([((x - x0) * k, (y - y0) * k) for x, y in pts], fill=1); a = np.asarray(im).reshape(h, k, w, k).mean((1, 3)) >= .5
        s.blit(a, x0, y0, mat, sh, em)
    def blit(s, a, x0, y0, mat, sh, em=False):
        h, w = a.shape; f = np.zeros((s.h, s.w), bool); X0, Y0, X1, Y1 = max(0, x0), max(0, y0), min(s.w, x0 + w), min(s.h, y0 + h)
        if X1 > X0 and Y1 > Y0: f[Y0:Y1, X0:X1] = a[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]; s.put(f, mat, sh, em)
    def ell(s, mat, cx, cy, rx, ry, sh=.5, em=False, ball=0.0):
        x0, y0 = int(cx - rx) - 1, int(cy - ry) - 1; w, h = int(2 * rx) + 4, int(2 * ry) + 4; Y, X = np.mgrid[y0:y0 + h, x0:x0 + w]; u, v = (X + .5 - cx) / rx, (Y + .5 - cy) / ry; a = u * u + v * v <= 1
        if ball: f = np.zeros((s.h, s.w), np.float32); Y0, X0 = max(0, y0), max(0, x0); Y1, X1 = min(s.h, y0 + h), min(s.w, x0 + w); f[Y0:Y1, X0:X1] = (sh - ball * (v * .8 + u * .45))[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]; sh = f
        s.blit(a, x0, y0, mat, sh, em)
    def line(s, mat, pts, sh=.5, w=1, em=False):
        im = Image.new("L", (s.w, s.h)); ImageDraw.Draw(im).line([(int(x), int(y)) for x, y in pts], fill=1, width=w); s.put(np.asarray(im) > 0, mat, sh, em)
    def dots(s, mat, pts, sh=.5, em=False):
        for x, y in pts:
            if 0 <= x < s.w and 0 <= y < s.h: x, y = int(x), int(y); s.m[y, x] = MID[mat]; s.s[y, x] = sh; s.a[y, x] = True; s.e[y, x] = em
    def shade(s, x, y, w, h, d):
        q = np.s_[max(0, int(y)):int(y + h), max(0, int(x)):int(x + w)]; s.s[q] += d
    def wood(s, mat, x, y, w, h, sh=.5, seed=0, vert=False, amp=.10, edge=.10):
        """Grain: long streaks with slow drift, knots left out on purpose at this scale."""
        q = rnd(seed); W, Hh = (h, w) if vert else (w, h); g = np.repeat(q.random((Hh, W // 9 + 3)), 9, 1); o = q.integers(0, 9, Hh); g = np.stack([g[i, o[i]:o[i] + W] for i in range(Hh)]); g = (g - .5) * amp + ((q.random((Hh, 1)) - .5) * amp * 1.1); g[q.random((Hh, W)) > .985] -= amp
        s.r(mat, x, y, w, h, (sh + (g.T if vert else g)).astype(np.float32), edge=edge)
def render(L, light, tint=.55, dither=.42, colors=0, lamps=1.0):
    """light: HxWx3 linear light. Shade times light picks the ramp step; light colour leans the hue; emissive pixels ignore light."""
    lum = light @ np.array([.35, .45, .20]); v = np.where(L.e, np.where((L.m == MID["amber"]) | (L.m == MID["paper"]), L.s * lamps, L.s), L.s * lum); n = LUT.shape[1]; Y, X = np.mgrid[0:L.h, 0:L.w]
    i = np.clip(np.floor(np.clip(v, 0, 1.1) * (n - 1) + .5 + B4[Y % 4, X % 4] * dither), 0, n - 1).astype(int); c = LUT[L.m, i]; hue = light / np.maximum(lum[..., None], 1e-4)
    c = np.where(L.e[..., None], c, c * np.clip(hue, .45, 1.7) ** tint); c = np.clip(c, 0, 255); c = (np.round(c / 6) * 6).clip(0, 255)
    return np.dstack([c, L.a * 255]).astype(np.uint8)
