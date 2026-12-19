extends Control
## Paso 1 de cada evento: el taller de ingeniería (pedido del usuario, 2026-12-13). Como un
## programa CAD sencillo: catálogo de piezas a la izquierda (ordenado por categoría y precio),
## el robot en 3D al centro con sus puntos de montaje y, a la derecha, el árbol del robot, cómo
## cambia su rendimiento y la inspección del reglamento (cubo de 18 in, 20 × 42 in, puertos).
## Las piezas se arrastran al robot; el dinero solo se gasta al confirmar. Lo que se quita va al
## inventario sin reembolso y se puede volver a montar gratis donde se quiera.

const PROGRAMMING_SCENE := "res://scenes/workshop/programming_workshop.tscn"
const SEASON_SCENE := "res://scenes/season/season_hub.tscn"
const GOLD := GameTheme.GOLD
const DIM := GameTheme.DIM
const GOOD := GameTheme.GOOD
const BAD := GameTheme.BAD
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
	var locked := false

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if locked:
			return null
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
var _menu: PopupMenu
var _money_label: RichTextLabel
var _catalog: VBoxContainer
var _tree: VBoxContainer
var _stats_box: GridContainer
var _inspection: VBoxContainer
var _filter_row: HBoxContainer
var _thumbs: PartThumbnails
## Miniaturas esperando su imagen: {id: [TextureRect, ...]}.
var _thumb_slots := {}
## Piezas que se desbloquearon desde la última visita (llevan la marca NUEVA).
var _new_parts: Array[String] = []
var _detail: VBoxContainer
var _detail_view: SubViewport
var _detail_pivot: Node3D


func _ready() -> void:
	garage = GameState.season.garage
	# Los cambios sin confirmar se guardan y siguen aquí al volver (pedido del usuario, 2026-12-18).
	for id: String in PartsCatalog.PARTS:
		var tier := PartsCatalog.tier_of(id)
		if tier > garage.seen_tier and tier <= garage.unlocked_tier:
			_new_parts.append(id)
	garage.seen_tier = garage.unlocked_tier
	_thumbs = PartThumbnails.new()
	add_child(_thumbs)
	_thumbs.thumbnail_ready.connect(_on_thumbnail)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(GameBackdrop.new())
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
	if not _new_parts.is_empty():
		_status(tr("ENG_NEW_PARTS"), GameTheme.CYAN)


func _process(delta: float) -> void:
	if _detail_pivot:
		_detail_pivot.rotation.y += delta * 0.6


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
	_show_detail(id)
	_fill_catalog()


## Monta `id` en `socket` del robot en armado (no se paga hasta confirmar).
## Con la temporada terminada el taller solo se puede ver; entre partidos siempre se puede cambiar.
func locked() -> bool:
	return not GameState.engineering_open()


func install(socket: String, id: String) -> bool:
	if locked():
		_status(tr("ENG_LOCKED"), BAD)
		return false
	if socket.is_empty():
		_status(tr("ENG_DROP_ON_POINT"), BAD)
		GameTheme.play("error")
		return false
	var reason := garage.install(socket, id)
	if not reason.is_empty():
		_status(tr(reason), BAD)
		GameTheme.play("error")
		return false
	GameTheme.play("install")
	var msg := tr("ENG_INSTALLED") % [tr("PART_" + id.to_upper()), tr("SOCK_" + socket.to_upper())]
	if garage.arm_moved:
		msg += " · " + tr("ENG_ARM_MOVED_FRONT" if socket.begins_with("front") else "ENG_ARM_MOVED_BACK")
	_status(msg, GOOD)
	selected_part = ""
	view.active_part = ""
	GameState.save()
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
	GameState.save()
	refresh()
	return true


func confirm() -> void:
	var cost := garage.pending_cost()
	if garage.confirm():
		GameState.save()
		GameTheme.play("purchase" if cost > 0 else "confirm")
		_status(tr("ENG_CONFIRMED") % cost, GOOD)
	refresh()


