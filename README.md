# TQ Engine – neutral Godot base (tested with Godot 4.5.1)

A technical port of the world engine of the Inform 7 game Trap Quest to GDScript:
procedural labyrinth generator, region links, portals, barriers, monsters, traps, rulebooks,
a small parser and save/load. The sample content is deliberately neutral (dungeon, chests,
monsters and traps with damage/stun/confusion effects). Game content and texts of the original
are NOT included.

## Run
1. Open Godot 4.5.x or 4.7.x -> Import -> `project.godot`.
2. Press F5 (run the project). The game starts in the capsule: press `1` or click **Push** next to the big red button.

## Controls (button UI)
No typing is needed: everything can be done with the mouse or with single key presses.

| Key | Action |
|-----|--------|
| arrows or W A S D | move north / west / south / east |
| R / F (or PageUp / PageDown) | up / down |
| Space, L, X | wait, look, flee |
| 1 - 9 | act on the n-th thing in the "Here" list (attack, open, take, push, look) |
| F1 - F4 | take the n-th portal destination |
| I, C, M | switch to Inventory, Equipment (paper doll) or Map |
| Enter | default action for the selected item (use, wear / take off, examine) |
| E, U, T, Del | examine, use, wear / take off, drop the selected item |
| Esc | clear the selection |
| F5 / F9 | save / load (slot `quicksave`) |
| ` (backquote) | show or hide the debug console |

On screen: a status bar (health bar, turn, effects), the message log, the "Here" list with one button per
thing in the room, a 3x3 movement pad (buttons are disabled where there is no exit), portal buttons when you
stand at a portal, and on the right three tabs plus a detail panel:
- **Equipment**: a paper doll with a slot for every body zone. Worn items are drawn in their slots; layered
  zones (torso, waist, legs) show the stack with the outermost item in front and hidden layers dimmed.
  Click a slot to select its outermost item, click again to cycle inwards.
- **Inventory**: a grid of item icons (worn items carry a green dot). Click selects, double click performs
  the default action.
- **Map** and a **detail panel** with the selected item's icon, text and action buttons.

Icons are drawn procedurally from simple shapes (`scripts/ui/icon_factory.gd`), tinted by material or kind,
so no image files are needed; to use your own art, replace `IconFactory.draw_icon`.

The debug console (`) still accepts the old text commands:
`n/e/s/w/up/down`, `look`, `examine X`, `take X`, `drop X`, `open X`, `push X`, `use X`, `wear X`, `remove X`, `worn`,
`attack X`, `flee`, `portal [target]`, `inventory`, `wait`, `map`, `save [name]`, `load [name]`, `saves`.
German verbs work as synonyms there (gehe, nimm, schau, ...). Debug: `debug kinds [word]`, `debug item <kind>`,
`debug traps`, `debug trap <id>`, `debug monsters`, `debug spawn [id]`, `debug barrier [kind]`, `debug rooms`.

## Inform -> Godot
| Inform                                   | Godot                                   |
|------------------------------------------|-----------------------------------------|
| room, shape (L9/1-1-1-1-1-1), grid pos   | `RoomPiece` (doors flags, pos Vector3i) |
| Region Building (solve the puzzle)       | `RegionBuilder.build()`                 |
| flip the table around                    | retry loop in `build()`                 |
| mandatory / pinned / closing tile        | `RoomPiece.mandatory/pinned/door_count` |
| Spatial vectors, Solid Rock              | `Dirs.vec()`, grid border 0 and 24      |
| Deploying (click/wire/pressure/sticky)   | `TrapDeployer.deploy()`                 |
| kind of trap, potentially ...            | `TrapData`, `TrapInstance`              |
| Rulebooks (check/carry out/report)       | `Rulebook`, `GameWorld.try_action()`    |
| Every turn                               | `GameWorld.turn_rules`                  |
| Understand ... as ...                    | `CommandParser.VERBS`                   |
| Barriers.i7x                             | `Barrier`                               |
| Monster Framework (neutral core)         | `MonsterSystem`, `MonsterData`          |

