class_name CommandParser
extends RefCounted
## Simple verb-object parser (German + English). Passes an action to
## world.try_action(). Custom verbs: add them to VERBS and attach rules in
## DefaultRules.register().

const ARTICLES: Array[String] = ["der", "die", "das", "den", "dem", "ein", "eine", "einen", "the", "a", "an"]
const NO_NOUN: Array[String] = ["look", "inventory", "wait", "map", "help", "go", "portal", "flee", "worn"]

const VERBS := {
	"go": ["gehe", "geh", "gehen", "go", "walk"],
	"look": ["schau", "schaue", "l", "look", "umsehen"],
	"examine": ["untersuche", "x", "examine", "betrachte", "inspect"],
	"take": ["nimm", "nehme", "nehmen", "take", "get", "hol"],
	"drop": ["lass", "leg", "ablegen", "drop", "wirf"],
	"open": ["öffne", "oeffne", "open"],
	"push": ["drücke", "druecke", "push", "press", "betätige"],
	"portal": ["portal", "teleport", "warp"],
	"attack": ["greife", "greif", "attack", "hit", "schlage", "kämpfe", "kaempfe"],
	"flee": ["flieh", "fliehe", "flee", "renn", "rennen", "lauf"],
	"use": ["use", "eat", "drink", "benutze", "iss", "trink"],
	"wear": ["wear", "don", "trage", "anziehen", "ziehe"],
	"remove": ["remove", "doff", "ausziehen", "entferne"],
	"worn": ["worn", "clothes", "clothing", "equipment", "kleidung", "ausrüstung"],
	"save": ["save", "speichere", "speichern"],
	"load": ["load", "lade", "laden"],
	"saves": ["saves", "spielstände", "spielstaende"],
	"inventory": ["inventar", "i", "inv", "inventory"],
	"wait": ["warte", "z", "wait"],
	"map": ["karte", "map"],
	"help": ["hilfe", "help", "?"],
}

var _verb_map := {}


func _init() -> void:
	for action in VERBS:
		for word in VERBS[action]:
			_verb_map[word] = action


func execute(w: GameWorld, line: String) -> void:
	var tokens: Array[String] = []
	for t in line.to_lower().strip_edges().split(" ", false):
		tokens.append(t)
	if tokens.is_empty():
		w.say("Please enter a command.")
		return

	# Two-word forms: "take off X", "put on X", German "ziehe X aus".
	if tokens.size() >= 2 and tokens[0] == "take" and tokens[1] == "off":
		var fixed: Array[String] = ["remove"]
		fixed.append_array(tokens.slice(2))
		tokens = fixed
	elif tokens.size() >= 2 and tokens[0] == "put" and tokens[1] == "on":
		var fixed2: Array[String] = ["wear"]
		fixed2.append_array(tokens.slice(2))
		tokens = fixed2
	elif tokens.size() >= 3 and tokens[0] == "ziehe" and tokens[tokens.size() - 1] == "aus":
		var fixed3: Array[String] = ["remove"]
		fixed3.append_array(tokens.slice(1, tokens.size() - 1))
		tokens = fixed3

	# A bare direction ("n", "east") means "go ...".
	if tokens.size() == 1 and Dirs.parse(tokens[0]) != 0:
		w.try_action("go", null, Dirs.parse(tokens[0]))
		return

	var verb: String = tokens[0]
	if verb == "debug":
		_debug(w, tokens)
		return
	if not _verb_map.has(verb):
		w.say("I don't know that verb. (help)")
		return
	var action: String = _verb_map[verb]

	var rest: Array[String] = []
	for t in tokens.slice(1):
		if not ARTICLES.has(t):
			rest.append(t)

	match action:
		"help":
			w.say("Commands: n/e/s/w/up/down, look, examine X, take X, drop X, open X, push X, use X, wear X, remove X, worn, attack X, flee, portal [target], save [name], load [name], inventory, wait, map. (German verbs work too: gehe, nimm, schau, ...)")
		"save":
			w.save_requested.emit(" ".join(rest))
		"load":
			w.load_requested.emit(" ".join(rest))
		"saves":
			var slots := SaveGame.list_slots()
			w.say("Saved games: %s" % (", ".join(slots) if not slots.is_empty() else "none"))
		"portal":
			w.try_action("portal", null, 0, null, " ".join(rest))
		"go":
			var d := Dirs.parse(rest[0]) if not rest.is_empty() else 0
			if d == 0:
				w.say("Which way?")
			else:
				w.try_action("go", null, d)
		_:
			var noun: ItemData = null
			if not NO_NOUN.has(action) or not rest.is_empty():
				if not rest.is_empty():
					noun = w.find_item(rest)
					if noun == null:
						w.say("You don't see that here.")
						return
			w.try_action(action, noun)


