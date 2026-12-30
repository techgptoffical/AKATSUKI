class_name Lang
extends Translation
## The language of the whole app. The code keeps its English texts; they are looked up here on their way to the screen, also when they contain
## names and numbers: "%d agents are working" is one entry and {1} stands for the first changing part. What people and agents write is never touched.
## English, Hindi and Hinglish come with the app (data/lang, made by tools/lang.py). Any other language can be made once by a connected free model.
const OWN := {"en": "English", "hi": "हिन्दी", "hi_Latn": "Hinglish"}
const MORE := {"ar": "العربية", "bn": "বাংলা", "de": "Deutsch", "es": "Español", "fa": "فارسی", "fr": "Français", "gu": "ગુજરાતી", "id": "Bahasa Indonesia", "it": "Italiano", "ja": "日本語", "kn": "ಕನ್ನಡ", "ko": "한국어", "ml": "മലയാളം", "mr": "मराठी",
	"ne": "नेपाली", "pa": "ਪੰਜਾਬੀ", "pt": "Português", "ru": "Русский", "ta": "தமிழ்", "te": "తెలుగు", "tr": "Türkçe", "ur": "اردو", "vi": "Tiếng Việt", "zh_Hans": "简体中文"}
const ENGLISH := {"en": "English", "hi": "Hindi in Devanagari letters", "hi_Latn": "Hinglish, everyday Hindi in Latin letters", "ar": "Arabic", "bn": "Bengali", "de": "German", "es": "Spanish", "fa": "Persian", "fr": "French", "gu": "Gujarati", "id": "Indonesian", "it": "Italian",
	"ja": "Japanese", "kn": "Kannada", "ko": "Korean", "ml": "Malayalam", "mr": "Marathi", "ne": "Nepali", "pa": "Punjabi in Gurmukhi letters", "pt": "Portuguese", "ru": "Russian", "ta": "Tamil", "te": "Telugu", "tr": "Turkish", "ur": "Urdu", "vi": "Vietnamese", "zh_Hans": "Simplified Chinese"}
const RTL := ["ar", "fa", "ur"]
static var dir := "user://lang/"
static var code := "en"
static var now: Lang
static var names := []                  # names of the agents: "<name> finished ..." is looked up without the name
static var missing := {}                # texts without a translation, collected while a check runs
static var collect := false
static var making := ""                 # the language being made
static var stop := false
var exact := {}
var shapes := []
var memo := {}

static func own(c: String) -> bool: return OWN.has(c)
static func path(c: String) -> String: return ("res://data/lang/%s.json" if own(c) else dir + "%s.json") % c
static func texts(c: String) -> Dictionary: var d = JSON.parse_string(FileAccess.get_file_as_string(path(c))) if FileAccess.file_exists(path(c)) else null; return d if d is Dictionary else {}
static func ready_made() -> Array: return MORE.keys().filter(func(c): return FileAccess.file_exists(path(c)))
static func label_of(c: String) -> String: return OWN.get(c, MORE.get(c, c))
static func system() -> String: return "hi" if OS.get_locale_language() == "hi" else "en"

static func use(want: String) -> void:
	var c := system() if want == "auto" else want
	if c != "en" and texts(c).is_empty(): c = "en"
	if now: TranslationServer.remove_translation(now); now = null
	code = c
	if c != "en": now = Lang.new(); now.locale = c; now._read(texts(c)); TranslationServer.add_translation(now)
	TranslationServer.set_locale(c)

static func known(s: String) -> String: return now.exact.get(s, s) if now else s          # a fixed sentence of the app inside a conversation
static func habit() -> String: return "Answer in %s, unless the owner writes in another language." % ENGLISH.get(code, "English")
static func say(s: String) -> String: return now.tell(s) if now else s

func _get_message(src: StringName, _context: StringName) -> StringName: var s := str(src); var o := tell(s); return &"" if o == s else StringName(o)