## Real region data
`tools/convert_rooms.py` reads the room files of the Inform extensions and writes
`data/regions/<region>_region.json`. Only structure is taken over: ID, kind, display name, doors
(from `shape L<n>/U-D-N-E-S-W`), fixed grid position, flags (pinned, mandatory, important,
untrappable, unspawnable, bossed, no-roof ...), tags (sandy, dodgy, creaky, guest, corporate,
toilets ...), forbidden directions and special rooms (`puzzle: false`, e.g. boss chamber, sky).
Description texts are not copied; `description` stays empty.

    python3 tools/convert_rooms.py <Extensions/Rooms> data/regions

The start positions of Woods, Hotel and Mansion are in the `Scramble` routines of the sources
(level 2/3/4, position 12/12) and are hard-coded in the converter. In the game you pick a region
with the selector on the right; "Whole World" builds everything.

## Object data (item catalog)
`tools/convert_items.py` converts the object definitions of the Inform extensions (clothing, equippables,
bags, consumables, food, drinks, crafting, furniture, collectibles, ...) into `data/items/*.json`:

    python3 tools/convert_items.py <path/to/Extensions> data/items            # convert
    python3 tools/convert_items.py <path/to/Extensions> data/items --list     # show scope only
    python3 tools/convert_items.py <path/to/Extensions> data/items --groups "Skirts,Shoes"

Only STRUCTURE is extracted, never descriptions or messages: kinds and their parent kind, adjectives
(certain and "usually"), enumerated properties (e.g. `clothing-material`), number fields, fixed numbers
(`skirt-length`, `initial outrage`, ...), yes/no flags from `Definition: ... decide yes/no`, how many exist,
the words the player can type, the text shortcut, image file name, a short name and the plain part of the
printed name. Rule bodies and long texts are ignored.

Scope: a conservative default list of neutral folders (see `GROUPS` in the script). Files with sexual,
fetish or age-play themed names are skipped (`EXCLUDE_KEYWORDS`, 40 files by default), and every kind,
property, alias or name containing such words is filtered out of the exported data, together with all
kinds derived from a filtered kind (`EXPLICIT_TOKENS`, `EXPLICIT_SUBSTRINGS`). Both lists are plain
Python data at the top of the script. Names of kinds are checked more strictly than properties
(`EXPLICIT_NAME_SUBSTRINGS`, slogan shirts). Result: 305 kinds in 19 groups, plus
`index.json`.

`ItemCatalog` (`scripts/item_catalog.gd`) loads the JSON and resolves properties along the inheritance
chain, nearest definition wins: `number()`, `flag()`, `has_adjective()`, `enum_values()`, `field_names()`,
`ancestors()`, `is_a()`, `find_by_word()`, `concrete_kinds()` and `make_item(world, kind, location)`, which
creates an `ItemData` with `kind` set (saved and restored with the game). Such items can be addressed by
their short name and by the words of their kind name (a "ribbon dress" whose short name is "red ribbons"
answers to both). In the game:
`debug kinds [word]` lists kinds, `debug item <kind>` puts one into your inventory.
Not done yet: wearing/layering rules for clothing and any behaviour of these items; the catalog only
provides their data.

## Clothing and equipment (wardrobe)
`Wardrobe` (`scripts/wardrobe.gd`) gives the catalog items behaviour: `wear X` (`put on X`), `remove X`
(`take off X`), `worn` (German: `trage`, `ziehe ... aus`, `kleidung`).
- Zones. Layered: torso, waist, legs (up to 4 items each, stacked: layer 1 = innermost, later items go on
  top, as in the original top/mid/bottom layering). Single slot: head, neck, feet, back (one item), hands
  (two), accessory (four). A kind's zones come from words in its name (`NAME_RULES`), otherwise from its
  group (`GROUP_DEFAULT`); all 199 clothing kinds of the data get a zone.
- Original data used: `layer-blocking` (an outer item blocks taking off what is below it),
  `clothing-transparency` (dense hides lower layers in the `worn` list, sheer/see-through do not,
  sheer-when-wet counts as sheer on a wet floor), `clothing-exclusivity` (only `totally-exclusive` has an
  effect: it needs and blocks all of torso/waist/legs; top-/bottom-exclusive are ignored because the
  data uses them inconsistently), `clothing-material`.
