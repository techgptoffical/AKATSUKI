class_name Checks
extends RefCounted
## Real, local checks of the files a mission produced. No AI is involved, so the findings are facts.
const VOID := ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr", "!doctype", "path", "circle", "rect", "line", "polyline", "polygon", "ellipse", "use", "stop"]
static func _r(p: String) -> RegEx: var r := RegEx.new(); r.compile(p); return r

static func files(all: Dictionary) -> Array[String]:
	var bad: Array[String] = []
	for f in all:
		var t: String = all[f]; var x: String = f.get_extension().to_lower()
		if t.strip_edges() == "": bad.append("%s is empty" % f); continue
		if _r("(?i)(rest of (the )?(code|file)|remaining code|\\.\\.\\. ?existing code|same as (above|before))").search(t): bad.append("%s is shortened with a placeholder instead of complete contents" % f)
		match x:
			"json": var j := JSON.new(); if j.parse(t) != OK: bad.append("%s is not valid JSON: line %d, %s" % [f, j.get_error_line() + 1, j.get_error_message()])
			"svg":
				var im := Image.new()
				if im.load_svg_from_string(t) != OK or im.is_empty(): bad.append("%s cannot be drawn" % f)
				elif im.is_invisible(): bad.append("%s draws nothing visible" % f)
				if "viewBox" not in t: bad.append("%s has no viewBox" % f)
			"html", "htm": _html(f, t, all, bad)
			"js", "mjs", "ts", "css": _brackets(f, t, bad)
	return bad

static func _html(f: String, t: String, all: Dictionary, bad: Array[String]) -> void:
	var bare := _r("(?is)<(script|style)\\b[^>]*>.*?</\\1>|<!--.*?-->").sub(t, "", true); var stack := []
	for m in _r("(?i)<(/?)([a-z!][a-z0-9-]*)([^>]*)>").search_all(bare):
		var n := m.get_string(2).to_lower()
		if n in VOID or m.get_string(3).ends_with("/") or n in ["p", "li", "td", "tr", "th", "option", "dt", "dd", "tbody", "thead"]: continue
		if m.get_string(1) == "": stack.append(n)
		elif stack.is_empty() or stack[-1] != n: bad.append("%s: </%s> closes nothing or in the wrong order" % [f, n]); stack.erase(n)
		else: stack.pop_back()
	if not stack.is_empty(): bad.append("%s: never closed: %s" % [f, ", ".join(stack.slice(0, 6))])
	if "<title" not in t.to_lower(): bad.append("%s has no title" % f)
	if "viewport" not in t.to_lower(): bad.append("%s has no viewport setting, so it will not fit phones" % f)
	var ids := {}
	for m in _r("(?i)\\sid=[\"']([^\"']+)[\"']").search_all(bare):
		var k := m.get_string(1)
		if ids.has(k): bad.append("%s uses the id %s twice" % [f, k])
		ids[k] = 1
	for m in _r("(?i)(?:src|href)=[\"']([^\"'#?]+)").search_all(t):
		var u := m.get_string(1)
		if ":" in u or u.begins_with("//") or u == "/" or "{" in u or "$" in u: continue
		var p := (f.get_base_dir().path_join(u) if not u.begins_with("/") else u.substr(1)).simplify_path()
		if u.ends_with("/"): p = p.path_join("index.html")
		if not all.has(p): bad.append("%s links to %s, which does not exist" % [f, u])
	for m in _r("(?i)<a\\b[^>]*href=[\"']#([^\"']+)[\"']").search_all(t): if not ids.has(m.get_string(1)): bad.append("%s links to #%s, which does not exist" % [f, m.get_string(1)])
	for m in _r("(?i)<img\\b(?![^>]*\\balt=)[^>]*>").search_all(bare): bad.append("%s has an image without alt text" % f); break
	for m in _r("(?is)<script\\b(?![^>]*src=)(?![^>]*json)[^>]*>(.*?)</script>").search_all(t): _brackets(f + " script", m.get_string(1), bad)

static func _brackets(f: String, t: String, bad: Array[String]) -> void:
	## Brackets outside strings and comments. Files with regular expressions or nested templates are skipped rather than guessed at.
	if _r("[=(,:]\\s*/[^/*\\n]+/[gimsuy]*").search(t) or _r("\\$\\{[^}]*`").search(t): return
	var clean := _r("(?s)/\\*.*?\\*/|(?<![:\\\\])//[^\\n]*|\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*'|`(?:\\\\.|[^`\\\\])*`").sub(t, "", true); var st := []; var line := 1
	for c in clean:
		if c == "\n": line += 1
		elif c in "([{": st.append(c)
		elif c in ")]}":
			if st.is_empty() or st[-1] != {")": "(", "]": "[", "}": "{"}[c]: bad.append("%s: unexpected %s" % [f, c]); return
			st.pop_back()
	if not st.is_empty(): bad.append("%s: %d bracket%s never closed" % [f, st.size(), "" if st.size() == 1 else "s"])

