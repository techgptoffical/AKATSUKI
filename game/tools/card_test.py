"""The desktop card on the real screen: are the figure and the buttons really there for Windows, and does a click on Allow arrive? Never uses the mouse."""
import subprocess, ctypes, time, sys, pathlib
from ctypes import wintypes as w
R = pathlib.Path(__file__).resolve().parents[2]; ctypes.windll.shcore.SetProcessDpiAwareness(2); u = ctypes.WinDLL("user32"); g = ctypes.windll.gdi32; fails = []
u.WindowFromPoint.argtypes = [w.POINT]; u.WindowFromPoint.restype = w.HWND; u.GetAncestor.argtypes = [w.HWND, w.UINT]; u.GetAncestor.restype = w.HWND; u.FindWindowW.restype = w.HWND; g.CreateRectRgn.restype = w.HRGN; u.GetWindowRgn.argtypes = [w.HWND, w.HRGN]; g.PtInRegion.argtypes = [w.HRGN, ctypes.c_int, ctypes.c_int]
L = open(R / ".tmp/card.log", "wb"); P = subprocess.Popen(sys.argv[1:], stdout=L, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL); h = None; t = time.time()
E32 = ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM); u.EnumWindows.argtypes = [E32, w.LPARAM]; u.GetWindowTextW.argtypes = [w.HWND, w.LPWSTR, ctypes.c_int]; u.IsWindowVisible.argtypes = [w.HWND]; u.GetWindowRect.argtypes = [w.HWND, ctypes.c_void_p]
def find():
    out = []
    def f(x, _):
        b = ctypes.create_unicode_buffer(200); u.GetWindowTextW(x, b, 200)
        if b.value.startswith("AKATSUKI, ") and u.IsWindowVisible(x): out.append(x)
        return True
    u.EnumWindows(E32(f), 0); return out[0] if out else None
while not h and time.time() - t < 20: h = find(); time.sleep(.05)
def ok(c, s): print("ok  " if c else "FAIL", s); c or fails.append(s)
ok(h, "Windows shows the card")
if h:
    time.sleep(1.2); r = w.RECT(); u.GetWindowRect(h, ctypes.byref(r)); rg = g.CreateRectRgn(0, 0, 0, 0); kind = u.GetWindowRgn(h, rg); W, H = r.right - r.left, r.bottom - r.top; k = W / 430
    shown = lambda x, y: kind == 0 or bool(g.PtInRegion(rg, int(x * k), int(y * k)))
    hit = lambda x, y: u.GetAncestor(u.WindowFromPoint(w.POINT(int(r.left + x * k), int(r.top + y * k))), 2) == h
    print("     window", (r.left, r.top, W, H), "screen", (u.GetSystemMetrics(0), u.GetSystemMetrics(1)), "region", kind)
    ok(shown(356, 230), "Windows draws the figure"); ok(shown(230, 290), "Windows draws the Allow button"); ok(hit(230, 290), "a click there reaches the card"); ok(not hit(150, 40), "a click above the card reaches the program underneath")
    u.PostMessageW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM]; done = 0; t = time.time()
    while done < 3 and time.time() - t < 14:          # move, press, release, held as long as people hold: to this window only
        for x in (R / ".tmp/card.log").read_text(encoding="utf8", errors="replace").splitlines():
            if x.startswith("CARDAT %d " % done):
                at = (int(int(x.split()[3]) * k) << 16) | int(int(x.split()[2]) * k)
                h = find() or h          # an earlier part may have closed its own card
                print("     sent", done, "at", round(time.time() - t, 1), "s, window", bool(u.IsWindowVisible(h)));
                for m, a, z in ((0x200, 0, .05), (0x201, 1, (.02, .12, .4)[done]), (0x202, 0, .05)): u.PostMessageW(h, m, a, at); time.sleep(z)
                done += 1; break
        time.sleep(.05)
try: P.wait(timeout=15)
except subprocess.TimeoutExpired: subprocess.run(["taskkill", "/T", "/F", "/PID", str(P.pid)], capture_output=True); fails.append("did not end")          # only the app this test started
L.close(); o = (R / ".tmp/card.log").read_text(encoding="utf8", errors="replace"); l = [x for x in o.splitlines() if x.startswith(("TOUR", "FAIL", "CARD", "SCRIPT ERROR"))]; print("\n".join(l)); ok(any("result=PASS" in x for x in l), "the app's own part")
print("CARD TEST", "PASS" if not fails else "FAIL")
