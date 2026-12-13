extends Control
## Paso 1 de cada evento: el taller de ingeniería (pedido del usuario, 2026-12-13). Como un
## programa CAD sencillo: catálogo de piezas a la izquierda (ordenado por categoría y precio),
## el robot en 3D al centro con sus puntos de montaje y, a la derecha, el árbol del robot, cómo
## cambia su rendimiento y la inspección del reglamento (cubo de 18 in, 20 × 42 in, puertos).
## Las piezas se arrastran al robot; el dinero solo se gasta al confirmar. Lo que se quita va al
## inventario sin reembolso y se puede volver a montar gratis donde se quiera.

const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const BG := Color(0.09, 0.06, 0.15)
const PANEL := Color(0.13, 0.09, 0.22, 0.95)
const GOLD := Color(1.0, 0.82, 0.5)
const DIM := Color(1, 1, 1, 0.6)
const GOOD := Color(0.55, 0.92, 0.6)
const BAD := Color(1.0, 0.5, 0.45)
const CAT_COLORS := {
	"mobility": Color(0.35, 0.7, 1.0), "lifting": Color(1.0, 0.7, 0.3), "grabbing": Color(0.5, 0.9, 0.5),
	"ascent": Color(0.85, 0.55, 1.0), "control": Color(0.4, 0.9, 0.9), "structure": Color(0.75, 0.75, 0.8),
}
## Filtros del catálogo.
const FILTERS := ["ENG_FILTER_ALL", "ENG_FILTER_INVENTORY", "ENG_FILTER_AFFORD"]


