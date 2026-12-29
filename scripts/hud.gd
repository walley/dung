extends CanvasLayer

@onready var margin: MarginContainer = $Margin
@onready var health_bar: ProgressBar = $Margin/VBox/HealthBar
@onready var health_label: Label = $Margin/VBox/HealthLabel
@onready var enemies_label: Label = $Margin/VBox/EnemiesLabel
@onready var level_label: Label = $Margin/VBox/LevelLabel
@onready var inventory_label: Label = $Margin/VBox/InventoryLabel
@onready var message_label: Label = $Margin/VBox/MessageLabel
@onready var toast_label: Label = $Margin/VBox/ToastLabel

var _toast_time := 0.0

func _ready() -> void:
	# A Control parented to a CanvasLayer does not auto-resolve to the
	# viewport, so stretch it explicitly to cover the whole screen.
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			toast_label.visible = false

func set_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "HP  %d / %d" % [current, maximum]

func set_enemies_remaining(count: int) -> void:
	enemies_label.text = "Enemies left: %d" % count

func set_enemies_visible(visible: bool) -> void:
	enemies_label.visible = visible

func set_level(level: int) -> void:
	level_label.text = "Level %d" % level

## Sets the world indicator ("Open World", "Dungeon — Level N").
func set_world(text: String) -> void:
	level_label.text = text

func set_inventory(summary: String) -> void:
	inventory_label.text = summary

## Shows a short lived message, e.g. "Picked up Iron Blade".
func show_toast(text: String, duration := 2.5) -> void:
	toast_label.text = text
	toast_label.visible = true
	_toast_time = duration

func show_message(text: String) -> void:
	message_label.text = text
	message_label.visible = true

func hide_message() -> void:
	message_label.visible = false
