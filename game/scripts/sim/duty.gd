class_name Duty
extends RefCounted
## What every agent has to do right now, read from the work itself: missions here, missions in the cloud, direct orders, open questions and
## waiting lines. The characters follow this list. Nothing depends on a message that could be missed, and work never waits for a character.
##   work   = the AI or a tool is running        recover = repairing a failed step      approve = needs the owner's answer
##   queue  = waits for a free allowance or for the connection                          stand   = waits for another agent's result
##   watch  = leads a running mission
const RANK := {"approve": 6, "recover": 5, "work": 4, "queue": 3, "watch": 2, "stand": 1}
const STATE := {"work": "Working", "recover": "Recovering", "approve": "Waiting for approval", "queue": "Waiting for resources", "stand": "Waiting for a colleague", "watch": "Overseeing"}

static func read(p) -> Dictionary:
	var out := {}; var brain = p.get("brain"); var cloud = brain.cloud if brain else null
	for m in p.missions.values(): _mission(out, m, p, cloud)
	if brain == null: return out
	for s in brain.now:
		if not out.has(s) or out[s].do != "work": _put(out, s, "work", brain.now[s], "", brain.now[s])
		else: out[s].tool = brain.now[s]
	for a in brain._asks.values(): if a.yes == null and not a.get("still", false): _put(out, a.slot, "approve", "Waiting for your answer")
	return out

static func _put(out: Dictionary, slot: String, what: String, label: String, mission := "", tool := "") -> void:
	if not out.has(slot) or RANK[what] > RANK[out[slot].do]: out[slot] = {"do": what, "label": label, "mission": mission, "tool": tool}

static func _mission(out: Dictionary, m: Dictionary, p, cloud) -> void:
	var note := str(m.get("note", "")); var lead := "command"
	match m.phase:
		"planning": _put(out, lead, "queue" if note.begins_with("queued") else "work", note.left(1).to_upper() + note.substr(1) if note.begins_with("queued") else "Planning the mission", m.id)
		"briefing": for w in m.team: _put(out, w, "work" if w == lead else "stand", "Handing out the tasks" if w == lead else "Getting the task", m.id)
		"approval": _put(out, "oversight" if "oversight" in m.team else lead, "approve", "Waiting for your approval", m.id)
		"running", "cloud":
			var far: bool = m.phase == "cloud"; var cut: bool = far and cloud != null and (not cloud.connected() or cloud.trouble != ""); var any := false
			if far and m.tasks.is_empty(): _put(out, lead, "queue" if cut else "work", "No connection to the cloud" if cut else "Planning in the cloud", m.id); return
			for t in m.tasks:
				var held := str(t.get("note", "")).begins_with("queued")
				if t.state in ["active", "travel"]:
					any = true
					if cut: _put(out, t.agent, "queue", "No connection to the cloud", m.id)
					else: _put(out, t.agent, "queue" if held else "work", str(t.note).left(1).to_upper() + str(t.note).substr(1) if held else t.name + (", in the cloud" if far else ""), m.id)
				elif t.state == "recovering": any = true; _put(out, "recovery", "recover", "Repairing “%s”" % t.name, m.id); _put(out, t.agent, "stand", "Waiting for the repair", m.id)
			for t in m.tasks:
				if t.state != "waiting": continue
				var on := ""
				for k in t.needs: if m.tasks[int(k)].state != "done": on = m.tasks[int(k)].agent; break
				_put(out, t.agent, "stand", "Waiting for %s" % p.say(on) if on != "" and p.has_method("say") else "Next in line", m.id)
			if any or far: _put(out, lead, "watch", "Following the mission", m.id)