## Tarjeta de una pieza del catálogo: se arrastra al robot o se elige con un clic.
class PartCard:
	extends PanelContainer
	var part_id := ""
	var workshop: Control

	func _get_drag_data(_at_position: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = "  " + tr("PART_" + part_id.to_upper())
		preview.add_theme_font_size_override("font_size", 16)
		set_drag_preview(preview)
		workshop.select_part(part_id)
		return {"part": part_id}

	func _gui_input(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			workshop.select_part("" if workshop.selected_part == part_id else part_id)


var garage: RobotGarage
var view: EngineeringView
var selected_part := ""
var filter := "ENG_FILTER_ALL"
var confirm_button: Button
var discard_button: Button
var next_button: Button
var status_label: Label
var _money_label: RichTextLabel
var _catalog: VBoxContainer
var _tree: VBoxContainer
var _stats_box: GridContainer
var _inspection: VBoxContainer
var _filter_row: HBoxContainer


func _ready() -> void:
	garage = GameState.season.garage
	garage.discard()  # se empieza del robot confirmado
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = BG
	add_child(background)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 16
	column.offset_right = -16
	column.offset_top = 12
	column.offset_bottom = -12
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	column.add_child(_top_bar())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	column.add_child(body)
	body.add_child(_catalog_panel())
	body.add_child(_center_panel())
	body.add_child(_robot_panel())
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and view and selected_part.is_empty():
		view.active_part = ""
		view.queue_redraw_sockets()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_language"):
		I18n.toggle_language()
		refresh()
	elif event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		select_part("")


# --- Acciones ------------------------------------------------------------------------------

func select_part(id: String) -> void:
	selected_part = id
	view.active_part = id
	view.queue_redraw_sockets()
	if not id.is_empty():
		_status(tr("ENG_PLACE_HINT") % tr("PART_" + id.to_upper()), GOLD)
	_fill_catalog()


## Monta `id` en `socket` del robot en armado (no se paga hasta confirmar).
## Con el evento ya empezado el taller solo se puede ver (los cambios van entre eventos).
func locked() -> bool:
	return not GameState.engineering_open()


func install(socket: String, id: String) -> bool:
	if locked():
		_status(tr("ENG_LOCKED"), BAD)
		return false
	if socket.is_empty():
		_status(tr("ENG_DROP_ON_POINT"), BAD)
		return false
	var reason := garage.install(socket, id)
	if not reason.is_empty():
		_status(tr(reason), BAD)
		return false
	_status(tr("ENG_INSTALLED") % [tr("PART_" + id.to_upper()), tr("SOCK_" + socket.to_upper())], GOOD)
	selected_part = ""
	view.active_part = ""
	refresh()
	return true


func remove(socket: String) -> bool:
	if locked():
		_status(tr("ENG_LOCKED"), BAD)
		return false
	var id: String = garage.working.get(socket, "")
	var owned_before := int(garage.owned.get(id, 0)) > 0
	var reason := garage.remove(socket)
	if not reason.is_empty():
		_status(tr(reason), BAD)
		return false
	_status(tr("ENG_REMOVED_INVENTORY" if owned_before else "ENG_REMOVED_PENDING") % tr("PART_" + id.to_upper()), GOLD)
	refresh()
	return true


func confirm() -> void:
	var cost := garage.pending_cost()
	if garage.confirm():
		GameState.save()
		_status(tr("ENG_CONFIRMED") % cost, GOOD)
	refresh()


func discard() -> void:
	garage.discard()
	_status(tr("ENG_DISCARDED"), DIM)
	refresh()


func go_next() -> void:
	if garage.has_changes():
		return
	if locked() or not GameState.season.is_playable():
		get_tree().change_scene_to_file(SEASON_SCENE)
		return
	GameState.finish_engineering()
	get_tree().change_scene_to_file(PROGRAMMING_SCENE)


func _on_socket_clicked(socket: String) -> void:
	if not selected_part.is_empty():
		install(socket, selected_part)
	elif garage.working.has(socket):
		_status("%s: %s" % [tr("SOCK_" + socket.to_upper()), tr("PART_" + String(garage.working[socket]).to_upper())], GOLD)


func _check(socket: String, id: String) -> String:
	var reason := PartsCatalog.check_install(garage.working, socket, id)
	if reason.is_empty():
		var trial := garage.working.duplicate()
		var saved := garage.working
		garage.working = trial
		trial[socket] = id
		if garage.pending_cost() > garage.money:
			reason = "RULE_MONEY"
		garage.working = saved
	return reason


func _status(text: String, color: Color) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", color)


# --- Construcción de la pantalla -------------------------------------------------------------

func _top_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	var event := GameState.season.event_label(tr) if GameState.season.is_playable() else tr("ENG_NO_EVENT")
	var title := _label(tr("ENG_TITLE") % event, 24, GOLD)
	title.set_meta("key", "title")
	bar.add_child(title)
	bar.add_child(_label(tr("ENG_STEPS"), 15, DIM))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_money_label = RichTextLabel.new()
	_money_label.bbcode_enabled = true
	_money_label.fit_content = true
	_money_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_money_label.custom_minimum_size = Vector2(440, 0)
	_money_label.add_theme_font_size_override("normal_font_size", 18)
	_money_label.add_theme_font_size_override("bold_font_size", 18)
	bar.add_child(_money_label)
	return bar


## Botones de acción, abajo del panel del robot.
func _action_buttons() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	discard_button = _button("BTN_DISCARD", discard)
	row.add_child(discard_button)
	confirm_button = _button("BTN_CONFIRM_CHANGES", confirm)
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_button.add_theme_color_override("font_color", GOOD)
	row.add_child(confirm_button)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	box.add_child(row2)
	row2.add_child(_button("BTN_BACK_SEASON", func() -> void: get_tree().change_scene_to_file(SEASON_SCENE)))
	next_button = _button("BTN_TO_PROGRAMMING", go_next)
	next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_button.add_theme_color_override("font_color", GOLD)
	row2.add_child(next_button)
	return box


func _catalog_panel() -> PanelContainer:
	var panel := _panel(310)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label(tr("ENG_CATALOG"), 19, Color.WHITE))
	_filter_row = HBoxContainer.new()
	box.add_child(_filter_row)
	for key: String in FILTERS:
		var b := _button(key, func() -> void:
			filter = key
			_fill_catalog())
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 13)
		_filter_row.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_catalog = VBoxContainer.new()
	_catalog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog.add_theme_constant_override("separation", 6)
	scroll.add_child(_catalog)
	return panel


