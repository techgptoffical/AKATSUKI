class_name Orders
extends RefCounted
## Understands who is being spoken to, and simple computer orders, on this PC and at once: English, Hindi and Hinglish.
## Anything it is not sure about goes to the agent's AI instead.
const SITES := {"youtube": "https://www.youtube.com", "google": "https://www.google.com", "gmail": "https://mail.google.com", "github": "https://github.com", "google maps": "https://maps.google.com", "maps": "https://maps.google.com", "chatgpt": "https://chatgpt.com", "claude": "https://claude.ai", "netflix": "https://www.netflix.com", "instagram": "https://www.instagram.com", "facebook": "https://www.facebook.com", "twitter": "https://x.com", "x": "https://x.com", "linkedin": "https://www.linkedin.com", "reddit": "https://www.reddit.com", "wikipedia": "https://www.wikipedia.org", "amazon": "https://www.amazon.in", "flipkart": "https://www.flipkart.com", "google drive": "https://drive.google.com", "drive": "https://drive.google.com", "google docs": "https://docs.google.com", "google sheets": "https://sheets.google.com", "google calendar": "https://calendar.google.com", "whatsapp web": "https://web.whatsapp.com", "stack overflow": "https://stackoverflow.com"}
const DEVA := {"यूट्यूब": "youtube", "यूटयूब": "youtube", "गूगल": "google", "जीमेल": "gmail", "गिटहब": "github", "फेसबुक": "facebook", "इंस्टाग्राम": "instagram", "व्हाट्सएप": "whatsapp", "नोटपैड": "notepad", "कैलकुलेटर": "calculator", "क्रोम": "chrome", "मैप्स": "google maps", "विकिपीडिया": "wikipedia", "सेटिंग्स": "settings", "नेटफ्लिक्स": "netflix"}
const FOLDERS := {"downloads": "Downloads", "download folder": "Downloads", "downloads folder": "Downloads", "documents": "Documents", "documents folder": "Documents", "pictures": "Pictures", "desktop folder": "Desktop", "music folder": "Music", "videos folder": "Videos"}
const OPEN1 := "^(?:please |can you |could you |zara |jara |ज़रा |जरा )*(?:open|launch|start|run|kholo|khol do|chalu karo|खोलो)(?: up)? (?:the |my |mera |meri |mere )?(.+?)(?: app| website| for me| please| now)*$"
const OPEN2 := "^(?:please |zara |jara |ज़रा |जरा |mera |meri |mere )*(.+?) (?:ko |को )?(?:khol|kholo|kholna|kholiye|kholdo|khol do|khol dena|kholo na|open karo|open kar do|open kar|open kariye|chalu karo|chalu kar do|chalao|start karo|launch karo|खोलो|खोल दो|खोलिए|खोल|चालू करो|चलाओ|ओपन करो)(?: please| na| ना| zara)*$"
const CLOSE := ["^(?:please )?(?:close|exit|quit) (?:the |my )?(.+?)(?: app| window)?$", "^(.+?) (?:ko |को )?(?:band karo|band kar do|band kardo|close karo|close kar do|बंद करो|बंद कर दो)$"]
const FIND := ["^(?:please )?(?:search|look up|find|google)(?: for)? (.+?) (?:on|in|at) (youtube|google|github|wikipedia|amazon|flipkart|maps|google maps)$", "^(?:please )?(?:open )?(youtube|google|github|wikipedia|amazon|flipkart|maps|google maps) (?:and |par |pe |pr |mein |me |पर |aur )+(?:search |search for |play )?(.+?)(?: search karo| search kar do| dhundo| dhoondo| khojo| chalao| play karo| सर्च करो| ढूंढो| चलाओ)*$", "^(?:play|bajao) (.+?) (?:on|par) (youtube)$"]
const FIND_AT := {"youtube": "https://www.youtube.com/results?search_query=", "google": "https://www.google.com/search?q=", "github": "https://github.com/search?q=", "wikipedia": "https://en.wikipedia.org/w/index.php?search=", "amazon": "https://www.amazon.in/s?k=", "flipkart": "https://www.flipkart.com/search?q=", "maps": "https://www.google.com/maps/search/", "google maps": "https://www.google.com/maps/search/"}
const KEYS := [["(?:volume up|increase (?:the )?volume|awaa?z badhao|आवाज़? बढ़ाओ|volume badhao)", "volumeup", 5, "Volume up"], ["(?:volume down|decrease (?:the )?volume|lower (?:the )?volume|awaa?z kam karo|volume kam karo|आवाज़? कम करो)", "volumedown", 5, "Volume down"], ["(?:mute|unmute|mute karo|म्यूट करो)(?: (?:the )?(?:sound|volume|computer|pc))?", "volumemute", 1, "Sound switched on or off"], ["(?:pause|resume|play)(?: (?:the )?(?:music|video|song))|gaana (?:roko|chalao)", "playpause", 1, "Play or pause"], ["(?:next|skip)(?: (?:the )?(?:song|track))|agla gaana", "nexttrack", 1, "Next track"], ["(?:show (?:the )?desktop|minimi[sz]e (?:all|everything)|sab minimi[sz]e karo)", "win+d", 1, "Showing the desktop"]]
const BUILD := "(?i)\\b(build|building|create|creating|make|making|design|develop|generate|write|draft|prepare|plan|organi[sz]e|banao|bana ?do|bana ?dena|banana|banaiye|likho|likh do|taiyar|tayyar)\\b|बनाओ|बना दो|लिखो|तैयार"
const THING := "(?i)\\b(websites?|web ?page|web ?site|site|landing page|app|application|game|software|program|tool|script|report|article|document|presentation|slides|deck|plan|campaign|video|storyboard|logo|poster|brochure|mission|dashboard|api|database|store|shop|portfolio|resume|cv|ebook|book|newsletter|blog|proposal|strategy)\\b|वेबसाइट|ऐप|रिपोर्ट|मिशन|गेम"

