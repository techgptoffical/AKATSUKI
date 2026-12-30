"""Developer studio, 960x540 native pixels, drawn from code. Outputs depth-sorted layers, a light map and layout.json."""
import json, math, sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from px import *
OUT = sys.argv[1]; W, HT, FL = 960, 540, 322              # FL: where wall meets floor
layers, meta = {}, {"layers": [], "screens": {}, "lamps": []}
def lay(n, sort): layers[n] = (Layer(W, HT), sort); return layers[n][0]
B = lay("back", 0)
# ------------------------------------------------------------------ wall: dark plaster between timber posts
q = rnd(1); n = q.random((FL, W)); n = (n + np.roll(n, 1, 1) + np.roll(n, 1, 0)) / 3; big = np.kron(q.random((FL // 24 + 1, W // 40 + 1)), np.ones((24, 40)))[:FL, :W]; B.r("plaster", 0, 0, W, FL, (.50 + (n - .5) * .13 + (big - .5) * .03).astype(np.float32))
B.wood("walnut", 0, 292, W, 30, .40, 2); B.r("walnut", 0, 290, W, 2, .72); B.r("ink", 0, 319, W, 3, .2)            # wainscot and skirting
def post(x, w=12, y0=0, y1=FL): B.wood("walnut", x, y0, w, y1 - y0, .46, x, True, .12, .16); B.shade(x + w, y0, 4, y1 - y0, -.14)
# ------------------------------------------------------------------ floor: planks in gentle perspective
y, row = FL, 0
while y < HT:
    h = 7 + int((y - FL) * .055); x = -int(rnd(row).integers(0, 150))
    while x < W: L_ = int(rnd(row * 31 + x + 500).integers(120, 230)); B.wood("oak", x, y, L_, h, .50 + (rnd(row * 7 + x + 900).random() - .5) * .13, row * 97 + x + 2000, False, .09, 0); B.r("ink", x, y, 1, h, .25); x += L_
    B.r("ink", 0, y + h - 1, W, 1, .32); B.shade(0, y, W, 1, .07); y += h; row += 1
B.shade(0, FL, W, 5, -.20); B.shade(0, FL + 5, W, 6, -.08)
# ------------------------------------------------------------------ doorway to the corridor, split curtain
def door():
    B.r("ink", 14, 112, 92, 212, .3); B.wood("walnut", 16, 262, 88, 34, .5, 41); B.r("plaster", 16, 126, 88, 138, .62); B.r("oak", 16, 296, 88, 28, .55)
    for i in range(4): B.r("ink", 16, 299 + i * 7, 88, 1, .3)
    for x in (30, 62): B.r("paper", x, 150, 26, 96, .74, True); [B.r("walnut", x + k, 150, 1, 96, .35) for k in (0, 8, 17, 25)]; [B.r("walnut", x, 150 + k * 19, 26, 1, .35) for k in range(6)]
    B.r("amber", 50, 134, 14, 9, .92, True); B.r("ink", 48, 132, 18, 2, .3)
    post(4, 12, 100); post(104, 12, 100); B.wood("walnut", 0, 98, 122, 14, .52, 5); B.shade(0, 112, 122, 3, -.2)
    for i, x in enumerate((16, 45, 74)):              # curtain panels with folds and a sun-over-horizon mark
        hh = 66 + (i == 1) * 3; f = np.array([[.50 + .13 * math.sin((a + x) * .52) - .10 * (b / hh) for a in range(29 + (i == 2))] for b in range(hh)], np.float32); B.r("crimson", x, 114, 29 + (i == 2), hh, f); B.shade(x + 28, 114, 1, hh, -.2); B.r("crimson", x, 114 + hh - 2, 28, 1, .75)
    yy, xx = np.mgrid[0:HT, 0:W]; d = np.hypot(xx - 60.5, yy - 154); arc = (d > 9) & (d < 12) & (yy < 154); B.put(arc, "paper", .62); B.r("paper", 45, 156, 32, 2, .62); B.r("paper", 51, 161, 20, 2, .5)
    B.r("steel", 12, 113, 98, 2, .6)
door()
# ------------------------------------------------------------------ bookshelf
def shelf(x, y, w, h, rows, seed):
    B.wood("walnut", x, y, w, h, .42, seed, True); B.r("ink", x + 5, y + 5, w - 10, h - 10, .30); rh = (h - 10) // rows; g = rnd(seed)
    for r_ in range(rows):
        by = y + 5 + (r_ + 1) * rh; B.wood("walnut", x + 4, by - 4, w - 8, 4, .60, seed + r_); B.r("ink", x + 5, by, w - 10, 3, .1); cx = x + 7; kind = g.integers(0, 4)
        while cx < x + w - 14:
            if g.random() < .13:
                k = g.integers(0, 4)
                if k == 0: B.ell("ceramic", cx + 7, by - 12, 6, 8, .55, ball=.25); B.r("ceramic", cx + 4, by - 23, 6, 5, .5)
                elif k == 1: B.r("steel", cx, by - 20, 15, 15, .45, edge=.2); B.r("cool", cx + 2, by - 18, 11, 8, .55, True); B.dots("amber", [(cx + 3, by - 7), (cx + 6, by - 7)], .8, True)
                elif k == 2: [B.r(("crimson", "slate", "ceramic")[a], cx + (a % 2), by - 7 - a * 4, 16, 4, .5, edge=.12) for a in range(3)]
                else: B.r("ceramic", cx + 3, by - 10, 9, 7, .5, edge=.15); [B.line("leaf", [(cx + 7, by - 10), (cx + 7 + dx, by - 17 - abs(3 - abs(dx)))], .6) for dx in (-6, -3, 0, 3, 6)]
                cx += 19; continue
            bw, bh = int(g.integers(3, 8)), int(g.integers(rh * .55, rh * .84)); m = ["crimson", "slate", "ink", "ceramic", "leaf", "walnut", "slate", "ink", "tatami"][g.integers(0, 9)]; sh = .42 + g.random() * .22; B.r(m, cx, by - 4 - bh, bw, bh, sh, edge=.13)
            if bw > 4: B.r(m, cx + 1, by - 4 - bh + 4, bw - 2, 1, sh + .25); B.r(m, cx + 1, by - 9, bw - 2, 1, sh + .2); B.r("paper", cx + bw // 2, by - bh + 5, 1, max(2, bh // 3), .45)
            cx += bw + (g.random() < .08) * 4
    B.shade(x + w, y, 5, h, -.14)
shelf(130, 92, 112, 230, 6, 11)
B.r("walnut", 138, 82, 46, 10, .48, edge=.15); B.r("tatami", 192, 74, 34, 18, .5, edge=.15); B.r("tatami", 206, 74, 5, 18, .38); B.r("steel", 146, 70, 30, 12, .4, edge=.2)
# ------------------------------------------------------------------ window: blue hour, city, rain, bamboo
wx, wy, ww, wh = 262, 78, 178, 186
B.a[wy:wy + wh, wx:wx + ww] = False; g = rnd(5)                       # a real opening: house.py paints the outdoor view behind it
for x in (wx - 6, wx + 57, wx + 116, wx + ww): B.wood("walnut", x, wy - 6, 6, wh + 12, .44, x, True, .1, .18)
for yy in (wy - 6, wy + 46, wy + wh): B.wood("walnut", wx - 6, yy, ww + 12, 6 if yy != wy + 46 else 4, .5, yy, False, .1, .18)
B.wood("walnut", wx - 12, wy + wh + 6, ww + 24, 7, .66, 77); B.shade(wx - 12, wy + wh + 13, ww + 24, 5, -.2)
for k in range(9): B.r("tatami", wx - 4, wy - 4 + k * 3, ww + 8, 2, .52 - .02 * k); B.r("ink", wx - 4, wy - 2 + k * 3, ww + 8, 1, .2)         # rolled bamboo blind
[B.r("crimson", x, wy - 4, 2, 34, .45) for x in (wx + 26, wx + 88, wx + 150)]
# low cabinet under the window, sill objects
B.wood("walnut", 258, 282, 186, 40, .46, 78); B.wood("walnut", 256, 278, 190, 5, .68, 79)
for i in range(3): B.wood("walnut", 262 + i * 61, 287, 57, 31, .40, 80 + i, False, .1, .14); [B.r("ink", 264 + i * 61, 290 + k * 4, 53, 1, .2) for k in range(7)]; B.r("steel", 284 + i * 61, 288, 12, 2, .8)
def succulent(L, x, y, s=1, seed=0):
    g = rnd(seed); L.r("ceramic", x - 6 * s, y - 9 * s, 12 * s, 9 * s, .46, edge=.16)
    for i in range(9): a = math.pi * (i + .5) / 9; r_ = (9 + 5 * g.random()) * s; L.poly("leaf", [(x - 1, y - 9 * s), (x + math.cos(a) * r_ * .6 - 1.5, y - 9 * s - math.sin(a) * r_ * .7), (x + math.cos(a) * r_, y - 9 * s - math.sin(a) * r_), (x + 1, y - 9 * s)], .40 + .25 * g.random())
succulent(B, 276, 270, 1, 1); succulent(B, 418, 270, 1, 2); B.r("steel", 330, 255, 26, 15, .42, edge=.2); B.r("ink", 333, 258, 13, 9, .3); B.dots("amber", [(350, 260), (350, 264)], .85, True)           # small radio
[B.r(m, 300 + i * 2, 273 - 3 * i + 2, 22 - i * 2, 3, .5, edge=.1) for i, m in enumerate(("slate", "crimson", "ceramic"))]
# ------------------------------------------------------------------ monitor wall: slatted walnut, lit shelf, three displays
B.r("ink", 456, 66, 252, 256, .22)
for x in range(456, 708, 7): B.wood("walnut", x, 66, 5, 256, .47, x, True, .14, .12)
B.wood("walnut", 452, 60, 260, 7, .62, 90); B.wood("walnut", 466, 118, 232, 6, .66, 91); B.r("amber", 468, 124, 228, 1, .92, True); B.shade(466, 125, 232, 3, .12); g = rnd(21); x = 472
while x < 560: bw = int(g.integers(4, 8)); bh = int(g.integers(24, 40)); B.r(["ink", "slate", "crimson", "ceramic", "ink"][g.integers(0, 5)], x, 118 - bh, bw, bh, .45 + g.random() * .18, edge=.13); x += bw
B.poly("slate", [(562, 118), (572, 84), (577, 85), (568, 118)], .5); B.r("steel", 590, 92, 34, 26, .42, edge=.2); B.r("ink", 593, 95, 28, 17, .2); [B.r("cool", 595 + i * 4, 109 - h_, 2, h_, .72, True) for i, h_ in enumerate((5, 9, 12, 7, 10, 4))]
B.ell("ceramic", 645, 107, 9, 11, .55, ball=.3); B.r("ceramic", 641, 92, 8, 6, .5); [B.line("walnut", [(645, 92), (645 + dx, 92 - dy)], .7) for dx, dy in ((-9, 20), (2, 24), (10, 15))]; B.dots("crimson", [(636, 73), (637, 74), (647, 69), (654, 78), (640, 80), (650, 84), (646, 74)], .78)
succulent(B, 682, 118, 1, 4)
def display(L, name, x, y, w, h):
    L.r("ink", x - 4, y - 4, w + 8, h + 9, .42, edge=.22); L.r("cool", x, y, w, h, .13, True); L.r("steel", x + w // 2 - 4, y + h + 2, 8, 1, .7); L.dots("crimson", [(x + w - 3, y + h + 2)], .8, True); L.shade(x - 4, y + h + 5, w + 8, 4, -.18) if L is B else None; meta["screens"][name] = [x, y, w, h]
display(B, "board", 470, 138, 150, 84); display(B, "log", 634, 138, 62, 104); display(B, "term", 470, 240, 50, 56)
# notes and cable tray
[B.r(m, x, yy, 9, 9, .62) or B.r("ink", x + 2, yy + 3, 5, 1, .4) for m, x, yy in (("paper", 604, 240), ("amber", 615, 244), ("tatami", 605, 252), ("paper", 617, 256))]
B.r("steel", 470, 304, 226, 5, .34, edge=.15); [B.line("ink", [(x, 296 if x < 600 else 250), (x + 2, 304)], .55, 2) for x in (520, 560, 660)]
# ------------------------------------------------------------------ alcove with ink scroll and bonsai
post(716, 12); post(838, 12); B.r("plaster", 728, 40, 110, 262, .60 + 0 * 1); g = rnd(31); B.s[40:302, 728:838] += ((g.random((262, 110)) - .5) * .08).astype(np.float32); B.shade(728, 40, 6, 262, -.16); B.shade(728, 40, 110, 8, -.16)
B.wood("walnut", 728, 34, 110, 12, .55, 32); B.r("paper", 760, 74, 46, 132, .56); B.r("slate", 757, 70, 52, 138, .40); B.r("paper", 762, 84, 42, 108, .60); B.r("walnut", 753, 66, 60, 4, .6); B.r("walnut", 753, 207, 60, 5, .6); B.line("ink", [(783, 54), (757, 66)], .4); B.line("ink", [(783, 54), (809, 66)], .4)
B.ell("crimson", 789, 112, 10, 10, .62); B.poly("ink", [(764, 160), (774, 138), (781, 148), (790, 128), (800, 150), (802, 160)], .75); B.r("ink", 764, 163, 38, 1, .7); B.r("ink", 770, 167, 26, 1, .85); B.line("ink", [(768, 176), (782, 174), (799, 177)], .9)
[B.r("ink", 766, 92 + i * 6, 3 + (i % 2), 4, .5) for i in range(4)]; B.r("crimson", 766, 118, 4, 5, .6)
B.wood("walnut", 724, 296, 118, 26, .58, 33); B.r("walnut", 724, 296, 118, 2, .85); B.r("ceramic", 750, 283, 52, 11, .42, edge=.2); B.r("ceramic", 754, 294, 6, 3, .3); B.r("ceramic", 792, 294, 6, 3, .3); B.r("leaf", 754, 281, 44, 3, .4)
[B.line("walnut", p, .62, w_) for p, w_ in (([(774, 283), (770, 272), (779, 262), (774, 250), (784, 242)], 4), ([(778, 263), (792, 256), (802, 252)], 3), ([(774, 252), (762, 248), (754, 250)], 2))]
for cx, cy, rx, ry in ((786, 236, 17, 9), (804, 248, 14, 7), (754, 245, 13, 6), (772, 230, 11, 6)):
    B.ell("leaf", cx, cy, rx, ry, .44, ball=.26); g = rnd(int(cx)); [B.dots("leaf", [(cx + (g.random() * 2 - 1) * rx * .85, cy - g.random() * ry * .8)], .85) for _ in range(int(rx * 1.4))]; [B.dots("ink", [(cx + (g.random() * 2 - 1) * rx * .8, cy + g.random() * ry * .8)], .3) for _ in range(int(rx * .6))]
# ------------------------------------------------------------------ server rack and shoji
B.r("steel", 852, 132, 52, 192, .30, edge=.2); B.r("ink", 856, 137, 44, 182, .30); g = rnd(41); meta["leds"] = []
for i in range(17):
    yy = 139 + i * 10.6; B.r("steel", 857, yy, 42, 9, .34 + .05 * (i % 3 == 0), edge=.16)
    if i % 4 == 3: [B.r("ink", 860 + k * 4, yy + 2, 2, 5, .2) for k in range(9)]
    else: [B.r("ink", 873 + k * 3, yy + 3, 2, 1, .2) or B.r("ink", 873 + k * 3, yy + 5, 2, 1, .2) for k in range(8)]; meta["leds"] += [[860, int(yy) + 3], [863, int(yy) + 3], [866, int(yy) + 5]]
B.r("steel", 850, 128, 56, 5, .5, edge=.2); B.wood("walnut", 854, 106, 20, 22, .5, 42); B.r("tatami", 878, 112, 24, 16, .5, edge=.15)
B.wood("walnut", 910, 92, 50, 10, .55, 43); post(910, 7, 92); B.r("paper", 917, 102, 43, 216, .70, True); Y, X = np.mgrid[0:216, 0:43]; B.s[102:318, 917:960] = (.80 - .20 * np.abs(Y / 216 - .42) * 1.6 + B4[Y % 4, X % 4] * .04)
[B.r("walnut", x, 102, 2, 216, .40) for x in (926, 942, 957)]; [B.r("walnut", 917, 102 + k * 27, 43, 2, .40) for k in range(9)]; B.wood("walnut", 917, 264, 43, 56, .46, 44); B.r("ink", 921, 268, 39, 48, .3); [B.wood("walnut", 922 + k * 8, 269, 6, 46, .48, 45 + k, True) for k in range(5)]
# ------------------------------------------------------------------ ceiling beams, ducts, pendants
B.r("ink", 0, 0, W, 34, .30); [B.wood("walnut", x, 0, 9, 34, .34, x + 3, True) for x in range(20, W, 78)]; B.wood("walnut", 0, 32, W, 13, .46, 50); B.shade(0, 45, W, 7, -.22); B.shade(0, 52, W, 5, -.10)
B.r("steel", 0, 14, W, 7, .34, edge=.18); [B.r("steel", x, 12, 5, 11, .45, edge=.15) for x in range(60, W, 156)]
def pendant(x, y):
    B.line("ink", [(x, 40), (x, y)], .7); B.r("walnut", x - 15, y, 30, 3, .6)
    for i in range(34): w_ = int(15 * math.sin(math.pi * (.22 + .56 * i / 33)) + 5); B.r("paper", x - w_, y + 3 + i, 2 * w_, 1, .90 - abs(i - 19) * .012 - .22 * (i % 6 == 0), True)
    B.r("walnut", x - 13, y + 37, 26, 3, .55); meta["lamps"].append([x, y + 20])
pendant(350, 48) if False else None; pendant(196 + 54, 50); pendant(884, 50)
# clock, framed blueprint, switch
B.ell("walnut", 687, 262, 0, 0) if False else None; B.r("steel", 119, 214, 6, 9, .6, edge=.2)
# ------------------------------------------------------------------ rugs on the floor
def rug(L, pts, mat, sh, border):
    L.poly(mat, pts, sh); g = rnd(61); cx = sum(p[0] for p in pts) / 4; cy = sum(p[1] for p in pts) / 4
    for k, m, s_ in ((.94, border, .5), (.91, mat, sh)): L.poly(m, [(cx + (a - cx) * k, cy + (b - cy) * k) for a, b in pts], s_)
rug(B, [(352, 382), (708, 382), (742, 446), (322, 446)], "ink", .62, "crimson"); Y, X = np.mgrid[0:HT, 0:W]; t_ = (B.m == MID["ink"]) & (Y > 382) & (Y < 447); B.s[t_] += np.where((X + Y)[t_] % 3 == 0, .10, 0)
# tatami platform on the right
B.poly("walnut", [(712, 432), (960, 432), (960, 540), (664, 540)], .40); B.poly("walnut", [(714, 428), (960, 428), (960, 433), (712, 433)], .74)
for a, b_ in ((0, 1), (1, 2)):
    y0, y1 = 436 + a * 52, 436 + b_ * 52 - 3; xl = lambda yy: 716 - (yy - 432) * .445
    for k in range(2):
        xa = lambda yy, k=k: xl(yy) + (960 - xl(yy)) * k * .52; xb = lambda yy, k=k: xl(yy) + (960 - xl(yy)) * (.52 if k == 0 else 1.0); B.poly("tatami", [(xa(y0) + 2, y0), (xb(y0) - 2, y0), (xb(y1) - 2, y1), (xa(y1) + 2, y1)], .50 + .05 * ((a + k) % 2)); B.line("ink", [(xa(y0) + 2, y0), (xb(y0) - 2, y0)], .7, 3); B.line("ink", [(xa(y1) + 2, y1), (xb(y1) - 2, y1)], .6, 2)
tm = B.m == MID["tatami"]; B.s[tm & (Y > 434) & (Y % 3 == 0)] -= .07; B.s[tm & (Y > 434) & ((X * 7 + Y * 13) % 23 == 0)] += .09
# contact shadows
def shadow(cx, cy, rx, ry, d=-.20): e = ((X - cx) / rx) ** 2 + ((Y - cy) / ry) ** 2; B.s[(e < 1) & (Y > FL)] += d * .5; B.s[(e < .6) & (Y > FL)] += d * .5
shadow(575, 412, 150, 14); shadow(436, 414, 38, 9); shadow(812, 496, 92, 14); shadow(186, 326, 70, 8); shadow(60, 520, 90, 20); shadow(300, 420, 28, 7)
# ================================================================== desk (people walk in front of or behind it)
D = lay("desk", 408)
D.r("steel", 462, 352, 5, 58, .40, edge=.15); D.r("steel", 684, 352, 5, 58, .40, edge=.15); D.r("steel", 474, 344, 4, 44, .26); D.r("steel", 674, 344, 4, 44, .26); D.r("steel", 462, 398, 16, 3, .3); D.r("steel", 674, 398, 15, 3, .3)
D.r("steel", 632, 352, 46, 52, .26, edge=.16); D.r("ink", 636, 356, 38, 44, .3); D.ell("crimson", 647, 371, 8, 8, .62, True); D.ell("ink", 647, 371, 5, 5, .3); D.ell("crimson", 647, 388, 8, 8, .55, True); D.ell("ink", 647, 388, 5, 5, .3); D.r("cool", 660, 362, 10, 3, .7, True); D.r("steel", 660, 369, 10, 22, .5, edge=.2)     # workstation tower
[D.line("ink", p, .8, 1) for p in ([(560, 352), (556, 372), (590, 380), (632, 376)], [(520, 352), (524, 366), (548, 370), (558, 352)])]
D.poly("walnut", [(462, 330), (690, 330), (696, 347), (454, 347)], .62); g = rnd(71)
for i in range(16): t = i / 16; D.line("walnut", [(462 - 8 * t + g.integers(0, 60), 330 + 17 * t), (690 - g.integers(0, 70), 330 + 17 * t)], .56 + g.random() * .16)
D.r("walnut", 454, 347, 242, 5, .84); D.r("walnut", 454, 352, 242, 2, .34)
# angled main monitor facing the chair, its light falls on the engineer
D.r("steel", 566, 322, 8, 16, .4, edge=.2); D.poly("steel", [(548, 337), (594, 337), (598, 342), (544, 342)], .46)
D.poly("ink", [(528, 260), (616, 246), (616, 328), (528, 318)], .46); D.poly("ink", [(616, 246), (622, 249), (622, 325), (616, 328)], .8); D.poly("cool", [(532, 264), (613, 251), (613, 323), (532, 314)], .14, True); meta["screens"]["main"] = [532, 251, 81, 72]
D.poly("ink", [(470, 338), (520, 338), (522, 344), (466, 344)], .62); [D.r("steel", 471 + k * 4 - (r_ == 2), 338 + r_ * 2, 3, 1, .68) for k in range(12) for r_ in range(3)]; D.dots("crimson", [(471, 338), (472, 338)], .75, True); D.ell("ink", 532, 342, 4, 2, .8)      # keyboard, mouse
G = lay("mug", 408); G.r("ceramic", 457, 328, 9, 10, .74, edge=.2); G.line("ceramic", [(456, 330), (454, 332), (454, 334), (456, 335)], .7); G.r("leather", 459, 329, 5, 1, .3); meta["steam"] = [461, 325]
D.line("steel", [(684, 338), (684, 300), (662, 282)], .62, 2); D.r("steel", 676, 336, 17, 4, .5, edge=.2); D.poly("crimson", [(652, 286), (661, 276), (672, 284), (662, 293)], .55); D.line("amber", [(652, 287), (662, 294)], .95, 2, True); meta["lamps"].append([657, 292])
[D.r(m, 606 + i, 340 - 3 * i, 24 - 2 * i, 3, .5, edge=.12) for i, m in enumerate(("slate", "ink", "crimson"))] if False else None; succulent(D, 662, 340, 1, 6)
# chair: high-back, worn leather
K = lay("chair", 409); CX = 26
K.r("steel", 407, 386, 5, 18, .5, edge=.2); [K.line("steel", [(409, 402), (409 + dx, 410 + dy)], .55, 3) for dx, dy in ((-24, 2), (24, 2), (-10, 5), (12, 5))]; [K.ell("ink", 409 + dx, 413 + dy, 3, 3, .7) for dx, dy in ((-24, 0), (24, 0), (-10, 3), (12, 3))]
K.poly("leather", [(380, 372), (430, 372), (437, 377), (436, 386), (430, 389), (384, 389), (378, 383)], .48); K.poly("leather", [(383, 372), (430, 372), (435, 376), (382, 376)], .72); K.line("leather", [(384, 383), (434, 383)], .30)
K.poly("ink", [(368, 306), (374, 304), (384, 376), (378, 380), (371, 352)], .55)                                    # shell, then three stitched pads and a headrest
for pts in ([(373, 300), (388, 297), (393, 303), (393, 318), (376, 321)], [(376, 323), (393, 320), (396, 326), (396, 342), (379, 345)], [(379, 347), (396, 344), (399, 351), (398, 370), (384, 374)]): K.poly("leather", pts, .50); K.line("leather", [pts[0], pts[1]], .80); K.line("leather", [pts[1], pts[2], pts[3]], .66); K.line("leather", [pts[4], pts[3]], .26)
K.poly("leather", [(374, 284), (387, 281), (392, 286), (391, 294), (377, 297)], .56); K.line("leather", [(374, 284), (387, 281)], .84); K.line("steel", [(380, 296), (382, 300)], .6, 3)
K.poly("ink", [(392, 349), (420, 349), (423, 352), (420, 355), (392, 355)], .85); K.line("ink", [(393, 349), (420, 349)], 1.0); K.line("steel", [(402, 355), (402, 373)], .5, 3)
# ================================================================== low table with tea and token bowl
T = lay("table", 494)
T.poly("walnut", [(752, 446), (872, 446), (886, 466), (738, 466)], .60); g = rnd(81); [T.line("walnut", [(750 - i + g.integers(0, 30), 447 + i * 1.15), (872 + i * .8 - g.integers(0, 40), 447 + i * 1.15)], .55 + g.random() * .16) for i in range(16)]
T.r("walnut", 738, 466, 148, 5, .82); T.r("walnut", 738, 471, 148, 2, .32); [T.wood("walnut", x, 472, 9, 23, .42, x, True) for x in (746, 869)]
T.ell("ink", 776, 452, 10, 6, .75, ball=.3); T.line("ink", [(785, 450), (792, 446)], .8, 2); T.line("walnut", [(768, 446), (776, 440), (784, 446)], .6, 1); T.ell("ceramic", 802, 456, 5, 3, .65); T.r("leaf", 799, 454, 6, 2, .5); T.ell("ceramic", 836, 457, 13, 6, .52, ball=.2); T.ell("ink", 836, 453, 11, 3, .4)
[T.r("amber", x, y_, 4, 3, s_, True) for x, y_, s_ in ((828, 451, .62), (833, 449, .72), (838, 451, .60), (842, 450, .70), (835, 452, .55))]; T.line("walnut", [(852, 462), (868, 455)], .8); T.line("walnut", [(854, 463), (870, 456)], .7); meta["steam2"] = [802, 450]
U = lay("cushion", 470); U.poly("crimson", [(786, 474), (838, 474), (844, 484), (780, 484)], .50); U.r("crimson", 780, 484, 64, 4, .36); U.poly("crimson", [(790, 475), (834, 475), (836, 477), (788, 477)], .64)
# cat cushion in front of the platform
N = lay("catbed", 520); N.ell("slate", 706, 512, 32, 9, .46, ball=.16); N.ell("slate", 706, 509, 27, 6, .34); meta["cat"] = [706, 508]
# ================================================================== foreground, kept dark to frame the scene
F = lay("front", 600); g = rnd(91)
F.poly("ceramic", [(12, 486), (92, 486), (82, 540), (22, 540)], .34); F.r("ceramic", 8, 482, 88, 6, .46)
for i in range(17):
    a = math.pi * (.12 + .76 * i / 16) + (g.random() - .5) * .16; L_ = 74 + g.random() * 58; bx, by = 52 + (i % 5 - 2) * 5, 484; mx, my = bx + math.cos(a) * L_ * .55, by - math.sin(a) * L_ * .72; ex, ey = bx + math.cos(a) * L_, by - math.sin(a) * L_ * .74 + abs(math.cos(a)) * 26; nx, ny = -math.sin(a) * 5.5, -math.cos(a) * 5.5
    s_ = .30 + g.random() * .16; F.poly("leaf", [(bx, by), (mx + nx, my + ny), (ex, ey), (mx - nx, my - ny)], s_); F.line("leaf", [(bx, by), (mx, my), (ex, ey)], s_ + .20)
# ================================================================== light
def pool(cx, cy, rx, ry, col, k, p=1.5): e = np.sqrt(((X - cx) / rx) ** 2 + ((Y - cy) / ry) ** 2); return (np.clip(1 - e, 0, 1) ** p * k)[..., None] * np.array(col)
WARM, COOL, RED = (1.35, .95, .55), (.55, .92, 1.35), (1.4, .45, .45)
amb = np.ones((HT, W, 3)) * np.array([.50, .50, .58]) * 1.04; wall = (Y < FL)[..., None]
light = amb + wall * (pool(250, 84, 215, 190, WARM, .95) + pool(884, 84, 190, 200, WARM, .85) + pool(783, 60, 80, 250, WARM, .75) + pool(582, 128, 175, 66, WARM, .95) + pool(545, 190, 190, 130, COOL, .42) + pool(350, 180, 190, 150, COOL, .22) + pool(60, 200, 90, 160, WARM, .75) + pool(660, 300, 92, 70, WARM, .9))
light += (~(Y < FL))[..., None] * (pool(250, 376, 260, 78, WARM, .70) + pool(862, 452, 235, 100, WARM, .92) + pool(655, 356, 135, 62, WARM, .85) + pool(486, 392, 165, 62, COOL, .62) + pool(60, 334, 130, 56, WARM, .8) + pool(950, 350, 130, 70, WARM, .7) + pool(350, 344, 150, 44, COOL, .34) + pool(560, 470, 420, 90, WARM, .22))
light *= np.clip(1.06 - .30 * (((X - 520) / 620) ** 2 + ((Y - 330) / 380) ** 2), .55, 1.1)[..., None]
def sun(li):                                              # daylight version: lamps count for little, the window lights the room
    d = np.ones((HT, W, 3)) * np.array([1.30, 1.27, 1.22]) + (li - amb) * .28; S_ = (1.10, 1.02, .88)
    return d + wall * pool(351, 180, 270, 210, S_, .45) + (~(Y < FL))[..., None] * (pool(351, 372, 230, 74, S_, .55) + pool(351, 350, 520, 170, S_, .20))
os.makedirs(OUT, exist_ok=True)
for name, (L, sort) in layers.items():
    li = light * (.52 if name == "front" else 1.0)
    if name in ("desk", "chair", "mug"): li = np.maximum(li, amb) + pool(505, 330, 110, 70, COOL, .55) + pool(655, 336, 70, 50, WARM, .9)
    im = render(L, li); ys, xs = np.where(L.a); dx = CX if name == "chair" else 0; x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1; Image.fromarray(im[y0:y1, x0:x1]).save(f"{OUT}/{name}.png", optimize=True); (Image.fromarray(render(L, sun(light), lamps=.80)[y0:y1, x0:x1]).save(f"{OUT}/{name}_day.png", optimize=True) if name == "back" else None); meta["layers"].append({"name": name, "x": int(x0) + dx, "y": int(y0), "sort": sort})
Image.fromarray((np.clip(sun(light)[2::4, 2::4] / 2.2, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/light_day.png"); lm = np.clip(light[2::4, 2::4] / 2.2, 0, 1); Image.fromarray((lm * 255).astype(np.uint8)).save(f"{OUT}/light.png"); json.dump(meta, open(f"{OUT}/layout.json", "w"))
prev = Image.new("RGBA", (W, HT)); [prev.alpha_composite(Image.open(f"{OUT}/{m['name']}.png"), (m["x"], m["y"])) for m in sorted(meta["layers"], key=lambda m: m["sort"])]; prev.convert("RGB").resize((W * 2, HT * 2), 0).save(sys.argv[2]); print("ROOM ok, colours", len(set(prev.convert("RGB").getdata())))
