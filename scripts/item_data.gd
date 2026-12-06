class_name ItemData
extends RefCounted
## Inform "thing". The location is an ID: room ID, "player" or the ID of a container.

var id := ""
var display_name := ""
var description := ""
var aliases: Array[String] = []
var portable := true
var is_container := false
var is_open := false
var location := ""
var heal := 0             ## health restored by `use`
var cures := ""           ## status removed by `use` ("poison")
var listed := true        ## false = does not show up in "Here:" (scenery like revealed traps)


func name_words() -> Array[String]:
	var out: Array[String] = []
	for w in display_name.to_lower().split(" ", false):
		out.append(w)
	for a in aliases:
		out.append(a.to_lower())
	return out
