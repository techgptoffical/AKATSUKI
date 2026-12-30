class_name Web
extends Node
## Reading the public internet for the research agent. Only https, only public addresses, only text, no cookies and no logins.
const MAXB := 3 * 1024 * 1024
const AGENT := "User-Agent: AKATSUKI/1.1 (desktop app)"

static func safe(u: String) -> bool:
	if not u.begins_with("https://") or " " in u or "@" in u.trim_prefix("https://").get_slice("/", 0): return false
	var h := u.trim_prefix("https://").get_slice("/", 0).get_slice("?", 0).get_slice("#", 0).get_slice(":", 0).to_lower()
	return "." in h and not h.is_valid_ip_address() and not "[" in h and not h.ends_with(".local") and not h.ends_with(".internal") and not h.ends_with(".localhost") and not h.ends_with(".lan") and not h.replace(".", "").is_valid_int()
static func public_ip(ip: String) -> bool:
	if ":" in ip: var l := ip.to_lower(); return not (l == "::1" or l == "::" or l.begins_with("fe8") or l.begins_with("fe9") or l.begins_with("fea") or l.begins_with("feb") or l.begins_with("fc") or l.begins_with("fd") or l.begins_with("::ffff"))
	var p := Array(ip.split(".")).map(func(x): return int(x))
	return p.size() == 4 and not (p[0] in [0, 10, 127] or p[0] >= 224 or (p[0] == 172 and p[1] >= 16 and p[1] < 32) or (p[0] == 192 and p[1] == 168) or (p[0] == 169 and p[1] == 254) or (p[0] == 100 and p[1] >= 64 and p[1] < 128))

func get_url(u: String, secs := 25.0) -> Dictionary:
	## Follows at most 4 redirects by hand, so every hop passes the same checks.
	for hop in 5:
		if not safe(u): return {"ok": false, "text": "Only public https addresses can be opened"}
		var host := u.trim_prefix("https://").get_slice("/", 0).get_slice(":", 0); var q := IP.resolve_hostname_queue_item(host); var end := Time.get_ticks_msec() + 8000
		while IP.get_resolve_item_status(q) == IP.RESOLVER_STATUS_WAITING and Time.get_ticks_msec() < end: await get_tree().process_frame
		var ips := IP.get_resolve_item_addresses(q); IP.erase_resolve_item(q)
		if ips.is_empty(): return {"ok": false, "text": "Address not found"}
		for ip in ips: if not public_ip(ip): return {"ok": false, "text": "That address is on a private network"}
		var a: Array = await Net.fetch(u, [AGENT, "Accept: text/html,application/json,application/xml,text/plain", "Accept-Encoding: gzip"], HTTPClient.METHOD_GET, PackedByteArray(), secs, MAXB, func() -> bool: return not is_inside_tree()); if a.is_empty(): return {"ok": false, "text": "Stopped"}
		var type := ""; var to := ""
		for l in a[2]:
			if l.to_lower().begins_with("location:"): to = l.substr(9).strip_edges()
			if l.to_lower().begins_with("content-type:"): type = l.substr(13).strip_edges().to_lower()
		if a[1] >= 300 and a[1] < 400 and to != "":
			u = to if "://" in to else ("https:" + to if to.begins_with("//") else "https://" + host + ("" if to.begins_with("/") else "/") + to); continue
		if a[0] == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED: return {"ok": false, "text": "That page is too large to read"}
		if a[0] != HTTPRequest.RESULT_SUCCESS: return {"ok": false, "text": "No answer from " + host}
		if a[1] >= 400: return {"ok": false, "text": "%s answered with error %d" % [host, a[1]]}
		if type != "" and not ("text" in type or "json" in type or "xml" in type): return {"ok": false, "text": "That address is a %s file, not a page" % type.get_slice(";", 0)}
		return {"ok": true, "text": (a[3] as PackedByteArray).get_string_from_utf8(), "type": type, "url": u}
	return {"ok": false, "text": "Too many redirects"}

static func strip(h: String) -> String:
	for p in [["(?is)<(script|style|noscript|svg|nav|footer|header|form|iframe)\\b.*?</\\1>", " "], ["(?s)<!--.*?-->", " "], ["(?i)<(br|/p|/div|/li|/tr|/h[1-6]|/title)[^>]*>", "\n"], ["(?i)<h[1-6][^>]*>", "\n## "], ["(?s)<[^>]+>", " "]]: var r := RegEx.new(); r.compile(p[0]); h = r.sub(h, p[1], true)
	h = h.xml_unescape().replace("&nbsp;", " ").replace("&#160;", " ").replace("&mdash;", "—").replace("&ndash;", "–").replace("&rsquo;", "’"); var s := RegEx.new(); s.compile("[ \\t\\x{00a0}]+"); h = s.sub(h, " ", true); s.compile("\\s*\\n\\s*"); return s.sub(h, "\n", true).strip_edges()

func page(u: String) -> Dictionary:
	var r := await get_url(u)
	if not r.ok: return r
	var t: String = strip(r.text) if "html" in r.type or r.text.strip_edges().begins_with("<") else r.text
	return {"ok": t.length() > 40, "text": "Page %s\n%s" % [r.url, t.left(14000)] if t.length() > 40 else "That page has no readable text without a full browser", "url": r.url}

