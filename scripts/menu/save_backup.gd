class_name SaveBackup
extends HBoxContainer
## Respaldo de la partida (Configuración; pedido del usuario, 2026-12-18). El juego guarda solo en
## cada cambio, pero en el navegador cada dirección (Claude, Cloudflare) tiene su propio guardado
## y borrar los datos del sitio lo pierde. Con esto se descarga un archivo con todo (temporada,
## torneo en curso, robot, dinero y programa) y se carga en cualquier versión del juego.

signal loaded(ok: bool)

const FILE_NAME := "robots-de-temporada-respaldo.cfg"
## Lo que se lee del selector de archivos del navegador llega aquí (se revisa cada cuadro).
const JS_SLOT := "window.__ftcBackup"

var _waiting_web := false
var _dialog: FileDialog


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var caption := Label.new()
	caption.text = tr("SETTINGS_BACKUP")
	caption.add_theme_font_size_override("font_size", 20)
	caption.add_theme_color_override("font_color", Color(1.0, 0.82, 0.5))
	add_child(caption)
	add_child(_button(tr("BACKUP_DOWNLOAD"), download))
	add_child(_button(tr("BACKUP_LOAD"), func() -> void:
		Confirm.ask(self, tr("CONFIRM_LOAD_BACKUP"), tr("CONFIRM_YES_LOAD"), pick_file)))


## Texto del archivo de respaldo (el mismo formato que user://season.cfg).
static func export_text() -> String:
	var state := (Engine.get_main_loop() as SceneTree).root.get_node("GameState")
	var path := "user://backup_export.cfg"
	(state.season as SeasonProgress).save(path)
	var text := FileAccess.get_file_as_string(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return text


## Carga un respaldo: si es válido reemplaza la partida y la guarda. Devuelve false si no sirve.
static func import_text(text: String) -> bool:
	var config := ConfigFile.new()
	if config.parse(text) != OK or not config.has_section_key("season", "team_number"):
		return false
	var path := "user://backup_import.cfg"
	if config.save(path) != OK:
		return false
	var progress := SeasonProgress.load_or_new(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var state := (Engine.get_main_loop() as SceneTree).root.get_node("GameState")
	state.season = progress
	state.last_result = {}
	state.last_match = {}
	state.save()
	state.apply_sound()
	return true


func download() -> void:
	var text := export_text()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), FILE_NAME, "text/plain")
		return
	_open_dialog(FileDialog.FILE_MODE_SAVE_FILE)


func pick_file() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("""(() => {
			%s = null;
			const input = document.createElement('input');
			input.type = 'file';
			input.accept = '.cfg,.txt,text/plain';
			input.onchange = () => {
				const file = input.files && input.files[0];
				if (!file) { %s = ''; return; }
				file.text().then((t) => { %s = t; }, () => { %s = ''; });
			};
			input.click();
		})()""" % [JS_SLOT, JS_SLOT, JS_SLOT, JS_SLOT], true)
		_waiting_web = true
		return
	_open_dialog(FileDialog.FILE_MODE_OPEN_FILE)


func _process(_delta: float) -> void:
	if not _waiting_web:
		return
	var value: Variant = JavaScriptBridge.eval(JS_SLOT, true)
	if value is String:
		_waiting_web = false
		JavaScriptBridge.eval("%s = null" % JS_SLOT, true)
		if not (value as String).is_empty():
			loaded.emit(import_text(value))


func _open_dialog(mode: FileDialog.FileMode) -> void:
	if _dialog:
		_dialog.queue_free()
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = mode
	_dialog.filters = PackedStringArray(["*.cfg ; Respaldo"])
	_dialog.current_file = FILE_NAME
	_dialog.use_native_dialog = true
	_dialog.file_selected.connect(func(path: String) -> void:
		if mode == FileDialog.FILE_MODE_SAVE_FILE:
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file:
				file.store_string(export_text())
		else:
			loaded.emit(import_text(FileAccess.get_file_as_string(path))))
	add_child(_dialog)
	_dialog.popup_centered_ratio(0.6)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(220, 40)
	button.pressed.connect(action)
	return button