static func safety(all: Dictionary) -> Array[String]:
	var out: Array[String] = []; var seen := {}
	for f in all:
		var t: String = all[f]
		for p in [["(?i)(api[_-]?key|secret|password|token)\\s*[:=]\\s*[\"'][A-Za-z0-9_\\-]{16,}[\"']", "may contain a real key or password"], ["-----BEGIN [A-Z ]*PRIVATE KEY-----", "contains a private key"], ["(?i)\\beval\\s*\\(|new Function\\(", "runs text as code (eval)"], ["(?i)(rm -rf|Remove-Item[^\\n]*-Recurse|format [a-z]:|del /[sq])", "deletes files"], ["(?i)(Invoke-Expression|DownloadString|curl[^\\n|]*\\|\\s*(ba)?sh)", "downloads and runs code"], ["(?i)innerHTML\\s*\\+?=", "writes raw HTML (innerHTML), check that no visitor text reaches it"]]: if _r(p[0]).search(t): out.append("%s %s" % [f, p[1]])
		for m in _r("(?i)(?:src|href|fetch\\()\\s*=?\\s*[\"'](https?://[^\"'/]+)").search_all(t): var h := m.get_string(1); if not seen.has(h): seen[h] = 1; out.append("%s uses an outside address: %s" % [f, h])
	return out

static func contrast(a: String, b: String) -> float:
	var l := func(c: Color) -> float: var k := c.srgb_to_linear(); return 0.2126 * k.r + 0.7152 * k.g + 0.0722 * k.b
	var x: float = l.call(Color(a)); var y: float = l.call(Color(b)); return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)

static func docx(md: String) -> PackedByteArray:
	## A plain Word document from Markdown: headings, lists, tables, bold and italic.
	var body := ""; var rows := []
	var run := func(s: String) -> String:
		var o := ""; var on := {"b": false, "i": false}; var at := 0
		for m in _r("\\*\\*|(?<!\\*)\\*(?!\\*)|`").search_all(s + "\uE000"):
			o += _run(s.substr(at, m.get_start() - at), on.b, on.i); at = m.get_end()
			if m.get_string() == "**": on.b = not on.b
			elif m.get_string() == "*": on.i = not on.i
		return o + _run(s.substr(at), on.b, on.i)
	for l in (md + "\n").split("\n"):
		if l.strip_edges().begins_with("|"):
			if not _r("^[\\s|:-]+$").search(l): rows.append(Array(l.strip_edges().trim_prefix("|").trim_suffix("|").split("|")))
			continue
		if not rows.is_empty():
			body += "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders>" + "".join(["top", "left", "bottom", "right", "insideH", "insideV"].map(func(x): return "<w:%s w:val=\"single\" w:sz=\"4\" w:color=\"BFBFBF\"/>" % x)) + "</w:tblBorders></w:tblPr>"
			for r in rows: body += "<w:tr>" + "".join(r.map(func(c): return "<w:tc><w:p>%s</w:p></w:tc>" % run.call(("**%s**" % c.strip_edges()) if r == rows[0] else c.strip_edges()))) + "</w:tr>"
			body += "</w:tbl>"; rows = []
		var t: String = l.strip_edges(); var st := ""; var h := 0
		while t.begins_with("#"): t = t.substr(1); h += 1
		if h: st = "<w:pPr><w:spacing w:before=\"240\" w:after=\"80\"/><w:outlineLvl w:val=\"%d\"/></w:pPr>" % (mini(h, 6) - 1); body += "<w:p>%s<w:r><w:rPr><w:b/><w:sz w:val=\"%d\"/></w:rPr><w:t xml:space=\"preserve\">%s</w:t></w:r></w:p>" % [st, [36, 30, 26, 24, 24, 24][mini(h, 6) - 1], t.strip_edges().replace("**", "").xml_escape()]; continue
		if t.begins_with("- ") or t.begins_with("* "): t = "•  " + t.substr(2); st = "<w:pPr><w:ind w:left=\"360\" w:hanging=\"240\"/></w:pPr>"
		if t != "": body += "<w:p>%s%s</w:p>" % [st, run.call(t)]
	var path := OS.get_user_data_dir().path_join("docx_%d.tmp" % Time.get_ticks_usec()); var z := ZIPPacker.new()
	if z.open(path) != OK: return PackedByteArray()
	for p in [["[Content_Types].xml", "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/></Types>"],
		["_rels/.rels", "<?xml version=\"1.0\" encoding=\"UTF-8\"?><Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"r1\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument\" Target=\"word/document.xml\"/></Relationships>"],
		["word/document.xml", "<?xml version=\"1.0\" encoding=\"UTF-8\"?><w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:body>" + body + "<w:sectPr/></w:body></w:document>"]]: z.start_file(p[0]); z.write_file(p[1].to_utf8_buffer()); z.close_file()
	z.close(); var b := FileAccess.get_file_as_bytes(path); DirAccess.remove_absolute(path); return b
static func _run(s: String, b: bool, i: bool) -> String:
	s = s.replace("\uE000", ""); return "" if s == "" else "<w:r><w:rPr>%s%s</w:rPr><w:t xml:space=\"preserve\">%s</w:t></w:r>" % ["<w:b/>" if b else "", "<w:i/>" if i else "", s.xml_escape()]
