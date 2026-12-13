extends Control
## Taller del mecánico: tienda de piezas (VOLT Robotics y Gear Tork, ficticias) con presupuesto
## de 5,000 USD, estadísticas del robot en vivo e inspección antes de ir al torneo.

const MATCH_SCENE := "res://scenes/match/match.tscn"
const MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const GOLD := Color(1.0, 0.82, 0.5)
const PANEL_BG := Color(0.12, 0.09, 0.2, 0.92)

var purchases: Dictionary = {}

var _catalog_box: VBoxContainer
var _budget_label: Label
var _stats_box: VBoxContainer
var _inspection_box: VBoxContainer
var _go_button: Button
var _preview_pivot: Node3D


func _ready() -> void:
	purchases = {}
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.09, 0.06, 0.15)
	add_child(background)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_top = 16
	root.offset_right = -16
	root.offset_bottom = -16
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	root.add_child(_top_bar())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	root.add_child(columns)
	columns.add_child(_catalog_panel())
	columns.add_child(_robot_panel())
	_refresh()


func _process(delta: float) -> void:
	if _preview_pivot:
		_preview_pivot.rotation.y += delta * 0.6


func add_part(id: String) -> void:
	if PartCatalog.can_add(purchases, id):
		purchases[id] = int(purchases.get(id, 0)) + 1
		_refresh()


func remove_part(id: String) -> void:
	if int(purchases.get(id, 0)) > 0:
		purchases[id] = int(purchases[id]) - 1
		if purchases[id] == 0:
			purchases.erase(id)
		_refresh()


func _refresh() -> void:
	var spent := PartCatalog.spent(purchases)
	var left := PartCatalog.BUDGET - spent
	_budget_label.text = tr("SHOP_BUDGET") % [_money(PartCatalog.BUDGET), _money(spent), _money(left)]
	_fill_catalog()
	_fill_stats()
	var issues := PartCatalog.inspection(purchases)
	for child: Node in _inspection_box.get_children():
		child.queue_free()
	_inspection_box.add_child(_text("SHOP_INSPECTION", 20, Color.WHITE))
	if issues.is_empty():
		_inspection_box.add_child(_text("INSPECT_OK", 16, Color(0.5, 1.0, 0.6)))
	for issue: String in issues:
		var line := _text("", 15, Color(1.0, 0.6, 0.5))
		line.text = "x " + tr(issue)
		_inspection_box.add_child(line)
	_go_button.disabled = not issues.is_empty()


func _fill_catalog() -> void:
	for child: Node in _catalog_box.get_children():
		child.queue_free()
	for category: String in PartCatalog.CATEGORY_ORDER:
		_catalog_box.add_child(_text(category, 18, GOLD))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		_catalog_box.add_child(grid)
		for id: String in PartCatalog.PARTS:
			var part: Dictionary = PartCatalog.PARTS[id]
			if part["category"] == category:
				grid.add_child(_part_card(id, part))


