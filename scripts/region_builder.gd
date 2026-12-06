class_name RegionBuilder
extends RefCounted
## Port of "Region Building" (solve the puzzle / flip the table around).
##
## Idea: there is a set of pieces with doors. Placed pieces have open
## "sockets" (door present, neighbouring cell empty). Pick a piece and a
## socket at random, then look for an unplaced piece that fits:
##   1. "fully ready": all neighbours already adjacent line up door-to-door
##   2. otherwise "mostly ready": only the chosen door fits
##   3. otherwise mark the socket as impossible
## In both cases the piece must be "allowed" (forbidden directions).
## The "last" socket of a direction must not be closed with dead ends at
## first (closing-forbidden), otherwise the region ends too early.
## If mandatory rooms are missing in the end -> reset everything ("flip the table").

const LO := 1    ## grid border 0 and 24 remain "Solid Rock", as in the original
const HI := 23
const MAX_STEPS := 5000

var rng: RandomNumberGenerator
var pieces: Array[RoomPiece] = []
var grid: Dictionary = {}         ## Vector3i -> RoomPiece
var impossible: Dictionary = {}   ## room ID -> {dir: true}
var attempts_used := 0
var debug := false


func build(p_pieces: Array[RoomPiece], p_rng: RandomNumberGenerator, max_attempts := 20) -> bool:
	pieces = p_pieces
	rng = p_rng
	for attempt in max_attempts:
		attempts_used = attempt + 1
		_reset()
		_solve()
		if _mandatory_placed():
			_connect_exits()
			return true
	return false


## Neighbouring cell in direction d (same level).
static func step(c: Vector3i, d: int) -> Vector3i:
	var v := Dirs.vec(d)
	return Vector3i(c.x + v.x, c.y + v.y, c.z)


func _reset() -> void:
	grid.clear()
	impossible.clear()
	for p in pieces:
		impossible[p.id] = {}
		p.exits.clear()
		if p.pinned:
			p.placed = true
			grid[p.pos] = p
		else:
			p.placed = false
			p.pos = Vector3i.ZERO


func _solve() -> void:
	var only_singles := false
	var steps := 0
	while steps < MAX_STEPS:
		steps += 1
		var solvable: Array[RoomPiece] = []
		for p in pieces:
			if p.placed and not _open_sockets(p).is_empty():
				solvable.append(p)
		if solvable.is_empty():
			if only_singles:
				return
			only_singles = true            # "ONLY SINGLES LEFT"
			for k in impossible:
				impossible[k] = {}
			continue
		var target: RoomPiece = solvable[rng.randi_range(0, solvable.size() - 1)]
		var sockets := _open_sockets(target)
		var d: int = sockets[rng.randi_range(0, sockets.size() - 1)]
		var forbid_closing := (not only_singles) and _is_final_one(d, target)
		var tgt := step(target.pos, d)
		if not _in_bounds(tgt):
			impossible[target.id][d] = true
			continue
		var cand := _candidates(tgt, d, forbid_closing, true)
		if cand.is_empty():
			cand = _candidates(tgt, d, forbid_closing, false)
		if cand.is_empty():
			impossible[target.id][d] = true
			continue
		var chosen: RoomPiece = cand[rng.randi_range(0, cand.size() - 1)]
		chosen.pos = tgt
		chosen.placed = true
		grid[tgt] = chosen
		if debug:
			print("%s -> %s from %s at %s" % [chosen.id, Dirs.label(d), target.id, tgt])


func _in_bounds(c: Vector3i) -> bool:
	return c.x >= LO and c.x <= HI and c.y >= LO and c.y <= HI


## "empty puzzle socket": door present, not marked impossible, cell free.
func _open_sockets(p: RoomPiece) -> Array[int]:
	var out: Array[int] = []
	for d in Dirs.ALL:
		if p.has_door(d) and not impossible[p.id].has(d) and not grid.has(step(p.pos, d)):
			out.append(d)
	return out


## "the-final-one": no other placed piece still has a socket in direction d.
func _is_final_one(d: int, target: RoomPiece) -> bool:
	for q in pieces:
		if q.placed and q != target and _open_sockets(q).has(d):
			return false
	return true


func _candidates(tgt: Vector3i, d: int, forbid_closing: bool, full: bool) -> Array[RoomPiece]:
	var out: Array[RoomPiece] = []
	for p in pieces:
		if p.placed or not p.has_door(Dirs.opposite(d)):
			continue
		if forbid_closing and p.door_count() == 1 and not p.mandatory:
			continue
		if not _allowed(p, tgt):
			continue
		if full and not _doors_line_up(p, tgt):
			continue
		out.append(p)
	return out


## "allowed" + "standard puzzle restrictions rule":
##  - no neighbour may stand in the forbidden directions of the piece
##  - no neighbour may have us on one of its forbidden sides
func _allowed(p: RoomPiece, tgt: Vector3i) -> bool:
	for f in p.forbidden:
		if grid.has(step(tgt, f)):
			return false
	for d in Dirs.ALL:
		var nb: RoomPiece = grid.get(step(tgt, d))
		if nb != null and nb.forbidden.has(Dirs.opposite(d)):
			return false
	return true


## Do all already occupied neighbouring cells line up door-to-door?
func _doors_line_up(p: RoomPiece, tgt: Vector3i) -> bool:
	for dd in Dirs.ALL:
		var nb: RoomPiece = grid.get(step(tgt, dd))
		if nb != null and p.has_door(dd) != nb.has_door(Dirs.opposite(dd)):
			return false
	return true


func _mandatory_placed() -> bool:
	for p in pieces:
		if p.mandatory and not p.placed:
			return false
	return true


## Derive the real exits from doors + neighbours. Everything else stays
## wall ("Solid Rock").
func _connect_exits() -> void:
	for p in pieces:
		if not p.placed:
			continue
		if not p.fixed_exits.is_empty():
			p.exits = p.fixed_exits.duplicate()
			continue
		for d in Dirs.ALL:
			if not p.has_door(d):
				continue
			var nb: RoomPiece = grid.get(step(p.pos, d))
			if nb != null and nb.has_door(Dirs.opposite(d)):
				p.exits[d] = nb.id
