class_name AgentMemory
extends RefCounted
## What one agent remembers between days: facts, lessons and the recent conversation. One small file per agent, on this PC only.
var root := "user://agents"
var data := {}

func of(slot: String) -> Dictionary:
	if not data.has(slot):
		var d = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(slot + ".json"))) if FileAccess.file_exists(root.path_join(slot + ".json")) else null
		data[slot] = {"facts": [], "talk": []}
		if d is Dictionary: for k in data[slot]: if d.get(k) is Array: data[slot][k] = d[k]
	return data[slot]

func save(slot: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root)); var f := FileAccess.open(root.path_join(slot + ".json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(of(slot), "\t"))

func learn(slot: String, fact: String) -> bool:
	fact = fact.strip_edges().replace("\n", " ").left(300); var m := of(slot)
	if fact == "" or fact in m.facts: return false
	m.facts.append(fact)
	while m.facts.size() > 40: m.facts.pop_front()
	save(slot); return true

func said(slot: String, who: String, text: String, extra := {}) -> Dictionary:
	var e := {"who": who, "text": text, "at": Time.get_datetime_string_from_system(false, true)}; e.merge(extra); var m := of(slot); m.talk.append(e)
	while m.talk.size() > 60: m.talk.pop_front()
	save(slot); return e

func recent(slot: String, n := 12) -> Array:
	## The last turns in chat form. Error lines are left out.
	var out := []
	for e in of(slot).talk.slice(-n): if e.who in ["you", "agent"] and e.text != "": out.append({"role": "user" if e.who == "you" else "assistant", "content": str(e.text).left(3000)})
	return out
func forget(slot: String) -> void: data[slot] = {"facts": [], "talk": []}; save(slot)
