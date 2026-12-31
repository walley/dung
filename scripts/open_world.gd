class_name OpenWorld
extends Node3D

## The open world the player starts in: grass, pine trees, wandering animals
## and a procedurally generated ruin marking the dungeon entrance. Walking
## into the ruin's gap emits `ruin_entered`.
##
## The world is registered in the "wander" group and implements
## `random_floor_point()` so the shared animal wanderer works here unchanged.

signal ruin_entered

const GROUND_SIZE := 160.0
const RUIN_POSITION := Vector3(0, 0, -30)
const SPAWN_POSITION := Vector3(0, 0, 8)
const GATE_POSITION := Vector3(0, 0, -20)
const TREE_COUNT := 35
const ROCK_COUNT := 8
const ANIMAL_COUNT := 10

const PineTreeScene := preload("res://models/PineTree.tscn")

var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group("wander")
	_rng.seed = int(Time.get_unix_time_from_system() * 1000.0)
	_build_ground()
	_build_trees()
	_build_rocks()
	_build_ruin()
	_build_animals()

func random_floor_point() -> Variant:
	for _i in range(50):
		var point := Vector3(_rng.randf_range(-50.0, 50.0), 0.0, _rng.randf_range(-50.0, 50.0))
		if _in_ruin_area(point) or _in_spawn_area(point):
			continue
		return point
	return null

## Points in the ruin's footprint and the player's spawn area are never
## wander targets — the ruin is an entrance, the spawn is the start point.
func _in_ruin_area(point: Vector3) -> bool:
	var local := point - RUIN_POSITION
	local.y = 0.0
	return absf(local.x) < 12.0 and absf(local.z) < 12.0

func _in_spawn_area(point: Vector3) -> bool:
	var local := point - SPAWN_POSITION
	local.y = 0.0
	return local.length() < 8.0

static func get_spawn_position() -> Vector3:
	return SPAWN_POSITION

## Position in front of the ruin's gap, used when re-entering the open world
## from the dungeon.
static func get_gate_position() -> Vector3:
	return GATE_POSITION

func _build_ground() -> void:
	var ground := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	ground.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.42, 0.20)
	ground.material_override = mat
	ground.position = Vector3(0, -0.02, 0)
	add_child(ground)

	# Walkable floor: the grass plane is visual only, so the floor is a
	# StaticBody3D with a thin box shape.
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(GROUND_SIZE, 0.1, GROUND_SIZE)
	shape.shape = box
	shape.position = Vector3(0, -0.05, 0)
	floor_body.add_child(shape)
	add_child(floor_body)

func _build_trees() -> void:
	for _i in range(TREE_COUNT):
		var point: Variant = _scatter_point(8.0, 12.0)
		if point == null:
			continue
		var scale := _rng.randf_range(0.9, 1.5)
		var body := StaticBody3D.new()
		body.position = point
		body.rotation.y = _rng.randf() * TAU
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.35 * scale
		cylinder.height = 1.6 * scale
		shape.shape = cylinder
		shape.position = Vector3(0, 0.8 * scale, 0)
		body.add_child(shape)
		var tree := PineTreeScene.instantiate()
		tree.scale = Vector3.ONE * scale
		body.add_child(tree)
		add_child(body)

func _build_rocks() -> void:
	for _i in range(ROCK_COUNT):
		var point: Variant = _scatter_point(8.0, 12.0)
		if point == null:
			continue
		var rock := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		var radius := _rng.randf_range(0.5, 1.2)
		mesh.radius = radius
		rock.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.38, 0.36, 0.34)
		rock.material_override = mat
		rock.position = point + Vector3(0, radius * 0.3, 0)
		rock.rotation = Vector3(_rng.randf() * PI, _rng.randf() * PI, _rng.randf() * PI)
		rock.scale = Vector3(_rng.randf_range(0.8, 1.3), _rng.randf_range(0.5, 0.7), _rng.randf_range(0.8, 1.3))
		add_child(rock)

