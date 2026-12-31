extends CanvasLayer

## HUD: a small HP banner at the top right with EXP under it, and a
## Minecraft-style quick inventory at the bottom center — a left-hand slot,
## nine quick slots and a right-hand slot, separated by gaps. The HUD is
## display-only except for the slots, which are clickable (select + use).

@onready var world_label: Label = $WorldLabel
@onready var health_label: Label = $TopRightPanel/HealthLabel
@onready var health_bar: ProgressBar = $TopRightPanel/HealthBar
@onready var exp_label: Label = $TopRightPanel/ExpLabel
@onready var enemies_label: Label = $TopRightPanel/EnemiesLabel
@onready var toast_label: Label = $ToastLabel
@onready var message_label: Label = $MessageLabel
@onready var quick_bar: HBoxContainer = $QuickBar
@onready var tooltip_label: Label = $TooltipLabel

const SLOT_COUNT := 9

var _player: PlayerStats = null
var _slots: Array = []
var _entries: Array = []
var _selected_slot := -1
var _toast_time := 0.0

func _ready() -> void:
	# The HUD is display-only. Containers default to STOP, which would
	# intercept every mouse click meant for the 3D world — force everything to
	# IGNORE except the quick bar's slots (created on refresh).
	_ignore_mouse(self)
	quick_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ignore_mouse(node: Node) -> void:
	if node is Control and node != quick_bar:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		if child == quick_bar:
			continue
		_ignore_mouse(child)

func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			toast_label.visible = false

# --- World / health / exp / enemies ─────────────────────────────────────

func set_world(text: String) -> void:
	world_label.text = text

func set_health(current: int, maximum: int) -> void:
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "HP  %d / %d" % [current, maximum]

func set_exp(amount: int) -> void:
	exp_label.text = "EXP  %d" % amount

func set_enemies_remaining(count: int) -> void:
	enemies_label.text = "Enemies left: %d" % count

func set_enemies_visible(visible: bool) -> void:
	enemies_label.visible = visible

# --- Quick inventory ────────────────────────────────────────────────────

## Rebuilds the slots from the player's current backpack.
func refresh_quick_inventory(player: PlayerStats) -> void:
	_player = player
	for child in quick_bar.get_children():
		quick_bar.remove_child(child)
		child.queue_free()
	_slots.clear()
	_entries = _quick_entries(player)

	var previous_selected := _selected_slot
	_selected_slot = -1

	# Left hand: potions (click to drink).
	var left := _make_slot()
	quick_bar.add_child(left)
	_slots.append(left)
	_set_slot(left, "Potions\n×%d" % player.potions, Color(0.85, 0.3, 0.3), false)
	quick_bar.add_child(_spacer())

	# Quick inventory: gold, best weapon, best armor, remaining carried items.
	for i in range(SLOT_COUNT):
		var slot := _make_slot()
		quick_bar.add_child(slot)
		_slots.append(slot)
		if i < _entries.size():
			_set_slot(slot, _entries[i]["text"], _entries[i]["color"], false)
		else:
			_set_slot(slot, "", Color(0.28, 0.28, 0.31), false)

	quick_bar.add_child(_spacer())

	# Right hand: best weapon (click to attack).
	var right := _make_slot()
	quick_bar.add_child(right)
	_slots.append(right)
	var best_weapon := _best_weapon(player)
	if best_weapon != null:
		_set_slot(right, _short_name(best_weapon.display_name), best_weapon.color, false)
	else:
		_set_slot(right, "None", Color(0.28, 0.28, 0.31), false)

	# Re-apply the previous selection if the slot still exists.
	if previous_selected >= 0 and previous_selected < _slots.size():
		_selected_slot = previous_selected
		_refresh_selection()

	_update_tooltip()

func _quick_entries(player: PlayerStats) -> Array:
	var entries: Array = []
	if player.gold > 0:
		entries.append({"text": "Gold ×%d" % player.gold, "color": Color(0.95, 0.8, 0.25), "kind": "gold", "item": null, "count": player.gold})
	for id in player.weapon_ids:
		var item := Item.by_id(id)
		if item != null:
			entries.append({"text": _short_name(item.display_name), "color": item.color, "kind": "weapon", "item": item, "count": 1})
	for id in player.armor_ids:
		var item := Item.by_id(id)
		if item != null:
			entries.append({"text": _short_name(item.display_name), "color": item.color, "kind": "armor", "item": item, "count": 1})
	return entries

func _best_weapon(player: PlayerStats) -> Item:
	var best: Item = null
	for id in player.weapon_ids:
		var item := Item.by_id(id)
		if item != null and (best == null or item.value > best.value):
			best = item
	return best

