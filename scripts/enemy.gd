extends Humanoid

const ATTACK_RANGE := 1.5
const DAMAGE := 8
const ATTACK_COOLDOWN := 1.2

@export var attack_range := ATTACK_RANGE
@export var attack_cooldown := ATTACK_COOLDOWN

var _cooldown_left := 0.0
var _dead := false

func _ready() -> void:
	super()
	add_to_group("enemy")
	damage = DAMAGE
	health = max_health
	health = 50
	max_health = 50

func _physics_process(delta: float) -> void:
	_cooldown_left = max(0.0, _cooldown_left - delta)
	apply_gravity(delta)

	var player_nodes := get_tree().get_nodes_in_group("player")
	var target: Node3D = null
	if player_nodes.size() > 0:
		target = player_nodes[0] as Node3D

	if target == null:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		update_move_anim(0.0)
		return

	var to_player := target.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	if dist > 0.001:
		face_direction(to_player)

	var direction := Vector3.ZERO
	if dist > attack_range:
		direction = to_player

	var travelled := move_along(direction, delta)
	update_move_anim(clamp(travelled / max(delta, 0.0001) / max(speed, 0.001), 0.0, 1.0))

	if dist <= attack_range and _cooldown_left <= 0.0:
		_cooldown_left = attack_cooldown
		play_attack()
		var timer := get_tree().create_timer(0.18)
		timer.timeout.connect(func():
			if is_instance_valid(self) and not _dead:
				if target.has_method("apply_incoming_damage"):
					target.apply_incoming_damage(damage)
				elif target.has_method("take_damage"):
					target.take_damage(damage)
		)

func take_damage(amount: int) -> void:
	if _dead:
		return
	health -= amount
	if health <= 0:
		health = 0
		_dead = true
		queue_free()
