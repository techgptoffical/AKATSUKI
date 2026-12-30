"""Cat animation and the 3x5 terminal font."""
import sys, os, math, json
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from px import *
OUT = sys.argv[1]; W, HT = 64, 44; fr = []
def cat(i, awake):
    L = Layer(W, HT); b = .6 * math.sin(i / 8 * 2 * math.pi)
    if not awake:
        L.ell("paper", 32, 32, 19, 9 + b, .46, ball=.24); L.ell("leather", 40, 28, 9, 5 + b, .52, ball=.2); L.ell("ink", 27, 27, 6, 3, .8); L.ell("paper", 18, 33, 8, 6.4, .50, ball=.2); L.poly("leather", [(11, 30), (12, 23), (17, 28)], .5); L.poly("ink", [(19, 28), (24, 23), (25, 30)], .8); L.line("ink", [(13, 34), (15, 35), (16, 34)], .3); L.line("ink", [(20, 34), (22, 35), (23, 34)], .3); L.dots("crimson", [(18, 36)], .7)
        L.line("leather", [(50, 34), (46, 39), (34, 40), (26 - (i % 8 == 5) * 2, 39 - (i % 8 == 5))], .56, 4); L.line("leather", [(49, 33), (45, 37), (34, 38)], .72)
    else:
        L.ell("paper", 36, 32, 14, 9, .46, ball=.24); L.ell("leather", 42, 28, 8, 6, .5, ball=.2); L.poly("paper", [(20, 40), (22, 22), (32, 22), (34, 40)], .50); L.ell("paper", 25, 17, 9, 8, .56, ball=.2); L.poly("leather", [(17, 14), (17, 4), (24, 10)], .5); L.poly("ink", [(27, 10), (33, 4), (33, 14)], .8); L.r("paper", 21, 38, 5, 4, .66); L.r("paper", 28, 38, 5, 4, .60)
        blink = i == 3; [L.r("ink", x, 17, 3, 1, .1) if blink else (L.r("amber", x, 15, 3, 4, .72, True), L.r("ink", x + 1, 15, 1, 4, .1)) for x in (20, 27)]; L.dots("crimson", [(24, 20), (25, 20)], .7); L.line("ink", [(22, 22), (24, 23), (27, 22)], .35); t = round(3 * math.sin(i / 8 * 2 * math.pi)); L.line("leather", [(48, 38), (55, 36), (58, 28), (56 + t, 20)], .56, 4)
    im = render(L, np.ones((HT, W, 3)) * np.array([1.06, .96, .86]), .5, .1); p = np.pad(L.a, 1); o = ~L.a & (p[1:-1, :-2] | p[1:-1, 2:] | p[:-2, 1:-1] | p[2:, 1:-1]); im[o] = (12, 9, 12, 255); return Image.fromarray(im)
S = Image.new("RGBA", (W * 8, HT * 2)); [S.paste(cat(i, r == 1), (i * W, r * HT)) for r in range(2) for i in range(8)]; S.save(f"{OUT}/cat.png")
F = dict(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", "25755 65656 34443 65556 74647 74644 34553 55755 72227 11152 55655 44447 57755 65555 25552 65644 25563 65655 34216 72222 55557 55552 55775 55255 55222 71247 25552 26227 61247 61216 55711 74616 34757 71122 75757 75716".split()))
F.update({".": "00002", ",": "00024", ":": "02020", "-": "00700", "_": "00007", "/": "11244", "(": "24442", ")": "21112", "[": "64446", "]": "31113", "=": "07070", "+": "02720", "*": "05250", "#": "57575", '"': "55000", "'": "22000", "!": "22202", "?": "61202", ">": "42124", "<": "12421", "%": "51245", "$": "36236", "@": "75747", "&": "25253", "|": "22222", ";": "02024", "{": "32623", "}": "62326"})
im = np.zeros((6 * 5, 16 * 3, 4), np.uint8)
for ch, g in F.items():
    k = ord(ch) - 32; k = k - 6 * 16 + 96 if k < 96 else k; cx, cy = k % 16 * 3, k // 16 * 5
    for y, r in enumerate(g): [im.__setitem__((cy + y, cx + x), 255) for x in range(3) if int(r) >> (2 - x) & 1]
Image.fromarray(im).save(f"{OUT}/font.png"); print("EXTRAS ok")