func _debug(w: GameWorld, tokens: Array[String]) -> void:
	if tokens.size() > 1 and tokens[1] == "traps":
		for t in w.traps:
			var trig :String= ["-", "click", "wire", "pressure", "sticky"][t.trigger]
			w.say("%s in %s: %s, direction %s, container %s | %s%s%s" % [
				t.data.display_name, t.room_id, trig, Dirs.label(t.direction), t.container_id,
				"armed" if t.armed else "triggered", ", revealed" if t.revealed else "",
				(", reset in %d" % t.reset_timer) if t.reset_timer > 0 else ""])
	elif tokens.size() > 2 and tokens[1] == "trap":
		# Place a trap from the catalog in the current room: debug trap tripwire|summoning|sprinkler|catapult|laser|dart|spikes|glue
		for d in TrapCatalog.all():
			if d.id == tokens[2]:
				var t := TrapDeployer.deploy(w, d, w.current_room())
				w.say("Trap placed." if t != null else "That didn't work here (e.g. no container for a click trap).")
	elif tokens.size() > 1 and tokens[1] == "rooms":
		w.say("%d rooms placed" % w.rooms.size())
	elif tokens.size() > 1 and tokens[1] == "monsters":
		for m in w.monsters:
			w.say("%s in %s (HP %d/%d, Schwierigkeit %d, %s)" % [
				m.display_name, m.location, m.health, m.max_health(w.combat_speed), m.difficulty,
				"active" if m.interested else ("asleep" if not m.is_awake() else "calm")])
	elif tokens.size() > 1 and tokens[1] == "spawn":
		# Test monster in the current room, immediately after you: debug spawn [id]
		var want: String = tokens[2] if tokens.size() > 2 else "guard"
		for t in DemoContent.monster_templates():
			if t.id == want:
				var m := MonsterSystem.create(w, t, w.player_room)
				m.interested = true
				w.say("%s erscheint." % m.nom().capitalize())
	elif tokens.size() > 1 and tokens[1] == "kinds":
		# debug kinds [word]: list item kinds from the catalog that match the word
		if w.item_catalog == null:
			w.say("No item catalog loaded.")
		else:
			var found := w.item_catalog.find_by_word(tokens[2]) if tokens.size() > 2 else w.item_catalog.concrete_kinds()
			w.say("%d kinds: %s" % [found.size(), ", ".join(found.slice(0, 30))])
	elif tokens.size() > 2 and tokens[1] == "item":
		# debug item <kind>: puts an item of that kind into your inventory
		var wanted := " ".join(tokens.slice(2))
		if w.item_catalog == null:
			w.say("No item catalog loaded.")
		else:
			var kind_name := wanted if w.item_catalog.has_kind(wanted) else ""
			if kind_name == "":
				var matches := w.item_catalog.find_by_word(wanted)
				kind_name = matches[0] if not matches.is_empty() else ""
			var made := w.item_catalog.make_item(w, kind_name, "player") if kind_name != "" else null
			w.say("You now carry: %s." % made.display_name if made != null else "No such kind.")
	elif tokens.size() > 1 and tokens[1] == "barrier":
		# Test barrier in the current room: opens after 3 turns.
		var start_turn := w.turn
		var kind: String = tokens[2] if tokens.size() > 2 and Barrier.KINDS.has(tokens[2]) else "vine"
		var b := w.add_barrier(kind, w.player_room)
		b.condition = func(world: GameWorld, _b: Barrier) -> bool: return world.turn >= start_turn + 3
		w.say("Barrier (%s) placed, opens in 3 turns." % kind)
