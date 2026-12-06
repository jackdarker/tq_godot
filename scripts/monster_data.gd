class_name MonsterData
extends Resource
## Monster template (Inform: "kind of monster" with "dungeon dwelling" etc.).
## Only neutral values here. Create your own monsters as .tres or in code.

@export var id := ""
@export var display_name := ""
@export_multiline var description := ""
@export var aliases: Array[String] = []
@export var regions: Array[String] = []   ## regions it lives in ("dwelling")
@export var raw_difficulty := -1          ## -1 = default of the region (Hotel 11, Mansion 10, Woods 8, Dungeon 6, otherwise 5)
@export var airborne := false             ## flying monsters (placeholder for forest special rules)
@export var hostile := true               ## false = peaceful, never attacks
@export var max_sleep := 0            ## initial sleep in turns (random 0..max_sleep)
@export var stationary := false     ## never wanders or chases; only fights when you are in its room
@export var speed := 1              ## moves per turn (2 = fast)
@export var steals := false         ## a hit takes one of your items instead of dealing damage; then it flees
@export var regen := 0              ## health regained per turn while it is not hunting you
@export var flee_below := 0.0       ## flees when its health ratio drops below this (0 = never)
@export var armor := 0              ## reduces the damage you deal
@export var power := 0              ## bonus damage it deals
@export var loot: Array[String] = []  ## LootCatalog kinds dropped when it is defeated
@export var random_spawn := true    ## false = only appears via traps or code
