class_name Voice
extends Node
## Ears and mouth. Records only while the owner has switched listening on, stops by itself after a pause, turns the speech into text with the
## connected AI service (or Windows, for English), and reads answers aloud with a different voice per agent.
signal changed                                          # connecting, listening, thinking, working, speaking or off
signal heard(text: String, slot: String)
signal trouble(text: String)
signal note(text: String)
const RATE := 16000
const FILE := "user://voice.json"
var cfg := {"device": "Default", "wake": false, "replies": "voice", "follow": true, "live": "ask", "language": "auto", "echo": "speakers", "transcripts": true, "voices": {}, "leak": 0.25}      # replies: voice = only to spoken orders, always, never
var file := FILE
var router: AiRouter
var desk: Desk
var hint := ""
var names := {}                   # slot -> names Windows can listen for
var mode := "off"
var slot := ""                    # who is being spoken to; "" lets the sentence decide
var caption := ""
var level := 0.0
var volume := 0.8
var chatty := false               # the last order was spoken, so keep listening after the answer
var speaking := ""
var live: LiveTalk                # real-time conversation, when a service for it is connected
var _then := true                 # listen again once this has been said
var _cap: AudioEffectCapture
var _mic: AudioStreamPlayer
var _pcm := PackedFloat32Array()
var _floor := 0.004
var _talked := 0.0
var _quiet := 0.0
var _age := 0.0
var _turn := 0
var _voices := []
var _utter := 0

func setup(r: AiRouter, d: Desk, people: Array, called: Dictionary) -> void:
	router = r; desk = d; desk.heard.connect(_event)
	var n: Array = people.map(func(p): return str(p.display_name)); hint = ", ".join(n)
	for k in called: if str(k).unicode_at(0) < 0x80: names[called[k]] = names.get(called[k], []) + [k]
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		_voices = DisplayServer.tts_get_voices()
		for k in [DisplayServer.TTS_UTTERANCE_ENDED, DisplayServer.TTS_UTTERANCE_CANCELED]: DisplayServer.tts_set_utterance_callback(k, _spoken)
	if FileAccess.file_exists(file):
		var c = JSON.parse_string(FileAccess.get_file_as_string(file))
		if c is Dictionary:
			for k in cfg: if typeof(c.get(k)) == typeof(cfg[k]): cfg[k] = c[k]
	if cfg.device in AudioServer.get_input_device_list(): AudioServer.input_device = cfg.device
	if cfg.wake: wake(true)

func put(k: String, v) -> void:
	cfg[k] = v; var f := FileAccess.open(file, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(cfg))
	if k == "device": AudioServer.input_device = v
	if k == "wake": wake(v)

func can_hear() -> bool: return not AudioServer.get_input_device_list().is_empty()
func wake(on: bool) -> void:
	## Optional: Windows listens on this PC for an agent's name. Nothing is recorded or sent until a name is heard.
	var r := await desk.ask("ear_wake" if on else "ear_wake_off", {"names": names})
	if on and not r.ok: trouble.emit("Wake words are not available: " + str(r.text))

func _event(e: Dictionary) -> void:
	match e.event:
		"wake": if mode in ["off", "speaking"]: listen(str(e.agent), true)
		"partial": if mode == "listening": caption = str(e.text); changed.emit()

# --- listening ------------------------------------------------------------------------------------------------------------------------
func _set_mode(m: String) -> void:
	if mode == m: return
	mode = m; changed.emit()

func listen(who := "", by_name := false) -> void:
	if live and live.on:
		if who == "" or who == live.slot: cancel()
		else: live.start(who)
		return
	if live and live.can() and mode == "off":
		hush()
		if await _agreed(who):
			_turn += 1; caption = ""; chatty = false
			if _mic_on(): live.start(who)
		if live.on or cfg.live != "off": return
	if mode == "listening": finish(); return
	hush(); _turn += 1; slot = who; caption = ""
	if not _mic_on(): return
	_pcm = PackedFloat32Array(); _talked = 0.0; _quiet = 0.0; _age = 0.0; _floor = 0.004; chatty = true; _set_mode("listening")
	if desk.present(): desk.ask("ear_live")            # live captions from Windows while the real recognition waits for the full sentence

