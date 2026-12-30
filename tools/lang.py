"""Builds game/data/lang/hi.json and hi_Latn.json from tools/lang/*.txt. One text per line: English | Hindi | Hinglish.
{1}, {2} stand for the changing parts. Reports texts that no longer exist in the program and parts that got lost."""
import json, re, sys, glob
from pathlib import Path
R = Path(__file__).resolve().parent.parent; hi, la, bad = {}, {}, 0
src = "\n".join(p.read_text(encoding="utf8") for p in [*R.glob("game/scripts/**/*.gd"), *R.glob("game/data/*.json"), *R.glob("game/data/cloud/worker.js"), *R.glob("game/assets/pixel/house/house.json")]).replace('\\"', '"')
for f in sorted((R / "tools/lang").glob("*.txt")):
    free = False
    for n, l in enumerate(f.read_text(encoding="utf8").splitlines(), 1):
        if l.startswith("#"): free = "composed" in l; continue
        if not l.strip(): continue
        p = [x.strip() for x in l.split(" | ")]
        if len(p) != 3: print(f"{f.name}:{n} has {len(p)} columns: {l[:80]}"); bad += 1; continue
        k, a, b = (x.replace("\\n", "\n") for x in p); parts = len(re.findall(r"%[sd]", k))
        for v in (a, b):
            used = {int(x) for x in re.findall(r"\{(\d)\}", v)}
            if used - set(range(1, parts + 1)) or (parts and not used): print(f"{f.name}:{n} wrong parts {used} of {parts}: {k[:70]}"); bad += 1
            if re.search(r"%[sd]", v): print(f"{f.name}:{n} %s left: {v[:70]}"); bad += 1
        if k in hi: print(f"{f.name}:{n} twice: {k[:70]}"); bad += 1
        if not free and p[0] not in src and not all(x in src or x[:1].lower() + x[1:] in src for x in re.split(r"%[sd]", p[0]) if len(x.strip()) > 2): print(f"{f.name}:{n} not in the program: {k[:90]}"); bad += 1
        hi[k] = a; la[k] = b
O = R / "game/data/lang"; O.mkdir(exist_ok=True)
for n, d in (("hi", hi), ("hi_Latn", la)): (O / f"{n}.json").write_text(json.dumps(d, ensure_ascii=False, indent=0), encoding="utf8")
print("LANG", len(hi), "texts,", bad, "faults"); sys.exit(bool(bad))