func tube(name_: String, kind := "channel", known := {}) -> Dictionary:
	## Finds the address of a channel, or of a video, by the name the owner said. `known`: channels opened before, name -> address, which win when speech was heard a little wrong.
	var key := func(s: String) -> String: return Orders.sound(RegEx.create_from_string("[^\\p{L}\\p{N}]+").sub(s.to_lower().uri_decode(), "", true))
	var want: String = key.call(name_); var near := maxi(1, int(want.length() * 0.3)); var hit := {}
	for k in known: var d := Orders.far(want, key.call(k)); if d <= near: near = d; hit = {"title": k, "url": known[k], "sure": true}
	var all := "https://www.youtube.com/results?search_query=" + name_.uri_encode()
	if hit.is_empty():
		var r := await get_url(all + "&sp=EgIQAg%3D%3D", 9.0); var top := 99.0; var i := 0
		if r.ok: for m in RegEx.create_from_string("\"channelRenderer\":\\{\"channelId\":\"(UC[\\w-]+)\",\"title\":\\{\"simpleText\":\"((?:[^\"\\\\]|\\\\.)*)\"").search_all(r.text).slice(0, 6):
			var h := RegEx.create_from_string("\"canonicalBaseUrl\":\"(/@[^\"\\\\]+)\"").search(r.text, m.get_end()); var at: String = h.get_string(1) if h and h.get_start() - m.get_end() < 8000 else "/channel/" + m.get_string(1); var d := float(mini(Orders.far(want, key.call(m.get_string(2))), Orders.far(want, key.call(at.trim_prefix("/@"))))) + i * 0.9; i += 1
			if d < top: top = d; hit = {"title": str(JSON.parse_string("\"%s\"" % m.get_string(2))).strip_edges(), "url": "https://www.youtube.com" + at, "sure": d <= maxf(2.0, want.length() * 0.35)}
	if kind == "channel": return {"ok": true, "url": hit.url, "title": hit.title, "sure": true} if not hit.is_empty() and hit.sure else {"ok": true, "url": all + "&sp=EgIQAg%3D%3D", "title": name_, "sure": false}
	var from: String = hit.url + "/videos" if not hit.is_empty() and hit.sure else all; var v := await get_url(from, 9.0); var f := RegEx.create_from_string("\"(?:videoId|contentId)\":\"([\\w-]{11})\"").search(v.text) if v.ok else null
	return {"ok": true, "url": "https://www.youtube.com/watch?v=" + f.get_string(1) if f else from, "title": hit.title if from != all else name_, "sure": f != null, "channel": hit.url if from != all else ""}

func _json(u: String): var r := await get_url(u); return JSON.parse_string(r.text) if r.ok else null
func search(q: String, where := "web") -> Dictionary:
	var e := q.strip_edges().uri_encode(); var out: Array[String] = []
	if e == "": return {"ok": false, "text": "Nothing to search for"}
	match where:
		"papers":
			var j = await _json("https://api.crossref.org/works?rows=8&select=title,DOI,published,container-title,is-referenced-by-count&query=" + e)
			if j is Dictionary: for x in j.message.items: if x.get("title", []).size(): out.append("%s (%s, cited %d) https://doi.org/%s" % [x.title[0], str(int(x.get("published", {}).get("date-parts", [[0]])[0][0])), int(x.get("is-referenced-by-count", 0)), x.DOI])
		"code":
			var j = await _json("https://api.github.com/search/repositories?per_page=8&q=" + e)
			if j is Dictionary: for x in j.get("items", []): out.append("%s: %s (%d stars, updated %s) %s" % [x.full_name, str(x.description).left(160), int(x.stargazers_count), str(x.pushed_at).left(10), x.html_url])
		"questions":
			var j = await _json("https://api.stackexchange.com/2.3/search/advanced?order=desc&sort=relevance&pagesize=8&site=stackoverflow&q=" + e)
			if j is Dictionary: for x in j.get("items", []): out.append("%s (score %d, %s) %s" % [str(x.title).xml_unescape(), int(x.score), "answered" if x.is_answered else "open", x.link])
		"news": await _news(e, out)
		_:
			await _wiki(e, out)
			if where != "wikipedia": await _news(e, out)
	return {"ok": not out.is_empty(), "text": "Results for “%s” (%s):\n%s" % [q, where, "\n".join(out)] if not out.is_empty() else "Nothing found for “%s” in %s" % [q, where]}
func _wiki(e: String, out: Array[String]) -> void:
	var j = await _json("https://en.wikipedia.org/w/api.php?action=query&list=search&format=json&srlimit=6&srsearch=" + e)
	if j is Dictionary: for x in j.get("query", {}).get("search", []): out.append("%s: %s https://en.wikipedia.org/wiki/%s" % [x.title, strip(x.snippet), str(x.title).replace(" ", "_").uri_encode()])
func _news(e: String, out: Array[String]) -> void:
	var j = await _json("https://hn.algolia.com/api/v1/search?tags=story&hitsPerPage=8&query=" + e)
	if j is Dictionary: for x in j.get("hits", []): if x.get("url") is String and x.url != "": out.append("%s (%s, %d points) %s" % [x.title, str(x.created_at).left(10), int(x.points) if x.points != null else 0, x.url])
