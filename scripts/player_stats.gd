class_name PlayerStats
extends Humanoid

## The player character: movement, combat, and the backpack.
##
## Weapons and armour are tracked as lists plus a best-item lookup, which is
## enough for the prototype and keeps the UI trivial.

signal died
signal inventory_changed
signal gold_changed(amount: int)
signal stats_changed
signal exp_changed(amount: int)

const ATTACK_RANGE := 2.0
const DAMAGE := 25
const ATTACK_COOLDOWN := 0.6
const MAX_POTIONS := 5

# Fallback mapping for the fixed isometric camera (offset (14, 18, 14)),
# used when no camera is available. The real mapping is derived from the
# active camera at runtime, so it cannot drift out of sync with it.
const SCREEN_RIGHT := Vector3(0.7071, 0.0, -0.7071)
const SCREEN_UP := Vector3(-0.7071, 0.0, -0.7071)

@export var attack_range := ATTACK_RANGE
@export var attack_cooldown := ATTACK_COOLDOWN

var gold := 0
var potions := 0
var weapon_ids: Array[String] = []
var armor_ids: Array[String] = []

var _weapon_bonus := 0
var _armor_bonus := 0
var _cooldown_left := 0.0
var _dead := false

func _ready() -> void:
	super()
	add_to_group("player")
	health = max_health
	health = 100
	max_health = 100
	_recompute_stats()

func _physics_process(delta: float) -> void:
	_cooldown_left = max(0.0, _cooldown_left - delta)
	apply_gravity(delta)

	var input_dir := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	# Numpad corners act as diagonals (7 up-left, 9 up-right, 1 down-left,
	# 3 down-right). Detected by physical keycode so they work with NumLock on
	# or off; the logical numpad keycodes change with NumLock state.
	if Input.is_physical_key_pressed(KEY_KP_7): input_dir += Vector2(-1, -1)
	if Input.is_physical_key_pressed(KEY_KP_9): input_dir += Vector2(1, -1)
	if Input.is_physical_key_pressed(KEY_KP_1): input_dir += Vector2(-1, 1)
	if Input.is_physical_key_pressed(KEY_KP_3): input_dir += Vector2(1, 1)

	var screen_right := SCREEN_RIGHT
	var screen_up := SCREEN_UP
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var right := cam.global_transform.basis.x
		right.y = 0.0
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		if right.length() > 0.001 and fwd.length() > 0.001:
			screen_right = right.normalized()
			screen_up = fwd.normalized()

	var direction := Vector3.ZERO
	if input_dir.length() > 0.01:
		direction = (screen_right * input_dir.x + screen_up * -input_dir.y).normalized()

	var travelled := move_along(direction, delta)
	if direction.length() > 0.01:
		face_direction(direction)

	update_move_anim(clamp(travelled / max(delta, 0.0001) / max(speed, 0.001), 0.0, 1.0))

	if Input.is_action_just_pressed("attack") and _cooldown_left <= 0.0:
		_attack()

	if Input.is_action_just_pressed("use_potion"):
		drink_potion()

func _attack() -> void:
	_cooldown_left = attack_cooldown
	play_attack()
	# The damage lands partway through the swing, when the fist connects.
	var delay := 0.18
	var timer := get_tree().create_timer(delay)
	timer.timeout.connect(func():
		if is_instance_valid(self) and not _dead:
			_apply_damage()
	)

## Public wrapper used by the HUD: triggers the attack if the cooldown allows.
func attack_now() -> void:
	if _dead:
		return
	if _cooldown_left <= 0.0:
		_attack()

func _apply_damage() -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is Node3D and enemy.global_position.distance_to(global_position) <= attack_range:
			if enemy.has_method("take_damage"):
				var was_alive: bool = enemy.health > 0
				enemy.take_damage(current_damage())
				if was_alive and enemy.health <= 0:
					Progress.add_exp(10)
					exp_changed.emit(Progress.exp)
	# Animals are non-hostile but react when hit: they startle and flee.
	for animal in get_tree().get_nodes_in_group("animal"):
		if animal is Node3D and animal.global_position.distance_to(global_position) <= attack_range:
			if animal.has_method("take_damage"):
				animal.take_damage(current_damage())

func take_damage(amount: int) -> void:
	if _dead:
		return
	health -= amount
	if health <= 0:
		health = 0
		_dead = true
		died.emit()

## Adds an item to the backpack. Returns false when the item was rejected.
func pick_up(item: Item) -> bool:
	if item == null:
		return false
	match item.kind:
		Item.Kind.HEALTH:
			if potions >= MAX_POTIONS:
				return false
			potions += 1
		Item.Kind.GOLD:
			gold += item.value
			gold_changed.emit(gold)
		Item.Kind.WEAPON:
			weapon_ids.append(item.id)
		Item.Kind.ARMOR:
			armor_ids.append(item.id)
	_recompute_stats()
	inventory_changed.emit()
	return true

## Uses one healing potion. Returns false when none are left.
func drink_potion() -> bool:
	if potions <= 0 or health >= max_health:
		return false
	potions -= 1
	health = mini(health + 30, max_health)
	inventory_changed.emit()
	return true

## Damage bonus from the best weapon in the backpack.
func weapon_damage() -> int:
	return _weapon_bonus

## Damage reduction from the best armour in the backpack.
func armor_reduction() -> int:
	return _armor_bonus

func _recompute_stats() -> void:
	_weapon_bonus = 0
	for id in weapon_ids:
		var item := Item.by_id(id)
		if item != null:
			_weapon_bonus = maxi(_weapon_bonus, item.value)
	_armor_bonus = 0
	for id in armor_ids:
		var item := Item.by_id(id)
		if item != null:
			_armor_bonus = maxi(_armor_bonus, item.value)
	stats_changed.emit()

## Applies the player's attack damage including the weapon bonus.
func current_damage() -> int:
	return damage + _weapon_bonus

## Applies incoming damage after the armour reduction.
func apply_incoming_damage(amount: int) -> int:
	var reduced := maxi(1, amount - _armor_bonus)
	take_damage(reduced)
	return reduced

func inventory_summary() -> String:
	var lines: Array[String] = []
	lines.append("Gold: %d" % gold)
	lines.append("Potions: %d/%d" % [potions, MAX_POTIONS])
	var weapon := "None"
	if not weapon_ids.is_empty():
		var weapon_item := Item.by_id(weapon_ids[weapon_ids.size() - 1])
		if weapon_item != null:
			weapon = weapon_item.display_name
	lines.append("Weapon: %s (+%d dmg)" % [weapon, _weapon_bonus])
	var armor := "None"
	if not armor_ids.is_empty():
		var armor_item := Item.by_id(armor_ids[armor_ids.size() - 1])
		if armor_item != null:
			armor = armor_item.display_name
	lines.append("Armor: %s (-%d dmg taken)" % [armor, _armor_bonus])
	return "\n".join(lines)
