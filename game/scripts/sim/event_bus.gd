class_name EventBus
extends RefCounted
## The only channel between the working agents and the headquarters: the scene and the interface listen to these events.
## The app only sends real ones. The life test marks its own as simulated.
signal event(e: Dictionary)
const TYPES := ["MissionAssigned", "AgentPlanning", "ToolExecutionStarted", "AgentResearching", "AgentCoding", "AgentCollaborating", "AgentWorking", "WaitingForApproval",
	"ApprovalResolved", "MissionCheckpointSaved", "AgentRecovering", "AgentTaskCompleted", "MissionCompleted", "MissionFailed", "MissionCancelled", "MissionHandedOver", "ResourceUpdate", "ToolUsed", "AgentCalled"]
var clock := 0.0
var log: Array[Dictionary] = []

func send(type: String, mission: String, agent := "", data := {}, simulated := false) -> void:
	assert(type in TYPES, "Unknown event " + type)
	var e := {"type": type, "mission": mission, "agent": agent, "data": data, "simulated": simulated, "at": clock}
	log.append(e)
	if log.size() > 2000: log = log.slice(500)
	event.emit(e)
