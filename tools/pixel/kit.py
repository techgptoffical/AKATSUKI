"""Room kit: walls, floors, furniture and light for the pixel house. Every usable object registers its own activity spot and footprint."""
import math
import numpy as np
from px import *
WARM, COOL, RED, GREEN, VIOLET = (1.35, .95, .55), (.55, .92, 1.35), (1.4, .45, .45), (.55, 1.25, .75), (.95, .65, 1.35)
DAYAMB, SUN = np.array([1.30, 1.27, 1.22]), (1.12, 1.02, .86)
def daylight(pools, wins, fl):
    """By day the lamps matter little and light comes in through the windows, on the wall round them and as a patch on the floor."""
    return [(a, b, c, d, col, k * (.30 if wins else .55), on) for a, b, c, d, col, k, on in pools] + [q for x, y, w, h, _ in wins for q in ((x + w / 2, y + h * .55, w * 1.5, h * 1.15, SUN, .42, "wall"), (x + w / 2, fl + 34, w * 1.25, 62, SUN, .55, "floor"), (x + w / 2, fl + 20, w * 3.2, 150, SUN, .22, "all"))]
class Room:
    def __init__(s, id, name, w, h, fl, agent=""):
        s.id, s.name, s.w, s.h, s.fl, s.agent = id, name, w, h, fl, agent; s.layers = {}; s.slots, s.solids, s.screens, s.pools, s.leds, s.steam, s.fx = [], [], [], [], [], [], []; s.amb = 1.0; s.win = []
        s.B = s.lay("back", 0); s.Y, s.X = np.mgrid[0:h, 0:w]
    def lay(s, n, sort): s.layers[n] = (Layer(s.w, s.h), sort); return s.layers[n][0]
    def slot(s, kind, x, y, face, act, seat, ax, ay, anim, title, area, owner=None): s.slots.append(dict(kind=kind, x=x, y=y, face=face, act=act, seat=seat, ax=ax, ay=ay, anim=anim, title=title, area=[int(v) for v in area], owner=s.agent if owner is None and kind == "work" else (owner or "")))
    def solid(s, x, y, w, h): s.solids.append([int(x), int(y), int(w), int(h)])
    def lit(s, cx, cy, rx, ry, col=WARM, k=.8, on="all"): s.pools.append((cx, cy, rx, ry, col, k, on))
    def shadow(s, cx, cy, rx, ry, d=-.2): e = ((s.X - cx) / rx) ** 2 + ((s.Y - cy) / ry) ** 2; f = s.Y > s.fl; s.B.s[(e < 1) & f] += d * .5; s.B.s[(e < .6) & f] += d * .5
    def light(s, day=False):
        X, Y = s.X, s.Y; L = np.ones((s.h, s.w, 3)) * (np.array([.56, .55, .61]) * 1.14 if not day else DAYAMB) * s.amb
        for cx, cy, rx, ry, col, k, on in s.pools:
            e = np.sqrt(((X - cx) / rx) ** 2 + ((Y - cy) / ry) ** 2); p = (np.clip(1 - e, 0, 1) ** 1.25 * k * 1.2)[..., None] * np.array(col)
            if on != "all": p = p * ((Y < s.fl) if on == "wall" else (Y >= s.fl))[..., None]
            L = L + p
        return L
