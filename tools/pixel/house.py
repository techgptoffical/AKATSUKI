"""Builds the whole house: draws every room, joins them round a staircase, and writes art, lights, spots, footprints and walkable areas together.
python tools/pixel/house.py   (run room.py and extras.py for the engineering studio first)"""
import json, os, sys, shutil, concurrent.futures as cf
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit import *
import rooms_home, rooms_work
W, H_, OX, SX = 3160, 1720, 40, 1000                      # canvas, left wall, stairwell
ROOT = "game/assets/pixel"; OUT = ROOT + "/house"
AT = {"bedroom": (40, 80), "bathroom": (1240, 80), "archive": (1560, 80), "recovery": (1880, 80), "meeting": (40, 440), "oversight": (680, 440), "desktop": (40, 980), "research": (360, 980), "automation": (680, 980), "creative": (1240, 980), "lab": (1560, 980), "resources": (1880, 980), "kitchen": (40, 1340), "living": (1240, 1340), "recreation": (1740, 1340), "garden": (2200, 1000), "stairs": (SX, 80)}
STUDIO = (1240, 440); ROWS = [(80, 360, 252), (440, 540, 322), (980, 360, 252), (1340, 360, 252)]      # top, height, floor line
FLIGHTS = [[(200, 1612), (46, 1474), (200, 1336)], [(200, 1256), (46, 1116), (200, 976)], [(200, 786), (46, 611), (200, 436)]]   # foot points, stairwell x and house y
SPOTS = [("work", 431, 413, 90, "sit_type", .47, 424, 430, "type", (454, 246, 170, 110), "Engineering workstation", "engineering"), ("dine", 812, 463, 0, "sit", .30, 812, 442, "eat", (738, 440, 148, 56), "Tea table and token bowl", ""), ("browse", 188, 341, 180, "use", 0, 188, 350, "browse", (130, 92, 112, 230), "Bookshelf", ""), ("window", 350, 341, 180, "idle", 0, 350, 350, "back_idle", (256, 72, 190, 206), "Studio window", ""), ("inspect", 876, 341, 180, "use", 0, 876, 350, "browse", (850, 128, 56, 194), "Server rack", ""), ("bonsai", 786, 341, 180, "use", 0, 786, 350, "browse", (726, 60, 112, 262), "Bonsai alcove", ""), ("cat", 656, 514, 90, "idle", 0, 646, 514, "side_idle", (674, 476, 64, 46), "Cat", ""), ("inspect", 728, 398, -90, "idle", 0, 738, 398, "side_idle", (466, 134, 234, 112), "Mission wall", "")]
SOLID = [[454, 394, 242, 20], [410, 402, 50, 16], [738, 468, 148, 28], [674, 502, 64, 20], [0, 486, 104, 54]]
def stairs():
    """Hall on every floor, built from the same wall and floorboards as the rooms beside it, with the flights on top."""
    R = Room("stairs", "Staircase", 240, 1620, 1512); B = R.B
    for i, (top, h, fl) in enumerate(ROWS):
        T = Room("hall", "", 240, h, fl); wall(T, seed=202 + i, ceil=36 if h > 400 else 26); planks(T, seed=(0, 101, 141, 41)[i]); t = top - 80
        for k in "msae": getattr(B, k)[t:t + h] = getattr(T.B, k)
        lx = 40; B.r("walnut", lx - 9, t + 64, 18, 3, .6); [B.r("paper", lx - 8, t + 67 + k, 16, 1, .9 - .2 * (k % 5 == 0), True) for k in range(24)]; B.r("walnut", lx - 9, t + 91, 18, 3, .6); R.pools += [(lx + 40, t + 90, 190, 150, WARM, .75, "all"), (110, t + fl + 50, 190, 66, WARM, .75, "all")]
    scroll(R, 176, 70, 34, 96, 3, 2); cabinet(B, 78, 210, 84, 42, 2, "walnut", 231); succulent(B, 98, 206, 1, 3); books(B, 118, 210, 34, 8, 15, 232); bigplant(B, 200, 262, 84, 21); [bigplant(B, 40, t - 80 + fl + 14, 74, 22 + t) for t, h, fl in ROWS[1:]]
    def flight(a, b):                                       # treads between two foot points, stringer below, handrail above
        (x0, y0), (x1, y1) = a, b; n = 13; s = 1 if x1 > x0 else -1; B.poly("walnut", [(x0, y0 + 3), (x1, y1 + 3), (x1, y1 + 17), (x0, y0 + 17)], .30)
        for k in range(n + 1): x = x0 + (x1 - x0) * k / n; y = y0 + (y1 - y0) * k / n; B.r("walnut", min(x, x - s * 14), y, 15, 4, .74); B.r("walnut", min(x, x - s * 14), y + 4, 15, 7, .44); B.r("amber", min(x, x - s * 14) + 2, y + 4, 11, 1, .5, True)
        for k in range(0, n + 1, 3): x = x0 + (x1 - x0) * k / n; y = y0 + (y1 - y0) * k / n; B.line("steel", [(x, y - 44), (x, y)], .42)
        B.line("walnut", [(x0, y0 - 44), (x1, y1 - 44)], .7, 3)
    for f in FLIGHTS:
        p = [(x, y - 80) for x, y in f]; B.r("ink", 150, p[2][1] - 20, 78, 40, .16); B.wood("walnut", 146, p[2][1] - 22, 84, 4, .66, 233); [B.wood("walnut", x, p[2][1] - 22, 4, 44, .56, 234 + x, True) for x in (146, 226)]; flight(p[1], p[2]); [B.r("walnut", x - 2, y - 50, 5, 52, .62, edge=.12) or B.r("walnut", x - 3, y - 53, 7, 4, .78) for x, y in (p[2], p[0])]; B.wood("walnut", 12, p[1][1], 58, 6, .72, 230); B.r("walnut", 12, p[1][1] + 6, 58, 9, .36); B.line("walnut", [(14, p[1][1] - 44), (46, p[1][1] - 44)], .7, 3); [B.line("steel", [(x, p[1][1] - 44), (x, p[1][1])], .42) for x in (15, 46)]; flight(p[0], p[1]); B.r("walnut", p[0][0] - 2, p[0][1] - 50, 5, 52, .62, edge=.12); B.r("walnut", p[0][0] - 3, p[0][1] - 53, 7, 4, .78)
    return R