const STOPS := "(?:(?:emergency )?stop|cancel|halt|abort|quit it|leave it|forget it|never ?mind|enough|don'?t do it|ruk(?:o|na|iye|ie)?(?: ?ja(?:o|iye|na)?)?|rok(?:o| do| de)?|bas(?: kar(?:o| do| de)?)?|band (?:kar(?:o| do| de)?|ho ja(?:o)?)|r[ae]h?ne (?:de|do|dijiye)|chh?or? ?d+(?:o| do| de)?|chh?od+(?:o| do| de)?|mat kar(?:o)?|रुक(?:ो|ना|िए)?(?: ?जा(?:ओ|इए|ना)?)?|रोक(?:ो| दो| दे)?|बस(?: कर(?:ो| दो| दे)?)?|बंद (?:कर(?:ो| दो| दे)?|हो जा(?:ओ)?)|रहने (?:दे|दो|दीजिए)|छोड़(?:ो| दो| दे)?|छोड(?:ो| दो| दे)?|मत कर(?:ो)?)"
const FILL := "(?:ok(?:ay)?|hey|please|now|it|that|this|working|searching|abhi|ab|ar[er]?e?y?|abe|oye?|o|bhai|beta|yaar|boss|ach?ha|theek hai|thik hai|haan|han|na|no|nah?i|wait|ek minute|kaam|इसे|अभी|अब|अरे|अबे|ओ|ओए|भाई|बेटा|यार|अच्छा|ठीक है|हाँ|हां|ना|नहीं|ओके|प्लीज)"
const EVERY := "(?:everything|every ?one|all|sab(?: kuch| log| ko)?|sabko|सब(?: कुछ)?|सबको)"
static func halt(text: String) -> String:
	## "" = not an order to stop, "one" = stop this, "all" = stop everybody. Said in the words people really use, also twice in a row.
	var t := _r("[\\s.,!?।;:\"“”…-]+").sub(text.to_lower(), " ", true).strip_edges()
	if t == "" or t.length() > 90 or _r("^(?:(?:%s|%s|%s)(?: |$))+$" % [STOPS, FILL, EVERY]).search(t) == null or _r("(?:^| )%s(?: |$)" % STOPS).search(t) == null: return ""
	return "all" if "emergency" in t or _r("(?:^| )%s(?: |$)" % EVERY).search(t) else "one"