func discard() -> void:
	garage.discard()
	GameState.save()
	_status(tr("ENG_DISCARDED"), DIM)
	refresh()


## Repara las piezas rotas en el último partido (pit): cobra las refacciones o, si no
## alcanza, otro equipo las presta.
func repair() -> void:
	if garage.damaged.is_empty():
		return
	var paid := garage.repair()
	GameState.save()
	GameTheme.play("purchase" if paid > 0 else "confirm")
	_status(tr("ENG_REPAIRED") % paid if paid > 0 else tr("ENG_REPAIRED_LOAN"), GOOD)
	refresh()


func go_next() -> void:
	if garage.has_changes() or not garage.damaged.is_empty():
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
		if not locked():
			_part_menu(socket)


## Al hacer clic en una pieza montada: moverla al otro lado (si se puede) o quitarla.
func _part_menu(socket: String) -> void:
	if _menu:
		_menu.queue_free()
	_menu = PopupMenu.new()
	add_child(_menu)
	var target := PartsCatalog.mirror_socket(socket)
	if not target.is_empty():
		var reason := String(PartsCatalog.moved(garage.working, socket)["reason"])
		var label := tr("ENG_MOVE_TO") % tr("SOCK_" + target.to_upper())
		if not reason.is_empty():
			label += " — " + tr(reason)
		_menu.add_item(label, 0)
		_menu.set_item_disabled(0, not reason.is_empty())
	if socket != "drive":
		_menu.add_item(tr("ENG_REMOVE"), 1)
	_menu.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			move_part(socket)
		else:
			remove(socket))
	_menu.position = Vector2i(get_viewport().get_mouse_position())
	_menu.popup()


func move_part(socket: String) -> bool:
	if locked():
		_status(tr("ENG_LOCKED"), BAD)
		return false
	var id: String = garage.working.get(socket, "")
	var reason := garage.move(socket)
	if not reason.is_empty():
		_status(tr(reason), BAD)
		GameTheme.play("error")
		return false
	GameTheme.play("install")
	var target := PartsCatalog.mirror_socket(socket)
	_status(tr("ENG_MOVED") % [tr("PART_" + id.to_upper()), tr("SOCK_" + target.to_upper())], GOOD)
	refresh()
	GameState.save()
	return true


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
	bar.add_theme_constant_override("separation", 18)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", -6)
	bar.add_child(titles)
	var event := GameState.season.event_label(tr) if GameState.season.is_playable() else tr("ENG_NO_EVENT")
	var kicker := _label(tr("ENG_STEPS"), 16, GameTheme.CYAN)
	titles.add_child(kicker)
	titles.add_child(GameTheme.title(tr("ENG_TITLE") % event, 40))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", GameTheme.box(Color(0.06, 0.09, 0.18, 0.95), GameTheme.LINE,
		Vector4(2, 2, 2, 2), GameTheme.SKEW, 3, Vector4(24, 8, 24, 8)))
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(chip)
	_money_label = RichTextLabel.new()
	_money_label.bbcode_enabled = true
	_money_label.fit_content = true
	_money_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_money_label.custom_minimum_size = Vector2(470, 0)
	_money_label.add_theme_font_size_override("normal_font_size", 20)
	_money_label.add_theme_font_size_override("bold_font_size", 26)
	_money_label.add_theme_font_override("bold_font", GameTheme.FONT_TITLE)
	chip.add_child(_money_label)
	return bar