SUN_AT = (2560, 0, 3160, 550)
TOD = {"night": ("night", .12, .56, (.34, .25, .17), "night"), "dusk": ("dusk", .10, .95, (.30, .20, .10), "dusk"), "day": ("day", .16, .92, (.62, .46, .30), "haze")}   # sky ramp, top, bottom, skyline shades far to near, skyline ramp
def city(S, x0, x1, base, tod, g, sizes, widths, step):
    """A skyline in three depths. Lit windows at night, a few at dusk, only glass by day."""
    _, _, _, shades, mat = TOD[tod]; lit = {"night": .26, "dusk": .20, "day": .30}[tod]
    for l, (lo, hi) in enumerate(sizes):
        x = x0
        while x < x1:
            bw = min(int(g.integers(widths[l], widths[l] * 2)), x1 - x); bh = int(g.integers(lo, hi)); top = base - bh; S.r(mat, x, top, bw, bh, shades[l], True); S.r(mat, x, top, bw, 1, shades[l] + .10, True); S.r(mat, x + bw - 1, top, 1, bh, shades[l] - .06, True)
            for yy in range(top + 3, base - 3, step + l):
                for xx in range(x + 2, x + bw - 2, step - 1 + l):
                    if g.random() < lit: (S.r(mat, xx, yy, 1 + (l > 0), 2, shades[l] + (.16 if l else .10), True) if tod == "day" else S.r("amber" if g.random() < .8 else "cool", xx, yy, 1 + (l > 0), 2, .46 + g.random() * .2 + .06 * l, True))
            x += bw + int(g.integers(0, 3))