const TUBE := "(?:youtube|yotube|utube|you tube|yt)"
static func tube(t: String) -> Dictionary:
	## “open the X channel on YouTube”, “mere PC pe X ki video chala”: {name, kind} or {}. `t` is clean and in small letters.
	t = t.replace("चैनल", "channel").replace("वीडियो", "video").replace("विडियो", "video")
	if _r("(?:^| )(?:channel|videos?)(?: |$)").search(t) == null or _r("(?:^| )(?:subscribe|like|comments?|download|upload|edit|make|create|build|banao|bana|likho|delete|search|find|about|folder|file|summar\\w*|kaise|how|what|why|kya|call|meeting)(?: |$)").search(t): return {}
	if _r("(?:^| )(?:open|launch|play|show|start|go to|khol\\w*|chala\\w*|dikha\\w*|laga\\w*|खोल\\S*|चला\\S*|दिखा\\S*|लगा\\S*)(?: |$)").search(t) == null: return {}
	var kind := "channel" if _r("(?:^| )channel(?: |$)").search(t) else "video"
	t = _r("(?:^| )(?:%s|open|launch|play|show|start|go to|khol\\w*|chala\\w*|dikha\\w*|laga\\w*|खोल\\S*|चला\\S*|दिखा\\S*|लगा\\S*|channel|videos?|please|zara|jara|the|a|an|me|my|mer[aei]|mujhe|m(?:ai)?n?e?in?|par|pe|pr|on|in|of|by|from|se|ka|ki|ke|ko|kar|karo|do|de|dena|dijiye|na|bhai|ek|koi|latest|newest|new|nay[aie]|wal[aie]|pc|computer|laptop|browser|chrome|app|then|there|website|ज़रा|मेर[ाीे]|मुझे|में|पर|पे|का|की|के|को|कर|करो|दो|दे|ना|एक|पीसी|भाई)(?= |$)" % TUBE).sub(t, "", true).strip_edges()
	return {"name": t, "kind": kind} if t != "" and t.length() >= 2 and t.split(" ").size() <= 6 and _r("(?:^| )(?:and|aur|then|phir|और)(?: |$)").search(t) == null else {}

static func _r(p: String) -> RegEx: var r := RegEx.new(); r.compile(p); return r
static func clean(t: String) -> String:
	t = _r("[\\s]+").sub(t.strip_edges(), " ", true); t = _r("[.!?।,;:\"“”]+$").sub(t, ""); return t.strip_edges()

static func far(a: String, b: String) -> int:
	## Edit distance.
	var p := range(b.length() + 1)
	for i in a.length():
		var c := [i + 1]
		for j in b.length(): c.append(mini(mini(c[j] + 1, p[j + 1] + 1), p[j] + (0 if a[i] == b[j] else 1)))
		p = c
	return p[-1]
static func sound(s: String) -> String:
	## Rough sound key, so “Nageto”, “Eetachi” and “Itachy” still match.
	s = s.to_lower()
	for x in [["ee", "i"], ["oo", "u"], ["ch", "c"], ["sh", "s"], ["ph", "f"], ["y", "i"], ["h", ""], ["k", "c"], ["q", "c"], ["z", "s"], ["e", "i"], ["o", "u"], ["ai", "i"]]: s = s.replace(x[0], x[1])
	var o := ""
	for c in s: if o == "" or o[-1] != c: o += c
	return o

static func names(people: Dictionary, extra := {}) -> Dictionary:
	## Every way to address an agent -> role.
	var o := {}
	for s in people: o[str(people[s].display_name).to_lower()] = s
	for s in extra: for n in extra[s]: o[str(n).to_lower()] = s
	return o

static func split(text: String, called: Dictionary) -> Dictionary:
	## {slot, rest, called}: who the sentence is addressed to (first or last words) and the order without the name.
	var t := clean(text); var w := t.split(" ", false); var skip := 0
	while skip < w.size() - 1 and w[skip].to_lower().trim_suffix(",") in ["hey", "ok", "okay", "hi", "hello", "arey", "are", "arre", "suno", "अरे", "सुनो", "हे", "so", "please", "and"]: skip += 1
	if w.is_empty(): return {"slot": "", "rest": t}
	for n in called:          # a name of two words, set off by a comma: "Attack it, open…" is how a speech service may write a name
		if " " in n and w.size() > skip + 2 and w[skip + 1].ends_with(",") and (w[skip] + " " + w[skip + 1].trim_suffix(",")).to_lower() == n: return split(" ".join([str(called[n])] + Array(text.strip_edges().split(" ", false)).slice(skip + 2)), {str(called[n]): called[n]})
	for pass_ in 2:
		var x := w[skip] if pass_ == 0 else w[-1]; var bare := _r("[,.:;!?।'’]+(s)?$").sub(x, "").to_lower(); var s := match_name(bare, called, "," in x or pass_ == 1)
		if s != "" and (pass_ == 0 or w.size() > 1):
			if pass_ == 0 and "," not in x and skip + 1 < w.size() and w[skip + 1].to_lower() in ["ka", "ki", "ke", "kaun", "का", "की", "के", "कौन", "is", "was", "has", "does"]: return {"slot": s, "rest": t, "called": x, "about": true}          # spoken about, not to
			var rest := " ".join(w.slice(skip + 1)) if pass_ == 0 else " ".join(w.slice(0, -1)); var raw := _r("\\s+").sub(text.strip_edges(), " ", true).split(" ", false); return {"slot": s, "full": _r("^(?:,|जी|ji|bhai|भाई|please)\\s+").sub(" ".join(raw.slice(skip + 1)), "").strip_edges() if pass_ == 0 else rest, "rest": clean(_r("^(?:,|जी|ji|bhai|भाई|please)\\s+").sub(rest, "").trim_prefix(",").strip_edges()), "called": x}
	return {"slot": "", "rest": t}

