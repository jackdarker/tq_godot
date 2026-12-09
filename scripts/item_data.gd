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
var worn := false         ## currently worn (see Wardrobe)
var worn_seq := 0         ## order of putting on; defines the layer (1 = innermost)
var kind := ""            ## kind from the ItemCatalog ("" = hand-made item)
var heal := 0             ## health restored by `use`
var cures := ""           ## status removed by `use` ("poison")
var listed := true        ## false = does not show up in "Here:" (scenery like revealed traps)


func name_words() -> Array[String]:
	var out: Array[String] = []
	for w in display_name.to_lower().split(" ", false):
		out.append(w)
	for a in aliases:
		out.append(a.to_lower())
	# Catalog items can also be addressed by the words of their kind name, e.g. "ribbon dress" for a
	# thing whose short name is "red ribbons".
	if kind != "":
		for w in kind.to_lower().replace("-", " ").split(" ", false):
			if not out.has(w):
				out.append(w)
	return out
