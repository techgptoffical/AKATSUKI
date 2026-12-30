class_name TalkBar
extends PanelContainer
## A voice conversation, on every page: who is listening, what was understood, and one button to finish or leave.
## The bars follow the real microphone level. While nobody speaks into it they rest.
var sh: Shell
var _who := "?"
var _face := MarginContainer.new()
var _name: Label
var _state: Label
var _cap: Label
var _wave := Control.new()
var _go: Button
var _mute: Button
var _still: Button
var _levels := []

func setup(s: Shell) -> void:
	sh = s; Glass.on(self, 12, 34.0, "float", {"tint": Color(0.07, 0.074, 0.08, 0.7)}); hide(); _name = Ui.label("", Ui.TXT, 15, 600); _state = Ui.label("", Ui.MID, 13); _cap = Ui.clip(Ui.label("", Ui.TXT, 14)); _wave.custom_minimum_size = Vector2(108, 34); _wave.size_flags_vertical = SIZE_SHRINK_CENTER; _wave.draw.connect(_bars)
	var words := Ui.wide(Ui.col(1, [Ui.row(8, [_name, _state]), _cap])); words.size_flags_vertical = SIZE_SHRINK_CENTER; _go = Ui.orb("check", "Done speaking", func(): sh.voice.finish(), 44)
	_mute = Ui.tool("mic", "Mute the microphone", func(): sh.voice.live.set_mute(not sh.voice.live.mute), 44); _still = Ui.tool("speaker", "Mute the voice", func(): sh.voice.live.quiet = not sh.voice.live.quiet, 44)
	add_child(Ui.row(14, [_face, words, _wave, _go, _mute, _still, Ui.tool("close", "End the conversation (Esc)", func(): sh.voice.cancel(), 44)]))

func _process(_d: float) -> void:
	var v := sh.voice; visible = v.mode != "off"
	if not visible: return
	if v.slot != _who:
		_who = v.slot; Ui.clear(_face); var a: Dictionary = sh.brain.people.get(_who, {}); _face.add_child(Ui.face(a, 44, 0.5) if not a.is_empty() else Ui.glyph("wave", 28, Ui.TXT)); _name.text = a.get("display_name", "Your team")
	_state.text = {"listening": "Listening", "thinking": "Understanding", "speaking": "Speaking", "connecting": "Connecting", "working": "Working, you can go on talking"}.get(v.mode, ""); var real: bool = v.live != null and v.live.on
	_mute.visible = real; _still.visible = real
	if real:
		_mute.modulate.a = 0.4 if v.live.mute else 1.0; _still.modulate.a = 0.4 if v.live.quiet else 1.0; _mute.tooltip_text = "Microphone is muted. Press to speak" if v.live.mute else "Mute the microphone"
		if v.live.mute: _state.text = "Muted"
	_cap.text = v.caption if v.caption != "" else ("Say what you need" if v.mode == "listening" else ""); _cap.visible = _cap.text != ""; _cap.add_theme_color_override("font_color", Ui.TXT if v.caption != "" else Ui.DIM)
	_go.visible = v.mode == "listening" and not real; _levels.append(v.level if v.mode == "listening" or real else 0.0); _levels = _levels.slice(-60); _wave.queue_redraw()

func _bars() -> void:
	for i in 18:
		var v: float = _levels[-1 - i * 2] if _levels.size() > i * 2 else 0.0; var h := 4.0 + 28.0 * clampf(v, 0.0, 1.0)
		_wave.draw_style_box(Ui.box(Color(1, 1, 1, 0.95 - i * 0.042), 0, 2), Rect2(104 - i * 6, 17 - h / 2.0, 3, h))