func _center_panel() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	view = EngineeringView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.checker = _check
	view.socket_clicked.connect(_on_socket_clicked)
	view.part_dropped.connect(install)
	box.add_child(view)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	box.add_child(tools)
	for item: Array in [["ENG_MODE_BUILD", EngineeringView.Mode.BUILD], ["ENG_MODE_STOWED", EngineeringView.Mode.STOWED],
			["ENG_MODE_EXPANDED", EngineeringView.Mode.EXPANDED]]:
		var mode_value: EngineeringView.Mode = item[1]
		tools.add_child(_small_button(item[0], func() -> void: view.set_mode(mode_value)))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tools.add_child(spacer)
	for item: Array in [["ENG_VIEW_ISO", PI + 0.7, -0.42], ["ENG_VIEW_FRONT", PI, -0.15],
			["ENG_VIEW_SIDE", PI * 0.5, -0.15], ["ENG_VIEW_TOP", PI, -1.4]]:
		var yaw: float = item[1]
		var pitch: float = item[2]
		tools.add_child(_small_button(item[0], func() -> void: view.set_view(yaw, pitch)))
	status_label = _label(tr("ENG_HELP"), 15, DIM, true)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(status_label)
	return box


func _robot_panel() -> PanelContainer:
	var panel := _panel(360)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	outer.add_child(_action_buttons())
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	box.add_child(_label(tr("ENG_ROBOT_TREE"), 19, Color.WHITE))
	_tree = VBoxContainer.new()
	_tree.add_theme_constant_override("separation", 3)
	box.add_child(_tree)
	box.add_child(_label(tr("ENG_PERFORMANCE"), 19, Color.WHITE))
	_stats_box = GridContainer.new()
	_stats_box.columns = 3
	_stats_box.add_theme_constant_override("h_separation", 10)
	box.add_child(_stats_box)
	box.add_child(_label(tr("ENG_INSPECTION"), 19, Color.WHITE))
	_inspection = VBoxContainer.new()
	box.add_child(_inspection)
	return panel


## Vuelve a llenar todo con el estado del garage.
func refresh() -> void:
	var stats := garage.working_stats()
	view.show_robot(stats, FieldSpec.Alliance.RED, GameState.season.team_number)
	var cost := garage.pending_cost()
	var after := garage.money - cost
	_money_label.text = tr("ENG_MONEY") % [garage.money, cost, after]
	confirm_button.disabled = not garage.has_changes() or cost > garage.money
	confirm_button.text = tr("BTN_CONFIRM_CHANGES") % cost if garage.has_changes() else tr("BTN_NO_CHANGES")
	discard_button.disabled = not garage.has_changes()
	next_button.disabled = garage.has_changes()
	next_button.tooltip_text = tr("ENG_CONFIRM_FIRST") if garage.has_changes() else ""
	if locked():
		next_button.text = tr("BTN_BACK_SEASON")
		_status(tr("ENG_LOCKED"), GOLD)
	_fill_catalog()
	_fill_tree()
	_fill_stats(garage.stats(), stats)
	_fill_inspection()


func _fill_catalog() -> void:
	if _catalog == null:
		return
	for child: Node in _catalog.get_children():
		child.queue_free()
	for b: Node in _filter_row.get_children():
		(b as Button).button_pressed = (b as Button).text == tr(filter)
	var inventory := garage.inventory()
	for category: Array in PartsCatalog.CATEGORIES:
		var ids: Array[String] = []
		for id: String in PartsCatalog.PARTS:
			if (category[1] as Array).has(PartsCatalog.category_of(id)) and _passes_filter(id, inventory):
				ids.append(id)
		if ids.is_empty():
			continue
		# Por tipo (en el orden de la categoría) y luego por precio.
		var kinds: Array = category[1]
		ids.sort_custom(func(a: String, b: String) -> bool:
			var ka := kinds.find(PartsCatalog.category_of(a))
			var kb := kinds.find(PartsCatalog.category_of(b))
			if ka != kb:
				return ka < kb
			return int(PartsCatalog.part(a)["price"]) < int(PartsCatalog.part(b)["price"]))
		var header := _label(tr("CAT_" + String(category[0]).to_upper()), 15, CAT_COLORS[category[0]])
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_catalog.add_child(header)
		for id: String in ids:
			_catalog.add_child(_part_card(id, CAT_COLORS[category[0]], int(inventory.get(id, 0))))


