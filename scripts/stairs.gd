class_name Stairs
extends Node3D

## A set of stairs in the dungeon. Walking over the trigger zone emits
## `used` with the stairs' direction ("up" or "down").

signal used(direction: String)

@export var direction := "down"

func _ready() -> void:
	add_to_group("stairs_" + direction)
	_build_visual()
	_build_trigger()

## Steps descending into a dark pit, plus a soft glow marker so the stairs
## read as a landmark even from the isometric camera.
func _build_visual() -> void:
	var step_mat := StandardMaterial3D.new()
	step_mat.albedo_color = Color(0.32, 0.30, 0.28)
	var pit_mat := StandardMaterial3D.new()
	pit_mat.albedo_color = Color(0.04, 0.04, 0.05)

	var pit := MeshInstance3D.new()
	var pit_mesh := BoxMesh.new()
	pit_mesh.size = Vector3(2.6, 0.2, 3.2)
	pit.mesh = pit_mesh
	pit.material_override = pit_mat
	pit.position = Vector3(0, 0.02, 0)
	add_child(pit)

	for i in range(4):
		var step := MeshInstance3D.new()
		var step_mesh := BoxMesh.new()
		step_mesh.size = Vector3(2.4, 0.22, 0.62)
		step.mesh = step_mesh
		step.material_override = step_mat
		step.position = Vector3(0, 0.32 - i * 0.18, -1.05 + i * 0.62)
		add_child(step)

	var glow := MeshInstance3D.new()
	var glow_mesh := BoxMesh.new()
	glow_mesh.size = Vector3(2.4, 0.06, 0.3)
	glow.mesh = glow_mesh
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.9, 0.75, 0.35)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(0.9, 0.75, 0.35)
	glow_mat.emission_energy_multiplier = 1.4
	glow.material_override = glow_mat
	glow.position = Vector3(0, 0.12, 1.55)
	add_child(glow)

func _build_trigger() -> void:
	var area := Area3D.new()
	area.name = "Trigger"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 2.0, 3.0)
	shape.shape = box
	shape.position = Vector3(0, 1.0, 0)
	area.add_child(shape)
	area.body_entered.connect(_on_body_entered)
	add_child(area)

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		used.emit(direction)