## Botones de acción, abajo del panel del robot.
func _action_buttons() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	discard_button = _button("BTN_DISCARD", func() -> void:
		Confirm.ask(self, tr("CONFIRM_DISCARD"), tr("CONFIRM_YES_DISCARD"), discard))
	row.add_child(discard_button)
	confirm_button = _button("BTN_CONFIRM_CHANGES", confirm)
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm_button.set_meta("silent", true)
	var m := Vector4(22, 9, 22, 9)
	confirm_button.add_theme_stylebox_override("normal", GameTheme.box(Color(0.1, 0.4, 0.22), GOOD, Vector4(2, 2, 2, 2),
		GameTheme.SKEW, 2, m))
	confirm_button.add_theme_stylebox_override("hover", GameTheme.box(Color(0.14, 0.52, 0.3), Color.WHITE,
		Vector4(2, 2, 2, 2), GameTheme.SKEW, 2, m))
	row.add_child(confirm_button)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	box.add_child(row2)
	row2.add_child(_button("BTN_BACK_SEASON", func() -> void: get_tree().change_scene_to_file(SEASON_SCENE)))
	next_button = _button("BTN_TO_PROGRAMMING", go_next)
	next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_button.theme_type_variation = "PrimaryButton"
	next_button.add_theme_font_size_override("font_size", 22)
	row2.add_child(next_button)
	return box


func _catalog_panel() -> PanelContainer:
	var panel := _panel(370, GOLD)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(GameTheme.header(tr("ENG_CATALOG"), GOLD, 24))
	_filter_row = HBoxContainer.new()
	box.add_child(_filter_row)
	for key: String in FILTERS:
		var b := _button(key, func() -> void:
			filter = key
			_fill_catalog())
		b.toggle_mode = true
		b.theme_type_variation = "SmallButton"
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
		var mode_button := _small_button(item[0], func() -> void: view.set_mode(mode_value))
		tools.add_child(mode_button)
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
	var panel := _panel(380, GameTheme.CYAN)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)
	outer.add_child(_detail_panel())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	outer.add_child(_action_buttons())
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	box.add_child(GameTheme.header(tr("ENG_ROBOT_TREE"), GameTheme.CYAN, 22))
	_tree = VBoxContainer.new()
	_tree.add_theme_constant_override("separation", 3)
	box.add_child(_tree)
	box.add_child(GameTheme.header(tr("ENG_PERFORMANCE"), GameTheme.CYAN, 22))
	_stats_box = GridContainer.new()
	_stats_box.columns = 3
	_stats_box.add_theme_constant_override("h_separation", 10)
	box.add_child(_stats_box)
	box.add_child(GameTheme.header(tr("ENG_INSPECTION"), GameTheme.CYAN, 22))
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
	var broken := not garage.damaged.is_empty()
	next_button.disabled = garage.has_changes() or broken
	next_button.tooltip_text = ""
	if garage.has_changes():
		next_button.tooltip_text = tr("ENG_CONFIRM_FIRST")
	elif broken:
		next_button.tooltip_text = tr("ENG_REPAIR_FIRST")
	# Ya hay un botón "< Temporada"; con el taller cerrado no se repite en el botón principal.
	next_button.visible = not locked()
	if locked():
		_status(tr("ENG_LOCKED"), GOLD)
	elif broken:
		_status(tr("ENG_REPAIR_FIRST"), BAD)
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
			var la := not garage.is_unlocked(a)
			var lb := not garage.is_unlocked(b)
			if la != lb:
				return lb  # las bloqueadas al final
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
	card.locked = not garage.is_unlocked(id)
	card.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if card.locked else Control.CURSOR_DRAG
	var selected := id == selected_part
	var bg := Color(0.17, 0.22, 0.38, 0.98) if selected else GameTheme.PANEL_LIGHT
	var style := GameTheme.card_style(accent if not card.locked else Color(DIM, 0.4), bg)
	if selected:
		style.border_color = GOLD
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
	card.add_theme_stylebox_override("panel", style)
	if card.locked:
		card.modulate = Color(1, 1, 1, 0.55)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	# Miniatura 3D de la pieza.
	var thumb_frame := PanelContainer.new()
	thumb_frame.add_theme_stylebox_override("panel", GameTheme.box(Color(0.03, 0.05, 0.1, 0.9), Color(accent, 0.35),
		Vector4(1, 1, 1, 1), 0.0, 3, Vector4(2, 2, 2, 2)))
	row.add_child(thumb_frame)
	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(88, 66)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_frame.add_child(thumb)
	if PartThumbnails.cache.has(id):
		thumb.texture = PartThumbnails.cache[id]
	else:
		(_thumb_slots.get_or_add(id, []) as Array).append(thumb)
		_thumbs.request(id)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	row.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var name_label := _label(tr("PART_" + id.to_upper()), 16, Color.WHITE, true)
	name_label.add_theme_font_override("font", GameTheme.FONT_TEXT_BOLD)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	if _new_parts.has(id):
		top.add_child(_badge(tr("ENG_NEW_BADGE"), GameTheme.CYAN))
	var fx := _label(PartsCatalog.effect_text(id, tr), 13, DIM, true)
	box.add_child(fx)
	var bottom := HBoxContainer.new()
	box.add_child(bottom)
	var price := int(PartsCatalog.part(id)["price"])
	var affordable := in_inventory > 0 or garage.money - garage.pending_cost() >= price
	var mounted_socket := _socket_of(id)
	var price_text := "$%d" % price
	var price_color := GOLD if affordable else BAD
	if card.locked:
		price_text = tr("ENG_LOCKED_PART") % tr(PartsCatalog.TIER_EVENTS[PartsCatalog.tier_of(id)]).replace(" %d", "")
		price_color = DIM
	elif in_inventory > 0:
		price_text = tr("ENG_IN_INVENTORY") % in_inventory
		price_color = GOOD
	elif not mounted_socket.is_empty():
		price_text = tr("ENG_MOUNTED")
		price_color = GameTheme.CYAN
	var price_label := _label(price_text, 18 if price_text.begins_with("$") else 14, price_color)
	price_label.add_theme_font_override("font", GameTheme.FONT_HEAD)
	price_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(price_label)
	# Pieza ya montada (y no es el tren motriz): se puede quitar desde aquí antes de confirmar.
	if not mounted_socket.is_empty() and mounted_socket != "drive" and not locked():
		var remove_button := _small_button("ENG_CARD_REMOVE", func() -> void: remove(mounted_socket))
		remove_button.add_theme_color_override("font_color", BAD)
		bottom.add_child(remove_button)
	for child: Node in [row, thumb_frame, thumb, box, top, name_label, fx, bottom, price_label]:
		(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.tooltip_text = tr("ENG_CARD_TIP") + "\n" + tr("ENG_GOES") % _places_text(id)
	return card


func _badge(text: String, color: Color) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", GameTheme.box(color, Color.TRANSPARENT, Vector4.ZERO, GameTheme.SKEW, 2,
		Vector4(8, 0, 8, 0)))
	var label := _label(text, 12, GameTheme.GOLD_DARK)
	label.add_theme_font_override("font", GameTheme.FONT_HEAD)
	badge.add_child(label)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return badge


