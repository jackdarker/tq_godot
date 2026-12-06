class_name MonsterInstance
extends ItemData
## A monster in the world. Inherits from ItemData so that it appears like any thing in the room
## (examine, target of commands) and "lies" in the room.

var data: MonsterData
var difficulty := 5
var health := 10
var sleep := 0            ## turns until it wakes up (awake = sleep <= 0)
var boredom := 0          ## turns until it pays attention to the player again
var scared := 0           ## turns it keeps fleeing
var interested := false   ## actively seeks contact with the player
var hostile := true       ## "unfriendly"
var alive := true
var moved := false
var seeked := false
var time_alive := 0


## Original: (10 + difficulty * 7 / 3) * combatSpeed
func max_health(combat_speed := 1.0) -> int:
	return int((10.0 + floorf(difficulty * 7.0 / 3.0)) * combat_speed)


func nom() -> String:
	return "the " + display_name.to_lower()


func acc() -> String:
	return nom()


func is_awake() -> bool:
	return sleep <= 0


func status_text() -> String:
	var s := ""
	if not is_awake():
		s = "It is asleep."
	elif scared > 0:
		s = "It looks frightened."
	elif interested and hostile:
		s = "It has you in its sights."
	elif not hostile:
		s = "It looks peaceful."
	else:
		s = "It ignores you."
	var ratio := float(health) / float(maxi(1, max_health()))
	if ratio < 0.34:
		s += " It is badly hurt."
	elif ratio < 0.67:
		s += " It is wounded."
	return s
