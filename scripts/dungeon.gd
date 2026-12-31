extends StaticBody3D

## Procedurally generated dungeon floor.
##
## The layout is built on a tile grid: rooms are placed at random, connected
## with L-shaped corridors, and everything that is not carved out stays solid
## rock. The same seed always produces the same dungeon, which keeps level
## progression reproducible and debuggable.

const TILE := 2.0
const WALL_H := 4.0
const WALL := "#"
const FLOOR := "."

const WALL_MATERIAL := preload("res://assets/materials/brickOrange/brick_orange.tres")

@export var level := 1
@export var base_seed := 0
@export var room_count := 8

var cols := 44
var rows := 32

var _grid: Array = []
var _rooms: Array[Rect2i] = []
var _rng := RandomNumberGenerator.new()
## Tiles already claimed by scattered props (trees, animals, loot) so they do
## not spawn on top of each other within a level. Cleared on every generate().
var _reserved: Dictionary = {}
## Computed once per generate(): where the player appears and where the
## stairs-up sits (right next to the entry point).
var _player_spawn := Vector3.ZERO
var _stairs_up_pos := Vector3.ZERO

func _ready() -> void:
	add_to_group("dungeon")
	add_to_group("wander")

## Public API: generate the dungeon for a specific level.
## Safe to call multiple times; clears previous geometry first.
func generate(p_level: int) -> void:
	level = p_level
	_generate()
	_compute_spawn_and_stairs()
	_build()

func _generate() -> void:
	_rng.seed = base_seed + level * 7919 if base_seed != 0 else int(Time.get_unix_time_from_system() * 1000.0) + level * 7919

	_grid.clear()
	_rooms.clear()
	_reserved.clear()
	for z in range(rows):
		var row: Array = []
		for x in range(cols):
			row.append(WALL)
		_grid.append(row)

	_place_rooms()
	_connect_rooms()

## Drops non-overlapping rooms onto the grid until the target count is met
## or the attempts run out.
func _place_rooms() -> void:
	var attempts := room_count * 40
	while _rooms.size() < room_count and attempts > 0:
		attempts -= 1
		var w := _rng.randi_range(5, 11)
		var h := _rng.randi_range(5, 9)
		var x := _rng.randi_range(1, cols - w - 2)
		var y := _rng.randi_range(1, rows - h - 2)
		var rect := Rect2i(x, y, w, h)
		if _room_fits(rect):
			_rooms.append(rect)
			_carve_room(rect)

## A room needs a one tile gap from every other room so the corridors
## between them stay meaningful.
func _room_fits(rect: Rect2i) -> bool:
	var padded := rect.grow(1)
	for other in _rooms:
		if padded.intersects(other):
			return false
	return true

func _carve_room(rect: Rect2i) -> void:
	for z in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			_grid[z][x] = FLOOR

## Joins each room to the one before it with an L-shaped corridor.
func _connect_rooms() -> void:
	for i in range(1, _rooms.size()):
		var from := _rooms[i - 1].get_center()
		var to := _rooms[i].get_center()
		if _rng.randi() % 2 == 0:
			_carve_h(from.x, to.x, from.y)
			_carve_v(from.y, to.y, to.x)
		else:
			_carve_v(from.y, to.y, from.x)
			_carve_h(from.x, to.x, to.y)

func _carve_h(x0: int, x1: int, z: int) -> void:
	for x in range(mini(x0, x1), maxi(x0, x1) + 1):
		_grid[z][x] = FLOOR

func _carve_v(z0: int, z1: int, x: int) -> void:
	for z in range(mini(z0, z1), maxi(z0, z1) + 1):
		_grid[z][x] = FLOOR

