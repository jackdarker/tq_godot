class_name DefaultRules
extends RefCounted
## Default rules (the Inform standard library in miniature). Pure static
## Functions that receive their world through ctx["world"] (no reference cycles).

static func register(w: GameWorld) -> void:
	w.turn_rules.add("stun countdown", _every_turn_stun, 100)
	w.turn_rules.add("barriers raising", _every_turn_barriers, 50)

	w.rb("check", "go").add("stunned", _go_stunned, 10)
	w.rb("check", "go").add("has exit", _go_has_exit, 8)
	w.rb("check", "go").add("barrier here", _go_barrier_here, 5)
	w.rb("check", "go").add("barrier ahead", _go_barrier_ahead, 4)
	w.rb("carry_out", "go").add("move", _go_move)
	w.rb("report", "go").add("describe", _go_report)

	w.rb("carry_out", "look").add("look", _look)
	w.rb("check", "examine").add("needs noun", _needs_noun, 10)
	w.rb("report", "examine").add("examine", _examine)

	w.rb("check", "take").add("needs noun", _needs_noun, 10)
	w.rb("check", "take").add("takeable", _take_check, 0)
	w.rb("carry_out", "take").add("take", func(c): c["noun"].location = "player")
	w.rb("report", "take").add("report", func(c): c["world"].say("Taken."))

	w.rb("check", "drop").add("needs noun", _needs_noun, 10)
	w.rb("check", "drop").add("carried", _drop_check, 0)
	w.rb("carry_out", "drop").add("drop", func(c): c["noun"].location = c["world"].player_room)
	w.rb("report", "drop").add("report", func(c): c["world"].say("Dropped."))

	w.rb("check", "open").add("needs noun", _needs_noun, 10)
	w.rb("check", "open").add("openable", _open_check, 0)
	w.rb("carry_out", "open").add("open", _open_carry)
	w.rb("report", "open").add("report", _open_report)

	w.rb("check", "push").add("needs noun", _needs_noun, 10)
	w.rb("carry_out", "push").add("push", _push)
	w.rb("carry_out", "portal").add("portal", _portal)

	w.rb("check", "use").add("needs noun", _needs_noun, 10)
	w.rb("check", "use").add("usable", _use_check, 0)
	w.rb("carry_out", "use").add("use", _use_carry)

	w.rb("carry_out", "inventory").add("inv", _inventory)
	w.rb("report", "wait").add("wait", func(c): c["world"].say("You wait."))
	w.rb("carry_out", "map").add("map", _map)