- Gameplay (own tuning): defense from worn body items by material (metal 2; leather, pvc, denim, wool,
  latex 1; max 5) reduces damage you take; the best worn melee item (`slap ready`) adds attack bonus
  1, +2 if metal. Worn items cannot be dropped or stolen by thieves. Worn state and order are saved.
- Resolved by `ItemCatalog.enum_value_of()`: the nearest kind whose adjectives contain a value of the
  enumerated property wins ("usually cotton" on clothing is overridden by "metal" on a chainmail top).
- Where to find clothes: a **Wardrobe Chest** in the first play room (Dungeon12) holds a shirt, jacket, jeans, sneakers and
  a sword; further clothing and equipment lie in chests (every second one) and on the floor (about one room in six).
  Open the chest with its number key in the Here list, take things, then wear them from the Inventory tab (select, Enter).
- Try it quickly: `debug item shirt`, `debug item jacket` in the console.

## Whole world, stairs, barriers
- `UniverseBuilder` builds Dungeon, Woods, Hotel, Mansion, School and the Predicament world and
  links them via `data/regions/links.json` (generated by the converter). Vertical links come from
  the sources ("Woods01 is above Stairwell01", "Stairwell02 is below Hotel01" ...), plus two
  hand-maintained school links (School33 -> School07 one-way; School07 -> School33 only once the
  player enters School33) and Predicament20 -> School01. `up` and `down` exist as exits.
- `Barrier` ports `Barriers.i7x`: a barrier blocks the exits of a room and the way into it and
  opens as soon as no hostile active monster is left there (`world.danger_sources`) or the
  player has left the room. Alternatively set `barrier.condition`. Kinds: vine, flame, wind,
  door, bars. The special "modesty shutter" is not ported.

## Fixed rooms, portals, capsule
- `Predicament World.i7x` is converted as a 70-room region with a fixed map (level 8). Its exits
  come from the explicit relations ("X is east of Y") because many rooms only carry the default
  shape (`exits` in the JSON, `RoomPiece.fixed_exits`). Kind inheritance (park/road/arena are
  subkinds of "predicament room") provides default names, shapes and `pinned`. The toilets hang
  off Park02 by stairs; the arena (9 rooms) is only entered by an event.
- `Static Rooms.i7x`: Start, Loading, Capsule, Holding Pen (`static_rooms.json`). The game starts
  in the capsule: `push button` leads to Dungeon12.
- Warp portals (`portals.json`, from Warp Portal.i7x): Dungeon10, Hotel40, Mansion32, School01.
  In a portal room `portal` lists the destinations and `portal hotel` travels there. Hotel and
  Mansion become available once their portal room has been visited. The Academy is opened by
  `world.flags["school_open"]` (on by default here; in the original it depends on armband/rank),
  the Extra Credit Zone by `world.flags["extra_zone_open"]` (off, the predicament content is not
  ported).

## Monsters (neutral core)
Ported from `Compute Monsters`, `Motion`, `Perception`, `Set Up Monsters` and `Monster Adjectives`.
Files: `monster_data.gd` (template), `monster_instance.gd` (state, inherits from `ItemData`),
`monster_system.gd` (turn loop).
- States as in the original: sleep (awake = sleep <= 0), interested, boredom, scared, hostile
  ("unfriendly"), health, difficulty, moved/seeked, time_alive.
- Health: `(10 + difficulty * 7 / 3) * combat_speed`. Starting difficulty by region: Hotel 11,
  Mansion 10, Woods 8, Dungeon 6, otherwise 5.
- Turn loop: simulated are monsters that are interested, stand in the player's room or live in
  the player's region, in random order. Perception, then flee / attack or chase / wander.
  Whoever just became alert does not act this turn.
- Wandering: compass exits only, 45 % chance per turn, never into boss rooms, never through barriers.
- Chasing: shortest path (breadth-first search, same region), 75 % success per turn; chasers lose
  interest at 1:15 per turn.
- Own assumptions (not from the original): hit chances (monsters 60 %, player 80 %) and damage.
  They are constants at the top of `monster_system.gd`.