def view(S, x, y, w, h, seed, tod, bamboo=False):
    """What is outside one window."""
    mat, a, b, _, _ = TOD[tod]; S.r(mat, x, y, w, h, (a + .16 + (b - a - .16) * (np.mgrid[0:h, 0:w][0] / h) ** 1.2 + B4[np.mgrid[0:h, 0:w][0] % 4, np.mgrid[0:h, 0:w][1] % 4] * .06).astype(np.float32), True); g = rnd(seed)
    if tod == "day": [S.ell("day", x + w * (.2 + .6 * g.random()), y + h * (.12 + .2 * g.random()), min(w * .22, 26), 4, .95, True) for _ in range(2)]
    T = Layer(w, h); T.a[:] = True; T.m[:], T.s[:], T.e[:] = S.m[y:y + h, x:x + w], S.s[y:y + h, x:x + w], True; city(T, 0, w, h, tod, g, [(int(h * p), max(int(h * q), int(h * p) + 2)) for p, q in ((.32, .62), (.2, .46), (.1, .3))], (8, 11, 14), 4)
    if bamboo:
        v = {"night": 0, "dusk": .04, "day": .28}[tod]
        for bx, lean, sh in ((14, 5, .16), (28, -3, .22), (158, -7, .20), (170, 3, .14)):
            p = [(bx + lean * t / 10, h - t * h / 10) for t in range(11)]; T.line("leaf", p, sh + v + .10, 3, True); [T.r("leaf", q[0] - 1, q[1], 4, 1, sh + v + .28, True) for q in p]
            for i in range(15): t = g.random() * 9 + 1; px_, py = bx + lean * t / 10, h - t * h / 10; d = 1 if g.random() < .5 else -1; L_ = 8 + g.random() * 9; T.poly("leaf", [(px_, py), (px_ + d * L_ * .5, py - 1), (px_ + d * L_, py + 3 + g.random() * 7), (px_ + d * L_ * .4, py + 3)], sh + v + .08 + g.random() * .12, True)
    S.m[y:y + h, x:x + w], S.s[y:y + h, x:x + w] = T.m, T.s
