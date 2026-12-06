class_name TrapCatalog
extends RefCounted
## Neutral traps whose trigger types, quantities (pool_size) and placement are modelled
## on the original traps. Source of the numbers in the original files:
##   Tripwire "30 wire", Summoning "6 click", Sprinkle "10 wire/sticky", Slingshot "5 pressure/sticky",
##   Discombobulator Laser "20 click/wire". Region counts come from their "spawn initial ... rules"
##   (Sprinkler Dungeon 1-3 / Hotel 2, Laser Dungeon 4 / Woods 3 / Hotel 2, Summoning 3 in Dungeon and Woods; the rules for Hotel/Mansion are commented out in the original,
##   and the pool of 6 is used up exactly with 3 + 3).
##   Where the original says nothing (Tripwire, dart, spike, glue), the numbers are estimates.
## Effects and texts are own, neutral placeholders.

const CLICK := TrapData.Trigger.CLICK
const WIRE := TrapData.Trigger.WIRE
const PRESSURE := TrapData.Trigger.PRESSURE
const STICKY := TrapData.Trigger.STICKY


static func _t(id: String, label: String, aliases: Array[String], triggers: Array[int], effect: String,
		counts: Dictionary, effect_text: String) -> TrapData:
	var d := TrapData.new()
	d.id = id
	d.display_name = label
	d.aliases = aliases
	d.potential_triggers = triggers
	d.effect = effect
	d.spawn_counts = counts
	d.effect_text = effect_text
	return d