func _passes_filter(id: String, inventory: Dictionary) -> bool:
	match filter:
		"ENG_FILTER_INVENTORY":
			return inventory.has(id)
		"ENG_FILTER_AFFORD":
			return inventory.has(id) or garage.money - garage.pending_cost() >= int(PartsCatalog.part(id)["price"])
	return true


func _part_card(id: String, accent: Color, in_inventory: int) -> PartCard:
	var card := PartCard.new()
	card.part_id = id
	card.workshop = self
	card.mouse_default_cursor_shape = Control.CURSOR_DRAG
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.15, 0.32) if id != selected_part else Color(0.32, 0.25, 0.45)
	style.border_width_left = 4
	style.border_color = accent
	style.set_corner_radius_all(4)
	style.content_margin_left = 10
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(top)
	var name_label := _label(tr("PART_" + id.to_upper()), 15, Color.WHITE, true)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	var price := int(PartsCatalog.part(id)["price"])
	var affordable := in_inventory > 0 or garage.money - garage.pending_cost() >= price
	var price_text := tr("ENG_IN_INVENTORY") % in_inventory if in_inventory > 0 else "$%d" % price
	var price_color := GOOD if in_inventory > 0 else (GOLD if affordable else BAD)
	if in_inventory == 0 and garage.working.values().has(id):
		price_text = tr("ENG_MOUNTED")
		price_color = DIM
	top.add_child(_label(price_text, 15, price_color))
	var fx := _label(PartsCatalog.effect_text(id, tr), 13, DIM, true)
	fx.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(fx)
	var where := _label(tr("ENG_GOES") % _places_text(id), 12, Color(1, 1, 1, 0.45), true)
	where.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(where)
	for child: Node in box.get_children() + top.get_children():
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.tooltip_text = tr("ENG_CARD_TIP")
	return card


func _places_text(id: String) -> String:
	var names: Array[String] = []
	for socket: String in PartsCatalog.SOCKETS:
		if PartsCatalog.SOCKETS[socket]["cats"].has(PartsCatalog.category_of(id)):
			names.append(tr("SOCK_" + socket.to_upper()))
	return ", ".join(names)


func _fill_tree() -> void:
	for child: Node in _tree.get_children():
		child.queue_free()
	var buy := garage.purchases()
	for socket: String in PartsCatalog.SOCKETS:
		if not garage.working.has(socket):
			continue
		var id: String = garage.working[socket]
		var row := HBoxContainer.new()
		_tree.add_child(row)
		var text := _label("%s · %s" % [tr("SOCK_" + socket.to_upper()), tr("PART_" + id.to_upper())], 14, Color.WHITE, true)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		if buy.has(id):
			row.add_child(_label(tr("ENG_NEW") % int(PartsCatalog.part(id)["price"]), 13, GOLD))
		if socket != "drive":
			var remove_button := _small_button("ENG_REMOVE", func() -> void: remove(socket))
			remove_button.set_meta("socket", socket)
			row.add_child(remove_button)
	# Piezas que se quitaron en este armado (van al inventario al confirmar).
	var going := garage.inventory()
	for id: String in going:
		var note := _label(tr("ENG_IN_STOCK") % [tr("PART_" + id.to_upper()), going[id]], 13, DIM, true)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tree.add_child(note)
	var stats := garage.working_stats()
	for warning: Array in [[not stats.has_claw, "ENG_WARN_NO_CLAW"], [stats.lift_stages == 0, "ENG_WARN_NO_LIFT"],
			[stats.hook_side == 0, "ENG_WARN_NO_HOOK"], [not stats.can_strafe, "ENG_WARN_TANK"]]:
		if warning[0]:
			var label := _label(tr(warning[1]), 13, Color(1.0, 0.72, 0.45), true)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_tree.add_child(label)