- Not ported: all content-specific interactions and special frameworks (combat details,
  conversation, special events, student/staff/woman/supporter/robots frameworks and all files in
  `Monster/`). Hooks: `turn_rules`, rulebooks via `rb(...)` and `danger_sources`.

### More monster content
Optional traits in `MonsterData`: `stationary` (never wanders or chases), `speed` (moves per turn),
`steals` (a hit takes one of your items; the monster flees and drops it when defeated), `regen`,
`flee_below` (flees when badly hurt), `armor` (reduces your damage), `power` (bonus damage),
`loot` (items from `LootCatalog` dropped on defeat) and `random_spawn` (false = only via traps).
Sample monsters: Stone Golem, Cave Rat, Cutpurse, Moss Troll, Will-o'-Wisp, Animated Armor,
Bouncer, Stray Cat (peaceful) and the Mimic (only from the Mimic Chest trap).
Loot items (`loot_catalog.gd`) can be found in chests and dropped by monsters; `use <item>` heals
(`heal`) or cures poison (`cures`). `tools/sim_monsters.py` also checks that speed-2 chasers arrive
in about half the time.

## Traps
Ported from `Trap Framework`, `Going.i7x` (triggering and avoiding), `Periodic Effects` (reset) and
`Deploying`. Files: `trap_data.gd`, `trap_instance.gd`, `trap_system.gd`, `trap_catalog.gd`,
`trap_deployer.gd`.
- Triggers: click (opening a container), wire and pressure (crossing the trap's exit, in both
  directions), sticky (entering the room).
- Wire: `R = d(2..INT) + d(2..INT)`; if the wire is revealed, `d10 + memory` is added; R > 15 = avoided.
  Pressure: known plates are avoided safely, otherwise `d(1..DEX) + d(1..DEX)`, R > 13 = avoided.
  Attributes: `world.intelligence` and `world.dexterity` (default 10).
- States as in the original: armed (untriggered), triggered (known), expired, revealed,
  reset_timer, memory (tripwire, 30 turns). Unrevealed traps cannot be examined; revealed ones
  appear in the room description and as an examinable thing.
- Reset: timer per turn; afterwards armed again, unrevealed, click containers closed. Known
  pressure plates stay known. The tripwire is `reusable` and always stays armed.
- Placement (`TrapSystem.setup_all`): catalog counts per region, pool limits, never in
  `untrappable` rooms or the start room, never twice the same kind in a room, unoccupied rooms first.
- Neutral effects (own placeholders): damage, stun, trip, summon (calls monsters), fling
  (catapult into a neighbouring room), slippery (wet floor), confuse (confused directions),
  poison (1 damage per turn, cured by an antidote), alarm (wakes every sleeper in the region;
  hostile monsters within 6 rooms start hunting you), teleport (rune: random room of the
  region) and ambush (summons a fixed monster, e.g. the Mimic Chest).
  Trigger types, pool sizes and region counts of the neutral models (Tripwire, Summoning,
  Sprinkle, Slingshot, Laser) come from the source; the originals' content is not ported.
- Reset durations are in turns and are estimates (the original counts in seconds).

## Save / load
`save [name]`, `load [name]`, `saves` (or the Save/Load buttons, slot `quicksave`). Saves are JSON
files in `user://saves/`. Only dynamic state is stored: room positions and exits, visited flags,
items, monsters, traps, barriers, hidden links, portals, flags, player values and the random
number generator state (stored as strings, JSON numbers lose 64-bit precision). Static data
(doors, descriptions, flags, templates, catalogs) is reloaded from the data files. Not saved:
`condition` callables of debug barriers.

## Assumptions to check against the original
- Wire/pressure traps trigger in both directions across the trap's exit, click when opening the
  container, sticky when entering (the original needs ground contact, e.g. falling or crawling).
- The region-specific rulebooks are not ported (the hotel entrance rule is dead code in the
  source; the `forbidden` directions are in the data and are honoured).
- Multiple levels (maze levels) are tracked via z; the generator itself works per level.

