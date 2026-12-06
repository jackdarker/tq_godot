class_name Barrier
extends RefCounted
## Inform "barrier" (Rooms/Barriers.i7x): a non-portable thing that blocks all
## exits of a room and the way into it until it opens.
##
## Opening rule ("barriers raising rule", every turn): the barrier disappears
## when the room has no dangerous enemies OR the player is not inside.
## Instead of the enemy check, `condition` can be set:
##     func(world: GameWorld, barrier: Barrier) -> bool

const KINDS := {
	"vine": {"label": "The vine wall", "open": "The vines retract and clear the way."},
	"flame": {"label": "The wall of flames", "open": "The wall of flames dies down."},
	"wind": {"label": "The wall of wind", "open": "The wall of wind settles."},
	"door": {"label": "The reinforced door", "open": "The door leaves swing open."},
	"bars": {"label": "The iron bars", "open": "The barred door swings open."},
}

var kind := ""
var display_name := ""
var open_text := ""
var room_id := ""
var condition := Callable()


static func create(p_kind: String, p_room_id: String) -> Barrier:
	var b := Barrier.new()
	var k: Dictionary = KINDS.get(p_kind, KINDS["door"])
	b.kind = p_kind
	b.display_name = k["label"]
	b.open_text = k["open"]
	b.room_id = p_room_id
	return b