## Rendimiento: lo confirmado contra lo que se está armando.
func _fill_stats(before: RobotStats, after: RobotStats) -> void:
	for child: Node in _stats_box.get_children():
		child.queue_free()
	for row: Array in [
		["STAT_SPEED", before.max_speed, after.max_speed, "%.2f m/s"],
		["STAT_ACCEL", before.acceleration, after.acceleration, "%.1f m/s²"],
		["STAT_STRAFE", float(before.can_strafe), float(after.can_strafe), "bool"],
		["STAT_LIFT", before.lift_max_height, after.lift_max_height, "%.2f m"],
		["STAT_REACH", before.extension_max * 100, after.extension_max * 100, "%.0f cm"],
		["STAT_CLAW", _claw_width(before), _claw_width(after), "%.0f cm"],
		["STAT_ASCENT", float(_ascent(before)), float(_ascent(after)), "level"],
		["STAT_PRECISION", before.auto_precision * 100, after.auto_precision * 100, "%.1f %%"],
		["STAT_MASS", before.mass, after.mass, "%.1f kg"],
	]:
		var name_label := _label(tr(row[0]), 14, DIM)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_stats_box.add_child(name_label)
		_stats_box.add_child(_label(_format(row[1], row[3]), 14, DIM))
		var delta: float = row[2] - row[1]
		var better := delta < 0.0 if row[0] == "STAT_MASS" else delta > 0.0
		var color := Color.WHITE if absf(delta) < 0.001 else (GOOD if better else BAD)
		_stats_box.add_child(_label("› " + _format(row[2], row[3]), 14, color))


func _format(value: float, pattern: String) -> String:
	match pattern:
		"bool":
			return tr("YES") if value > 0.5 else tr("NO")
		"level":
			return tr("STAT_LEVEL_NONE") if value < 1 else tr("STAT_LEVEL") % int(value)
	return pattern % value


func _claw_width(stats: RobotStats) -> float:
	return stats.intake_size.x * 100.0 if stats.has_claw else 0.0


## Nivel de ascenso al que llega el gancho (0 = sin gancho).
func _ascent(stats: RobotStats) -> int:
	if stats.hook_side == 0:
		return 0
	var tip := RobotHook.BASE_HEIGHT + stats.hook_max_extension
	return 3 if tip > FieldSpec.HIGH_RUNG_TOP + 0.03 else 2


func _fill_inspection() -> void:
	for child: Node in _inspection.get_children():
		child.queue_free()
	var report := PartsCatalog.inspect(garage.working)
	var cube: Vector3 = report["cube"]
	var expanded: Vector2 = report["expanded"]
	for line: Array in [
		[report["cube_ok"], tr("INSPECT_CUBE") % [cube.z * 100, cube.x * 100, cube.y * 100, PartsCatalog.CUBE * 100]],
		[report["expanded_ok"], tr("INSPECT_EXPANDED") % [expanded.y * 100, expanded.x * 100]],
		[report["motors"] <= report["motor_ports"], tr("INSPECT_MOTORS") % [report["motors"], report["motor_ports"]]],
		[report["servos"] <= report["servo_ports"], tr("INSPECT_SERVOS") % [report["servos"], report["servo_ports"]]],
	]:
		var label := _label(("OK  " if line[0] else "NO  ") + String(line[1]), 13, GOOD if line[0] else BAD, true)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_inspection.add_child(label)


func _panel(width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(action)
	return button


func _small_button(key: String, action: Callable) -> Button:
	var button := _button(key, action)
	button.add_theme_font_size_override("font_size", 13)
	return button


func _label(text: String, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
