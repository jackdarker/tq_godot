class_name UiActions
extends RefCounted
## Pure logic of the button UI: which actions exist in the current situation and what each key does.
## It contains no nodes, so it can be unit-tested (tests/run_tests.gd, section "ui logic").
##
## Commands are short strings:
##   go:<direction>   look   wait   flee   portal:<n>   here:<n>   tab:<name>   sel:<what>   save   load   console

const KEYMAP := {
	KEY_UP: "go:north", KEY_W: "go:north", KEY_DOWN: "go:south", KEY_S: "go:south",
	KEY_LEFT: "go:west", KEY_A: "go:west", KEY_RIGHT: "go:east", KEY_D: "go:east",
	KEY_R: "go:up", KEY_PAGEUP: "go:up", KEY_F: "go:down", KEY_PAGEDOWN: "go:down",
	KEY_SPACE: "wait", KEY_L: "look", KEY_X: "flee",
	KEY_M: "tab:map", KEY_I: "tab:inventory", KEY_C: "tab:equipment",
	KEY_ENTER: "sel:default", KEY_KP_ENTER: "sel:default",
	KEY_E: "sel:examine", KEY_U: "sel:use", KEY_T: "sel:toggle_wear",
	KEY_DELETE: "sel:drop", KEY_BACKSPACE: "sel:drop", KEY_ESCAPE: "sel:clear",
	KEY_F5: "save", KEY_F9: "load", KEY_QUOTELEFT: "console",
}

const PORTAL_KEYWORD := {
	"Dungeon": "dungeon", "Hotel": "hotel", "Mansion": "mansion", "School": "school", "Predicament": "extra",
}

const HELP_TEXT := "Keys: arrows / WASD move, R / F up / down, Space wait, L look, X flee, 1-9 act on things here, " \
		+ "I / C / M switch tab, Enter default action, E examine, T wear / take off, U use, Del drop, " \
		+ "F1-F4 portal, F5 save, F9 load, ` console"


## "" if the key has no meaning.
static func command_for_key(keycode: int) -> String:
	if KEYMAP.has(keycode):
		return KEYMAP[keycode]
	if keycode >= KEY_1 and keycode <= KEY_9:
		return "here:%d" % (keycode - KEY_1 + 1)
	if keycode >= KEY_F1 and keycode <= KEY_F4:
		return "portal:%d" % (keycode - KEY_F1 + 1)
	return ""


## direction -> can the player go that way (exits only; barriers are reported when trying)
static func move_available(w: GameWorld) -> Dictionary:
	var out := {}
	for d in Dirs.ALL_EXITS:
		out[d] = w.current_room().exits.has(d)
	return out


static func foes_here(w: GameWorld) -> Array[MonsterInstance]:
	var out: Array[MonsterInstance] = []
	for m in w.monsters:
		if m.alive and m.interested and m.hostile and m.location == w.player_room:
			out.append(m)
	return out


## Things in the room as rows: monsters first, then containers (with their contents when open),
## then everything else. Each entry: {item, indent, primary: {cmd, label}}.
static func room_entries(w: GameWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var here := w.items_at(w.player_room)
	var ordered: Array[ItemData] = []
	for it in here:
		if it is MonsterInstance:
			ordered.append(it)
	for it in here:
		if not (it is MonsterInstance) and it.is_container:
			ordered.append(it)
	for it in here:
		if not (it is MonsterInstance) and not it.is_container:
			ordered.append(it)
	for it in ordered:
		out.append({"item": it, "indent": 0, "primary": primary_for(it)})
		if it.is_container and it.is_open:
			for inner in w.items_at(it.id):
				out.append({"item": inner, "indent": 1, "primary": primary_for(inner)})
	return out


static func primary_for(it: ItemData) -> Dictionary:
	if it is MonsterInstance:
		return {"cmd": "attack", "label": "Attack"} if (it as MonsterInstance).hostile else {"cmd": "examine", "label": "Look"}
	if it is TrapInstance:
		return {"cmd": "examine", "label": "Look"}
	if it.is_container:
		return {"cmd": "examine", "label": "Look"} if it.is_open else {"cmd": "open", "label": "Open"}
	if it.id == "big_red_button":
		return {"cmd": "push", "label": "Push"}
	if it.portable:
		return {"cmd": "take", "label": "Take"}
	return {"cmd": "examine", "label": "Look"}


## Actions for an item the player carries: [{cmd, label, enabled, key}]
static func item_actions(w: GameWorld, it: ItemData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append({"cmd": "examine", "label": "Examine", "enabled": true, "key": "E"})
	if it.heal > 0 or it.cures != "":
		out.append({"cmd": "use", "label": "Use", "enabled": true, "key": "U"})
	if it.worn:
		out.append({"cmd": "remove", "label": "Take off", "enabled": true, "key": "T"})
	elif Wardrobe.is_wearable(w, it):
		out.append({"cmd": "wear", "label": "Wear", "enabled": true, "key": "T"})
	out.append({"cmd": "drop", "label": "Drop", "enabled": not it.worn, "key": "Del"})
	return out


## What Enter does with the selected item.
static func default_action(w: GameWorld, it: ItemData) -> String:
	if it.heal > 0 or it.cures != "":
		return "use"
	if it.worn:
		return "remove"
	if Wardrobe.is_wearable(w, it):
		return "wear"
	return "examine"


## [{word, label, region}] destinations of the portal in this room, sorted by label.
static func portal_choices(w: GameWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var opts := w.portal_options()
	for region in opts:
		out.append({"word": PORTAL_KEYWORD.get(region, ""), "label": str(opts[region]["label"]), "region": region})
	out.sort_custom(func(a, b): return a["label"] < b["label"])
	return out


static func status_effects(w: GameWorld) -> Array[String]:
	var out: Array[String] = []
	if w.stun > 0:
		out.append("Stuck %d" % w.stun)
	if w.poison > 0:
		out.append("Poisoned %d" % w.poison)
	if w.confused > 0:
		out.append("Confused %d" % w.confused)
	if w.room_effects.get(w.player_room, {}).get("slippery", 0) > 0:
		out.append("Wet floor")
	return out


## Runs one command on the world. `item` is the target of item actions, `arg` the portal keyword.
static func run(w: GameWorld, cmd: String, item: ItemData = null, arg := "") -> void:
	if cmd.begins_with("go:"):
		var d := Dirs.parse(cmd.substr(3))
		if d != 0:
			w.try_action("go", null, d)
		return
	match cmd:
		"look", "wait", "flee":
			w.try_action(cmd)
		"portal":
			w.try_action("portal", null, 0, null, arg)
		_:
			if item != null:
				w.try_action(cmd, item)
