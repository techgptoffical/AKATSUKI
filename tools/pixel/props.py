"""Things people hold or use that the character sheets leave out. python tools/pixel/props.py"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from px import *
def laptop():
    """Open laptop on the lap, seen from the front: the back of the lid, a glow over its edge, the base under it."""
    L = Layer(44, 24); L.poly("ink", [(4, 19), (40, 19), (42, 22), (2, 22)], .55); L.r("steel", 2, 21, 40, 2, .42); L.r("steel", 5, 19, 34, 1, .72)
    L.poly("steel", [(6, 4), (38, 4), (40, 19), (4, 19)], .50); L.poly("steel", [(7, 5), (37, 5), (38, 12), (6, 12)], .58); L.r("steel", 6, 3, 32, 1, .90); L.r("cool", 7, 2, 30, 1, .80, True); L.r("cool", 10, 1, 24, 1, .52, True)
    L.poly("cool", [(22, 8), (26, 12), (22, 16), (18, 12)], .82, True); L.poly("cool", [(22, 10), (24, 12), (22, 14), (20, 12)], .55, True); return L
def popcorn():
    L = Layer(44, 24); g = rnd(4); [L.ell("amber" if g.random() < .35 else "paper", 9 + g.random() * 26, 7 + g.random() * 5, 2.6, 2.2, .60 + g.random() * .16, ball=.2) for _ in range(34)]
    L.poly("crimson", [(5, 11), (39, 11), (33, 23), (11, 23)], .56); [L.poly("paper", [(x, 11), (x + 4, 11), (22 + (x + 4 - 22) * .66, 23), (22 + (x - 22) * .66, 23)], .64) for x in (9, 17, 25, 33)]; L.r("paper", 5, 11, 34, 1, .74); return L
def bento():
    L = Layer(44, 24); L.r("ink", 5, 10, 34, 13, .34, edge=.2); L.r("crimson", 5, 10, 34, 2, .62); L.r("paper", 8, 12, 13, 7, .90); L.dots("crimson", [(14, 15), (15, 15), (14, 16), (15, 16)], .6); L.r("leaf", 23, 12, 6, 7, .62); L.ell("amber", 33, 15, 3, 2.4, .72, ball=.2); L.r("leather", 23, 16, 6, 3, .5); L.line("walnut", [(3, 21), (30, 9)], .8); return L
def pieces():
    L = Layer(44, 24); L.wood("oak", 5, 15, 34, 7, .56, 3); L.r("walnut", 5, 21, 34, 2, .4)
    for i, x in enumerate((8, 14, 20, 26, 32)): m, v = ("paper", .84) if i % 2 else ("ink", .5); L.r(m, x, 14, 5, 2, v); L.r(m, x + 1, 9 + i % 3, 3, 5, v, edge=.15); L.ell(m, x + 2, 8 + i % 3, 1.8, 1.8, v + .08)
    return L
def noodles():
    L = Layer(44, 24); L.poly("slate", [(8, 12), (36, 12), (31, 21), (13, 21)], .62); L.r("slate", 16, 21, 12, 2, .4); L.r("crimson", 9, 14, 26, 1, .62); L.ell("amber", 22, 11, 13, 3, .74); [L.line("paper", [(12 + i * 4, 11), (15 + i * 4, 10)], .86) for i in range(5)]; L.ell("paper", 27, 10, 3, 1.6, .92); L.dots("leaf", [(16, 10), (18, 12), (24, 12)], .7); L.line("walnut", [(28, 11), (39, 3)], .78); L.line("walnut", [(30, 11), (41, 4)], .7); return L
for f in (laptop, popcorn, bento, pieces, noodles): Image.fromarray(render(f(), np.ones((24, 44, 3)), .5, .1)).save(f"game/assets/pixel/prop_{f.__name__}.png", optimize=True)
print("PROPS ok")
