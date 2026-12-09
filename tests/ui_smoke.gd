extends SceneTree
## Smoke test of the real UI scene: loads main.tscn, plays it through keys and buttons, lets the
## drawing code run for a few frames, and checks the visible state. Run from the project folder:
##   godot --headless --path . -s res://tests/ui_smoke.gd
## Errors from the drawing code show up in the console as SCRIPT ERROR lines; the summary counts checks.

var passed := 0
var failed := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		print("  FAIL %s" % msg)


func press(ui, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	ui._unhandled_key_input(ev)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	# The test saves and loads through the default slot; keep a real quicksave safe.
	var slot_file := SaveGame.slot_path(SaveGame.DEFAULT_SLOT)
	var backup := PackedByteArray()
	if FileAccess.file_exists(slot_file):
		backup = FileAccess.get_file_as_bytes(slot_file)
	var packed: PackedScene = load("res://main.tscn")
	var ui = packed.instantiate()
	root.add_child(ui)
	await frames(3)

	print("== structure")
	check(ui.world != null, "a game was started")
	check(ui.world.player_room == "Capsule", "the game starts in the capsule")
	check(ui.here_box.get_child_count() >= 1, "the Here list shows the button")
	check(ui.inventory_grid.get_child_count() >= 20, "the inventory grid has its empty slots")
	check(ui.tabs.get_tab_count() == 3, "three tabs: equipment, inventory, map")
	check(ui.move_buttons.size() == 9, "the 3x3 pad has nine buttons")
	check(ui.move_buttons["go:north"].disabled, "no exits in the capsule: the north button is disabled")

	print("== keys and buttons")
	press(ui, KEY_1)                     # push the big red button
	await frames(2)
	check(ui.world.player_room == "Dungeon12", "key 1 pushed the button and started the game")
	var moved := false
	for key in [KEY_W, KEY_D, KEY_S, KEY_A, KEY_UP, KEY_RIGHT, KEY_DOWN, KEY_LEFT]:
		var before: String = ui.world.player_room
		var turn_before: int = ui.world.turn
		press(ui, key)
		await frames(1)
		if ui.world.player_room != before:
			moved = true
		check(ui.world.turn >= turn_before, "a key press never moves time backwards")
	check(moved, "at least one arrow or WASD key moved the player")
	press(ui, KEY_SPACE)
	await frames(1)
	press(ui, KEY_L)
	await frames(1)
	check(ui.log_label.get_parsed_text().length() > 20, "the log has text")

	print("== inventory and doll")
	var w = ui.world
	for kind in ["shirt", "jacket", "jeans", "sneakers", "chainmail top", "sword"]:
		w.item_catalog.make_item(w, kind, "player")
	ui._after_action()
	await frames(2)
	check(ui.inventory_grid.get_child_count() >= 20, "inventory grid after pickup")
	var shirt = null
	var jacket = null
	for it in w.items_at("player"):
		if it.kind == "shirt":
			shirt = it
		elif it.kind == "jacket":
			jacket = it
	check(shirt != null and jacket != null, "the test items exist")
	ui._select_item(shirt)
	press(ui, KEY_ENTER)                 # default action: wear
	await frames(2)
	check(shirt.worn, "Enter wears the selected item")
	ui._select_item(jacket)
	press(ui, KEY_T)                     # toggle wear
	await frames(2)
	check(jacket.worn and Wardrobe.layer_of(w, jacket, "torso") == 2, "T wears the jacket over the shirt")
	press(ui, KEY_C)
	await frames(3)                      # let the doll draw
	check(ui.tabs.current_tab == 0, "C shows the equipment tab")
	ui._select_item(shirt)
	press(ui, KEY_T)                     # blocked by the jacket
	await frames(1)
	check(shirt.worn, "the jacket blocks taking off the shirt")
	press(ui, KEY_I)
	await frames(2)
	check(ui.tabs.current_tab == 1, "I shows the inventory tab")
	press(ui, KEY_M)
	await frames(2)
	check(ui.tabs.current_tab == 2 and ui.map_label.text != "", "M shows the map tab")
	press(ui, KEY_ESCAPE)
	await frames(1)
	check(ui.selected_item == null, "Escape clears the selection")

	print("== save, load, console")
	var room_before: String = w.player_room
	press(ui, KEY_F5)
	await frames(1)
	w.teleport("Dungeon10")
	ui._after_action()
	press(ui, KEY_F9)
	await frames(3)
	check(ui.world != w and ui.world.player_room == room_before, "F9 restores the saved position")
	var worn_count := 0
	for it in ui.world.items_at("player"):
		if it.worn:
			worn_count += 1
	check(worn_count == 2, "worn items survive the load (%d)" % worn_count)
	press(ui, KEY_QUOTELEFT)
	await frames(1)
	check(ui.console.visible, "the backquote key opens the debug console")
	ui._on_console_submitted("look")
	press(ui, KEY_QUOTELEFT)
	check(not ui.console.visible, "and closes it again")

	print("== random key presses")
	var rn := RandomNumberGenerator.new()
	rn.seed = 5
	var keys := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_R, KEY_F, KEY_SPACE, KEY_L, KEY_X, KEY_1, KEY_2, KEY_3, KEY_ENTER, KEY_E, KEY_U, KEY_T, KEY_I, KEY_C, KEY_M, KEY_F1, KEY_F2]
	for i in 300:
		if ui.world.game_over:
			break
		press(ui, keys[rn.randi_range(0, keys.size() - 1)])
		if i % 20 == 0:
			await frames(1)
		if i % 50 == 0:
			var ids: Array = ui.world.rooms.keys()
			ui.world.teleport(ids[rn.randi_range(0, ids.size() - 1)])
			ui._after_action()
	await frames(3)
	check(ui.world.rooms.has(ui.world.player_room), "after random play the player is still in a real room")

	# restore the player's own quicksave (or remove the one made by this test)
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_file))
	else:
		var f := FileAccess.open(slot_file, FileAccess.WRITE)
		if f != null:
			f.store_buffer(backup)

	print("")
	print("%d UI checks passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
