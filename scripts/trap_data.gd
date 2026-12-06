class_name TrapData
extends Resource
## Trap type (Inform: "kind of trap", e.g. "There are 30 wire tripwire traps").
## Effects are deliberately neutral; the trigger and reset mechanics follow the original.

enum Trigger { NONE, CLICK, WIRE, PRESSURE, STICKY }

@export var id := ""
@export var display_name := ""
@export var aliases: Array[String] = []
@export var potential_triggers: Array[int] = []   ## values from Trigger ("potentially click ...")
@export var sticky_regions: Array[String] = []    ## regions in which STICKY is allowed

@export_enum("damage", "stun", "trip", "summon", "fling", "slippery", "confuse", "poison", "alarm", "teleport", "ambush") var effect := "damage"
@export var damage := 0
@export var stun_turns := 0
@export var amount := 1             ## summon: number of monsters; slippery/confuse: duration in turns
@export var monster_id := ""        ## summon/ambush: fixed MonsterData ID (empty = random fitting monster)
@export var reusable := false       ## stays armed after triggering (tripwire)
@export var reset_turns := 60       ## turns until reset (9999 = practically never)
@export var pool_size := 0          ## number of existing copies, 0 = unlimited
@export var spawn_counts: Dictionary = {}   ## region -> number at game setup

@export_multiline var effect_text := ""
@export_multiline var environment_text := ""  ## line in the room description while revealed ("%s" = direction)
@export_multiline var examine_text := ""      ## text for "examine" while revealed ("%s" = direction)


func can_trigger(t: int) -> bool:
	return potential_triggers.has(t)