static func _every_turn_stun(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.stun > 0:
		w.stun -= 1
		if w.stun == 0:
			w.say("You have freed yourself.")
	return false


# -------------------------------------------------------------------- go

static func _go_stunned(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.stun > 0:
		w.say("You are stuck (%d more turns)." % w.stun)
		ctx["cost"] = true
		return true
	return false


static func _go_has_exit(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if not w.current_room().exits.has(ctx["dir"]):
		w.say("You can't go that way.")
		return true
	return false


static func _go_barrier_here(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var b := w.barrier_in(w.player_room)
	if b != null:
		w.say("%s blocks the exit!" % b.display_name)
		return true
	return false


static func _go_barrier_ahead(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var b := w.barrier_in(w.current_room().exits[ctx["dir"]])
	if b != null:
		w.say("%s blocks the way!" % b.display_name)
		return true
	return false


## "barriers raising rule": check every turn whether a barrier opens.
static func _every_turn_barriers(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	for b in w.barriers.duplicate():
		var can_open: bool
		if b.condition.is_valid():
			can_open = bool(b.condition.call(w, b))
		else:
			can_open = w.dangerous_in(b.room_id) == 0
		if can_open or w.player_room != b.room_id:
			var near: bool = w.player_room == b.room_id or w.current_room().exits.values().has(b.room_id)
			if near:
				w.say("[b]%s[/b]" % b.open_text)
			w.barriers.erase(b)
	return false


static func _go_move(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var from := w.player_room
	var dir: int = ctx["dir"]
	# Traps on the way: first when leaving, then when entering (see TrapSystem).
	TrapSystem.on_leave(w, from, dir)
	if w.hp <= 0:
		return false
	w.player_room = w.current_room().exits[dir]
	w.current_room().visited = true
	w.on_enter(w.player_room)
	TrapSystem.on_enter(w, w.player_room, dir)
	TrapSystem.on_arrive_sticky(w, w.player_room)
	return false


static func _go_report(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.hp > 0:
		w.say(w.describe_room())
	return false


# ------------------------------------------------------------ other actions

static func _look(ctx: Dictionary) -> bool:
	ctx["free"] = true
	ctx["world"].say(ctx["world"].describe_room())
	return false


static func _needs_noun(ctx: Dictionary) -> bool:
	if ctx["noun"] == null:
		ctx["world"].say("What exactly?")
		return true
	return false


static func _examine(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	ctx["free"] = true
	var s := it.description
	if it is MonsterInstance:
		s += " " + (it as MonsterInstance).status_text()
	if it.worn:
		s += " You are wearing it."
	if it.is_container:
		if it.is_open:
			var inside := w.items_at(it.id)
			if inside.is_empty():
				s += " It is open and empty."
			else:
				var names: Array[String] = []
				for i in inside:
					names.append(i.display_name)
				s += " Open. Inside: " + ", ".join(names) + "."
		else:
			s += " It is closed."
	w.say(s)
	return false


static func _take_check(ctx: Dictionary) -> bool:
	var it: ItemData = ctx["noun"]
	if it.location == "player":
		ctx["world"].say("You already have that.")
		return true
	if not it.portable:
		ctx["world"].say("You can't take that.")
		return true
	return false


static func _drop_check(ctx: Dictionary) -> bool:
	if ctx["noun"].worn:
		ctx["world"].say("You would have to take it off first.")
		ctx["free"] = true
		return true
	if ctx["noun"].location != "player":
		ctx["world"].say("You aren't carrying that.")
		return true
	return false


static func _open_check(ctx: Dictionary) -> bool:
	var it: ItemData = ctx["noun"]
	if not it.is_container:
		ctx["world"].say("You can't open that.")
		return true
	if it.is_open:
		ctx["world"].say("It is already open.")
		return true
	return false


static func _open_carry(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	it.is_open = true
	for t in w.traps:
		if t.armed and t.trigger == TrapData.Trigger.CLICK and t.container_id == it.id:
			w.trigger_trap(t)
	return false


static func _open_report(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	if w.hp <= 0:
		return false
	var inside := w.items_at(it.id)
	if inside.is_empty():
		w.say("You open %s. It is empty." % it.display_name)
	else:
		var names: Array[String] = []
		for i in inside:
			names.append(i.display_name)
		w.say("You open %s. Inside: %s." % [it.display_name, ", ".join(names)])
	return false


## Capsule: the big red button starts the game (Static Rooms.i7x, "Start The Machine").
static func _push(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	if it.id == "big_red_button" and w.start_room != "":
		w.say("You take a deep breath and press the button. A quiet hum grows louder and louder. Your body is sucked through an invisible hole ...")
		w.teleport(w.start_room)
		w.say(w.describe_room())
	else:
		w.say("Nothing happens.")
	return false


## "portal" lists the destinations, "portal hotel" travels there (Warp Portal.i7x, "teleport via").
static func _portal(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	if w.portal_here().is_empty():
		w.say("There is no portal here.")
		ctx["free"] = true
		return false
	var opts := w.portal_options()
	var arg := str(ctx["arg"]).strip_edges().to_lower()
	if arg == "":
		var labels: Array[String] = []
		for k in opts:
			labels.append(str(opts[k]["label"]))
		w.say("The portal leads to: %s. (Example: portal hotel)" % (", ".join(labels) if not labels.is_empty() else "nowhere"))
		ctx["free"] = true
		return false
	var region: String = GameWorld.PORTAL_WORDS.get(arg, "")
	if region == "" or not opts.has(region):
		w.say("This portal doesn't lead there.")
		ctx["free"] = true
		return false
	w.say("[color=#7fe07f]The portal swallows you ...[/color]")
	w.teleport(opts[region]["room"])
	w.say(w.describe_room())
	return false


static func _use_check(ctx: Dictionary) -> bool:
	var it: ItemData = ctx["noun"]
	if it.heal <= 0 and it.cures == "":
		ctx["world"].say("You can't use that.")
		ctx["free"] = true
		return true
	if it.location != "player":
		ctx["world"].say("You need to be carrying it first.")
		ctx["free"] = true
		return true
	return false


static func _use_carry(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	var it: ItemData = ctx["noun"]
	var parts: Array[String] = []
	if it.heal > 0:
		var before := w.hp
		w.hp = mini(w.max_hp, w.hp + it.heal)
		parts.append("+%d HP" % (w.hp - before))
	if it.cures == "poison" and w.poison > 0:
		w.poison = 0
		parts.append("poison cured")
	w.items.erase(it.id)
	w.say("You use the %s. (%s)" % [it.display_name.to_lower(), ", ".join(parts) if not parts.is_empty() else "no effect"])
	return false


static func _inventory(ctx: Dictionary) -> bool:
	var w: GameWorld = ctx["world"]
	ctx["free"] = true
	var inv := w.items_at("player")
	if inv.is_empty():
		w.say("You aren't carrying anything.")
	else:
		var names: Array[String] = []
		for i in inv:
			names.append(i.display_name + (" (worn)" if i.worn else ""))
		w.say("You are carrying: " + ", ".join(names) + ".")
	return false


static func _map(ctx: Dictionary) -> bool:
	ctx["free"] = true
	ctx["world"].say("[code]%s[/code]" % ctx["world"].map_ascii())
	return false
