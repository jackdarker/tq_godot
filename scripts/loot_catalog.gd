class_name LootCatalog
extends RefCounted
## Neutral loot items dropped by monsters and found in chests. `heal` restores health,
## `cures` removes a status ("poison"). Use them with `use <item>`.

const KINDS := {
	"herb": {"name": "Healing Herb", "desc": "A bundle of bitter green leaves.", "aliases": ["herb", "leaves", "kraut"], "heal": 4},
	"potion": {"name": "Red Potion", "desc": "A flask of warm red liquid.", "aliases": ["potion", "flask", "trank"], "heal": 8},
	"antidote": {"name": "Antidote Vial", "desc": "A small vial of cloudy liquid.", "aliases": ["antidote", "vial", "gegengift"], "cures": "poison"},
	"coins": {"name": "Coin Pouch", "desc": "A pouch heavy with old coins.", "aliases": ["coins", "pouch", "münzen"]},
	"gem": {"name": "Glittering Gem", "desc": "A gem that throws sparks of light.", "aliases": ["gem", "jewel", "edelstein"]},
	"dagger": {"name": "Rusty Dagger", "desc": "A dagger with a pitted blade.", "aliases": ["dagger", "knife", "dolch"]},
	"scrap": {"name": "Scrap of Cloth", "desc": "A torn piece of coarse cloth.", "aliases": ["scrap", "cloth", "fetzen"]},
}


static func kinds() -> Array:
	return KINDS.keys()


## Creates the item in `location` (room ID, container ID or "player") and registers it.
static func make(w: GameWorld, kind: String, location: String) -> ItemData:
	if not KINDS.has(kind):
		return null
	var k: Dictionary = KINDS[kind]
	var it := ItemData.new()
	it.id = w.next_item_id(kind)
	it.display_name = k["name"]
	it.description = k["desc"]
	for a in k["aliases"]:
		it.aliases.append(str(a))
	it.heal = int(k.get("heal", 0))
	it.cures = str(k.get("cures", ""))
	it.location = location
	w.add_item(it)
	return it
