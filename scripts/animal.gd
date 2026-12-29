class_name Animal
extends CharacterBody3D

## Non-hostile roaming animal (Kobo Low Poly Japanese Animals pack).
##
## The animal wanders the dungeon on its own: it picks a random floor point in
## one of the rooms, walks there, pauses to idle, and repeats. It is NOT
## hostile — it never chases or attacks the player. When it takes damage it
## reacts once (Hit animation) and then flees away from the player for a few
## seconds before calming down again. If its health reaches zero it plays the
## Death clip, holds the pose briefly, and is removed.

const GRAVITY := 20.0
const ACCELERATION := 10.0
const REACH_DISTANCE := 0.5
## Seconds of near-zero progress against a wall before the heading is changed.
const STUCK_TIMEOUT := 0.2

@export var display_name := "Animal"
@export var walk_speed := 2.0
@export var run_speed := 4.5
@export var health := 30
@export var max_health := 30

var _anim: AnimationPlayer = null
var _state := "roam"            # "roam", "hit", "flee", "dead"
var _target := Vector3.ZERO
var _has_target := false
var _pause_left := 0.0
var _flee_timer := 0.0
var _death_timer := -1.0
var _dead := false
var _rng := RandomNumberGenerator.new()
## Wall-stuck handling: after this many seconds of near-zero progress, the
## heading is overridden for a short time so the animal turns away instead of
## pushing into the same wall forever.
var _stuck_timer := 0.0
var _heading_override := Vector3.ZERO
var _heading_override_left := 0.0

func _ready() -> void:
	add_to_group("animal")
	_anim = _find_animation_player(self)
	if _anim == null:
		push_warning("Animal '%s' has no AnimationPlayer" % display_name)
		return
	for n in ["Idle", "Walk", "Run"]:
		if _anim.has_animation(n):
			var anim := _anim.get_animation(n)
			if anim != null and anim.loop_mode != Animation.LOOP_LINEAR:
				anim.loop_mode = Animation.LOOP_LINEAR
	_rng.seed = int(Time.get_unix_time_from_system() * 1000.0) + hash(display_name) % 100000
	if _anim.has_animation("Idle"):
		_anim.play("Idle")
	_pause_left = randf_range(0.5, 2.0)

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null

func _physics_process(delta: float) -> void:
	if _dead:
		# Hold the death pose; gravity settles the body and nothing else moves.
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		if _death_timer > 0.0:
			_death_timer -= delta
			if _death_timer <= 0.0:
				queue_free()
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0

	var direction := Vector3.ZERO
	var speed := walk_speed
	if _state == "flee":
		_flee_timer -= delta
		direction = _flee_direction()
		speed = run_speed
		if _flee_timer <= 0.0:
			_state = "roam"
			_has_target = false
			_pause_left = randf_range(1.0, 2.5)
	elif _state == "hit":
		# Stand still while the Hit clip plays; no movement.
		direction = Vector3.ZERO
	else:
		if _pause_left > 0.0:
			_pause_left -= delta
			direction = Vector3.ZERO
		else:
			if not _has_target or global_position.distance_to(_target) < REACH_DISTANCE:
				_pick_new_target()
			if _has_target:
				direction = Vector3(_target.x - global_position.x, 0.0, _target.z - global_position.z)
				if direction.length() > 0.001:
					direction = direction.normalized()

	# Wall-stuck override: keep walking the new heading for a short while, then
	# fall back to normal roaming (which re-picks a fresh target).
	if _heading_override_left > 0.0 and _state != "hit":
		_heading_override_left -= delta
		direction = _heading_override
		if _state == "flee":
			speed = run_speed
		elif _state != "hit":
			speed = walk_speed
		if _heading_override_left <= 0.0:
			_heading_override = Vector3.ZERO
			_has_target = false

	var wish := Vector3(direction.x, 0.0, direction.z) * speed
	velocity.x = move_toward(velocity.x, wish.x, ACCELERATION * delta * speed)
	velocity.z = move_toward(velocity.z, wish.z, ACCELERATION * delta * speed)
	var before := global_position
	move_and_slide()
	var travelled := Vector3(global_position.x - before.x, 0.0, global_position.z - before.z).length()

	if direction.length() > 0.001:
		var target_yaw := atan2(direction.x, direction.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 6.0 * delta)

	# If the animal pushed forward but barely travelled, it is stuck against a
	# wall — after a short grace period, change its heading.
	if direction.length() > 0.001 and travelled < speed * delta * 0.35:
		_stuck_timer += delta
		if _stuck_timer >= STUCK_TIMEOUT:
			_stuck_timer = 0.0
			_pick_new_heading()
	else:
		_stuck_timer = 0.0

	if _state == "hit" or _state == "dead":
		# Leave the Hit/Death clip alone; it plays once and holds its pose.
		pass
	elif _state == "flee":
		if _anim != null and _anim.current_animation != "Run":
			_anim.play("Run", 0.15)
	elif direction.length() > 0.001:
		if _anim != null and _anim.current_animation != "Walk":
			_anim.play("Walk", 0.2)
	else:
		if _anim != null and _anim.current_animation != "Idle":
			_anim.play("Idle", 0.25)

