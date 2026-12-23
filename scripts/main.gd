extends Node3D

const PlayerScene := preload("res://scenes/player.tscn")
const EnemyScene := preload("res://scenes/enemy.tscn")
const PickupScene := preload("res://scenes/pickup.tscn")
const PineTreeScene := preload("res://models/PineTree.tscn")
const AnimalScene := preload("res://scenes/animal.tscn")

## The six Kobo Low Poly Japanese Animals, with their collision box (w x h x l)
## from the pack's README and dung-appropriate walk/run speeds. Collision sizes
## are multiplied by the spawn scale at runtime.
const ANIMAL_SPECIES := [
	{"glb": preload("res://models/kobo_sika_deer.glb"), "name": "Sika deer", "size": Vector3(0.30, 1.00, 0.90), "walk": 2.6, "run": 5.0},
	{"glb": preload("res://models/kobo_inoshishi_boar.glb"), "name": "Wild boar", "size": Vector3(0.38, 0.58, 0.95), "walk": 1.8, "run": 3.4},
	{"glb": preload("res://models/kobo_shiba_inu.glb"), "name": "Shiba inu", "size": Vector3(0.25, 0.48, 0.60), "walk": 2.2, "run": 4.2},
	{"glb": preload("res://models/kobo_kitsune_fox.glb"), "name": "Red fox", "size": Vector3(0.22, 0.45, 0.70), "walk": 2.4, "run": 4.6},
	{"glb": preload("res://models/kobo_tanuki.glb"), "name": "Tanuki", "size": Vector3(0.25, 0.38, 0.60), "walk": 1.7, "run": 3.0},
	{"glb": preload("res://models/kobo_mike_neko.glb"), "name": "Mike-neko cat", "size": Vector3(0.15, 0.28, 0.40), "walk": 1.9, "run": 3.8},
]

@onready var dungeon: StaticBody3D = $Dungeon
@onready var camera: Camera3D = $Camera
@onready var hud: CanvasLayer = $Hud

var player: PlayerStats = null
var enemies: Array = []
var game_over := false
var level_cleared := false
## World-space point under the last left mouse click (on the floor plane).
var click_world_position := Vector3.ZERO

func _ready() -> void:
	_setup_input()
	_build_level(Progress.level)
	_update_hud()

## Builds the dungeon, the player and the enemies for the given level.
func _build_level(level: int) -> void:
	dungeon.generate(level)

	player = PlayerScene.instantiate()
	player.position = dungeon.get_player_spawn()
	player.gold = Progress.carried_gold
	player.potions = Progress.carried_potions
	for id in Progress.carried_items:
		var item := Item.by_id(id)
		if item != null:
			player.pick_up(item)
	add_child(player)
	player.died.connect(_on_player_died)

	camera._player = player
	camera.current = true

	var enemy_count := Progress.enemy_count_for_level(level)
	for spawn_pos in dungeon.get_enemy_spawns(enemy_count):
		var enemy := EnemyScene.instantiate()
		enemy.position = spawn_pos
		# Later levels hit harder, but the growth is capped so the game
		# does not become unfair too quickly.
		enemy.damage = 8 + mini(level - 1, 6) * 2
		enemy.health = 50 + mini(level - 1, 6) * 10
		enemy.max_health = enemy.health
		add_child(enemy)
		enemies.append(enemy)

	# Trees are decorative hazards: they block movement but do not interact
	# with enemies or loot. They skip the player's start room so spawning is clean.
	var tree_count := Progress.tree_count_for_level(level)
	for spawn in dungeon.get_scatter_spawns(tree_count):
		var body := StaticBody3D.new()
		body.position = spawn["position"]
		body.rotation.y = spawn["rotation_y"]
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.35 * spawn["scale"]
		cylinder.height = 1.6 * spawn["scale"]
		shape.shape = cylinder
		shape.position = Vector3(0, 0.8 * spawn["scale"], 0)
		body.add_child(shape)
		var tree := PineTreeScene.instantiate()
		tree.scale = Vector3.ONE * spawn["scale"]
		body.add_child(tree)
		add_child(body)

	# Animals are non-hostile scenery that wander freely; they only react when
	# attacked (see scripts/animal.gd). They skip the player's start room like trees.
	var animal_count := Progress.animal_count_for_level(level)
	for spawn in dungeon.get_scatter_spawns(animal_count):
		var species = ANIMAL_SPECIES[randi() % ANIMAL_SPECIES.size()]
		var animal := AnimalScene.instantiate()
		animal.position = spawn["position"]
		animal.rotation.y = spawn["rotation_y"]
		animal.display_name = species["name"]
		animal.walk_speed = species["walk"]
		animal.run_speed = species["run"]
		var shape: CollisionShape3D = animal.get_node("BodyShape")
		var box := BoxShape3D.new()
		box.size = Vector3(species["size"].x * spawn["scale"], species["size"].y * spawn["scale"], species["size"].z * spawn["scale"])
		shape.shape = box
		shape.position = Vector3(0, box.size.y * 0.5, 0)
		var model: Node3D = species["glb"].instantiate()
		model.name = "Model"
		model.scale = Vector3.ONE * spawn["scale"]
		animal.add_child(model)
		add_child(animal)

	var loot_count := Progress.loot_count_for_level(level)
	for spawn_pos in dungeon.get_loot_spawns(loot_count):
		var pickup := PickupScene.instantiate()
		pickup.position = spawn_pos
		add_child(pickup)
		pickup.collected.connect(_on_item_collected)

	hud.set_level(level)