## Lugar donde está montada `id` en el robot en armado ("" si no está).
func _socket_of(id: String) -> String:
	for socket: String in garage.working:
		if garage.working[socket] == id:
			return socket
	return ""


func _on_thumbnail(id: String, texture: Texture2D) -> void:
	for thumb: Variant in _thumb_slots.get(id, []):
		if is_instance_valid(thumb):
			(thumb as TextureRect).texture = texture
	_thumb_slots.erase(id)


## Vista grande de la pieza elegida: modelo 3D girando, nombre, precio y efecto.
func _detail_panel() -> VBoxContainer:
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 4)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(0, 150)
	_detail.add_child(container)
	_detail_view = SubViewport.new()
	_detail_view.own_world_3d = true
	_detail_view.transparent_bg = true
	_detail_view.msaa_3d = Viewport.MSAA_4X
	container.add_child(_detail_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_detail_view.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.9, 0.7, 0)
	light.light_energy = 1.4
	_detail_view.add_child(light)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(-0.3, -2.5, 0)
	rim.light_color = Color(0.6, 0.8, 1.0)
	_detail_view.add_child(rim)
	_detail_pivot = Node3D.new()
	_detail_view.add_child(_detail_pivot)
	var camera := Camera3D.new()
	camera.fov = 32.0
	camera.name = "Camera"
	_detail_view.add_child(camera)
	var info := _label(tr("ENG_HELP"), 14, DIM, true)
	info.name = "Info"
	_detail.add_child(info)
	return _detail