func _agreed(who: String) -> bool:
	## Asked once. Free use of the service has a price in privacy, and the owner decides that.
	if cfg.live == "on": return true
	if _asking: return false
	_asking = true; var s := who if who != "" else "command"; var y := await live.brain.ask_owner(s, "Talk live through Google Gemini?", "Your voice is streamed to Google while you talk, and the answer comes back spoken. It is free, within Google's limits. On the free plan Google may use what is said to improve its products. You can switch this off in Settings, Voice.", false, Callable(), ["No, the simple way", "Talk live"], false, true)
	_asking = false; put("live", "on" if y else "off"); return y
var _asking := false

func _mic_on() -> bool:
	if not can_hear(): trouble.emit("No microphone was found. Connect one, or choose it in Settings, Voice."); return false
	if AudioServer.get_bus_index("Mic") < 0:
		AudioServer.add_bus(); var i := AudioServer.bus_count - 1; AudioServer.set_bus_name(i, "Mic"); AudioServer.set_bus_mute(i, true); _cap = AudioEffectCapture.new(); _cap.buffer_length = 1.0; AudioServer.add_bus_effect(i, _cap)
	_mic = AudioStreamPlayer.new(); _mic.stream = AudioStreamMicrophone.new(); _mic.bus = "Mic"; add_child(_mic); _mic.play(); _cap.clear_buffer(); return true

func _mic_off() -> void:
	if _mic: _mic.stop(); _mic.queue_free(); _mic = null
	level = 0.0
	if desk.alive(): desk.ask("ear_live_off")

func live_over(why: String, bad: bool) -> void:
	_mic_off(); _set_mode("off")
	if why != "" and bad: trouble.emit(why)
	elif why != "": note.emit(why)
func cancel() -> void:
	if live: live.stop()
	_turn += 1; chatty = false; _mic_off(); hush(); _set_mode("off")

func feed(s: PackedFloat32Array, d: float) -> void:
	## One slice of microphone sound. Ends the recording after a clear pause.
	if s.is_empty(): return
	var sum := 0.0
	for v in s: sum += v * v
	var rms := sqrt(sum / s.size()); level = lerpf(level, clampf(rms * 9.0, 0.0, 1.0), 0.4); _pcm.append_array(s); var talking := rms > maxf(0.010, _floor * 3.0)
	if talking: _talked += d; _quiet = 0.0
	else: _quiet += d; _floor = lerpf(_floor, rms, 0.08)
	if (_talked > 0.25 and _quiet > 1.0) or _age > 25.0: finish()
	elif _talked <= 0.25 and _age > 7.0: chatty = false; _mic_off(); _set_mode("off"); trouble.emit("I did not hear anything. Check the microphone in Settings, Voice." if level < 0.02 else "I did not catch that.")

func _process(d: float) -> void:
	if live and live.on:
		var k := _cap.get_frames_available() if _mic else 0
		if k > 0: live.feed(_cap.get_buffer(k), AudioServer.get_mix_rate())
		return
	if mode != "listening" or _mic == null: return
	_age += d; var n := _cap.get_frames_available()
	if n < 64: return
	var b := _cap.get_buffer(n); var step := AudioServer.get_mix_rate() / RATE; var s := PackedFloat32Array(); s.resize(int(n / step))
	for i in s.size():
		var a := int(i * step); var z := mini(int((i + 1) * step), n); var v := 0.0
		for j in range(a, maxi(z, a + 1)): v += b[j].x + b[j].y
		s[i] = v / (2.0 * maxi(z - a, 1))
	feed(s, n / AudioServer.get_mix_rate())