static func all() -> Array[TrapData]:
	var out: Array[TrapData] = []

	var wire := _t("tripwire", "Tripwire", ["wire", "string", "draht", "faden"], [WIRE], "trip",
			{"Dungeon": 3, "Woods": 4, "Hotel": 2, "Mansion": 4},
			"The wire doesn't give, and you fall to the ground!")
	wire.stun_turns = 2
	wire.reusable = true
	wire.pool_size = 30
	wire.environment_text = "A thin wire is stretched at knee height across the exit to the %s."
	wire.examine_text = "A thin wire crosses the exit to the %s at knee height."
	out.append(wire)

	var summon := _t("summoning", "Summoning Sigil", ["sigil", "seal", "siegel", "beschwörung"], [CLICK], "summon",
			{"Dungeon": 3, "Woods": 3},
			"A hidden sigil flares up as you open it!")
	summon.amount = 1
	summon.pool_size = 6
	summon.reset_turns = 200
	summon.examine_text = "A sigil glowing on the inside of the lid."
	out.append(summon)

	var sprinkler := _t("sprinkler", "Sprinkler System", ["sprinkler", "nozzle", "düse"], [WIRE, STICKY], "slippery",
			{"Dungeon": 2, "Hotel": 2},
			"Nozzles in the ceiling start spraying and drench the room!")
	sprinkler.amount = 20
	sprinkler.pool_size = 10
	sprinkler.sticky_regions = ["Dungeon", "Hotel"]
	sprinkler.reset_turns = 80
	sprinkler.environment_text = "Nozzles in the ceiling glisten wetly."
	sprinkler.examine_text = "Small nozzles sit in the ceiling and are still wet."
	out.append(sprinkler)

	var sling := _t("catapult", "Catapult Trap", ["catapult", "spring", "katapult", "schleuder", "feder"], [PRESSURE, STICKY], "fling",
			{"Dungeon": 1, "Woods": 2},
			"A tension spring snaps loose and flings you away!")
	sling.damage = 1
	sling.pool_size = 5
	sling.sticky_regions = ["Dungeon", "Woods"]
	sling.reset_turns = 9999
	sling.examine_text = "A worn-out spring sticks out of the floor."
	out.append(sling)

	var laser := _t("laser", "Confusion Laser", ["laser", "lens", "beam", "strahl", "linse"], [CLICK, WIRE], "confuse",
			{"Dungeon": 4, "Woods": 3, "Hotel": 2},
			"A beam from a hidden device hits you, and everything starts spinning!")
	laser.amount = 8
	laser.pool_size = 20
	laser.reset_turns = 100
	laser.environment_text = "A small lens blinks in the wall."
	laser.examine_text = "A futuristic device peeks out of a hidden compartment."
	out.append(laser)

	var dart := _t("dart", "Dart Trap", ["dart", "darts", "pfeil", "pfeile"], [CLICK, WIRE, PRESSURE], "damage",
			{"Dungeon": 2, "Woods": 2, "Hotel": 1, "Mansion": 2},
			"A dart whizzes out of the wall and grazes you!")
	dart.damage = 2
	dart.examine_text = "A small hole in the wall where a dart came from."
	out.append(dart)

	var spikes := _t("spikes", "Spike Trap", ["spike", "spikes", "stachel", "stacheln"], [CLICK, PRESSURE], "damage",
			{"Dungeon": 1, "Mansion": 2},
			"Spikes shoot out of the floor!")
	spikes.damage = 3
	spikes.reset_turns = 90
	spikes.examine_text = "Slits in the floor that spikes shot out of."
	out.append(spikes)

	var glue := _t("glue", "Glue Trap", ["glue", "goo", "leim", "kleber"], [STICKY, PRESSURE], "stun",
			{"Dungeon": 2},
			"You step into sticky glue and get stuck!")
	glue.stun_turns = 2
	glue.sticky_regions = ["Dungeon"]
	glue.reset_turns = 80
	glue.examine_text = "A sticky, glistening puddle."
	out.append(glue)


	var snare := _t("snare", "Snare Net", ["net", "snare", "netz"], [WIRE, PRESSURE], "stun",
			{"Woods": 3, "Mansion": 1}, "A net snaps shut around you!")
	snare.stun_turns = 3
	snare.reset_turns = 80
	snare.environment_text = "A coil of cord lies half hidden near the exit to the %s."
	snare.examine_text = "A tangle of cord, lying in a loose heap."
	out.append(snare)

	var poison := _t("poison_dart", "Poison Dart Trap", ["poison", "dart", "gift"], [CLICK, WIRE], "poison",
			{"Dungeon": 2, "Woods": 2, "Hotel": 1, "Mansion": 2},
			"A dart pricks you, and a cold burn spreads through your veins!")
	poison.damage = 1
	poison.amount = 6
	poison.reset_turns = 70
	poison.examine_text = "A tiny hole stained with green residue."
	out.append(poison)

	var alarm := _t("alarm", "Alarm Bell", ["alarm", "bell", "glocke"], [WIRE, PRESSURE], "alarm",
			{"Dungeon": 2, "Hotel": 2, "Mansion": 2}, "A shrill bell clangs through the halls!")
	alarm.pool_size = 6
	alarm.reset_turns = 120
	alarm.environment_text = "A small brass bell hangs on a cord near the exit to the %s."
	alarm.examine_text = "A brass bell on a taut cord."
	out.append(alarm)

	var rune := _t("rune", "Teleport Rune", ["rune", "glyph"], [PRESSURE, STICKY], "teleport",
			{"Woods": 1, "Hotel": 1, "Mansion": 1}, "A rune flares under your feet, and the world lurches!")
	rune.pool_size = 4
	rune.sticky_regions = ["Woods", "Hotel", "Mansion"]
	rune.reset_turns = 300
	rune.examine_text = "A faintly glowing rune carved into the floor."
	out.append(rune)

	var mimic := _t("mimic_chest", "Mimic Chest", ["mimic", "teeth"], [CLICK], "ambush",
			{"Dungeon": 1, "Mansion": 1}, "The lid snaps up, and the chest bares rows of teeth!")
	mimic.monster_id = "mimic"
	mimic.pool_size = 3
	mimic.reset_turns = 9999
	mimic.examine_text = "Rows of wooden teeth line the inside of the lid."
	out.append(mimic)

	return out
