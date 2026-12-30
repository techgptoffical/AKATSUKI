"""Starts the finished program again and again with an empty graphics cache, as on the first start of a new version: start_test.py <folder> <seconds> [lanes]
Every start has its own data folder, so the owner's data is never touched. Prints how often it ended well, how often it crashed and how long a start took."""
import subprocess, os, sys, time, shutil, threading, collections
from pathlib import Path
E = str(Path(sys.argv[1]).resolve() / "AKATSUKI.exe"); end = time.time() + float(sys.argv[2]); T = Path(".tmp/start").resolve(); n = collections.Counter(); took = []
def lane(i):
    a = T / f"{Path(sys.argv[1]).name}{i}"
    while time.time() < end:
        shutil.rmtree(a, ignore_errors=True); (a / "data").mkdir(parents=True); t = time.time(); f = open(a / "log.txt", "w")
        try: c = subprocess.run([E, "--position", "0,1050", "--", "--tour", str(a / "pics"), "quiet"], env={**os.environ, "APPDATA": str(a / "data")}, stdout=f, stderr=subprocess.STDOUT, timeout=45).returncode & 0xffffffff
        except subprocess.TimeoutExpired: c = -1
        f.close(); n["good" if c == 0 else "no answer" if c == -1 else hex(c)] += 1
        if c == 0: took.append(time.time() - t)
L = [threading.Thread(target=lane, args=(i,)) for i in range(int(sys.argv[3]) if len(sys.argv) > 3 else 2)]; [t.start() for t in L]; [t.join() for t in L]
print("STARTS", sys.argv[1], sum(n.values()), dict(n), "%.1f s each" % (sum(took) / max(len(took), 1)), "PASS" if set(n) == {"good"} else "FAIL"); sys.exit(set(n) != {"good"})
