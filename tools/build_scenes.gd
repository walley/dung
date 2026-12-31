extends SceneTree

const SoldierScene := preload("res://models/Soldier.glb")
const XbotScene := preload("res://models/Xbot.glb")

func _initialize() -> void:
	_build_dungeon()
	_build_player()
	_build_enemy()
	_build_animal()
	_build_pickup()
	_build_hud()
	_build_open_world()
	_build_stairs()
	_build_main()
	quit()

func _save(packed: PackedScene, path: String) -> void:
	var err := ResourceSaver.save(packed, path)
	if err != OK:
		push_error("Failed to save %s: %s" % [path, err])
	else:
		print("Saved ", path)

func _build_dungeon() -> void:
	var root := StaticBody3D.new()
	root.name = "Dungeon"
	root.set_script(load("res://scripts/dungeon.gd"))
	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/dungeon.tscn")

## Builds a character whose visual body is an animated glTF humanoid.
## The model is parented to a "Model" pivot so we can scale/rotate it without
## touching the animation rig.
func _make_humanoid(
		root_name: String,
		script_path: String,
		model_scene: PackedScene,
		model_scale: float,
		model_yaw: float,
		anim_idle: String,
		anim_walk: String,
		anim_run: String
) -> CharacterBody3D:
	var root := CharacterBody3D.new()
	root.name = root_name
	root.set_script(load(script_path))

	# Create a pivot to hold the model so the AnimationPlayer
	# doesn't overwrite the facing correction we apply in _prepare_model.
	var pivot := Node3D.new()
	pivot.name = "ModelPivot"
	pivot.rotation.y = model_yaw
	root.add_child(pivot)
	pivot.owner = root

	var model := model_scene.instantiate()
	model.name = "Model"
	model.scale = Vector3.ONE * model_scale
	pivot.add_child(model)
	model.owner = root

	# The rig repair and the punch animation are applied at runtime by
	# Humanoid._prepare_model(): the model is stored in the scene as an
	# instance of the imported .glb, and changes to an instance's internals
	# are not serialised into the .tscn file.

	var shape := CollisionShape3D.new()
	shape.name = "BodyShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0, 0.85, 0)
	root.add_child(shape)
	shape.owner = root

	# Expose the animation names on the script instance.
	root.set("anim_idle", anim_idle)
	root.set("anim_walk", anim_walk)
	root.set("anim_run", anim_run)
	return root

func _build_player() -> void:
	var root := _make_humanoid(
		"Player",
		"res://scripts/player_stats.gd",
		SoldierScene,
		0.9,
		0.0,
		"Idle",
		"Walk",
		"Run"
	)
	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/player.tscn")

func _build_enemy() -> void:
	var root := _make_humanoid(
		"Enemy",
		"res://scripts/enemy.gd",
		XbotScene,
		# The Xbot is a bulky robot. Scaled down it reads as a smaller,
		# tougher foe next to the slim soldier rather than a giant.
		0.72,
		0.0,
		"idle",
		"walk",
		"run"
	)
	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/enemy.tscn")

## Builds the non-hostile animal scene. The visual model is NOT baked in —
## main.gd instantiates a random species GLB as the "Model" child at runtime,
## so one scene serves all six animals. Only the collision shape lives here;
## its size is adjusted per species by main.gd.
func _build_animal() -> void:
	var root := CharacterBody3D.new()
	root.name = "Animal"
	root.set_script(load("res://scripts/animal.gd"))

	var shape := CollisionShape3D.new()
	shape.name = "BodyShape"
	var box := BoxShape3D.new()
	box.size = Vector3(0.25, 0.5, 0.6)
	shape.shape = box
	shape.position = Vector3(0, 0.25, 0)
	root.add_child(shape)
	shape.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/animal.tscn")

func _build_pickup() -> void:
	var root := Area3D.new()
	root.name = "Pickup"
	root.set_script(load("res://scripts/pickup.gd"))

	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.35, 0.35)
	mesh.mesh = box
	mesh.position = Vector3(0, 0.5, 0)
	root.add_child(mesh)
	mesh.owner = root

	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.7
	shape.shape = sphere
	shape.position = Vector3(0, 0.5, 0)
	root.add_child(shape)
	shape.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/pickup.tscn")