func _best_armor(player: PlayerStats) -> Item:
	var best: Item = null
	for id in player.armor_ids:
		var item := Item.by_id(id)
		if item != null and (best == null or item.value > best.value):
			best = item
	return best

func _short_name(name: String) -> String:
	return name if name.length() <= 11 else name.substr(0, 10) + ".."

func _spacer() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(16, 0)
	return spacer

func _make_slot() -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(52, 52)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.11, 0.13)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.border_color = Color(0.28, 0.28, 0.31)
	slot.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.name = "Content"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 9)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot.add_child(label)
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	slot.gui_input.connect(_on_slot_gui_input.bind(slot))
	slot.mouse_entered.connect(_on_slot_hover.bind(slot))
	slot.mouse_exited.connect(_on_slot_exited.bind(slot))
	return slot

func _set_slot(slot: PanelContainer, short_text: String, border_color: Color, selected: bool) -> void:
	var label := slot.get_node("Content") as Label
	label.text = short_text
	var style := slot.get_theme_stylebox("panel") as StyleBoxFlat
	if style == null:
		return
	style.border_color = border_color
	style.bg_color = Color(0.2, 0.2, 0.24) if selected else Color(0.11, 0.11, 0.13)

func _refresh_selection() -> void:
	for i in range(_slots.size()):
		var slot := _slots[i] as PanelContainer
		var selected := i == _selected_slot
		var entry = _slot_entry(i)
		if entry == null:
			_set_slot(slot, "", Color(0.28, 0.28, 0.31), selected)
		elif i == 0:
			_set_slot(slot, "Potions\n×%d" % _player.potions, Color(0.85, 0.3, 0.3), selected)
		elif i == _slots.size() - 1:
			var best_weapon := _best_weapon(_player)
			if best_weapon != null:
				_set_slot(slot, _short_name(best_weapon.display_name), best_weapon.color, selected)
			else:
				_set_slot(slot, "None", Color(0.28, 0.28, 0.31), selected)
		else:
			_set_slot(slot, entry["text"], entry["color"], selected)
	_update_tooltip()

func _slot_entry(index: int) -> Variant:
	if index < 1 or index > SLOT_COUNT:
		return null
	var i := index - 1
	if i < _entries.size():
		return _entries[i]
	return null

func _update_tooltip() -> void:
	var text := ""
	if _selected_slot >= 0 and _player != null:
		if _selected_slot == 0:
			text = "Health Potion ×%d — click to drink" % _player.potions
		elif _selected_slot == _slots.size() - 1:
			var best_weapon := _best_weapon(_player)
			text = "%s — click to attack" % (best_weapon.display_name if best_weapon != null else "None")
		else:
			var entry = _slot_entry(_selected_slot)
			if entry != null:
				text = _tooltip_text(entry)
	tooltip_label.text = text

func _tooltip_text(entry: Dictionary) -> String:
	match entry["kind"]:
		"gold":
			return "Gold ×%d" % entry["count"]
		"weapon":
			return "%s — +%d damage" % [entry["item"].display_name, entry["item"].value]
		"armor":
			return "%s — -%d damage taken" % [entry["item"].display_name, entry["item"].value]
	return ""

func _on_slot_gui_input(event: InputEvent, slot: PanelContainer) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var index := _slots.find(slot)
	if index < 0:
		return
	if _selected_slot == index:
		_selected_slot = -1
		_refresh_selection()
		return
	_selected_slot = index
	_refresh_selection()
	_use_slot(index)

func _use_slot(index: int) -> void:
	if _player == null:
		return
	if index == 0:
		if _player.drink_potion():
			show_toast("Drank Health Potion")
		elif _player.potions <= 0:
			show_toast("No potions left")
		else:
			show_toast("Already at full health")
		return
	if index == _slots.size() - 1:
		_player.attack_now()
		return
	var entry = _slot_entry(index)
	if entry == null:
		return
	match entry["kind"]:
		"gold":
			show_toast("Gold: %d" % _player.gold)
		"weapon":
			_player.attack_now()
		"armor":
			show_toast("%s — -%d damage taken" % [entry["item"].display_name, entry["item"].value])

func _on_slot_hover(slot: PanelContainer) -> void:
	var index := _slots.find(slot)
	if index < 0 or _player == null:
		return
	if index == 0:
		tooltip_label.text = "Health Potion ×%d — click to drink" % _player.potions
	elif index == _slots.size() - 1:
		var best_weapon := _best_weapon(_player)
		tooltip_label.text = "%s — click to attack" % (best_weapon.display_name if best_weapon != null else "None")
	else:
		var entry = _slot_entry(index)
		tooltip_label.text = _tooltip_text(entry) if entry != null else ""

func _on_slot_exited(slot: PanelContainer) -> void:
	_update_tooltip()

# --- Toast / message ─────────────────────────────────────────────────────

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
