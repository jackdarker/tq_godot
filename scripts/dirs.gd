class_name Dirs
extends RefCounted
## Compass directions as bit flags. Corresponds to the Inform "directions" including
## "vector" from "Spatial Vectors and Shape". The four compass directions form
## the grid; UP/DOWN only exist as exits (stairs, region changes).

const N := 1
const E := 2
const S := 4
const W := 8
const UP := 16
const DOWN := 32
const ALL: Array[int] = [N, E, S, W]                       ## grid directions
const ALL_EXITS: Array[int] = [N, E, S, W, UP, DOWN]       ## all possible exits


static func vec(d: int) -> Vector2i:
	match d:
		N: return Vector2i(0, 1)
		E: return Vector2i(1, 0)
		S: return Vector2i(0, -1)
		W: return Vector2i(-1, 0)
	return Vector2i.ZERO


static func opposite(d: int) -> int:
	match d:
		N: return S
		S: return N
		E: return W
		W: return E
		UP: return DOWN
		DOWN: return UP
	return 0


static func label(d: int) -> String:
	match d:
		N: return "north"
		E: return "east"
		S: return "south"
		W: return "west"
		UP: return "up"
		DOWN: return "down"
	return "?"


## Returns 0 if the word is not a direction.
static func parse(word: String) -> int:
	match word:
		"n", "nord", "norden", "north": return N
		"o", "ost", "osten", "e", "east": return E
		"s", "süd", "sued", "süden", "south": return S
		"w", "west", "westen": return W
		"u", "hoch", "oben", "hinauf", "up": return UP
		"d", "runter", "unten", "hinab", "down": return DOWN
	return 0