func _show_detail(id: String) -> void:
	if _detail_pivot == null:
		return
	for child: Node in _detail_pivot.get_children():
		child.queue_free()
	var info: Label = _detail.get_node("Info")
	if id.is_empty():
		info.text = tr("ENG_HELP")
		return
	var model := PartModels.build(id)
	_detail_pivot.add_child(model)
	var bounds := AABB()
	var first := true
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := mesh.transform * mesh.get_aabb()
		bounds = b if first else bounds.merge(b)
		first = false
	model.position = -bounds.get_center()
	var camera: Camera3D = _detail_view.get_node("Camera")
	var radius := maxf(bounds.size.length() * 0.5, 0.02)
	camera.position = Vector3(0, 0.45, 1.0).normalized() * radius / sin(deg_to_rad(camera.fov * 0.5))
	camera.look_at(Vector3.ZERO)
	info.text = "%s · $%d\n%s" % [tr("PART_" + id.to_upper()), int(PartsCatalog.part(id)["price"]),
		PartsCatalog.effect_text(id, tr)]
	info.add_theme_color_override("font_color", GameTheme.TEXT)


func _places_text(id: String) -> String:
	var names: Array[String] = []
	for socket: String in PartsCatalog.SOCKETS:
		if PartsCatalog.SOCKETS[socket]["cats"].has(PartsCatalog.category_of(id)):
			names.append(tr("SOCK_" + socket.to_upper()))
	return ", ".join(names)


## Piezas rotas en el último partido, con el botón para repararlas (antes de todo lo demás).
func _fill_damage() -> void:
	if garage.damaged.is_empty():
		return
	_tree.add_child(GameTheme.header(tr("ENG_DAMAGED_TITLE"), BAD, 18))
	for socket: String in garage.damaged:
		var id := String(garage.installed.get(socket, ""))
		var line := _label(tr("ENG_DAMAGED_PART") % [tr("SOCK_" + socket.to_upper()), tr("PART_" + id.to_upper())],
			14, BAD, true)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tree.add_child(line)
	var cost := garage.repair_cost()
	var text := tr("ENG_REPAIR") % cost if cost <= garage.money else tr("ENG_REPAIR_LOAN")
	var button := Button.new()
	button.text = text
	button.theme_type_variation = "PrimaryButton"
	button.pressed.connect(repair)
	_tree.add_child(button)


func _fill_tree() -> void:
	for child: Node in _tree.get_children():
		child.queue_free()
	_fill_damage()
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
		if not PartsCatalog.mirror_socket(socket).is_empty() and not locked():
			var move_button := _small_button("ENG_MOVE_SHORT", func() -> void: move_part(socket))
			move_button.tooltip_text = tr("ENG_MOVE_TO") % tr("SOCK_" + PartsCatalog.mirror_socket(socket).to_upper())
			row.add_child(move_button)
		if socket != "drive" and not locked():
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
	# Consejos para planear un mejor robot (peso, movilidad, precisión...).
	var tips := PartsCatalog.advice(garage.working)
	if not tips.is_empty():
		_tree.add_child(GameTheme.header(tr("ENG_TIPS"), GameTheme.CYAN, 18))
		for tip: Array in tips:
			var text := tr(String(tip[0]))
			if not (tip[1] as Array).is_empty():
				text = text % tip[1]
			var line := _label("• " + text, 13, Color(0.75, 1.0, 0.95), true)
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_tree.add_child(line)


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


func _panel(width: float, accent: Color = GameTheme.CYAN) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	panel.add_theme_stylebox_override("panel", GameTheme.panel_style(accent))
	return panel


func _button(key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = key
	button.pressed.connect(action)
	return button


func _small_button(key: String, action: Callable) -> Button:
	var button := _button(key, action)
	button.theme_type_variation = "SmallButton"
	return button


func _label(text: String, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
