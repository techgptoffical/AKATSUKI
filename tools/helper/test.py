"""Checks the desktop helper: read-only abilities and hard limits. --act also opens and uses Notepad for real."""
import json, subprocess, sys, os, time, threading, queue, zipfile, pathlib
R = pathlib.Path(__file__).resolve().parents[2]; T = R / ".tmp/helper"; T.mkdir(parents=True, exist_ok=True); fails = []; n = 0
P = subprocess.Popen([str(R / "build/helper/AkatsukiHelper.exe")], stdin=subprocess.PIPE, stdout=subprocess.PIPE, env={**os.environ, "AKATSUKI_ROOTS": str(R / ".tmp")}); q = queue.Queue(); ev = []
def rd():
    for l in P.stdout: d = json.loads(l); (ev.append(d) if "event" in d else q.put(d))
threading.Thread(target=rd, daemon=True).start(); k = 0
def do(op, **a):
    global k; k += 1; t = time.time(); P.stdin.write((json.dumps({"id": k, "op": op, **a}) + "\n").encode()); P.stdin.flush(); r = q.get(timeout=60); r["took"] = round((time.time() - t) * 1000); return r
def ok(c, w):
    global n; n += 1; print("ok  " if c else "FAIL", w); c or fails.append(w)
r = do("ping"); ok(r["ok"], "answers"); r = do("apps"); ok(len(r["apps"]) > 20, f"knows {len(r['apps'])} apps from the Start menu"); r = do("windows"); ok(len(r["windows"]) > 0, f"sees {len(r['windows'])} windows in {r['took']} ms")
for u in ["http://example.com", "file:///C:/Windows", "javascript:alert(1)"]: ok(not do("open", target=u, url=True)["ok"], "refuses link " + u)
ok(not do("open", target=r"C:\Windows\System32\cmd.exe")["ok"], "does not start a program by path"); ok(not do("open", target="zzqx nothing")["ok"], "says when an app does not exist")
for p in [r"C:\Windows\win.ini", r"Documents\..\..\..\Windows\win.ini", r"C:\Users\Public", str(pathlib.Path.home() / ".ssh")]: ok(not do("files", action="list", path=p)["ok"], "keeps out of " + p)
ok(do("files", action="list", path="Documents")["ok"], "lists Documents"); a = T / "a.txt"; a.write_text("नमस्ते hello", "utf8"); (T / "b").mkdir(exist_ok=True); [x.unlink() for x in (T / "b").iterdir()]
ok("नमस्ते" in do("read", path=str(a))["text"], "reads text, Hindi included"); r = do("files", action="move", path=str(a), to=str(T / "b")); ok(r["ok"] and (T / "b/a.txt").exists(), "moves a file"); a.write_text("x"); ok(not do("files", action="move", path=str(a), to=str(T / "b"))["ok"], "never overwrites"); ok(do("files", action="trash", path=str(a))["ok"] and not a.exists(), "deletes to the Recycle Bin")
(T / "x.bat").write_text("echo"); ok(not do("files", action="open", path=str(T / "x.bat"))["ok"], "does not open scripts")
with zipfile.ZipFile(T / "d.docx", "w") as z: z.writestr("word/document.xml", "<w:document><w:p><w:t>Quarterly plan</w:t></w:p><w:p><w:t>Budget &amp; team</w:t></w:p></w:document>")
ok("Budget & team" in do("read", path=str(T / "d.docx"))["text"], "reads Word files")
from PIL import Image, ImageDraw, ImageFont
i = Image.new("RGB", (900, 400), "white"); ImageDraw.Draw(i).text((40, 60), "Invoice number 4821 is due on Friday", fill="black", font=ImageFont.truetype("arial.ttf", 40)); i.save(T / "p.pdf"); i.save(T / "p.png")
for f in ("p.pdf", "p.png"): r = do("read", path=str(T / f)); ok("4821" in r.get("text", ""), f"reads {f} on this PC in {r['took']} ms: {r['text'][:60]!r}")
for w in (0, 3): r = do("hear", path=str(R / f".tmp/ovh/v{w}.wav")); print("     offline ear", w, r.get("text"), r.get("sure"), r["took"], "ms")
if "--act" in sys.argv:
    do("begin", who="Desktop"); r = do("open", target="notepad"); ok(r["ok"], f"opens Notepad, {r.get('ms')} ms to launch"); time.sleep(2.5); r = do("look", title="notepad", ocr=True); ok(r["ok"] and len(r["elements"]) > 3, f"sees {len(r.get('elements', []))} controls and {len(r.get('text', []))} lines in {r['ms']} ms"); print("    ", r["window"], [e["type"] + ":" + e["name"] for e in r["elements"]][:12])
    e = [e for e in r["elements"] if e["type"] in ("Document", "Edit")]; do("key", keys="ctrl+n"); time.sleep(.8); r = do("look", title="notepad"); e = [e for e in r["elements"] if e["type"] in ("Document", "Edit")]; ok(bool(e) and do("click", element=e[0]["n"])["ok"], "moves the pointer and clicks the page"); ok(do("type", text="Typed by Desktop. नमस्ते!")["ok"], "types"); time.sleep(.4)
    r = do("look", title="notepad", ocr=True); ok(any("Desktop" in x["t"] for x in r["text"]), "reads back what it typed"); do("shot", path=str(T / "act.png")); do("end")
    P.stdin.write(b'{"id":999,"op":"halt"}\n'); P.stdin.flush(); q.get(timeout=5); ok(not do("click", x=500, y=500)["ok"], "does nothing after an emergency stop")
print("EVENTS", ev[:4]); print("HELPER checks", n, "fails", fails); P.stdin.close(); time.sleep(.5); ok(P.poll() is not None, "ends with the app"); sys.exit(bool(fails))