## Tests
### In Godot (headless)
`tests/run_tests.gd` is a self-contained test runner. It checks directions, rulebooks, the region
generator (all regions, 15 seeds each), the whole world (reachability, stairs, portals), actions and
the parser, barriers, trap placement, every trap effect and trigger rule, monster behaviour, save/load
round trips (including the random number generator state) and a random-play fuzz run with world
invariants. From the project folder:

    godot --headless --path . --import                      # once, so class names are known
    godot --headless --path . -s res://tests/run_tests.gd   # exit code 0 = everything passed

`tests/run.sh` and `tests/run.bat` do both steps (set `GODOT` to the executable if it is not in PATH).
Failed checks are printed as `FAIL [section] message`. Reference result (run by the project owner in Godot 4.5.1):
154445 checks passed, 0 failed. Not covered by the runner: the UI scene (`main.gd`), input handling and
rendering, i.e. the buttons, region selector and the log/map display.

### UI tests
The section "ui logic" of `tests/run_tests.gd` tests the pure UI logic (`UiActions`: key map, rows in the Here list,
item actions, portal choices, status effects), the icon data (every catalog kind gets a known shape) and the paper
doll layout (all slots inside the area, no overlaps, slot counts match the wardrobe capacity).
`tests/ui_smoke.gd` loads the real scene, plays it with key presses and buttons (start in the capsule, walk,
wear a shirt and a jacket, layering block, tabs, save/load, console, 300 random key presses) and lets the drawing
code run for a few frames:

    godot --headless --path . -s res://tests/ui_smoke.gd

It backs up and restores your own `quicksave`. Errors in drawing code show up as SCRIPT ERROR lines.

### Balance bot (headless)
`tests/balance_bot.gd` plays many complete games with a simple bot and reports how long the player
survives and what hurts most:

    godot --headless --path . -s res://tests/balance_bot.gd -- games=200 turns=600 seed=1
    godot --headless --path . -s res://tests/balance_bot.gd -- games=200 kit="chainmail top,boots,sword"
    godot --headless --path . -s res://tests/balance_bot.gd -- games=200 maxhp=20 caution=50

Options: `games`, `turns` (cap per game), `seed` (first seed), `maxhp`, `kit` (item kinds the player starts with;
the bot wears what it can), `caution` (flee/heal threshold in % of max health). The bot heals and cures
poison, fights monsters in its room and flees when low, picks up and opens everything, wears what it can,
explores unvisited rooms (stairs included) and uses portals once its region is explored. It does not know
about traps. The report lists deaths and survival time (median, mean, p10, p90), damage by monster and by
trap, monster hit rates, trap trigger counts, deaths by cause and region, and a few rules-of-thumb
observations; raw results go to `user://balance_report.json`. Compare runs with different `kit` or
`maxhp` values to see how much armor, weapons and health matter.

### Python mirrors (no Godot needed)
`tools/generator_prototype.py` is the Python prototype of the generator (300/300 seeds succeed).
- `tools/verify_regions.py ../data/regions 100`: Dungeon, Woods, Hotel, Mansion and School build
  in 100/100 seeds with no rule violations. In the School, rooms 33-35 (Dungeon Hall/Cell) are
  intentionally not reachable by compass; they are linked via `links.json`.
- `tools/verify_universe.py ../data/regions 100`: builds all regions plus links and runs a
  breadth-first search from Dungeon12. Dungeon, Woods, Hotel and Mansion were fully reachable in
  100/100 seeds; the school is intentionally separate (access via the school portal). It also
  checks the Predicament map (61/70 reachable from Predicament01, the rest is the arena) and the
  portal rooms.
- `tools/sim_traps.py`: placement, dice tests and reset of the traps on the real regions (0 rule
  violations; avoiding an unknown tripwire 18.5 %, known 100 %, pressure plate 27.9 %).
- `tools/sim_monsters.py`: the monster turn loop on the real Dungeon map (wanderers never leave
  the region; chasers need on average 1.25 times the path length, expected 1.33).

The game logic passes the headless Godot test runner, including the item catalog and wardrobe tests (see above). The Python mirrors remain as an
independent cross-check of the generator, traps and monsters.
