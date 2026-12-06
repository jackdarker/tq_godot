class_name TrapDeployer
extends RefCounted
## Port of "Deploying": pick a random trigger that fits the trap,
## the region and the room.

const ORDER: Array[int] = [
	TrapData.Trigger.CLICK, TrapData.Trigger.WIRE,
	TrapData.Trigger.PRESSURE, TrapData.Trigger.STICKY,
]


static func deploy(world: GameWorld, data: TrapData, room: RoomPiece) -> TrapInstance:
	var t := TrapInstance.new()
	world.trap_counter += 1
	t.id = "trap_%d" % world.trap_counter
	t.display_name = data.display_name
	t.aliases = data.aliases.duplicate()
	t.portable = false
	t.listed = false                       # does not appear in "Here:", only as environment text
	t.data = data
	t.room_id = room.id
	var r := world.rng.randi_range(0, 3)
	for _i in 4:  # each trigger is tried at most once
		var trig: int = ORDER[r]
		if _try_trigger(world, t, room, trig):
			world.traps.append(t)
			if world.debug:
				print("Trap %s in %s (%d)" % [data.display_name, room.id, trig])
			return t
		r = (r + 1) % 4
	return null


static func _try_trigger(world: GameWorld, t: TrapInstance, room: RoomPiece, trig: int) -> bool:
	if not t.data.can_trigger(trig):
		return false
	match trig:
		TrapData.Trigger.CLICK:
			var conts := world.containers_in(room.id)
			if conts.is_empty():
				return false
			var untrapped: Array[ItemData] = []
			for c in conts:
				if not world.is_trapped_container(c.id):
					untrapped.append(c)
			var pool := untrapped if not untrapped.is_empty() else conts
			t.container_id = pool[world.rng.randi_range(0, pool.size() - 1)].id
		TrapData.Trigger.WIRE, TrapData.Trigger.PRESSURE:
			var dirs: Array[int] = []
			for d in room.exits:
				if Dirs.ALL.has(d):   # stairs are not a trap direction
					dirs.append(int(d))
			if dirs.is_empty():
				return false
			t.direction = dirs[world.rng.randi_range(0, dirs.size() - 1)]
		TrapData.Trigger.STICKY:
			var region := room.region if room.region != "" else world.region_name
			if not t.data.sticky_regions.has(region):
				return false
	t.trigger = trig
	return true