static func match_name(x: String, called: Dictionary, sure := false) -> String:
	if called.has(x): return called[x]
	if x.length() < 4: return ""
	var best := ""; var top := 99; var k := sound(x)
	for n in called:
		if n.length() < 4 or n.unicode_at(0) > 0x7f: continue
		var d := far(k, sound(n)); if d < top: top = d; best = n
	return called[best] if best != "" and top <= (1 if best.length() < 7 else 2) and (sure or x[0] == best[0] or sound(x)[0] == sound(best)[0]) and absi(x.length() - best.length()) <= 2 else ""

static func quick(text: String) -> Array:
	## Instant computer steps, or [] when this needs thought. Each: {op, args, say, may}.
	var t := clean(text).to_lower(); t = _r("^(?:please|zara|jara|ज़रा|जरा) ").sub(t, "")
	for d in DEVA: t = t.replace(d, DEVA[d])
	if t == "" or t.length() > 120: return []
	for k in KEYS:
		if _r("^(?:" + k[0] + ")$").search(t): return range(k[2]).map(func(_i): return {"op": "key", "args": {"keys": k[1]}, "say": k[3], "may": "control"})
	if _r("^(?:take|capture)?(?: a)? ?screen ?shot(?: lo| le lo| please)?$|^स्क्रीनशॉट लो$").search(t): return [{"op": "shot", "args": {"path": "Pictures/AKATSUKI %s.png" % Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ")}, "say": "", "may": "files"}]
	var tb := tube(t); if not tb.is_empty(): return [{"op": "tube", "args": tb, "say": "Opening %s on YouTube" % _title(tb.name), "may": "apps"}]
	for i in FIND.size():
		var m := _r(FIND[i]).search(t)
		if m:
			var at := m.get_string(1 if i == 1 else 2); var q := m.get_string(2 if i == 1 else 1)
			if q.split(" ").size() <= 14: return [{"op": "open", "args": {"target": FIND_AT[at] + q.uri_encode(), "url": true}, "say": "Searching %s for %s" % [at.capitalize(), q], "may": "apps"}]
	for p in CLOSE: var m := _r(p).search(t); if m and m.get_string(1).split(" ").size() <= 4: return [{"op": "close", "args": {"title": m.get_string(1)}, "say": "", "may": "control"}]
	var what := ""
	for p in [OPEN1, OPEN2]: var m := _r(p).search(t); if m: what = m.get_string(1); break
	if what == "":
		var m := _r("^(.+?) (?:polo|kolo|golo|holo|cholo)$").search(t)                       # “kholo” as speech recognition often hears it; only for a name we know
		if m and SITES.has(m.get_string(1)): what = m.get_string(1)
	if what == "": return []
	var steps := []
	for part in _r(" (?:and|aur|और|then|phir) (?:open |launch )?|, ?").sub(what, "|", true).split("|", false):
		part = part.strip_edges()
		if part == "" or part.split(" ").size() > 4 or _r(BUILD).search(part) or _r("\\b(mission|task|website for|this|that|it|file|email|message)\\b").search(part): return []
		if SITES.has(part): steps.append({"op": "open", "args": {"target": SITES[part], "url": true}, "say": "Opening " + _title(part), "may": "apps"})
		elif FOLDERS.has(part): steps.append({"op": "files", "args": {"action": "open", "path": FOLDERS[part]}, "say": "Opening " + FOLDERS[part], "may": "apps"})
		elif _r("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.(com|org|net|in|io|dev|ai|co|edu|gov|app)(/\\S*)?$").search(part): steps.append({"op": "open", "args": {"target": "https://" + part, "url": true}, "say": "Opening " + part, "may": "apps"})
		else: steps.append({"op": "open", "args": {"target": part, "url": false}, "say": "Opening " + _title(part), "may": "apps", "guess": true})
	return steps
static func _title(s: String) -> String: return {"youtube": "YouTube", "github": "GitHub", "chatgpt": "ChatGPT", "linkedin": "LinkedIn", "x": "X"}.get(s, s.capitalize())

static func is_mission(text: String) -> bool:
	## A clear order to produce something: “build a website for me”, “ek website banao”.
	var t := clean(text); return t.split(" ").size() >= 3 and _r(BUILD).search(t) != null and _r(THING).search(t) != null and _r("(?i)^(how|what|why|when|who|can i|should|kya|kaise|kyu|क्या|कैसे)\\b").search(t) == null