# ------------------------------------------------------------------ shell
def wall(R, mat="plaster", sh=.50, wains=30, wm="walnut", seed=1, ceil=26):
    B, W, FL = R.B, R.w, R.fl; q = rnd(seed); n = q.random((FL, W)); n = (n + np.roll(n, 1, 1) + np.roll(n, 1, 0)) / 3; big = np.kron(q.random((FL // 24 + 1, W // 40 + 1)), np.ones((24, 40)))[:FL, :W]; B.r(mat, 0, 0, W, FL, (sh + (n - .5) * .13 + (big - .5) * .03).astype(np.float32))
    if wains: B.wood(wm, 0, FL - wains, W, wains, .40, seed + 2); B.r(wm, 0, FL - wains - 2, W, 2, .72)
    B.r("ink", 0, FL - 3, W, 3, .2); B.r("ink", 0, 0, W, ceil - 10, .30); [B.wood("walnut", x, 0, 8, ceil - 10, .34, x + 3, True) for x in range(16, W, 64)]; B.wood("walnut", 0, ceil - 12, W, 12, .46, seed + 5); B.shade(0, ceil, W, 6, -.22); B.shade(0, ceil + 6, W, 4, -.10)
def tiles_wall(R, mat="slate", sh=.46, tw=16, th=10, top=26, seed=3):
    B = R.B; q = rnd(seed)
    for j, y in enumerate(range(top, R.fl - 3, th)):
        for x in range(-(j % 2) * tw // 2, R.w, tw): v = sh + (q.random() - .5) * .10; B.r(mat, x, y, tw - 1, th - 1, v, edge=.07); B.r("ink", x + tw - 1, y, 1, th, .25)
        B.r("ink", 0, y + th - 1, R.w, 1, .25)
def planks(R, mat="oak", sh=.50, seed=0, step=.055):
    B, W = R.B, R.w; y, row = R.fl, 0
    while y < R.h:
        h = 7 + int((y - R.fl) * step); x = -int(rnd(row + seed).integers(0, 150))
        while x < W: n = int(rnd(row * 31 + x + 500 + seed).integers(110, 220)); B.wood(mat, x, y, n, h, sh + (rnd(row * 7 + x + 900 + seed).random() - .5) * .13, row * 97 + x + 2000 + seed, False, .09, 0); B.r("ink", x, y, 1, h, .25); x += n
        B.r("ink", 0, y + h - 1, W, 1, .32); B.shade(0, y, W, 1, .07); y += h; row += 1
    B.shade(0, R.fl, W, 5, -.20); B.shade(0, R.fl + 5, W, 6, -.08)
def slabs(R, mat="slate", sh=.44, tw=46, seed=9):
    B, W = R.B, R.w; y, row = R.fl, 0; q = rnd(seed); cx = W / 2
    while y < R.h:
        h = 9 + int((y - R.fl) * .11); k0, k1 = 1 + (y - R.fl) * .0016, 1 + (y + h - R.fl) * .0016; n = int(W / tw / 2) + 2
        for i in range(-n, n): B.poly(mat, [(cx + i * tw * k0 + 1, y), (cx + (i + 1) * tw * k0, y), (cx + (i + 1) * tw * k1, y + h - 1), (cx + i * tw * k1 + 1, y + h - 1)], sh + (q.random() - .5) * .10)
        B.r("ink", 0, y + h - 1, W, 1, .25); B.shade(0, y, W, 1, .08); y += h; row += 1
    m = B.a == False; B.put(m & (R.Y >= R.fl), "ink", .3); B.shade(0, R.fl, W, 5, -.2)
def post(L, x, y0, y1, w=10): L.wood("walnut", x, y0, w, y1 - y0, .46, int(x), True, .12, .16); L.shade(x + w, y0, 4, y1 - y0, -.14)
def rug(R, x0, x1, y0, y1, mat="ink", sh=.6, border="crimson", skew=.35):
    s = int((y1 - y0) * skew); pts = [(x0 + s, y0), (x1 - s, y0), (x1, y1), (x0, y1)]; cx, cy = (x0 + x1) / 2, (y0 + y1) / 2; R.B.poly(mat, pts, sh)
    for k, m, v in ((.94, border, .5), (.91, mat, sh)): R.B.poly(m, [(cx + (a - cx) * k, cy + (b - cy) * k) for a, b in pts], v)
    t = (R.B.m == MID[mat]) & (R.Y > y0) & (R.Y < y1) & (R.X > x0) & (R.X < x1); R.B.s[t] += np.where((R.X + R.Y)[t] % 3 == 0, .10, 0)
def tatami(R, x0, x1, y0, n=2):
    B = R.B; H_ = R.h - y0; B.r("walnut", x0, y0 - 4, x1 - x0, 5, .74); rows = max(1, H_ // 54)
    for a in range(rows):
        ya, yb = y0 + 2 + a * H_ // rows, y0 + (a + 1) * H_ // rows - 2
        for k in range(n): xa, xb = x0 + (x1 - x0) * k // n + 1, x0 + (x1 - x0) * (k + 1) // n - 1; B.r("tatami", xa, ya, xb - xa, yb - ya, .50 + .05 * ((a + k) % 2)); B.r("ink", xa, ya, xb - xa, 3, .7); B.r("ink", xa, yb - 2, xb - xa, 2, .6)
    t = (B.m == MID["tatami"]) & (R.Y > y0); B.s[t & (R.Y % 3 == 0)] -= .07; B.s[t & ((R.X * 7 + R.Y * 13) % 23 == 0)] += .09
# ------------------------------------------------------------------ wall pieces
def pendant(R, x, y, r=11, k=.95, reach=150):
    B = R.B; B.line("ink", [(x, 16), (x, y)], .7); B.r("walnut", x - r, y, 2 * r, 2, .6); h = int(r * 2)
    for i in range(h): w = int(r * math.sin(math.pi * (.22 + .56 * i / (h - 1))) + r * .3); B.r("paper", x - w, y + 2 + i, 2 * w, 1, .90 - abs(i - h * .55) * .014 - .22 * (i % 5 == 0), True)
    B.r("walnut", x - r + 2, y + h + 2, 2 * r - 4, 2, .55); R.lit(x, y + 18, reach, reach * .9, WARM, k, "wall"); R.lit(x, R.fl + 46, reach * 1.15, 62, WARM, k * .72, "floor")
def cone(R, x, y, mat="ink", k=.8, reach=90):
    B = R.B; B.line("ink", [(x, 16), (x, y)], .7); B.poly(mat, [(x - 3, y), (x + 3, y), (x + 13, y + 11), (x - 13, y + 11)], .62); B.r("amber", x - 11, y + 11, 22, 2, .95, True); R.lit(x, y + 40, reach * .8, reach, WARM, k, "wall"); R.lit(x, R.fl + 48, reach, 52, WARM, k * .7, "floor")
def succulent(L, x, y, s=1, seed=0):
    g = rnd(seed); L.r("ceramic", x - 6 * s, y - 9 * s, 12 * s, 9 * s, .46, edge=.16)
    for i in range(9): a = math.pi * (i + .5) / 9; r_ = (9 + 5 * g.random()) * s; L.poly("leaf", [(x - 1, y - 9 * s), (x + math.cos(a) * r_ * .6 - 1.5, y - 9 * s - math.sin(a) * r_ * .7), (x + math.cos(a) * r_, y - 9 * s - math.sin(a) * r_), (x + 1, y - 9 * s)], .40 + .25 * g.random())
def bigplant(L, x, y, h=90, seed=1, pot="ceramic", dark=0):
    g = rnd(seed); L.poly(pot, [(x - 15, y - 26), (x + 15, y - 26), (x + 11, y), (x - 11, y)], .44 - dark); L.r(pot, x - 17, y - 29, 34, 5, .58 - dark)
    for i in range(13):
        a = math.pi * (.10 + .80 * i / 12) + (g.random() - .5) * .2; n = h * (.62 + .4 * g.random()); bx, by = x + (i % 5 - 2) * 3, y - 28; mx, my = bx + math.cos(a) * n * .5, by - math.sin(a) * n * .7; ex, ey = bx + math.cos(a) * n * .85, by - math.sin(a) * n * .78 + abs(math.cos(a)) * 16; nx, ny = -math.sin(a) * 4, -math.cos(a) * 4; v = .38 - dark + g.random() * .2
        L.poly("leaf", [(bx, by), (mx + nx, my + ny), (ex, ey), (mx - nx, my - ny)], v); L.line("leaf", [(bx, by), (mx, my), (ex, ey)], v + .2)
def books(L, x, y, w, hmin, hmax, seed):
    g = rnd(seed); cx = x
    while cx < x + w - 3:
        bw, bh = int(g.integers(3, 8)), int(g.integers(hmin, hmax)); bw = min(bw, x + w - cx); m = ["crimson", "slate", "ink", "ceramic", "leaf", "walnut", "slate", "ink", "tatami"][g.integers(0, 9)]; v = .42 + g.random() * .22; L.r(m, cx, y - bh, bw, bh, v, edge=.13)
        if bw > 4: L.r(m, cx + 1, y - bh + 4, bw - 2, 1, v + .25); L.r("paper", cx + bw // 2, y - bh + 8, 1, max(2, bh // 3), .45)
        cx += bw + (g.random() < .08) * 4
def shelf(L, x, y, w, h, rows, seed, fill=.87):
    L.wood("walnut", x, y, w, h, .42, seed, True); L.r("ink", x + 4, y + 4, w - 8, h - 8, .30); rh = (h - 8) // rows; g = rnd(seed)
    for r_ in range(rows):
        by = y + 4 + (r_ + 1) * rh; L.wood("walnut", x + 3, by - 3, w - 6, 3, .60, seed + r_); L.r("ink", x + 4, by, w - 8, 2, .1); cx = x + 6
        while cx < x + w - 16:
            n = int(min(g.integers(14, 44), x + w - 8 - cx))
            if g.random() < fill: books(L, cx, by - 3, n, int(rh * .5), int(rh * .82), int(g.integers(0, 9999)))
            elif g.random() < .5: L.ell("ceramic", cx + 7, by - 10, 6, 7, .55, ball=.25); L.r("ceramic", cx + 4, by - 19, 6, 4, .5)
            else: succulent(L, cx + 8, by - 3, 1, int(g.integers(0, 99)))
            cx += n + 2
    L.shade(x + w, y, 4, h, -.14)
def window(R, x, y, w, h, panes=3, seed=5, bars=(.3,)):
    B = R.B; B.a[max(0, y):y + h, max(0, x):x + w] = False; R.win.append([x, y, w, h, seed])        # a real opening: house.py paints one outdoor view behind every window
    for i in range(panes + 1): B.wood("walnut", x - 5 + i * w // panes, y - 5, 5, h + 10, .44, x + i, True, .1, .18)
    for f in (0, 1) + tuple(bars): B.wood("walnut", x - 5, y - 5 + int(f * (h + 5)), w + 10, 5, .5, int(y + f * 99), False, .1, .18)
    B.wood("walnut", x - 9, y + h + 5, w + 18, 5, .66, 77); B.shade(x - 9, y + h + 10, w + 18, 4, -.2); R.lit(x + w / 2, y + h * .6, w * .9, h, COOL, .22, "wall")
def scroll(R, x, y, w=36, h=96, seed=1, kind=0):
    B = R.B; B.r("slate", x - 3, y, w + 6, h, .40); B.r("paper", x, y + 8, w, h - 16, .58); B.r("walnut", x - 6, y - 3, w + 12, 3, .6); B.r("walnut", x - 6, y + h, w + 12, 4, .6); B.line("ink", [(x + w // 2, y - 12), (x - 4, y - 3)], .4); B.line("ink", [(x + w // 2, y - 12), (x + w + 4, y - 3)], .4); g = rnd(seed); c = x + w // 2
    if kind == 0: B.ell("crimson", c + 4, y + 26, 6, 6, .62); B.poly("ink", [(x + 3, y + h - 24), (x + 10, y + 44), (x + 16, y + 54), (x + 23, y + 38), (x + w - 3, y + h - 24)], .75); B.r("ink", x + 4, y + h - 20, w - 8, 1, .7)
    elif kind == 1: B.line("ink", [(c - 6, y + h - 14), (c - 2, y + 50), (c + 5, y + 20)], .5, 2); [B.poly("ink", [(c + 2, y + 24 + i * 9), (c + 12, y + 20 + i * 9), (c + 5, y + 28 + i * 9)], .7) for i in range(4)]; B.r("crimson", x + 5, y + h - 20, 5, 5, .6)
    else: [B.line("ink", [(c - 8 + g.integers(0, 5), y + 20 + i * 13), (c + 8 - g.integers(0, 5), y + 18 + i * 13)], .4, 3) for i in range(4)]; B.line("ink", [(c, y + 16), (c - 1, y + h - 24)], .4, 3); B.r("crimson", x + w - 10, y + h - 18, 5, 5, .6)
def screen(R, L, kind, x, y, w, h, z=1): L.r("ink", x - 3, y - 3, w + 6, h + 7, .42, edge=.22); L.r("cool", x, y, w, h, .13, True); L.dots("crimson", [(x + w - 2, y + h + 1)], .8, True); R.screens.append([kind, x, y, w, h, z]); R.lit(x + w / 2, y + h / 2, w * .9, h * 1.2, COOL, .30, "wall")
def ledge(L, x, y, w, lit=True): L.wood("walnut", x, y, w, 5, .66, int(x + y)); (L.r("amber", x + 2, y + 5, w - 4, 1, .92, True) if lit else None); L.shade(x, y + 6, w, 3, -.1)
def rack(R, x, y0, y1, w=46, seed=41):
    B = R.B; B.r("steel", x, y0, w, y1 - y0, .30, edge=.2); B.r("ink", x + 3, y0 + 4, w - 6, y1 - y0 - 8, .30); y = y0 + 6; i = 0
    while y < y1 - 14:
        B.r("steel", x + 4, y, w - 8, 9, .34 + .05 * (i % 3 == 0), edge=.16)
        if i % 4 == 3: [B.r("ink", x + 7 + k * 4, y + 2, 2, 5, .2) for k in range((w - 16) // 4)]
        else: [B.r("ink", x + 18 + k * 3, y + 3, 2, 1, .2) for k in range((w - 26) // 3)]; R.leds += [[x + 7, y + 3], [x + 10, y + 3], [x + 13, y + 5]]
        y += 11; i += 1
def cabinet(L, x, y, w, h, n=3, mat="walnut", seed=7, handle="steel"):
    L.wood(mat, x, y, w, h, .46, seed); L.wood(mat, x - 2, y - 4, w + 4, 5, .68, seed + 1); p = w // n
    for i in range(n): L.wood(mat, x + 3 + i * p, y + 4, p - 6, h - 9, .40, seed + 2 + i, False, .1, .14); L.r(handle, x + i * p + p // 2 - 4, y + 7, 8, 2, .8)
# ------------------------------------------------------------------ free-standing pieces
def chair(L, cx, fy, mat="leather", flip=False):
    """Office chair in side view; cx, fy is where the sitter's hip column meets the floor."""
    T = Layer(L.w + 200, L.h + 60) if flip else L; ox, oy = cx - 431 + 26, fy - 413; P = lambda *p: [(x + ox, y + oy) for x, y in p]
    if flip: ox, oy = 100 - 431 + 26, fy - 413
    T.r("steel", 407 + ox, 386 + oy, 5, 18, .5, edge=.2); [T.line("steel", P((409, 402), (409 + dx, 410 + dy)), .55, 3) for dx, dy in ((-24, 2), (24, 2), (-10, 5), (12, 5))]; [T.ell("ink", 409 + dx + ox, 413 + dy + oy, 3, 3, .7) for dx, dy in ((-24, 0), (24, 0), (-10, 3), (12, 3))]
    T.poly(mat, P((380, 372), (430, 372), (437, 377), (436, 386), (430, 389), (384, 389), (378, 383)), .48); T.poly(mat, P((383, 372), (430, 372), (435, 376), (382, 376)), .72); T.line(mat, P((384, 383), (434, 383)), .30); T.poly("ink", P((368, 306), (374, 304), (384, 376), (378, 380), (371, 352)), .55)
    for pts in (((373, 300), (388, 297), (393, 303), (393, 318), (376, 321)), ((376, 323), (393, 320), (396, 326), (396, 342), (379, 345)), ((379, 347), (396, 344), (399, 351), (398, 370), (384, 374))): q = P(*pts); T.poly(mat, q, .50); T.line(mat, q[:2], .80); T.line(mat, q[1:4], .66); T.line(mat, [q[4], q[3]], .26)
    T.poly("ink", P((392, 349), (420, 349), (423, 352), (420, 355), (392, 355)), .85); T.line("steel", P((402, 355), (402, 373)), .5, 3)
    if flip:                                              # mirror about the hip column
        for x in range(200):
            X = cx + 100 - x
            if 0 <= X < L.w: c = T.a[:L.h, x]; L.m[c, X] = T.m[:L.h, x][c]; L.s[c, X] = T.s[:L.h, x][c]; L.a[c, X] = True; L.e[c, X] = T.e[:L.h, x][c]
def desk(R, D, x, fy, w, mat="walnut", tower=True, lamp="crimson", seed=3):
    """Desk whose near edge is at x, standing on fy. Returns the y of its top surface."""
    t = fy - 83; D.r("steel", x + 8, t + 22, 5, 58, .40, edge=.15); D.r("steel", x + w - 12, t + 22, 5, 58, .40, edge=.15); D.r("steel", x + 20, t + 16, 4, 44, .26); D.r("steel", x + w - 24, t + 16, 4, 44, .26)
    if tower: D.r("steel", x + w - 52, t + 26, 36, 48, .26, edge=.16); D.r("ink", x + w - 49, t + 30, 30, 40, .3); D.ell(lamp if lamp in RAMP else "crimson", x + w - 40, t + 42, 6, 6, .62, True); D.ell("ink", x + w - 40, t + 42, 4, 4, .3); D.r("cool", x + w - 30, t + 34, 8, 2, .7, True)
    D.poly(mat, [(x + 6, t), (x + w - 5, t), (x + w, t + 16), (x, t + 16)], .62); g = rnd(seed); [D.line(mat, [(x + 6 + g.integers(0, w // 3), t + i), (x + w - 5 - g.integers(0, w // 3), t + i)], .56 + g.random() * .16) for i in range(1, 16)]; D.r(mat, x, t + 16, w, 5, .84); D.r(mat, x, t + 21, w, 2, .34); return t
def monitor(R, D, x, t, w=62, h=50, kind="", z=0):
    """Angled display facing left, standing on surface t."""
    b = t - 8; D.r("steel", x + w // 2 - 3, b - 2, 7, 13, .4, edge=.2); D.poly("steel", [(x + w // 2 - 18, t + 7), (x + w // 2 + 18, t + 7), (x + w // 2 + 22, t + 11), (x + w // 2 - 22, t + 11)], .46); D.poly("ink", [(x, b - h + 8), (x + w, b - h - 2), (x + w, b + 2), (x, b - 6)], .46); D.poly("ink", [(x + w, b - h - 2), (x + w + 5, b - h + 1), (x + w + 5, b), (x + w, b + 2)], .8)
    D.poly("cool", [(x + 3, b - h + 11), (x + w - 2, b - h + 2), (x + w - 2, b - 2), (x + 3, b - 9)], .14, True); g = rnd(x + w)
    for r_ in range((h - 14) // 5):
        f0 = (r_ + .5) / ((h - 14) // 5); cx = x + 6 + int(g.integers(0, 3)) * 4
        while cx < x + w - 12:
            n = int(g.integers(4, 14)); m = ["cool", "crimson", "amber", "leaf", "cool"][g.integers(0, 5)]
            for q in range(cx, min(cx + n, x + w - 5)): u = (q - x) / w; y0, y1 = b - h + 12 - 9 * u, b - 10 + 7 * u; D.dots(m, [(q, y0 + (y1 - y0) * f0), (q, y0 + (y1 - y0) * f0 + 1)], .66, True)
            cx += n + 3
            if g.random() < .3: break
def keyboard(D, x, t): D.poly("ink", [(x, t + 7), (x + 46, t + 7), (x + 48, t + 13), (x - 3, t + 13)], .62); [D.r("steel", x + 1 + k * 4 - (r_ == 2), t + 7 + r_ * 2, 3, 1, .68) for k in range(11) for r_ in range(3)]
def desklamp(R, D, x, t, mat="crimson"): D.line("steel", [(x, t + 7), (x, t - 26), (x - 20, t - 42)], .62, 2); D.r("steel", x - 8, t + 5, 15, 4, .5, edge=.2); D.poly(mat, [(x - 30, t - 38), (x - 21, t - 48), (x - 10, t - 40), (x - 20, t - 31)], .55); D.line("amber", [(x - 30, t - 37), (x - 20, t - 30)], .95, 2, True); R.lit(x - 22, t, 66, 52, WARM, .9)
def station(R, cx, fy, w=150, mat="walnut", seat="leather", lamp="crimson", tower=True, mon=(62, 50), title="Workstation"):
    """Chair, desk, monitor and keyboard; the resident who owns the room works here."""
    K = R.lay("chair", fy - 4); chair(K, cx, fy, seat); D = R.lay("desk", fy - 5); t = desk(R, D, cx + 23, fy, w, mat, tower, "crimson", cx); keyboard(D, cx + 39, t); monitor(R, D, cx + 88, t, *mon); desklamp(R, D, cx + 23 + w - 10, t, lamp)
    R.slot("work", cx, fy, 90, "sit_type", .47, cx - 7, fy + 16, "type", title, (cx + 23, t - 60, w, 80)); R.solid(cx + 23, fy - 19, w, 20); R.solid(cx - 21, fy - 11, 44, 14); R.shadow(cx + 23 + w / 2, fy, w * .62, 12); R.shadow(cx + 4, fy + 1, 36, 8); R.lit(cx + 60, t, 80, 60, COOL, .4); return D, t
def table(L, x, y, w, top=16, h=34, mat="walnut", seed=4):
    L.poly(mat, [(x + 10, y), (x + w - 10, y), (x + w, y + top), (x, y + top)], .60); g = rnd(seed); [L.line(mat, [(x + 10 - i * 10 // top + g.integers(0, w // 4), y + i), (x + w - 10 - g.integers(0, w // 4), y + i)], .55 + g.random() * .16) for i in range(1, top)]; L.r(mat, x, y + top, w, 4, .82); L.r(mat, x, y + top + 4, w, 2, .32); [L.wood(mat, a, y + top + 6, 8, h - 6, .42, int(a), True) for a in (x + 6, x + w - 14)]
def stool(L, x, y, mat="walnut", h=30, cush="crimson"): [L.line(mat, [(x + dx * .6, y - h), (x + dx, y)], .5, 3) for dx in (-10, 10)]; L.line(mat, [(x - 9, y - 10), (x + 9, y - 10)], .4); L.ell(cush, x, y - h, 13, 5, .52, ball=.2); L.r(mat, x - 12, y - h + 3, 25, 2, .4)
def cushion(L, x, y, w=54, mat="crimson"): L.poly(mat, [(x - w // 2 + 5, y - 10), (x + w // 2 - 5, y - 10), (x + w // 2, y - 2), (x - w // 2, y - 2)], .52); L.r(mat, x - w // 2, y - 2, w, 4, .36)
def mugs(L, x, y, mat="ceramic"): L.r(mat, x, y - 9, 8, 9, .66, edge=.2); L.line(mat, [(x + 8, y - 7), (x + 10, y - 5), (x + 8, y - 3)], .6); L.r("leather", x + 1, y - 8, 6, 1, .3)
