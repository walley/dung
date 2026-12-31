class_name AnimalFactory
extends RefCounted

const ANIMAL_SCENE := preload("res://scenes/animal.tscn")

## Shared table of the six Kobo Low Poly Japanese Animals, with their
## collision box (w x h x l) from the pack's README and dung-appropriate
## walk/run speeds. Collision sizes are multiplied by the spawn scale.
static func species() -> Array:
	return [
		{"glb": preload("res://models/kobo_sika_deer.glb"), "name": "Sika deer", "size": Vector3(0.30, 1.00, 0.90), "walk": 2.6, "run": 5.0},
		{"glb": preload("res://models/kobo_inoshishi_boar.glb"), "name": "Wild boar", "size": Vector3(0.38, 0.58, 0.95), "walk": 1.8, "run": 3.4},
		{"glb": preload("res://models/kobo_shiba_inu.glb"), "name": "Shiba inu", "size": Vector3(0.25, 0.48, 0.60), "walk": 2.2, "run": 4.2},
		{"glb": preload("res://models/kobo_kitsune_fox.glb"), "name": "Red fox", "size": Vector3(0.22, 0.45, 0.70), "walk": 2.4, "run": 4.6},
		{"glb": preload("res://models/kobo_tanuki.glb"), "name": "Tanuki", "size": Vector3(0.25, 0.38, 0.60), "walk": 1.7, "run": 3.0},
		{"glb": preload("res://models/kobo_mike_neko.glb"), "name": "Mike-neko cat", "size": Vector3(0.15, 0.28, 0.40), "walk": 1.9, "run": 3.8},
	]

## Instantiates a random-species animal at the given position and adds it to
## the parent. Returns the animal node.
static func spawn(parent: Node3D, position: Vector3, rotation_y: float, scale: float) -> CharacterBody3D:
	var list := species()
	var species = list[randi() % list.size()]
	var animal: CharacterBody3D = ANIMAL_SCENE.instantiate()
	animal.position = position
	animal.rotation.y = rotation_y
	animal.display_name = species["name"]
	animal.walk_speed = species["walk"]
	animal.run_speed = species["run"]
	var shape: CollisionShape3D = animal.get_node("BodyShape")
	var box := BoxShape3D.new()
	box.size = Vector3(species["size"].x * scale, species["size"].y * scale, species["size"].z * scale)
	shape.shape = box
	shape.position = Vector3(0, box.size.y * 0.5, 0)
	var model: Node3D = species["glb"].instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * scale
	animal.add_child(model)
	parent.add_child(animal)
	return animal