func _read(d: Dictionary) -> void:
	for k in d:
		var s: String = k
		if not s.contains("%s") and not s.contains("%d"): exact[s] = d[k]; continue
		var re := "(?s)^"; var lit := ""; var bits := 0; var i := 0; var part := ""
		while i < s.length():
			var two := s.substr(i, 2)
			if two in ["%s", "%d"]:
				re += "(-?[0-9,.]+k?)" if two == "%d" else "(.*?)"; i += 2; bits += part.length(); lit = part if part.length() > lit.length() else lit; part = ""
			elif two == "%%": part += "%"; re += "%"; i += 2
			else: part += s[i]; re += ("\\" + s[i]) if s[i] in "\\^$.|?*+()[]{}/" else s[i]; i += 1
		bits += part.length(); lit = part if part.length() > lit.length() else lit; shapes.append({"re": RegEx.create_from_string(re + "$"), "out": d[k], "lit": lit, "bits": bits})
	shapes.sort_custom(func(a, b): return a.bits > b.bits)

func tell(s: String) -> String:
	if s == "" or s.length() > 900: return s
	if exact.has(s): return exact[s]
	if memo.has(s): return memo[s]
	var o := _find(s, 0)
	if memo.size() > 6000: memo.clear()
	memo[s] = o
	if collect and o == s: missing[s] = true
	return o

func _find(s: String, deep: int) -> String:
	if exact.has(s): return exact[s]
	if deep > 4 or not _worth(s): return s
	if s.contains(", "):                                        # short status lines: "Paused, today", "<name>, Deep Research"
		var a := s.split(", ")
		if a.size() < 4 and (exact.has(a[0]) or a[0] in names):
			var o := Array(a).map(func(p): return p if p in names else _find(p, deep + 1))
			if ", ".join(o) != s: return ", ".join(o)
	if s.substr(1, 2) == ". " and s.left(1).is_valid_int(): return s.left(3) + _find(s.substr(3), deep + 1)
	for x in shapes:
		if not s.contains(x.lit): continue
		var m: RegExMatch = x.re.search(s)
		if m == null: continue
		var o: String = x.out
		for i in range(m.get_group_count(), 0, -1): var a := m.get_string(i); o = o.replace("{%d}" % i, _find(a, deep + 1) if a.length() < 300 else a)
		return o
	var low := s.left(1).to_lower() + s.substr(1)          # "Finished ..." and "finished ..." are the same text
	if low != s: var r := _find(low, deep + 1); if r != low: return r.left(1).to_upper() + r.substr(1)
	if s.ends_with("."): var t := s.rstrip("."); if exact.has(t): return exact[t] + s.substr(t.length())
	var lead := s.length() - s.lstrip(" ,.").length()          # an added half sentence, such as ", in the cloud"
	if lead > 0: var r := _find(s.substr(lead), deep + 1); if r != s.substr(lead): return s.left(lead) + r
	for n in names:
		if s.begins_with(n + " "): var rest := s.substr(n.length() + 1); var cap := rest.left(1).to_upper() + rest.substr(1); for w in [rest, cap]: var r := _find(w, deep + 1); if r != w: return "%s: %s" % [n, r]
	for sep in ["\n", "    ", " · ", ". ", "; ", ": "]:
		if not s.contains(sep): continue
		var hit := false; var l := []
		for p in s.split(sep):
			var q := p + "." if sep == ". " and not p.ends_with(".") else p; var r := _find(q, deep + 1)
			if r == q and q != p: q = p; r = _find(p, deep + 1)
			if r != q: hit = true
			l.append(r.trim_suffix(".") if q != p and r.ends_with(".") else r)
		if hit:
			var out := ""
			for i in l.size(): out += l[i] + ("" if i == l.size() - 1 else (" " if sep == ". " and l[i].ends_with("।") else sep))
			return out
	return s

static func _worth(s: String) -> bool:
	for i in s.length(): var c := s.unicode_at(i); if (c > 64 and c < 91) or (c > 96 and c < 123): return true
	return false