## Builds the visible geometry and the collision bodies.
##
## Horizontal runs of wall tiles are merged into single boxes, which keeps the
## number of nodes low compared to one box per tile.
## Any previously generated geometry is cleared first, so this is safe to call
## multiple times (e.g. when transitioning levels).
func _build() -> void:
	_clear_geometry()

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.16, 0.15, 0.14)

	var plane := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(cols * TILE * 1.5, rows * TILE * 1.5)
	plane.mesh = quad
	plane.material_override = floor_mat
	plane.position = Vector3(0, -0.05, 0)
	add_child(plane)

	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(cols * TILE * 1.5, 0.1, rows * TILE * 1.5)
	floor_shape.shape = floor_box
	floor_shape.position = Vector3(0, -0.05, 0)
	floor_body.add_child(floor_shape)
	add_child(floor_body)

	for z in range(rows):
		var x := 0
		while x < cols:
			if _grid[z][x] != WALL:
				x += 1
				continue
			var start := x
			while x < cols and _grid[z][x] == WALL:
				x += 1
			var run := x - start
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(run * TILE, WALL_H, TILE)
			shape.shape = box
			var mesh := MeshInstance3D.new()
			var mesh_box := BoxMesh.new()
			mesh_box.size = Vector3(run * TILE, WALL_H, TILE)
			mesh.mesh = mesh_box
			mesh.material_override = WALL_MATERIAL
			body.add_child(shape)
			body.add_child(mesh)
			body.position = get_grid_pos(start + run * 0.5, z)
			body.position.y = WALL_H * 0.5
			add_child(body)

const UNIT_SIZE := 2.0

func get_grid_pos(x: float, z: float) -> Vector3:
	var half_x := cols * TILE * 0.5
	var half_z := rows * TILE * 0.5
	return Vector3(x * TILE - half_x + TILE * 0.5, 0.0, z * TILE - half_z + TILE * 0.5)

func is_floor(x: int, z: int) -> bool:
	if x < 0 or z < 0 or x >= cols or z >= rows:
		return false
	return _grid[z][x] == FLOOR

func get_rooms() -> Array[Rect2i]:
	return _rooms

## A random floor tile inside the given room, used for spawns and loot.
func random_point_in_room(room: Rect2i) -> Vector2i:
	for _i in range(20):
		var x := _rng.randi_range(room.position.x, room.position.x + room.size.x - 1)
		var z := _rng.randi_range(room.position.y, room.position.y + room.size.y - 1)
		if is_floor(x, z):
			return Vector2i(x, z)
	return room.get_center()

## Where the player appears when entering the dungeon.
func get_player_spawn() -> Vector3:
	return _player_spawn

## Computes the player spawn and the stairs-up position (right next to the
## entry point, a couple of tiles away toward the far corner of the start
## room) so the player can immediately return to the surface.
func _compute_spawn_and_stairs() -> void:
	_player_spawn = Vector3.ZERO
	_stairs_up_pos = Vector3.ZERO
	if _rooms.is_empty():
		return
	var room: Rect2i = _rooms[0]
	var spawn_point := random_point_in_room(room)
	_player_spawn = get_grid_pos(spawn_point.x, spawn_point.y)

	var corner := _farthest_corner(room, spawn_point)
	var dir := Vector2(corner.x - spawn_point.x, corner.y - spawn_point.y)
	if dir.length() < 0.001:
		dir = Vector2(1.0, 1.0)
	dir = dir.normalized()
	var offset := Vector2(round(dir.x * 2.5), round(dir.y * 2.5))
	if offset.length() < 0.5:
		offset = Vector2(dir.x, dir.y)
	var stairs_point := Vector2i(
		int(clamp(spawn_point.x + offset.x, room.position.x, room.position.x + room.size.x - 1)),
		int(clamp(spawn_point.y + offset.y, room.position.y, room.position.y + room.size.y - 1))
	)
	_stairs_up_pos = get_grid_pos(stairs_point.x, stairs_point.y)

func _farthest_corner(room: Rect2i, from: Vector2i) -> Vector2i:
	var corners: Array[Vector2i] = [
		Vector2i(room.position.x, room.position.y),
		Vector2i(room.position.x + room.size.x - 1, room.position.y),
		Vector2i(room.position.x, room.position.y + room.size.y - 1),
		Vector2i(room.position.x + room.size.x - 1, room.position.y + room.size.y - 1),
	]
	var best := corners[0]
	var best_d := -1.0
	for c in corners:
		var d := Vector2(c.x - from.x, c.y - from.y).length()
		if d > best_d:
			best_d = d
			best = c
	return best

