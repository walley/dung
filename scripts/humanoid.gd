class_name Humanoid
extends CharacterBody3D

## Shared behaviour for any humanoid character driven by the animation state
## machine: movement, gravity, ground detection and animation blending.
##
## Subclasses provide the visual model and the animation names to use.

const SPEED := 5.0
const ACCELERATION := 12.0
const GRAVITY := 20.0

@export var speed := SPEED
@export var health := 100
@export var max_health := 100
## Base attack damage. Subclasses may add bonuses on top of this.
@export var damage := 25

## Name of the child node holding the visual model.
@export var model_node_name := "Model"

var _gravity := GRAVITY
var _anim_player: AnimationPlayer = null
var _anim_state: StringName = &""

## Animation names, overridable per character.
@export var anim_idle := "Idle"
@export var anim_walk := "Walk"
@export var anim_run := "Run"
@export var anim_attack := "Attack"

## True while an attack animation is playing; movement is suppressed.
var _attacking := false
var _attack_timer := 0.0

func _ready() -> void:
	_prepare_model()
	_anim_player = _find_animation_player(self)

## Repairs the model's rig if its skeleton and mesh disagree on scale, and
## installs the procedurally generated punch animation.
##
## This happens at runtime rather than at scene-build time because the model is
## stored in the scene as an instance of the imported .glb: changes made to the
## instance's internals are not serialised into the .tscn file.
func _prepare_model() -> void:
	var model := get_node_or_null("ModelPivot/Model")
	if model == null:
		return
	HumanoidModel.fix(model)
	HumanoidAttack.install(model)
	_align_facing(model)

## Rotates the model so that it visually faces the same way as the body.
##
## The models disagree about which local axis they face along (the Soldier
## points down -Z, the Xbot down +Z). The correction is measured from the
## rig itself, so it works for any model without a hand tuned yaw.
##
## The body handles world-facing via look_at; the model's local rotation
## compensates for the mesh's orientation relative to the skeleton.
func _align_facing(model: Node3D) -> void:
	var pivot = get_node_or_null("ModelPivot")
	if pivot == null:
		return
	var correction := HumanoidModel.facing_correction(model)
	if is_zero_approx(correction):
		return
	# Apply the correction to the model's local rotation, not the pivot.
	# The pivot is kept at identity (or its initial orientation) so the
	# AnimationPlayer can animate the model locally.
	model.rotation.y += correction

func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null

func _play_anim(anim_name: String) -> void:
	if _anim_player == null or anim_name == "":
		return
	if _anim_state == anim_name:
		return
	if _anim_player.has_animation(anim_name):
		_anim_player.play(anim_name)
		_anim_state = anim_name

func apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

## Moves the body towards `direction` (world space, y ignored) and returns the
## distance actually travelled this frame.
func move_along(direction: Vector3, delta: float) -> float:
	var wish := Vector3(direction.x, 0.0, direction.z)
	if wish.length() > 0.001:
		wish = wish.normalized()
	var target := wish * speed
	velocity.x = move_toward(velocity.x, target.x, ACCELERATION * delta * speed)
	velocity.z = move_toward(velocity.z, target.z, ACCELERATION * delta * speed)
	var before := global_position
	move_and_slide()
	return global_position.distance_to(before)

func face_direction(direction: Vector3) -> void:
	var d := Vector3(direction.x, 0.0, direction.z)
	if d.length() < 0.001:
		return
	# Rotate the body to face the movement direction.
	# The model is a child of the body; its local rotation is set by the
	# AnimationPlayer (which animates it to face +Z locally).
	# For the Soldier (three.js export), the mesh faces -Z locally, so we
	# need an extra 180° rotation on the model to compensate.
	var model := get_node_or_null("ModelPivot/Model")
	if model != null:
		var is_soldier := (model.name == "Model" and name == "Player")
		var extra_rot := PI if is_soldier else 0.0
		model.rotation.y = extra_rot
	# Now rotate the body to face the movement direction.
	look_at(global_position + d, Vector3.UP)

## Picks the animation matching the current movement speed.
func update_move_anim(speed_ratio: float) -> void:
	if _attacking:
		return
	if speed_ratio > 0.55:
		_play_anim(anim_run)
	elif speed_ratio > 0.05:
		_play_anim(anim_walk)
	else:
		_play_anim(anim_idle)

## Starts the attack animation. Returns false when it could not be started.
func play_attack() -> bool:
	if _anim_player == null:
		return false
	if not _anim_player.has_animation(anim_attack):
		return false
	_anim_player.play(anim_attack)
	_anim_state = anim_attack
	_attacking = true
	var length := _anim_player.get_animation(anim_attack).length
	_attack_timer = length
	return true

func _process(delta: float) -> void:
	if _attacking:
		_attack_timer -= delta
		if _attack_timer <= 0.0:
			_attacking = false

func is_attacking() -> bool:
	return _attacking