def shell(tod="night", wins=(), sun=False):
    """Sky with moon or sun, distant city, the view behind every window, roof and foundation; partition walls in front."""
    S = Layer(W, H_); Y, X = np.mgrid[0:H_, 0:W]; g = rnd(301); mat, a, b, _, _ = TOD[tod]; S.r(mat, 0, 0, W, H_, (a + (b - a) * np.clip(Y / 1592, 0, 1) ** (1.5 if tod == "night" else 1.15) + B4[Y % 4, X % 4] * .05).astype(np.float32), True)
    if tod != "day":
        for i in range(520 if tod == "night" else 90): x, y = g.random() * W, g.random() ** 1.6 * (1000 if tod == "night" else 420); S.dots("cool", [(x, y)], (.45 if tod == "night" else .30) + .5 * g.random(), True)
    if tod == "night":
        d = np.hypot(X - 2790, Y - 330); S.s[d < 190] += (np.clip(1 - d / 190, 0, 1) * .30)[d < 190]; S.ell("paper", 2790, 330, 66, 66, .93, True); [S.ell("paper", 2790 + a_, 330 + b_, r, r * .8, .80, True) for a_, b_, r in ((-22, -16, 13), (18, 10, 17), (-10, 28, 9), (30, -24, 8), (-34, 14, 6))]
    elif tod == "dusk" or sun:                              # the high sun is a picture of its own (sun.png), so it can fade before the low one appears
        cx, cy, r = (2600, 1240, 74) if tod == "dusk" else (2860, 250, 58); d = np.hypot(X - cx, Y - cy); R_ = r * 5; q = d < R_; S.s[q] += (np.clip(1 - d / R_, 0, 1) ** 1.6 * .34 + B4[Y % 4, X % 4] * .04)[q]; S.ell("paper", cx, cy, r, r, .97 if tod == "day" else .82, True); S.ell("paper", cx, cy, r - 8, r - 8, 1.0 if tod == "day" else .90, True)
    g = rnd(302)
    for cx, cy, w in ((2420, 470, 210), (2960, 560, 250), (2620, 700, 180), (3060, 220, 130), (2380, 160, 170), (2700, 90, 150)): [S.ell(mat, cx + (g.random() - .5) * w * 1.6, cy + (g.random() - .5) * 16, w * (.2 + .3 * g.random()), 5 + g.random() * 7, {"night": .44, "dusk": .62, "day": .96}[tod], True) for _ in range(9)]
    if tod == "day":                                        # a few fuller clouds, lit from the right
        for cx, cy, k in ((2470, 300, 1.0), (2980, 430, 1.25), (2690, 560, .8), (2330, 620, .7)): [S.ell("day", cx + dx * k, cy + dy * k, r * k, r * .62 * k, .90, True) for dx, dy, r in ((-60, 8, 34), (-22, -8, 42), (24, -2, 38), (62, 10, 28))]; [S.ell("day", cx + dx * k + 4, cy + dy * k - 5, r * k, r * .5 * k, 1.0, True) for dx, dy, r in ((-58, 6, 28), (-20, -9, 36), (26, -3, 31), (62, 9, 21))]
    city(S, 2200, W, 1592, tod, rnd(303), ((190, 420), (120, 300), (60, 200)), (26, 30, 34), 7); [view(S, *q, tod, q[0] == STUDIO[0] + 262) for q in wins]
    for r_ in range(9):                                     # roof tiles, eaves flaring at both ends
        y = 14 + r_ * 7; ins = int((8 - r_) * 13); S.r("slate", 24 + ins, y, 2192 - 2 * ins, 7, .34 + .02 * r_); [S.r("slate", x, y, 5, 6, .46 + .02 * r_, edge=.12) for x in range(24 + ins + (r_ % 2) * 5, 2216 - ins - 6, 10)]
    S.r("slate", 128, 6, 1984, 9, .56, edge=.2); S.wood("walnut", 16, 77, 2208, 6, .5, 302); [S.poly("slate", p, .52) for p in ([(24, 77), (2, 66), (0, 60), (40, 70)], [(2216, 77), (2238, 66), (2240, 60), (2200, 70)])]
    S.r("slate", 0, 1700, W, 20, .26); [S.r("slate", x, 1702 + (x // 40) % 2 * 8, 38, 8, .34, edge=.08) for x in range(0, W, 40)]
    F, P = Layer(W, H_), Layer(W, H_)                       # F stands in front of everyone, P is the doorway frames behind them
    for t, h, fl in ROWS:
        F.wood("walnut", OX - 16, t, 16, h, .40, t, True); cuts = [SX, 1240] + {80: [1560, 1880], 440: [680], 980: [360, 680, 1560, 1880], 1340: [1740]}[t]; ce = t + (36 if h > 400 else 26)
        if t != 1340: F.wood("walnut", 2194, t, 16, h, .40, t + 1, True); F.r("ink", 2210, t, 2, h, .3)
        for x in cuts + ([2200] if t == 1340 else []):
            y0, y1 = ce - 12, t + fl; P.wood("walnut", x - 7, y0, 14, y1 - y0, .50, x + t, True, .10, .16); P.r("ink", x + 7, ce, 3, y1 - ce, .22); P.r("walnut", x - 10, y0, 20, 12, .56, edge=.16); P.r("walnut", x - 10, y1 - 12, 20, 12, .56, edge=.16)
            P.wood("walnut", x - 5, y1, 10, t + h - y1, .54, x + t + 1, True, .10, .14); P.r("ink", x + 5, y1, 1, t + h - y1, .2); P.r("ink", x - 6, y1, 1, t + h - y1, .2)
    F.wood("walnut", OX - 16, 1696, 2176, 5, .5, 303); [F.wood("walnut", OX, t + h - 3, SX - OX, 5, .44, t) or F.wood("walnut", 1240, t + h - 3, 960, 5, .44, t + 1) for t, h, _ in ROWS[:3]]
    return S, F, P
def draw(name): return stairs() if name == "stairs" else getattr(rooms_home if hasattr(rooms_home, name) else rooms_work, name)()
def lamps(R):
    """Lights in house pixels, tagged with their floor line, so they can shine through doorways."""
    ox, oy = AT[R.id]
    if R.id != "stairs": return [(oy, R.fl + oy, (cx + ox, cy + oy, rx, ry, col, k, on)) for cx, cy, rx, ry, col, k, on in R.pools]
    return [(t, t + fl, (cx + ox, cy + oy, rx, ry, col, k, on)) for cx, cy, rx, ry, col, k, on in R.pools for t, h, fl in ROWS if t <= cy + oy < t + h]
def shine(ox, oy, w, h, fl, amb, pools, day=False):
    T = Room("t", "", w, h, fl - oy); T.amb = amb; T.pools = [(cx - ox, cy - oy, rx, ry, col, k, on) for cx, cy, rx, ry, col, k, on in pools if cx + rx > ox and cx - rx < ox + w]; return T.light(day)
def make(job):
    R, near, near_day = job; ox, oy = AT[R.id]; L = []
    def lights(near, day):
        if R.id == "stairs": return np.concatenate([shine(ox, t, R.w, h, t + fl, 1.0, [p for q, _, p in near if q == t], day) for t, h, fl in ROWS])
        if R.id == "garden": R.pools = [(*q[:5], q[5] * (.15 if day else 1), q[6]) for q in R.pools]; return R.light(day) * (.86 if day else 1)
        return shine(ox, oy, R.w, R.h, oy + R.fl, 1.0, [p for q, _, p in near if q == oy], day)
    li = lights(near, False); ld = lights(near_day, True)
    for n, (lay, z) in R.layers.items():
        l = li if n in ("back",) else np.maximum(li, .9); im = render(lay, l); ys, xs = np.where(lay.a); x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1; f = f"{R.id}_{n}.png"; Image.fromarray(im[y0:y1, x0:x1]).save(f"{OUT}/{f}", optimize=True); (Image.fromarray(render(lay, ld, lamps=.80)[y0:y1, x0:x1]).save(f"{OUT}/{f[:-4]}_day.png", optimize=True) if n == "back" else None); L.append({"file": "house/" + f, "x": int(x0) + ox, "y": int(y0) + oy, "sort": z + oy if z else 0})
    sh = lambda a: [int(a[0]) + ox, int(a[1]) + oy] + [int(v) for v in a[2:]]
    return dict(id=R.id, layers=L, light=li[4::8, 4::8].astype(np.float32), day=ld[4::8, 4::8].astype(np.float32), win=[[x + ox, y + oy, w, h, sd] for x, y, w, h, sd in R.win], room=dict(id=R.id, name=R.name, x=ox, y=oy, w=R.w, h=R.h, floor=oy + R.fl, agent=R.agent), slots=[{**s, "room": R.id, "x": s["x"] + ox, "y": s["y"] + oy, "ax": s["ax"] + ox, "ay": s["ay"] + oy, "area": sh(s["area"])} for s in R.slots], solids=[sh(s) for s in R.solids],
        screens=[[k, x + ox, y + oy, w, h, z] for k, x, y, w, h, z in R.screens], leds=[sh(l) for l in R.leds], steam=[sh(l) for l in R.steam], fx=[[f[0]] + sh(f[1:]) for f in R.fx])
if __name__ == "__main__":
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); D = dict(size=[W, H_], rooms=[], layers=[], slots=[], solids=[], screens=[], leds=[], steam=[], fx=[]); lm = np.full((H_ // 8, W // 8, 3), .8, np.float32); ldm = np.full((H_ // 8, W // 8, 3), 1.0, np.float32)
    with cf.ProcessPoolExecutor(3) as ex:
        rooms = list(ex.map(draw, AT)); near = [p for R in rooms if R.id != "garden" for p in lamps(R)]; near_day = []
        for R in rooms:
            if R.id != "garden": keep = R.pools; R.pools = daylight(R.pools, R.win, R.fl); near_day += lamps(R); R.pools = keep
        parts = list(ex.map(make, [(R, near, near_day) for R in rooms])); wins = [q for p in parts for q in p["win"]] + [[STUDIO[0] + 262, STUDIO[1] + 78, 178, 186, 5]]; sunny = ex.submit(shell, "day", (), True); skies = [ex.submit(shell, t, wins) for t in ("dusk", "day")]; S, F, P = shell("night", wins); skies = dict(zip(("dusk", "day"), [q.result()[0] for q in skies]))
    for p in parts:
        D["rooms"].append(p["room"]); [D[k].extend(p[k]) for k in ("layers", "slots", "solids", "screens", "leds", "steam", "fx")]; l = p["light"]; x, y = p["room"]["x"] // 8, p["room"]["y"] // 8; h, w = min(l.shape[0], lm.shape[0] - y), min(l.shape[1], lm.shape[1] - x); lm[y:y + h, x:x + w] = l[:h, :w]; ldm[y:y + h, x:x + w] = p["day"][:h, :w]
    sx, sy = STUDIO; st = json.load(open(ROOT + "/studio/layout.json")); D["rooms"].append(dict(id="engineering", name="Engineering studio", x=sx, y=sy, w=960, h=540, floor=sy + 322, agent="engineering"))
    D["layers"] += [{"file": f"studio/{l['name']}.png", "x": l["x"] + sx, "y": l["y"] + sy, "sort": l["sort"] + sy if l["sort"] else 0} for l in st["layers"]]; D["screens"] += [[k, q[0] + sx, q[1] + sy, q[2], q[3], 408 + sy if k == "main" else 1] for k, q in st["screens"].items()]
    D["leds"] += [[a + sx, b + sy] for a, b in st["leds"]]; D["steam"] += [[st[k][0] + sx, st[k][1] + sy] for k in ("steam", "steam2")]; D["cat"] = [st["cat"][0] + sx, st["cat"][1] + sy]; D["solids"] += [[a + sx, b + sy, c, d] for a, b, c, d in SOLID]
    D["slots"] += [dict(kind=k, x=x + sx, y=y + sy, face=f, act=a, seat=s, ax=ax + sx, ay=ay + sy, anim=an, title=t, area=[ar[0] + sx, ar[1] + sy, ar[2], ar[3]], owner=o, room="engineering") for k, x, y, f, a, s, ax, ay, an, ar, t, o in SPOTS]
    a = np.asarray(Image.open(ROOT + "/studio/light.png").convert("RGB")).astype(np.float32) / 255 * 2.2; a = a[1::2, 1::2]; lm[sy // 8:sy // 8 + a.shape[0], sx // 8:sx // 8 + a.shape[1]] = a; a = np.asarray(Image.open(ROOT + "/studio/light_day.png").convert("RGB")).astype(np.float32)[1::2, 1::2] / 255 * 2.2; ldm[sy // 8:sy // 8 + a.shape[0], sx // 8:sx // 8 + a.shape[1]] = a
    D["walk"] = [[r["x"], r["floor"] + 8, r["w"], r["y"] + r["h"] - r["floor"] - 14] for r in D["rooms"] if r["id"] != "stairs"] + [[SX, t + fl + 8, 240, h - fl - 14] for t, h, fl in ROWS]; D["stairs"] = [[[x + SX, y] for x, y in f] for f in FLIGHTS]
    Image.fromarray(render(P, np.repeat(np.repeat(np.maximum(lm, .75), 8, 0), 8, 1))).save(OUT + "/frames.png", optimize=True); one = np.ones((H_, W, 3)) * .8; [Image.fromarray(render(q, np.ones((H_, W, 3)) * v)).save(f"{OUT}/sky_{t}.png", optimize=True) for t, q, v in (("dusk", skies["dusk"], .95), ("day", skies["day"], 1.25))]; Image.fromarray(render(S, one)).save(OUT + "/sky.png", optimize=True); Image.fromarray(render(F, one)).save(OUT + "/walls.png", optimize=True); D["layers"] = [{"file": "house/sky.png", "x": 0, "y": 0, "sort": -5}] + D["layers"] + [{"file": "house/frames.png", "x": 0, "y": 0, "sort": 1}, {"file": "house/walls.png", "x": 0, "y": 0, "sort": 1800}]
    a, b, c, d = SUN_AT; Image.fromarray(render(sunny.result()[0], np.ones((H_, W, 3)) * 1.25)[b:d, a:c]).save(OUT + "/sun.png", optimize=True); D["sun"] = [a, b]
    Image.fromarray((np.clip(lm / 2.6, 0, 1) * 255).astype(np.uint8)).save(OUT + "/light.png"); Image.fromarray((np.clip(ldm / 2.6, 0, 1) * 255).astype(np.uint8)).save(OUT + "/light_day.png"); D["win"] = [q[:4] for q in wins]; json.dump(D, open(OUT + "/house.json", "w"))
    im = Image.new("RGBA", (W, H_)); [im.alpha_composite(Image.open(f"{ROOT}/{l['file']}").convert("RGBA"), (l["x"], l["y"])) for l in sorted(D["layers"], key=lambda l: l["sort"])]; im.convert("RGB").save(".tmp/house.png"); dy = Image.new("RGBA", (W, H_)); [dy.alpha_composite(Image.open(f"{ROOT}/{l['file'][:-4]}_day.png" if os.path.exists(f"{ROOT}/{l['file'][:-4]}_day.png") else f"{ROOT}/{l['file']}").convert("RGBA"), (l["x"], l["y"])) for l in sorted(D["layers"], key=lambda l: l["sort"])]; dy.convert("RGB").resize((W // 2, H_ // 2), Image.BOX).save(".tmp/house_day.png"); im.convert("RGB").resize((W // 2, H_ // 2), Image.BOX).save(".tmp/house_half.png"); print("HOUSE rooms", len(D["rooms"]), "layers", len(D["layers"]), "slots", len(D["slots"]), "screens", len(D["screens"]))
