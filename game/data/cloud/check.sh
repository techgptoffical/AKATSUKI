#!/usr/bin/env bash
# Written by AKATSUKI. Finds out what kind of project this is, then installs, builds and tests it and takes screenshots of web pages.
# The last line it prints is a report the cloud engine reads. Everything is also kept in akatsuki-out/.
set -u
OUT="$PWD/akatsuki-out"; mkdir -p "$OUT/logs" "$OUT/screenshots"; : > "$OUT/steps.tsv"
PY="${PY:-$(command -v python3 || command -v python)}"; CHROME="${CHROME:-$(command -v google-chrome || command -v chromium || true)}"
step() { # name, seconds allowed, command
  local name="$1" limit="$2" log="$OUT/logs/$(echo "$1" | tr -c 'A-Za-z0-9\n' '-').txt" t=$SECONDS code
  echo "== $name"; timeout "$limit" bash -c "$3" > "$log" 2>&1; code=$?
  [ $code = 124 ] && echo "Stopped after $limit seconds" >> "$log"
  tail -n 40 "$log"; printf '%s\t%s\t%s\t%s\n' "$name" "$code" "$((SECONDS - t))" "$log" >> "$OUT/steps.tsv"; return $code
}
has() { [ -n "$(find . \( -name node_modules -o -name .git -o -name akatsuki-out -o -name .github -o -name .venv \) -prune -o -type f -name "$1" -print 2>/dev/null | head -1)" ]; }
script() { node -e 'const s=(JSON.parse(require("fs").readFileSync("package.json","utf8")).scripts||{})[process.argv[1]]||"";process.exit(s&&!s.includes("no test specified")?0:1)' "$1" 2>/dev/null; }

if [ -f package.json ]; then
  if step "Install packages" 420 'if [ -f package-lock.json ]; then npm ci --no-audit --no-fund || npm install --no-audit --no-fund; else npm install --no-audit --no-fund; fi'; then
    for s in typecheck lint build test; do script $s && step "npm run $s" 300 "CI=1 npm run $s"; done
  fi
fi
if has '*.py'; then
  step "Python syntax" 60 "'$PY' - <<'P'
import ast,pathlib,sys
bad=0
for f in pathlib.Path('.').rglob('*.py'):
    if any(p in ('node_modules','.venv','akatsuki-out') for p in f.parts): continue
    try: ast.parse(f.read_text(encoding='utf8'),str(f))
    except (SyntaxError,UnicodeDecodeError) as e: bad+=1; print(f,e)
sys.exit(bad>0)
P"
  if [ -f requirements.txt ]; then step "Python packages" 420 "'$PY' -m venv --system-site-packages .venv && . .venv/bin/activate && pip install -q -r requirements.txt" && PY="$PWD/.venv/bin/python"; fi
  if has 'test_*.py' || has '*_test.py'; then
    if grep -rqE '^(import|from) pytest' --include='*.py' --exclude-dir=node_modules --exclude-dir=.venv .; then step "Python tests" 300 "'$PY' -m pip install -q pytest --break-system-packages; '$PY' -m pytest -q"
    else step "Python tests" 300 "'$PY' - <<'P'
import pathlib,subprocess,sys
bad=0; n=0
for f in sorted(set(pathlib.Path('.').rglob('test_*.py'))|set(pathlib.Path('.').rglob('*_test.py'))):
    if any(p in ('node_modules','.venv','akatsuki-out') for p in f.parts): continue
    n+=1; print('##',f,flush=True)
    import os; e=dict(os.environ); e['PYTHONPATH']=os.pathsep.join([os.getcwd(),str(f.parent.resolve()),str(f.parent.parent.resolve())])
    r=subprocess.run([sys.executable,'-m','unittest','-v',f.stem],cwd=f.parent,env=e,stdout=sys.stdout,stderr=subprocess.STDOUT); bad+=r.returncode!=0
print(n,'test files'); sys.exit(bad>0)
P"; fi
  fi
fi
[ -f go.mod ] && step "Go build and tests" 400 'go build ./... && go test ./...'
[ -f Cargo.toml ] && step "Rust build and tests" 600 'cargo test --quiet'
[ -f pom.xml ] && step "Maven tests" 600 'mvn -q -B test'
if [ -f gradlew ]; then step "Gradle tests" 600 'bash ./gradlew test'; fi
if has '*.sln' || has '*.csproj'; then step ".NET build and tests" 500 'dotnet build && dotnet test --no-build'; fi
if [ ! -f package.json ] && has '*.js'; then step "JavaScript syntax" 90 'bad=0; while IFS= read -r f; do node --check "$f" || bad=1; done < <(find . \( -name node_modules -o -name .git -o -name akatsuki-out -o -name .github \) -prune -o -type f -name "*.js" -print); exit $bad'
  if has '*.test.js'; then step "JavaScript tests" 200 'node --test'; fi
