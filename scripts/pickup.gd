extends Area3D

## A pickup lying on the floor. The player walks over it to collect it.

signal collected(item: Item)

@export var item_id := "health_potion"

var item: Item = null

@onready var mesh: MeshInstance3D = $Mesh

func _ready() -> void:
	item = Item.by_id(item_id)
	if item == null:
		item = Item.random_item()
		item_id = item.id
	var mat := StandardMaterial3D.new()
	mat.albedo_color = item.color
	mat.emission_enabled = true
	mat.emission = item.color
	mat.emission_energy_multiplier = 0.5
	mesh.material_override = mat
	body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	# A slow spin and bob makes the pickups easy to spot on the floor.
	mesh.rotate_y(delta * 1.5)
	mesh.position.y = 0.5 + sin(Time.get_ticks_msec() * 0.003) * 0.1

func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	var player := body as PlayerStats
	if player == null:
		return
	if player.pick_up(item):
		collected.emit(item)
		queue_free()
