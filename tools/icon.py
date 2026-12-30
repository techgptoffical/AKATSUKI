"""Original app icon: a low sun over a horizon line, the same mark as in the app's top bar."""
from PIL import Image, ImageDraw
from pathlib import Path
O = Path(__file__).resolve().parents[1] / "game"; S = 1024; im = Image.new("RGBA", (S, S)); d = ImageDraw.Draw(im)
d.rounded_rectangle((32, 32, 992, 992), 200, fill="#12151b", outline="#353a42", width=16)
d.pieslice((272, 300, 752, 780), 180, 360, fill="#c23a50"); d.rounded_rectangle((192, 556, 832, 604), 24, fill="#e8dcc8"); d.rounded_rectangle((312, 676, 712, 712), 18, fill="#6b7078")
im.resize((256, 256), Image.LANCZOS).save(O / "icon.png"); im.save(O / "icon.ico", sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
