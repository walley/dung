class_name Progress
extends RefCounted

## Tracks the player's progress through the dungeon.
##
## Implemented with static variables rather than an autoload: the data has to
## survive scene reloads (each level reloads the main scene), and static
## state is not wiped when that happens. It also keeps the class usable from
## headless test scripts, where autoloads are not instantiated.

const START_LEVEL := 1

static var level := START_LEVEL
static var exp := 0
static var carried_gold := 0
static var carried_potions := 0
static var carried_items: Array[String] = []
static var best_level := START_LEVEL
static var total_gold := 0

## Resets everything for a fresh run.
static func start_new_game() -> void:
	level = START_LEVEL
	exp = 0
	carried_gold = 0
	carried_potions = 0
	carried_items.clear()
	total_gold = 0
	best_level = START_LEVEL
	save()

## Adds experience and saves. EXP is earned per enemy kill and carries across
## worlds, just like gold and potions.
static func add_exp(amount: int) -> void:
	exp += amount
	save()

## Called when the player clears a level.
static func complete_level() -> void:
	level += 1
	best_level = maxi(best_level, level)
	save()

static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "level", level)
	config.set_value("progress", "best_level", best_level)
	config.set_value("progress", "exp", exp)
	config.set_value("progress", "gold", carried_gold)
	config.set_value("progress", "potions", carried_potions)
	config.set_value("progress", "items", carried_items)
	config.set_value("progress", "total_gold", total_gold)
	config.save("user://dung_save.cfg")

static func load_save() -> void:
	var config := ConfigFile.new()
	if config.load("user://dung_save.cfg") != OK:
		return
	level = config.get_value("progress", "level", START_LEVEL)
	best_level = config.get_value("progress", "best_level", START_LEVEL)
	exp = config.get_value("progress", "exp", 0)
	carried_gold = config.get_value("progress", "gold", 0)
	carried_potions = config.get_value("progress", "potions", 0)
	carried_items = config.get_value("progress", "items", [] as Array[String])
	total_gold = config.get_value("progress", "total_gold", 0)

## Number of enemies that should be on the current level. It grows with the
## level number but is capped so the game stays playable.
static func enemy_count_for_level(current_level: int) -> int:
	return clampi(2 + current_level, 3, 9)

## Number of pine trees scattered through the current level. Trees are a
## decorative hazard, so they grow more slowly than enemies and stay modest.
static func tree_count_for_level(current_level: int) -> int:
	return clampi(2 + current_level, 3, 8)

## Number of non-hostile animals wandering the current level. They are harmless
## scenery that reacts when attacked, so they grow slowly and stay modest.
static func animal_count_for_level(current_level: int) -> int:
	return clampi(3 + current_level, 4, 10)

## Number of loot pickups on the current level.
static func loot_count_for_level(current_level: int) -> int:
	return clampi(4 + current_level, 5, 12)