## Enemies are spread over the rooms furthest from the player's start.
func get_enemy_spawns(count: int) -> Array[Vector3]:
	var spawns: Array[Vector3] = []
	if _rooms.is_empty():
		return spawns
	var start_room: Rect2i = _rooms[0]
	var start_pos := start_room.get_center()
	var ordered := _rooms.duplicate()
	ordered.sort_custom(func(a: Rect2i, b: Rect2i) -> bool:
		return a.get_center().distance_squared_to(start_pos) > b.get_center().distance_squared_to(start_pos))
	for i in range(min(count, ordered.size())):
		var point := random_point_in_room(ordered[i])
		spawns.append(get_grid_pos(point.x, point.y))
	return spawns

## Loot is scattered on floor tiles that are not part of a room centre, so
## it does not spawn right on top of an enemy.
func get_loot_spawns(count: int) -> Array[Vector3]:
	var spawns: Array[Vector3] = []
	if _rooms.is_empty():
		return spawns
	for _i in range(count * 30):
		if spawns.size() >= count:
			break
		var room: Rect2i = _rooms[_rng.randi_range(0, _rooms.size() - 1)]
		var point := random_point_in_room(room)
		if _reserved.has(point):
			continue
		_reserved[point] = true
		spawns.append(get_grid_pos(point.x, point.y))
	return spawns

## Returns true when a world-space point lands on a walkable floor tile of
## the grid (i.e. inside the dungeon and not on wall/void). Used to reject
## clicks that fall outside the actual dungeon footprint.
func is_floor_point(world_pos: Vector3) -> bool:
	var half_x := cols * TILE * 0.5
	var half_z := rows * TILE * 0.5
	var x := floori((world_pos.x + half_x) / TILE)
	var z := floori((world_pos.z + half_z) / TILE)
	return is_floor(x, z)

## Trees and animals are scattered through the rooms away from the player's
## start room, so the spawn area stays clear. Returns one dictionary per prop
## with its position, random yaw and uniform scale. Tiles claimed by earlier
## calls (trees, then animals) are reserved so props never overlap.
func get_scatter_spawns(count: int) -> Array[Dictionary]:
	var spawns: Array[Dictionary] = []
	if _rooms.size() <= 1:
		return spawns
	for _i in range(count * 30):
		if spawns.size() >= count:
			break
		var room: Rect2i = _rooms[_rng.randi_range(1, _rooms.size() - 1)]
		var point := random_point_in_room(room)
		if _reserved.has(point):
			continue
		_reserved[point] = true
		spawns.append({
			"position": get_grid_pos(point.x, point.y),
			"rotation_y": _rng.randf() * TAU,
			"scale": _rng.randf_range(0.8, 1.3),
		})
	return spawns

## Stairs-up position: right next to the player's entry point.
func get_stairs_up_pos() -> Vector3:
	return _stairs_up_pos

## Stairs-down position: far corner of the room furthest from the start.
func get_stairs_down_pos() -> Vector3:
	if _rooms.is_empty():
		return Vector3.ZERO
	var start_room: Rect2i = _rooms[0]
	var start_pos := start_room.get_center()
	var farthest: Rect2i = start_room
	var best := -1.0
	for room in _rooms:
		var d := room.get_center().distance_squared_to(start_pos)
		if d > best:
			best = d
			farthest = room
	var corner := Vector2i(farthest.position.x, farthest.position.y)
	return get_grid_pos(corner.x, corner.y)

## A random floor point in any room (including the player's start room), used
## by animals as wander targets. Returns null when no rooms exist.
func random_floor_point() -> Variant:
	if _rooms.is_empty():
		return null
	var room: Rect2i = _rooms[_rng.randi_range(0, _rooms.size() - 1)]
	var point := random_point_in_room(room)
	if not is_floor(point.x, point.y):
		return null
	return get_grid_pos(point.x, point.y)

## Clears all geometry built by _build(), making it safe to call _build() again.
func _clear_geometry() -> void:
	var to_remove: Array[Node3D] = []
	for child in get_children():
		if child is StaticBody3D or child is MeshInstance3D:
			to_remove.append(child)
	for node in to_remove:
		remove_child(node)
		node.queue_free()
