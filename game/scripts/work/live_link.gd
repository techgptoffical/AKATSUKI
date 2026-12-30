class_name LiveLink
extends RefCounted
## One open line to a service that listens and speaks at the same time. This class is what the app knows; `Gemini` below is the first service
## behind it. Another provider needs only the same few functions and signals.
signal opened
signal sound(pcm: PackedByteArray)                       # 16-bit mono at `rate_out`
signal heard(text: String)                               # what the owner said, as far as it is understood
signal said(text: String)                                # the words of the spoken answer
signal cut                                               # the owner spoke over the answer
signal turn_over
signal call(id: String, name: String, args: Dictionary)
signal uncall(ids: Array)
signal lost(code: int, why: String)                      # closed by the service or the network
var rate_out := 24000
var handle := ""                                         # lets a dropped line go on where it was
var used_in := 0
var used_out := 0
var ready := false

func open(_o: Dictionary) -> bool: return false
func poll() -> void: pass
func hear(_pcm: PackedByteArray) -> void: pass
func pause() -> void: pass                               # the microphone was muted
func tell(_text: String) -> void: pass
func answer(_id: String, _name: String, _result: Dictionary, _now: bool) -> void: pass
func close() -> void: pass

static func safe(url: String) -> bool: return url.begins_with("wss://") or url.begins_with("ws://127.0.0.1:")
static func join(before: String, piece: String) -> String:
	## The service may send transcripts in pieces or repeat them from the start. Both end up as one sentence.
	return piece if before != "" and piece.length() >= before.length() and piece.begins_with(before) else before + piece

class Gemini extends LiveLink:
	var _ws: WebSocketPeer
	var _setup := {}
	var _sent := false
	var _i := 0
	var _o := 0

	func open(o: Dictionary) -> bool:
		if not LiveLink.safe(o.url): return false
		var speech := {"voiceConfig": {"prebuiltVoiceConfig": {"voiceName": o.voice}}}
		if o.get("language", "") != "": speech["languageCode"] = o.language
		_setup = {"model": "models/" + str(o.model), "generationConfig": {"responseModalities": ["AUDIO"], "speechConfig": speech}, "systemInstruction": {"parts": [{"text": o.system}]},
			"inputAudioTranscription": {}, "outputAudioTranscription": {}, "contextWindowCompression": {"slidingWindow": {}}, "sessionResumption": {"handle": handle} if handle != "" else {}, "realtimeInputConfig": {"automaticActivityDetection": {"silenceDurationMs": 600, "prefixPaddingMs": 200}}}
		if not o.get("tools", []).is_empty(): _setup["tools"] = [{"functionDeclarations": o.tools}]
		_ws = WebSocketPeer.new(); _ws.inbound_buffer_size = 8 << 20; _ws.outbound_buffer_size = 2 << 20; _ws.max_queued_packets = 4096; _ws.handshake_headers = PackedStringArray(["x-goog-api-key: " + str(o.key)])          # in a header, so the key never stands in an address
		_sent = false; ready = false; return _ws.connect_to_url(o.url) == OK

	func _send(d: Dictionary) -> void: if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN: _ws.send_text(JSON.stringify(d))
	func hear(pcm: PackedByteArray) -> void: if ready: _send({"realtimeInput": {"audio": {"data": Marshalls.raw_to_base64(pcm), "mimeType": "audio/pcm;rate=16000"}}})
	func pause() -> void: if ready: _send({"realtimeInput": {"audioStreamEnd": true}})
	func tell(text: String) -> void: if ready: _send({"realtimeInput": {"text": text}})
	func answer(id: String, name: String, result: Dictionary, now: bool) -> void: _send({"toolResponse": {"functionResponses": [{"id": id, "name": name, "response": result, "scheduling": "INTERRUPT" if now else "WHEN_IDLE"}]}})
	func close() -> void:
		if _ws: _ws.close(1000)
		_ws = null; ready = false

	func poll() -> void:
		if _ws == null: return
		_ws.poll(); var s := _ws.get_ready_state()
		if s == WebSocketPeer.STATE_OPEN and not _sent: _sent = true; _send({"setup": _setup})
		while _ws and _ws.get_available_packet_count() > 0:
			var j := JSON.new()
			if j.parse(_ws.get_packet().get_string_from_utf8()) == OK and j.data is Dictionary: _read(j.data)
		if _ws and s == WebSocketPeer.STATE_CLOSED: var c := _ws.get_close_code(); var why := _ws.get_close_reason(); _ws = null; ready = false; lost.emit(c, why)

	func _read(d: Dictionary) -> void:
		if d.has("setupComplete"): ready = true; opened.emit()
		if d.get("sessionResumptionUpdate") is Dictionary: if d.sessionResumptionUpdate.get("resumable", false): handle = str(d.sessionResumptionUpdate.get("newHandle", handle))
		if d.get("usageMetadata") is Dictionary: _i = int(d.usageMetadata.get("promptTokenCount", _i)); _o = int(d.usageMetadata.get("responseTokenCount", _o))
		var c = d.get("serverContent")
		if c is Dictionary:
			if c.get("inputTranscription") is Dictionary: heard.emit(str(c.inputTranscription.get("text", "")))
			if c.get("modelTurn") is Dictionary:
				for p in c.modelTurn.get("parts", []): if p is Dictionary and p.get("inlineData") is Dictionary: sound.emit(Marshalls.base64_to_raw(str(p.inlineData.get("data", ""))))
			if c.get("outputTranscription") is Dictionary: said.emit(str(c.outputTranscription.get("text", "")))
			if c.get("interrupted", false): cut.emit()
			if c.get("turnComplete", false): used_in += _i; used_out += _o; _i = 0; _o = 0; turn_over.emit()
		if d.get("toolCall") is Dictionary: for f in d.toolCall.get("functionCalls", []): call.emit(str(f.get("id", "")), str(f.get("name", "")), f.args if f.get("args") is Dictionary else {})
		if d.get("toolCallCancellation") is Dictionary: uncall.emit(d.toolCallCancellation.get("ids", []))
		if d.has("goAway"): var w := _ws; _ws = null; ready = false; w.close(1000); lost.emit(1012, "The line is renewed")