fi

SITE=""; for d in . dist build out public; do [ -f "$d/index.html" ] && { SITE="$d"; [ "$d" != . ] && break; }; done
if [ -n "$SITE" ]; then
  step "Links and page structure" 60 "cd '$SITE' && '$PY' - <<'P'
import html.parser,pathlib,sys,urllib.parse
bad=[]
class H(html.parser.HTMLParser):
    def __init__(s,f): super().__init__(); s.f=f; s.ids=set(); s.title=False; s.view=False
    def handle_starttag(s,t,a):
        a=dict(a); s.title|=t=='title'; s.view|=t=='meta' and a.get('name')=='viewport'
        if a.get('id') in s.ids: bad.append(f'{s.f}: the id {a[\"id\"]} is used twice')
        if a.get('id'): s.ids.add(a['id'])
        u=a.get('src') or (a.get('href') if t in ('a','link') else None)
        if not u or ':' in u or u.startswith(('#','//')): return
        p=urllib.parse.unquote(u.split('#')[0].split('?')[0]); q=pathlib.Path('.')/p.lstrip('/') if p.startswith('/') else s.f.parent/p
        if p and not (q.is_file() or (q/'index.html').is_file()): bad.append(f'{s.f}: {u} does not exist')
for f in pathlib.Path('.').rglob('*.html'):
    if any(p in ('node_modules','akatsuki-out','.github') for p in f.parts): continue
    h=H(f); h.feed(f.read_text(encoding='utf8',errors='replace'))
    if not h.title: bad.append(f'{f}: no title')
    if not h.view: bad.append(f'{f}: no viewport setting, so it will not fit phones')
print('\n'.join(bad) or 'All pages are sound'); sys.exit(bool(bad))
P"
  if [ -n "$CHROME" ]; then
    PORT=${PORT:-8123}; "$PY" -m http.server $PORT --bind 127.0.0.1 --directory "$SITE" > "$OUT/logs/server.txt" 2>&1 & SRV=$!; sleep 1
    export CHROME PORT OUT
    step "Open in Chrome" 120 'set -e; for v in desktop:1280,800 phone:500,900; do
      "$CHROME" --headless=new --disable-gpu --no-sandbox --hide-scrollbars --no-first-run --user-data-dir="$OUT/chrome" --window-size="${v#*:}" --virtual-time-budget=6000 --enable-logging=stderr --screenshot="$OUT/screenshots/${v%%:*}.png" "http://127.0.0.1:$PORT/" 2> "$OUT/logs/chrome.txt" >/dev/null
      [ -s "$OUT/screenshots/${v%%:*}.png" ]; echo "Photographed: ${v%%:*}"
      if grep -E "CONSOLE.*(Uncaught|Failed to load resource|Error)" "$OUT/logs/chrome.txt" | grep -v favicon; then echo "The page reports errors"; exit 1; fi; done'
    kill $SRV 2>/dev/null; rm -rf "$OUT/chrome"
  fi
fi

"$PY" - "$OUT" <<'P'
import json,pathlib,re,sys
out=pathlib.Path(sys.argv[1]); steps=[]
for l in (out/'steps.tsv').read_text(encoding='utf8').splitlines():
    n,c,s,f=l.split('\t'); name=re.split(r'[\\/]',f)[-1]; t=(out/'logs'/name).read_text(encoding='utf8',errors='replace').strip().splitlines(); ok=c=='0'
    steps.append({'name':n,'ok':ok,'secs':int(s),'tail':'\n'.join(x[:300] for x in t[-(8 if ok else 60):])[-(500 if ok else 5000):]})
r={'steps':steps,'ok':bool(steps) and all(s['ok'] for s in steps),'tested':bool(steps),'screenshots':sorted(p.name for p in (out/'screenshots').glob('*.png') if p.stat().st_size)}
(out/'report.json').write_text(json.dumps(r,indent=1),encoding='utf8'); (out/'steps.tsv').unlink(); print('AKATSUKI_REPORT '+json.dumps(r),flush=True); sys.exit(0 if r['ok'] or not steps else 1)
P