## Picks a random floor point in one of the dungeon's rooms (any room, including
## the player's start room — animals are harmless and wander freely).
func _pick_new_target() -> void:
	_has_target = false
	# The wander target comes from whatever world we are in (dungeon or open
	# world); both register in the "wander" group and expose random_floor_point().
	var dungeon := get_tree().get_first_node_in_group("wander")
	if dungeon == null or not dungeon.has_method("random_floor_point"):
		return
	var point = dungeon.random_floor_point()
	if point is Vector3:
		_target = point
		_has_target = true
	else:
		# No usable target (e.g. dungeon not ready); pause briefly instead.
		_pause_left = randf_range(0.5, 1.5)

## Picks a new heading after pushing into a wall: turns 0.6-1.4 radians away
## from the current heading and walks it for a short time.
func _pick_new_heading() -> void:
	var base := 0.0
	if velocity.length() > 0.01:
		base = atan2(velocity.x, velocity.z)
	var turn := _rng.randf_range(PI * 0.6, PI * 1.4) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var angle := base + turn
	_heading_override = Vector3(sin(angle), 0.0, cos(angle))
	_heading_override_left = randf_range(0.7, 1.3)

## Direction away from the player, or a random heading when there is no player.
func _flee_direction() -> Vector3:
	var players := get_tree().get_nodes_in_group("player")
	if players.size() > 0 and players[0] is Node3D:
		var to_player: Vector3 = (players[0] as Node3D).global_position - global_position
		to_player.y = 0.0
		if to_player.length() > 0.001:
			return -to_player.normalized()
	var angle := _rng.randf() * TAU
	return Vector3(sin(angle), 0.0, cos(angle))

## Called by the player's attack (and any other damage source). Startles the
## animal into a short flight; kills it when health runs out.
func take_damage(amount: int) -> void:
	if _dead:
		return
	health -= amount
	if health <= 0:
		health = 0
		_die()
		return
	_startled()

func _startled() -> void:
	if _anim != null and _anim.has_animation("Hit"):
		_state = "hit"
		_anim.play("Hit", 0.05)
		var length := _anim.get_animation("Hit").length
		get_tree().create_timer(maxf(length, 0.2)).timeout.connect(func():
			if is_instance_valid(self) and not _dead:
				_state = "flee"
				_flee_timer = randf_range(2.0, 3.5)
				_has_target = false
		)
	else:
		# No Hit clip available; start fleeing right away.
		_state = "flee"
		_flee_timer = randf_range(2.0, 3.5)
		_has_target = false

func _die() -> void:
	_dead = true
	_state = "dead"
	if _anim != null and _anim.has_animation("Death"):
		_anim.play("Death", 0.05)
		var length := _anim.get_animation("Death").length
		_death_timer = maxf(length + 0.5, 1.2)
	else:
		_death_timer = 0.8