## Picks a point in the grass away from the ruin and the spawn area.
func _scatter_point(ruin_clearance: float, spawn_clearance: float) -> Variant:
	for _i in range(30):
		var point := Vector3(_rng.randf_range(-55.0, 55.0), 0.0, _rng.randf_range(-55.0, 55.0))
		var local := point - RUIN_POSITION
		local.y = 0.0
		if absf(local.x) < ruin_clearance and absf(local.z) < ruin_clearance:
			continue
		var spawn_local := point - SPAWN_POSITION
		spawn_local.y = 0.0
		if spawn_local.length() < spawn_clearance:
			continue
		return point
	return null

## Builds the ruin: a stone platform ringed by pillars (some broken), rubble
## and a gap in the south edge. The gap leads to a trigger zone that starts
## the dungeon.
func _build_ruin() -> void:
	var ruin := Node3D.new()
	ruin.name = "Ruin"
	ruin.position = RUIN_POSITION
	add_child(ruin)

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.42, 0.40, 0.38)
	var rubble_mat := StandardMaterial3D.new()
	rubble_mat.albedo_color = Color(0.34, 0.32, 0.30)

	var platform := MeshInstance3D.new()
	var platform_mesh := BoxMesh.new()
	platform_mesh.size = Vector3(12, 0.3, 12)
	platform.mesh = platform_mesh
	platform.material_override = stone_mat
	platform.position = Vector3(0, 0.15, 0)
	ruin.add_child(platform)

	# Ring of pillars around the platform. The south sector (facing the
	# player's spawn) is left open as the entrance gap.
	var pillar_count := 8
	var arc := TAU - 1.4
	for i in range(pillar_count):
		var angle := 0.7 + (arc / pillar_count) * (i + 0.5)
		var radius := 5.2
		var broken := _rng.randf() < 0.45
		var height := _rng.randf_range(1.0, 1.9) if broken else _rng.randf_range(2.8, 4.4)
		var pillar := MeshInstance3D.new()
		var pillar_mesh := CylinderMesh.new()
		pillar_mesh.top_radius = 0.5
		pillar_mesh.bottom_radius = 0.62
		pillar_mesh.height = height
		pillar.mesh = pillar_mesh
		pillar.material_override = stone_mat
		pillar.position = Vector3(sin(angle) * radius, height * 0.5, cos(angle) * radius)
		if broken:
			pillar.rotation = Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.35, 0.35))
		ruin.add_child(pillar)

		var body := StaticBody3D.new()
		body.position = pillar.position
		if broken:
			body.rotation = pillar.rotation
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.55
		cylinder.height = height
		shape.shape = cylinder
		body.add_child(shape)
		ruin.add_child(body)

	# Rubble scattered on and around the platform.
	for _i in range(5):
		var rubble := MeshInstance3D.new()
		var rubble_mesh := BoxMesh.new()
		var size := _rng.randf_range(0.6, 1.3)
		rubble_mesh.size = Vector3(size, size * 0.6, size * _rng.randf_range(0.6, 1.0))
		rubble.mesh = rubble_mesh
		rubble.material_override = rubble_mat
		rubble.position = Vector3(_rng.randf_range(-4.5, 4.5), size * 0.25, _rng.randf_range(-4.5, 4.5))
		rubble.rotation = Vector3(_rng.randf() * 0.6, _rng.randf() * TAU, _rng.randf() * 0.6)
		ruin.add_child(rubble)

	# Entrance zone in the south gap: walking into it starts the dungeon.
	var area := Area3D.new()
	area.name = "Entrance"
	area.position = Vector3(0, 0.5, 6.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.0, 3.0, 3.0)
	shape.shape = box
	area.add_child(shape)
	area.body_entered.connect(_on_entrance_entered)
	ruin.add_child(area)

func _on_entrance_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		ruin_entered.emit()

func _build_animals() -> void:
	for _i in range(ANIMAL_COUNT):
		var point: Variant = random_floor_point()
		if point == null:
			continue
		AnimalFactory.spawn(self, point, _rng.randf() * TAU, _rng.randf_range(0.9, 1.3))
