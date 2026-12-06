class_name TrapInstance
extends ItemData
## A placed trap. Inherits from ItemData: it is only put into the room as a thing
## (and thus examinable) while it is revealed ("revealed").
## States as in the original: untriggered = armed, triggered = known to the player,
## expired, revealed/unrevealed, reset-timer, memory (tripwire).

var data: TrapData
var room_id := ""
var trigger: int = TrapData.Trigger.NONE
var direction := 0          ## for WIRE/PRESSURE: exit of the room the trap lies across
var container_id := ""      ## for CLICK: the container that sets off the trap
var armed := true
var triggered := false
var expired := false
var revealed := false
var reset_timer := 0
var memory := 0             ## tripwire: for this many turns it stays fresh in the player's mind


func environment_line() -> String:
	var s := data.environment_text
	if s == "":
		return ""
	return s % Dirs.label(direction) if s.contains("%s") else s


func examine_line() -> String:
	var s := data.examine_text
	return s % Dirs.label(direction) if s.contains("%s") else s
