extends Camera3D

const OFFSET := Vector3(14.0, 18.0, 14.0)
const ZOOM := 22.0

var _player: Node3D = null

func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	size = ZOOM
	current = true

func set_zoom(value: float) -> void:
	size = value

func set_target(player: Node3D) -> void:
	_player = player

func _process(_delta: float) -> void:
	if _player:
		global_position = _player.global_position + OFFSET
		look_at(_player.global_position, Vector3.UP)
