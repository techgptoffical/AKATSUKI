#!/usr/bin/env bash
# Builds build/AKATSUKI, then build/release: a zip, an installer (needs Inno Setup 6) and SHA256.txt. The release never contains the optional
# characters folder. Your own copy in build/AKATSUKI gets it when there is one.
set -e; cd "$(dirname "$0")/.."; . tools/env.sh
A=${OUT:-build/AKATSUKI}; mkdir -p $A; bash tools/helper/build.sh | tail -1; cp build/helper/AkatsukiHelper.exe $A/      # OUT=folder builds elsewhere, for when the app is open
timeout 110 "$GD" --headless --path game --export-release Windows ../$A/AKATSUKI.exe >.tmp/export.log 2>&1 || { tail -20 .tmp/export.log; exit 1; }
grep -E '^(ERROR|SCRIPT ERROR)' .tmp/export.log | sort -u | head || true
cp docs/USER_GUIDE.md $A/README.md; cp docs/CHARACTERS.md $A/CHARACTERS.md; cp docs/THIRD_PARTY.txt $A/THIRD_PARTY.txt
python - $A <<'P'
import zipfile, json, shutil, re, sys
from pathlib import Path
A = Path(sys.argv[1]); V = re.search(r'config/version="([^"]+)"', Path("game/project.godot").read_text(encoding="utf8"))[1]; names = list(json.loads(Path("characters/names.json").read_text(encoding="utf8")).values()) if Path("characters/names.json").exists() else []
for f in ["AKATSUKI.exe", "AKATSUKI.pck", "AkatsukiHelper.exe"]:
    b = (A / f).read_bytes().lower(); hit = [n for n in names if len(n) > 4 and (n.lower().encode() in b or n.lower().encode("utf-16-le") in b)]
    print(f, len(b), "character names inside:", hit)
    assert not hit
src = [p for p in list(Path("game").rglob("*.gd")) + list(Path("game/data").rglob("*.json")) + [Path("docs/USER_GUIDE.md"), Path("docs/CHARACTERS.md")] if "tools" not in p.parts or p.name in ("tour.gd", "perf.gd")]
hit = [(str(p), n) for p in src for n in names if len(n) > 4 and re.search(r"\b" + n + r"\b", p.read_text(encoding="utf8"), re.I)]; print("names in sources:", hit); assert not hit
Z = Path(f"build/release/AKATSUKI-{V}-windows.zip"); shutil.rmtree("build/release", ignore_errors=True); Z.parent.mkdir(parents=True); S = Path(".tmp/stage"); shutil.rmtree(S, ignore_errors=True); S.mkdir(parents=True)
with zipfile.ZipFile(Z, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for f in ["AKATSUKI.exe", "AKATSUKI.pck", "AkatsukiHelper.exe", "README.md", "CHARACTERS.md", "THIRD_PARTY.txt"]: z.write(A / f, "AKATSUKI/" + f); shutil.copy(A / f, S / f)
    z.write("LICENSE", "AKATSUKI/LICENSE.txt")
(S / "version").write_text(V)
if names: shutil.copytree("characters", A / "characters", dirs_exist_ok=True)
P
[ -f characters/logo.ico ] && python tools/exe_icon.py $A/AKATSUKI.exe characters/logo.ico      # the owner's copy only, after the public zip was made
I=$(ls "/c/Program Files (x86)/Inno Setup 6/ISCC.exe" "$(cygpath -u "$LOCALAPPDATA")/Programs/Inno Setup 6/ISCC.exe" 2>/dev/null | head -1)
[ -n "$I" ] && MSYS2_ARG_CONV_EXCL='*' "$I" /Q "/DV=$(cat .tmp/stage/version)" "/DFROM=$(cygpath -w "$PWD/.tmp/stage")" "/DTO=$(cygpath -w "$PWD/build/release")" "$(cygpath -w installer/akatsuki.iss)" || echo "No installer: Inno Setup 6 was not found or reported a fault."
(cd build/release && sha256sum *.zip *.exe > SHA256.txt; ls -la; cat SHA256.txt)