static func wav(s: PackedFloat32Array) -> PackedByteArray:
	var peak := 0.02
	for v in s: peak = maxf(peak, absf(v))
	var g := minf(0.9 / peak, 12.0); var d := PackedByteArray(); d.resize(44 + s.size() * 2)
	for i in s.size(): d.encode_s16(44 + i * 2, int(clampf(s[i] * g, -1.0, 1.0) * 32767.0))
	for k in [[0, "RIFF"], [8, "WAVE"], [12, "fmt "], [36, "data"]]: for i in 4: d[k[0] + i] = str(k[1]).unicode_at(i)
	d.encode_u32(4, 36 + s.size() * 2); d.encode_u32(16, 16); d.encode_u16(20, 1); d.encode_u16(22, 1); d.encode_u32(24, RATE); d.encode_u32(28, RATE * 2); d.encode_u16(32, 2); d.encode_u16(34, 16); d.encode_u32(40, s.size() * 2); return d

func finish() -> void:
	if mode != "listening": return
	var me := _turn; var sound := _pcm; _mic_off()
	if _talked <= 0.2 and caption == "": _set_mode("off"); return
	_set_mode("thinking"); var got := {}; var guess := caption; var t := Time.get_ticks_msec()
	if not Orders.quick(guess).is_empty() and not Orders.quick(guess)[0].get("guess", false): _give(guess, me); return          # a simple English command Windows already understood
	if router.ears().is_empty():
		if guess != "": _give(guess, me); return
		_set_mode("off"); trouble.emit("Connect an AI service that understands speech first. Groq is free and the fastest."); return
	_ask(wav(sound), got)
	while got.is_empty():
		await get_tree().process_frame
		if me != _turn: return
		var s := (Time.get_ticks_msec() - t) / 1000.0
		if (s > 14.0 and guess != "") or s > 45.0: got = {"ok": false, "text": "The speech service took too long"}
	if me != _turn: return
	if got.ok: _give(got.text, me)
	elif guess != "": _give(guess, me)
	else: _set_mode("off"); trouble.emit(str(got.text))
func _ask(w: PackedByteArray, into: Dictionary) -> void: into.merge(await router.hear(w, hint))
func _give(text: String, me: int) -> void:
	if me != _turn: return
	caption = text; _set_mode("off"); heard.emit(text, slot)

# --- speaking -------------------------------------------------------------------------------------------------------------------------
static func hinglish(t: String) -> bool:
	var r := RegEx.new(); r.compile("(?i)[\\x{0900}-\\x{097F}]|\\b(hai|hain|kar|karo|raha|rahi|nahi|mein|aap|aapka|kya|gaya|diya|ho|tha|abhi|karta|karunga|kijiye|batao|bataiye|theek|kholo|banao|mera|meri|mujhe|kaise|kyun|kab|kahan|kaun|matlab|chahiye|dikhao|wala|ka|ki|ke|ko|aur)\\b"); return r.search_all(t).size() >= 2
func say(a: Dictionary, text: String, then := true) -> void:
	if (live and live.on) or (mode in ["listening", "thinking"] and not then): return
	if _voices.is_empty() or text.strip_edges() == "" or volume <= 0.0: return
	var r := RegEx.new(); r.compile("[*_#`>|]|https?://\\S+"); text = r.sub(text, "", true).left(700); var low := ["Heera", "Zira"] if a.slot == "knowledge" else (["Ravi"] if hinglish(text) else [["David", "Mark", "Ravi"][int(a.order) % 3]])
	if a.slot == "knowledge" and not hinglish(text): low.reverse()
	var v: String = _voices[0].id
	for n in low:
		var hit := _voices.filter(func(x): return n.to_lower() in str(x.name).to_lower())
		if not hit.is_empty(): v = hit[0].id; break
	_then = then; _utter += 1; speaking = a.slot; DisplayServer.tts_stop(); DisplayServer.tts_speak(text, v, int(volume * 100.0), float(a.voice.pitch), float(a.voice.rate), _utter, true); _set_mode("speaking")
func hush() -> void:
	if speaking == "": return
	speaking = ""; _utter += 1; DisplayServer.tts_stop()
	if mode == "speaking": _set_mode("off")
func _spoken(id: int) -> void:
	if id != _utter or speaking == "": return
	var who := speaking; speaking = ""; _set_mode("off")
	if chatty and cfg.follow and _then: listen(who)
func _exit_tree() -> void:
	if not _voices.is_empty(): DisplayServer.tts_stop()