func _part_card(id: String, part: Dictionary) -> PanelContainer:
	var owned := int(purchases.get(id, 0))
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(300, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := _style(Color(0.18, 0.13, 0.28), 10)
	if owned > 0:
		style.border_color = GOLD
		style.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	card.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var name_label := _text(part["name"], 16, Color.WHITE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var price := _text("", 16, GOLD)
	price.text = _money(int(part["price"]))
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	header.add_child(price)
	var store := _text("", 12, Color(0.6, 0.8, 1.0) if part["store"] == "VOLT Robotics" else Color(1.0, 0.85, 0.3))
	store.text = part["store"]
	box.add_child(store)
	box.add_child(_text(part["desc"], 13, Color(1, 1, 1, 0.75)))
	var controls := HBoxContainer.new()
	box.add_child(controls)
	var minus := Button.new()
	minus.text = "−"
	minus.custom_minimum_size = Vector2(36, 0)
	minus.disabled = owned == 0
	minus.pressed.connect(remove_part.bind(id))
	controls.add_child(minus)
	var count := _text("", 15, Color.WHITE)
	count.text = "%d / %d" % [owned, int(part["max"])]
	count.custom_minimum_size = Vector2(60, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_child(count)
	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size = Vector2(36, 0)
	plus.disabled = not PartCatalog.can_add(purchases, id)
	plus.pressed.connect(add_part.bind(id))
	controls.add_child(plus)
	return card


func _fill_stats() -> void:
	for child: Node in _stats_box.get_children():
		child.queue_free()
	var ok := PartCatalog.count_slot(purchases, "chassis") > 0 and PartCatalog.count_slot(purchases, "drive_motor") >= 4
	var stats := PartCatalog.build_stats(purchases)
	_stats_box.add_child(_text("SHOP_STATS", 20, Color.WHITE))
	_stat_bar("STAT_SPEED", stats.max_speed / 1.6 if ok else 0.0)
	_stat_bar("STAT_ACCEL", stats.acceleration / 5.0 if ok else 0.0)
	_stat_bar("STAT_LIFT", stats.lift_max_height / 1.25)
	_stat_bar("STAT_REACH", (stats.intake_reach - 0.2) / 0.2 if PartCatalog.count_slot(purchases, "intake") > 0 else 0.0)
	_stat_bar("STAT_AUTO", (stats.auto_precision - 0.9) / 0.1)
	var facts := _text("", 15, Color(1, 1, 1, 0.85))
	facts.text = "%s\n%s" % [
		tr("STAT_STRAFE_YES") if stats.can_strafe else tr("STAT_STRAFE_NO"),
		tr("STAT_MOTORS") % [PartCatalog.motor_count(purchases), PartCatalog.MAX_MOTORS],
	]
	_stats_box.add_child(facts)


func _stat_bar(key: String, value: float) -> void:
	var row := HBoxContainer.new()
	var label := _text(key, 15, Color.WHITE)
	label.custom_minimum_size = Vector2(170, 0)
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = clampf(value, 0.0, 1.0)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 18)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := _style(GOLD, 6)
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	_stats_box.add_child(row)


func _top_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.add_child(_button("BTN_BACK", func() -> void: get_tree().change_scene_to_file(MENU_SCENE)))
	var title := _text("SHOP_TITLE", 30, GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	bar.add_child(title)
	_budget_label = _text("", 18, Color.WHITE)
	_budget_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_budget_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_budget_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.add_child(_budget_label)
	bar.add_child(_button("BTN_RECOMMENDED", func() -> void:
		purchases = PartCatalog.DEFAULT_BUILD.duplicate()
		_refresh()))
	bar.add_child(_button("BTN_EMPTY_CART", func() -> void:
		purchases = {}
		_refresh()))
	_go_button = _button("BTN_TO_TOURNAMENT", func() -> void:
		GameState.purchases = purchases.duplicate()
		get_tree().change_scene_to_file(MATCH_SCENE))
	_go_button.add_theme_color_override("font_color", GOLD)
	bar.add_child(_go_button)
	return bar


func _catalog_panel() -> PanelContainer:
	var panel := _panel()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	_catalog_box = VBoxContainer.new()
	_catalog_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_catalog_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_catalog_box)
	return panel


func _robot_panel() -> PanelContainer:
	var panel := _panel()
	panel.custom_minimum_size = Vector2(440, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(0, 260)
	box.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	container.add_child(viewport)
	_build_preview(viewport)
	_stats_box = VBoxContainer.new()
	box.add_child(_stats_box)
	_inspection_box = VBoxContainer.new()
	box.add_child(_inspection_box)
	return panel


## Robot de muestra girando (aspecto de kit; todavía no cambia con cada pieza).
func _build_preview(viewport: SubViewport) -> void:
	var world := Node3D.new()
	viewport.add_child(world)
	_preview_pivot = Node3D.new()
	world.add_child(_preview_pivot)
	RobotVisual.new().build(_preview_pivot, FieldSpec.Alliance.RED, GameState.team_number, 0.32)
	var camera := Camera3D.new()
	var eye := Vector3(0, 0.55, 0.9)
	camera.transform = Transform3D(Basis.looking_at(Vector3(0, 0.22, 0) - eye), eye)
	camera.fov = 40.0
	world.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 40, 0)
	light.light_color = Color(1.0, 0.85, 0.65)
	world.add_child(light)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.6, 0.55, 0.85)
	world.add_child(environment)


func _money(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if amount < 0 else "") + "$" + digits + out


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL_BG, 12))
	return panel


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(10)
	return style


func _text(key: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = key
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(action)
	return button
