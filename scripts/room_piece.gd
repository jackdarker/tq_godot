class_name RoomPiece
extends Resource
## A "puzzle piece". Corresponds to an Inform room with "shape" (doors N/E/S/W),
## "grid position", "pinned", "mandatory" and the forbidden directions.

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export_flags("N:1", "E:2", "S:4", "W:8") var doors := 0
@export var pinned := false     ## fixed position, is never moved
@export var mandatory := false  ## must be placed after building

var region := ""                ## "Dungeon", "Woods", "Hotel", "Mansion", "School"
var kind := ""                  ## labyrinth, jungle, modern, haunted, academic
var flags: Array[String] = []   ## important, untrappable, unspawnable, bossed, no-roof ...
var tags: Array[String] = []    ## sandy, dodgy, creaky, guest, corporate, toilets ...
var forbidden: Array[int] = []  ## directions (Dirs.*) in which NO neighbour may stand
var has_up := false             ## vertical doors (stairs); the generator doesn't use them yet
var has_down := false
var puzzle := true              ## false = special room outside the grid (e.g. boss chamber)

var pos := Vector3i.ZERO        ## x = east, y = north, z = level
var placed := false
var exits: Dictionary = {}      ## dir (int) -> room ID (real connections only)
var fixed_exits: Dictionary = {} ## for regions with a fixed map: exits from the source relations
var visited := false


func cell() -> Vector2i:
	return Vector2i(pos.x, pos.y)


func has_door(d: int) -> bool:
	return (doors & d) != 0


func has_flag(f: String) -> bool:
	return flags.has(f)


func door_count() -> int:
	var n := 0
	for d in Dirs.ALL:
		if has_door(d):
			n += 1
	return n


## Reads a JSON file produced by the converter (tools/convert_rooms.py) or by hand.
## Special rooms (puzzle = false) are only returned with include_special = true.
static func load_json(path: String, include_special := false) -> Array[RoomPiece]:
	var out: Array[RoomPiece] = []
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_ARRAY:
		push_error("Could not read %s" % path)
		return out
	for e in data:
		var p := RoomPiece.new()
		p.puzzle = bool(e.get("puzzle", true))
		if not p.puzzle and not include_special:
			continue
		p.id = e["id"]
		p.display_name = e.get("name", e["id"])
		p.description = e.get("description", "")
		p.doors = int(e["doors"])
		p.pinned = bool(e.get("pinned", false))
		p.mandatory = bool(e.get("mandatory", false))
		p.region = e.get("region", "")
		p.kind = e.get("kind", "")
		for f in e.get("flags", []):
			p.flags.append(str(f))
		for t in e.get("tags", []):
			p.tags.append(str(t))
		for w in e.get("forbidden", []):
			var d := Dirs.parse(str(w))
			if d != 0:
				p.forbidden.append(d)
		var fe: Dictionary = e.get("exits", {})
		for k in fe:
			var fd := Dirs.parse(str(k))
			if fd != 0:
				p.fixed_exits[fd] = str(fe[k])
		var v: Dictionary = e.get("vertical", {})
		p.has_up = bool(v.get("up", false))
		p.has_down = bool(v.get("down", false))
		if e.has("pos"):
			var a: Array = e["pos"]
			p.pos = Vector3i(int(a[0]), int(a[1]), int(a[2]) if a.size() > 2 else 0)
		out.append(p)
	return out