func _build_hud() -> void:
	var root := CanvasLayer.new()
	root.name = "Hud"
	root.set_script(load("res://scripts/hud.gd"))

	var world_label := Label.new()
	world_label.name = "WorldLabel"
	world_label.anchor_left = 0.0
	world_label.anchor_top = 0.0
	world_label.anchor_right = 0.0
	world_label.anchor_bottom = 0.0
	world_label.offset_left = 12
	world_label.offset_top = 10
	world_label.offset_right = 0
	world_label.offset_bottom = 0
	world_label.add_theme_font_size_override("font_size", 14)
	world_label.text = "Open World"
	root.add_child(world_label)
	world_label.owner = root

	var top_right := VBoxContainer.new()
	top_right.name = "TopRightPanel"
	top_right.anchor_left = 1.0
	top_right.anchor_top = 0.0
	top_right.anchor_right = 1.0
	top_right.anchor_bottom = 0.0
	top_right.offset_left = -248
	top_right.offset_top = 10
	top_right.offset_right = -12
	top_right.offset_bottom = 0
	top_right.add_theme_constant_override("separation", 4)
	root.add_child(top_right)
	top_right.owner = root

	var health_label := Label.new()
	health_label.name = "HealthLabel"
	health_label.text = "HP  100 / 100"
	health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	health_label.add_theme_font_size_override("font_size", 14)
	top_right.add_child(health_label)
	health_label.owner = root

	var health_bar := ProgressBar.new()
	health_bar.name = "HealthBar"
	health_bar.max_value = 100
	health_bar.value = 100
	health_bar.custom_minimum_size = Vector2(220, 14)
	top_right.add_child(health_bar)
	health_bar.owner = root

	var exp_label := Label.new()
	exp_label.name = "ExpLabel"
	exp_label.text = "EXP 0"
	exp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	exp_label.add_theme_font_size_override("font_size", 13)
	top_right.add_child(exp_label)
	exp_label.owner = root

	var enemies_label := Label.new()
	enemies_label.name = "EnemiesLabel"
	enemies_label.text = "Enemies left: 0"
	enemies_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	enemies_label.add_theme_font_size_override("font_size", 13)
	top_right.add_child(enemies_label)
	enemies_label.owner = root

	var toast_label := Label.new()
	toast_label.name = "ToastLabel"
	toast_label.text = ""
	toast_label.visible = false
	toast_label.anchor_left = 0.5
	toast_label.anchor_top = 1.0
	toast_label.anchor_right = 0.5
	toast_label.anchor_bottom = 1.0
	toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_label.offset_left = -220
	toast_label.offset_top = -106
	toast_label.offset_right = 220
	toast_label.offset_bottom = -84
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.add_theme_font_size_override("font_size", 20)
	root.add_child(toast_label)
	toast_label.owner = root

	var message_label := Label.new()
	message_label.name = "MessageLabel"
	message_label.text = ""
	message_label.visible = false
	message_label.anchor_left = 0.0
	message_label.anchor_top = 0.0
	message_label.anchor_right = 1.0
	message_label.anchor_bottom = 1.0
	message_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	message_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message_label.add_theme_font_size_override("font_size", 48)
	root.add_child(message_label)
	message_label.owner = root

	var tooltip_label := Label.new()
	tooltip_label.name = "TooltipLabel"
	tooltip_label.text = ""
	tooltip_label.anchor_left = 0.5
	tooltip_label.anchor_top = 1.0
	tooltip_label.anchor_right = 0.5
	tooltip_label.anchor_bottom = 1.0
	tooltip_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tooltip_label.offset_left = -220
	tooltip_label.offset_top = -82
	tooltip_label.offset_right = 220
	tooltip_label.offset_bottom = -62
	tooltip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tooltip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tooltip_label.add_theme_font_size_override("font_size", 12)
	root.add_child(tooltip_label)
	tooltip_label.owner = root

	var quick_bar := HBoxContainer.new()
	quick_bar.name = "QuickBar"
	quick_bar.anchor_left = 0.5
	quick_bar.anchor_top = 1.0
	quick_bar.anchor_right = 0.5
	quick_bar.anchor_bottom = 1.0
	quick_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	quick_bar.offset_left = -280
	quick_bar.offset_top = -66
	quick_bar.offset_right = 280
	quick_bar.offset_bottom = -12
	quick_bar.add_theme_constant_override("separation", 8)
	root.add_child(quick_bar)
	quick_bar.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/hud.tscn")

func _build_main() -> void:
	var root := Node3D.new()
	root.name = "Main"
	root.set_script(load("res://scripts/main.gd"))

	var light := DirectionalLight3D.new()
	light.name = "Sun"
	light.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-35), 0)
	light.light_energy = 1.1
	root.add_child(light)
	light.owner = root

	var env := WorldEnvironment.new()
	env.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.05, 0.05, 0.07)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.7, 0.72)
	environment.ambient_light_energy = 0.6
	env.environment = environment
	root.add_child(env)
	env.owner = root

	# The current world (open world or dungeon) is built here at runtime by
	# main.gd; the scene only holds the persistent nodes.
	var holder := Node3D.new()
	holder.name = "WorldHolder"
	root.add_child(holder)
	holder.owner = root

	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.set_script(load("res://scripts/iso_camera.gd"))
	root.add_child(camera)
	camera.owner = root

	var hud_scene: PackedScene = load("res://scenes/hud.tscn")
	var hud := hud_scene.instantiate()
	hud.name = "Hud"
	root.add_child(hud)
	hud.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/main.tscn")

func _build_open_world() -> void:
	var root := Node3D.new()
	root.name = "OpenWorld"
	root.set_script(load("res://scripts/open_world.gd"))
	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/open_world.tscn")

func _build_stairs() -> void:
	var root := Node3D.new()
	root.name = "Stairs"
	root.set_script(load("res://scripts/stairs.gd"))
	var packed := PackedScene.new()
	packed.pack(root)
	_save(packed, "res://scenes/stairs.tscn")
