class_name Item
extends Resource

## Definition of a pickup. Instances are created in code, so a separate
## resource file per item would only add ceremony.

enum Kind {
	HEALTH,
	GOLD,
	WEAPON,
	ARMOR,
}

@export var id := "health_potion"
@export var display_name := "Health Potion"
@export var kind := Kind.HEALTH
@export var value := 25
@export var color := Color(0.9, 0.25, 0.3)

static func create(p_id: String, p_name: String, p_kind: Kind, p_value: int, p_color: Color) -> Item:
	var item := Item.new()
	item.id = p_id
	item.display_name = p_name
	item.kind = p_kind
	item.value = p_value
	item.color = p_color
	return item

## The catalogue of everything that can drop.
static func catalogue() -> Array[Item]:
	return [
		create("health_potion", "Health Potion", Kind.HEALTH, 25, Color(0.9, 0.25, 0.3)),
		create("gold", "Gold", Kind.GOLD, 10, Color(0.95, 0.8, 0.25)),
		create("rusty_blade", "Rusty Blade", Kind.WEAPON, 5, Color(0.7, 0.7, 0.75)),
		create("iron_blade", "Iron Blade", Kind.WEAPON, 12, Color(0.85, 0.9, 0.95)),
		create("leather_armor", "Leather Armor", Kind.ARMOR, 3, Color(0.55, 0.35, 0.2)),
		create("steel_armor", "Steel Armor", Kind.ARMOR, 7, Color(0.5, 0.55, 0.65)),
	]

static func by_id(p_id: String) -> Item:
	for item in catalogue():
		if item.id == p_id:
			return item
	return null

## Picks a random item, weighted so healing drops stay common.
static func random_item() -> Item:
	var pool := catalogue()
	var roll := randf()
	if roll < 0.45:
		return pool[0]
	elif roll < 0.70:
		return pool[1]
	return pool[randi_range(2, pool.size() - 1)]
