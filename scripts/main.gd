extends Node3D

const PlayerScene := preload("res://scenes/player.tscn")
const EnemyScene := preload("res://scenes/enemy.tscn")
const PickupScene := preload("res://scenes/pickup.tscn")
const PineTreeScene := preload("res://models/PineTree.tscn")
const StairsScene := preload("res://scenes/stairs.tscn")
const OpenWorldScene := preload("res://scenes/open_world.tscn")
const DungeonScene := preload("res://scenes/dungeon.tscn")

@onready var world_holder: Node3D = $WorldHolder
@onready var camera: Camera3D = $Camera
@onready var hud: CanvasLayer = $Hud
@onready var sun: DirectionalLight3D = $Sun
@onready var world_env: WorldEnvironment = $WorldEnvironment

var player: PlayerStats = null
var enemies: Array = []
var game_over := false
## World-space point under the last left mouse click.
var click_world_position := Vector3.ZERO
var current_world := "open"      # "open" or "dungeon"
var dungeon: StaticBody3D = null
var open_world: Node3D = null

func _ready() -> void:
	_setup_input()
	_enter_open_world(OpenWorld.get_spawn_position())
	_update_hud()

## --- World transitions ------------------------------------------------

func _clear_world() -> void:
	for child in world_holder.get_children():
		world_holder.remove_child(child)
		child.queue_free()
	enemies.clear()
	player = null
	dungeon = null
	open_world = null

func _enter_open_world(spawn_position: Vector3) -> void:
	_clear_world()
	current_world = "open"
	open_world = OpenWorldScene.instantiate()
	world_holder.add_child(open_world)
	open_world.connect("ruin_entered", Callable(self, "_on_ruin_entered"))
	player = PlayerScene.instantiate()
	player.position = spawn_position
	world_holder.add_child(player)
	player.died.connect(_on_player_died)
	player.inventory_changed.connect(_on_player_inventory_changed)
	player.exp_changed.connect(_on_player_exp_changed)
	camera.set_target(player)
	camera.set_zoom(40.0)
	_apply_lighting("open")
	hud.set_world("Open World")
	hud.set_enemies_visible(false)
	hud.set_exp(Progress.exp)
	hud.refresh_quick_inventory(player)
	_update_hud()

func _enter_dungeon(level: int) -> void:
	_clear_world()
	current_world = "dungeon"
	Progress.level = level
	dungeon = DungeonScene.instantiate()
	world_holder.add_child(dungeon)
	dungeon.generate(level)

	player = PlayerScene.instantiate()
	player.position = dungeon.get_player_spawn()
	player.gold = Progress.carried_gold
	player.potions = Progress.carried_potions
	for id in Progress.carried_items:
		var item := Item.by_id(id)
		if item != null:
			player.pick_up(item)
	world_holder.add_child(player)
	player.died.connect(_on_player_died)
	player.inventory_changed.connect(_on_player_inventory_changed)
	player.exp_changed.connect(_on_player_exp_changed)
	camera.set_target(player)
	camera.set_zoom(22.0)
	_apply_lighting("dungeon")

	_spawn_enemies(level)
	_spawn_trees(level)
	_spawn_animals(level)
	_spawn_loot(level)
	_spawn_stairs()

	hud.set_world("Dungeon — Level %d" % level)
	hud.set_enemies_visible(true)
	hud.set_exp(Progress.exp)
	hud.refresh_quick_inventory(player)
	hud.show_toast("Dungeon — Level %d" % level)
	_update_hud()

func _spawn_stairs() -> void:
	var up := StairsScene.instantiate()
	up.position = dungeon.get_stairs_up_pos()
	up.set("direction", "up")
	up.connect("used", Callable(self, "_on_stairs_used"))
	world_holder.add_child(up)

	var down := StairsScene.instantiate()
	down.position = dungeon.get_stairs_down_pos()
	down.set("direction", "down")
	down.connect("used", Callable(self, "_on_stairs_used"))
	world_holder.add_child(down)

func _spawn_enemies(level: int) -> void:
	var enemy_count := Progress.enemy_count_for_level(level)
	for spawn_pos in dungeon.get_enemy_spawns(enemy_count):
		var enemy := EnemyScene.instantiate()
		enemy.position = spawn_pos
		enemy.damage = 8 + mini(level - 1, 6) * 2
		enemy.health = 50 + mini(level - 1, 6) * 10
		enemy.max_health = enemy.health
		world_holder.add_child(enemy)
		enemies.append(enemy)

