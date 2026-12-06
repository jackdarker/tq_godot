class_name UniverseBuilder
extends RefCounted
## Builds all regions and links them via data/regions/links.json
## (stairs between Dungeon, Woods, Hotel and Mansion, special connections of the school).

const REGION_FILES: Array[String] = [
	"res://data/regions/dungeon_region.json",
	"res://data/regions/woods_region.json",
	"res://data/regions/hotel_region.json",
	"res://data/regions/mansion_region.json",
	"res://data/regions/school_region.json",
	"res://data/regions/predicament_region.json",
]
const STATIC_FILE := "res://data/regions/static_rooms.json"
const PORTALS_FILE := "res://data/regions/portals.json"
const LINKS_FILE := "res://data/regions/links.json"

var pieces: Array[RoomPiece] = []
var links: Array = []
var portals: Array = []
var attempts_used := 0
var report: Array[String] = []


## Loads all pieces, links and portals WITHOUT generating a layout (used when loading a
## save game; SaveGame.restore() then places the pieces from the saved positions).
func load_static() -> void:
	_load_data_files()
	for p in RoomPiece.load_json(STATIC_FILE, true):
		pieces.append(p)
	for f in REGION_FILES:
		for p in RoomPiece.load_json(f, true):
			pieces.append(p)


func build(rng: RandomNumberGenerator) -> bool:
	_load_data_files()
	for p in RoomPiece.load_json(STATIC_FILE, true):   # Start, Loading, Capsule, Holding Pen
		p.placed = true
		pieces.append(p)
	var linked := {}
	for l in links:
		linked[l["from"]] = true
		linked[l["to"]] = true

	for f in REGION_FILES:
		var puzzle: Array[RoomPiece] = []
		for p in RoomPiece.load_json(f, true):
			if p.puzzle:
				puzzle.append(p)
			elif linked.has(p.id):      # special room reachable via a link
				p.placed = true
				pieces.append(p)
		var b := RegionBuilder.new()
		if not b.build(puzzle, rng):
			report.append("Region from %s could not be built." % f)
			return false
		attempts_used += b.attempts_used
		pieces.append_array(puzzle)
	return true


func _load_data_files() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(LINKS_FILE))
	if typeof(data) == TYPE_ARRAY:
		links = data
	var pdata = JSON.parse_string(FileAccess.get_file_as_string(PORTALS_FILE))
	if typeof(pdata) == TYPE_ARRAY:
		portals = pdata