# --- a further language, made once by a connected free model ----------------------------------------------------------------------------------
static func make(c: String, router: AiRouter, told: Callable) -> String:
	## Returns "" when the language is ready, otherwise why not. Only the app's own texts are sent. Finished parts are kept, so it can go on later.
	if making != "": return "A language is being made already."
	making = c; stop = false; var all: Array = texts("hi").keys(); var got := {}; var part := dir + c + ".part"
	if FileAccess.file_exists(part): var d = JSON.parse_string(FileAccess.get_file_as_string(part)); if d is Dictionary: got = d
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)); var job := {"todo": all.filter(func(k): return not got.has(k)), "got": got, "all": all.size(), "part": part, "dry": 0, "open": 0, "why": "", "lang": c}
	for i in 3: job.open += 1; _hand(job, router, told)                 # three small requests at once: free models are slow, and the router keeps every limit
	while job.open > 0: await router.get_tree().process_frame
	if stop: job.why = "Stopped"
	elif job.why == "" and got.size() < all.size() * 0.95: job.why = "The model did not return usable texts. Try again later or choose another model."
	if job.why == "": _put(path(c), got); DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
	making = ""; return job.why

static func _hand(job: Dictionary, router: AiRouter, told: Callable) -> void:
	## One of the three helpers: takes texts from the pile until it is empty. What came back damaged goes to the pile's end.
	while not job.todo.is_empty() and not stop and job.why == "" and job.dry < 9:
		var some: Array = job.todo.slice(0, 20); job.todo = job.todo.slice(20); told.call(job.got.size(), job.all); var ask := {}
		for i in some.size(): ask[str(i)] = _numbered(some[i])
		var r: Dictionary = await router.call_agent("knowledge", [{"role": "system", "content": "You translate the texts of a desktop app. Answer with JSON only."}, {"role": "user", "content": "Translate each value of this JSON object into %s, in natural, short, polite app language. Keep the keys. Keep {1}, {2} and so on exactly and use each one. Keep product names, file names, keys such as Ctrl+Space, line breaks and quotation marks. AKATSUKI is the name of the app.\n%s" % [ENGLISH[job.lang], JSON.stringify(ask)]}])
		var rest := str(r.get("text", "")).get_slice("available again in ", 1) if "available again in " in str(r.get("text", "")) else ""; var nap := rest.to_int() if rest.ends_with(" s.") else (rest.to_int() * 60 if rest.ends_with(" min.") else -1)
		if not r.get("ok", false) and nap >= 0 and nap <= 180 and int(job.get("naps", 0)) < 60:      # a short rest of the free services is no reason to give up
			job["naps"] = int(job.get("naps", 0)) + 1; job.todo.append_array(some); await Engine.get_main_loop().create_timer(nap + 2.0).timeout; continue
		if not r.get("ok", false): job.why = str(r.get("text", r.get("error", "The service did not answer."))); break
		var n := 0; var t: String = r.text; var j = JSON.parse_string(t.substr(t.find("{"), t.rfind("}") - t.find("{") + 1))
		for i in some.size():
			var v = j.get(str(i)) if j is Dictionary else null
			if v is String and _fits(some[i], v): job.got[some[i]] = v; n += 1
			else: job.todo.append(some[i])
		job.dry = 0 if n > some.size() / 3 else job.dry + 1; _put(job.part, job.got); told.call(job.got.size(), job.all)
	job.open -= 1

static func _put(p: String, d: Dictionary) -> void: var f := FileAccess.open(p, FileAccess.WRITE); if f: f.store_string(JSON.stringify(d))
static func _numbered(s: String) -> String:
	var n := 0; var o := ""; var i := 0
	while i < s.length():
		if s.substr(i, 2) in ["%s", "%d"]: n += 1; o += "{%d}" % n; i += 2
		else: o += s[i]; i += 1
	return o
static func _latin(c: int) -> bool: return (c > 64 and c < 91) or (c > 96 and c < 123)
static func _fits(src: String, v: String) -> bool:
	if v.strip_edges() == "": return false
	for i in range(1, v.length()):                              # weak models leave Latin letters inside a word of another script
		var a := v.unicode_at(i - 1); var b := v.unicode_at(i)
		if (a > 0x5ff and a < 0x2000 and _latin(b)) or (_latin(a) and b > 0x5ff and b < 0x2000): return false
	var n := _numbered(src).count("{"); var a := 0
	for i in range(1, 10): if v.contains("{%d}" % i): a += 1; if i > n: return false
	return a == n or src.count("%s") + src.count("%d") > a and src.contains("%s")          # a plural ending may disappear