func _spawn_trees(level: int) -> void:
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
		world_holder.add_child(body)

func _spawn_animals(level: int) -> void:
	var animal_count := Progress.animal_count_for_level(level)
	for spawn in dungeon.get_scatter_spawns(animal_count):
		AnimalFactory.spawn(world_holder, spawn["position"], spawn["rotation_y"], spawn["scale"])

func _spawn_loot(level: int) -> void:
	var loot_count := Progress.loot_count_for_level(level)
	for spawn_pos in dungeon.get_loot_spawns(loot_count):
		var pickup := PickupScene.instantiate()
		pickup.position = spawn_pos
		world_holder.add_child(pickup)
		pickup.collected.connect(_on_item_collected)

func _leave_dungeon() -> void:
	_enter_open_world(OpenWorld.get_gate_position())

func _on_ruin_entered() -> void:
	if game_over:
		return
	# The ruin trigger fires inside a physics callback, so the world swap is
	# deferred to the next frame.
	get_tree().create_timer(0.0).timeout.connect(_do_ruin_entered)

func _do_ruin_entered() -> void:
	Progress.level = 1
	Progress.save()
	_enter_dungeon(1)

func _on_stairs_used(direction: String) -> void:
	if game_over:
		return
	# The stairs trigger fires inside a physics callback, so the world swap
	# is deferred to the next frame.
	get_tree().create_timer(0.0).timeout.connect(_do_stairs_used.bind(direction))

func _do_stairs_used(direction: String) -> void:
	if direction == "down":
		Progress.complete_level()
		_enter_dungeon(Progress.level)
	else:
		if Progress.level > 1:
			Progress.level -= 1
			Progress.save()
			_enter_dungeon(Progress.level)
		else:
			_leave_dungeon()

## --- World behaviour --------------------------------------------------

func _apply_lighting(world: String) -> void:
	var env := world_env.environment
	if world == "open":
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.45, 0.60, 0.85)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.85, 0.88, 0.95)
		env.ambient_light_energy = 0.9
		sun.light_energy = 1.4
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.05, 0.05, 0.07)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.7, 0.7, 0.72)
		env.ambient_light_energy = 0.6
		sun.light_energy = 1.1

func _process(_delta: float) -> void:
	if game_over:
		return
	_update_hud()
	if player != null and is_instance_valid(player) and player.health <= 0:
		_end_game(false)

func _update_hud() -> void:
	if player != null and is_instance_valid(player):
		hud.set_health(max(0, player.health), player.max_health)
	if current_world == "dungeon":
		hud.set_enemies_remaining(get_tree().get_nodes_in_group("enemy").size())

func _on_player_inventory_changed() -> void:
	if player != null and is_instance_valid(player):
		hud.refresh_quick_inventory(player)

func _on_player_exp_changed(_amount: int) -> void:
	hud.set_exp(Progress.exp)

func _on_item_collected(item: Item) -> void:
	hud.show_toast("Picked up %s" % item.display_name)

func _on_player_died() -> void:
	_end_game(false)

func _end_game(victory: bool) -> void:
	if game_over:
		return
	game_over = true
	hud.show_message("YOU DIED\nPress R to try again")

## Returns [world_point, found] for the point under a screen position,
## intersected with the floor plane (y = 0).
func get_mouse_world_position(screen_pos: Vector2) -> Array:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return [Vector3.ZERO, false]
	var t := -origin.y / dir.y
	if t < 0.0:
		return [Vector3.ZERO, false]
	return [origin + dir * t, true]

func _click_valid(point: Vector3) -> bool:
	if current_world == "dungeon":
		return dungeon != null and dungeon.is_floor_point(point)
	return absf(point.x) <= 70.0 and absf(point.z) <= 70.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var result := get_mouse_world_position(event.position)
		if not result[1] or not _click_valid(result[0]):
			print("Click ignored (outside walkable area)")
		else:
			click_world_position = result[0]
			print("Click world position: ", click_world_position)
	elif event.is_action_pressed("restart"):
		Progress.start_new_game()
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