func _process(_delta: float) -> void:
	if game_over:
		return
	_update_hud()
	if player != null and is_instance_valid(player) and player.health <= 0:
		_end_game(false)
	elif get_tree().get_nodes_in_group("enemy").is_empty() and not level_cleared:
		_clear_level()

func _update_hud() -> void:
	if player != null and is_instance_valid(player):
		hud.set_health(max(0, player.health), player.max_health)
		hud.set_inventory(player.inventory_summary())
	hud.set_enemies_remaining(get_tree().get_nodes_in_group("enemy").size())

## Called when the player picks something up.
func _on_item_collected(item: Item) -> void:
	hud.show_toast("Picked up %s" % item.display_name)

func _on_player_died() -> void:
	_end_game(false)

## Every enemy is dead: carry the loot forward and move to the next level.
func _clear_level() -> void:
	level_cleared = true
	Progress.carried_gold = player.gold
	Progress.carried_potions = player.potions
	Progress.carried_items.clear()
	for id in player.weapon_ids:
		Progress.carried_items.append(id)
	for id in player.armor_ids:
		Progress.carried_items.append(id)
	Progress.complete_level()
	hud.show_message("LEVEL %d CLEARED!\nPress SPACE to descend" % (Progress.level - 1))

func _end_game(victory: bool) -> void:
	if game_over:
		return
	game_over = true
	if victory:
		hud.show_message("YOU DIED\nPress R to try again")
	else:
		hud.show_message("YOU DIED\nPress R to try again")

## Returns [world_point, found] for the point under a screen position, intersected
## with the floor plane (y = 0). Used for mouse click -> target position; `found`
## is false when the ray cannot hit the plane.
func get_mouse_world_position(screen_pos: Vector2) -> Array:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return [Vector3.ZERO, false]
	var t := -origin.y / dir.y
	if t < 0.0:
		return [Vector3.ZERO, false]
	return [origin + dir * t, true]

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var result := get_mouse_world_position(event.position)
		if not result[1] or not dungeon.is_floor_point(result[0]):
			print("Click ignored (outside walkable area)")
		else:
			click_world_position = result[0]
			print("Click world position: ", click_world_position)
	elif event.is_action_pressed("restart"):
		Progress.start_new_game()
		get_tree().reload_current_scene()
	elif level_cleared and event.is_action_pressed("attack"):
		get_tree().reload_current_scene()

func _setup_input() -> void:
	_add_key("move_up", [KEY_W, KEY_UP])
	_add_key("move_down", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("attack", [KEY_SPACE, KEY_J])
	_add_key("restart", [KEY_R])
	_add_key("use_potion", [KEY_Q, KEY_E])

func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.keycode = key
		InputMap.action_add_event(action, ev)
