extends Node
## Murmullo del pabellón (grabación del usuario, `crowd_murmur.ogg`) en todos los momentos fuera
## del partido: temporada, taller, programación, antes del partido (junta de estrategia) y
## después del anuncio del ganador. Es un autoload para que siga sonando sin cortes al cambiar
## de pantalla; cada lugar pide su volumen con `set_level`. En el menú no suena.
## Durante el partido lo cubre el público festejando (`MatchAudio`), así que el partido lo baja.

const FILE := "res://assets/audio/crowd_murmur.ogg"
const OFF_DB := -60.0
## Volumen en las pantallas del evento (pit, temporada) y en el campo antes y después del partido.
const PIT_DB := -20.0
const FIELD_DB := -11.0  ## igual que MatchAudio.MURMUR_FIELD_DB
const FADE := 1.5
## Escenas donde se oye el pabellón (las demás, como el menú, quedan en silencio).
const EVENT_SCENES := ["season_hub", "engineering_workshop", "programming_workshop"]

## Lo que se pidió por última vez (para las pruebas).
var target_db := OFF_DB
var _player: AudioStreamPlayer
var _tween: Tween
var _scene: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.volume_db = OFF_DB
	add_child(_player)


## El partido (o cualquier pantalla) pide su volumen; se llega con un fundido.
func set_level(db: float, fade := FADE) -> void:
	target_db = db
	if db > OFF_DB and not _player.playing:
		var stream := (load(FILE) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		stream.loop = true
		_player.stream = stream
		_player.volume_db = OFF_DB
		_player.play(randf() * stream.get_length())
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_player, "volume_db", db, fade)
	if db <= OFF_DB:
		_tween.tween_callback(_player.stop)


func is_playing() -> bool:
	return _player.playing


## Cada pantalla nueva decide si se oye el pabellón (el partido lo maneja por su cuenta).
func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == _scene:
		return
	_scene = scene
	if scene == null or scene.scene_file_path.contains("match/"):
		return
	var name := scene.scene_file_path.get_file().get_basename()
	set_level(PIT_DB if EVENT_SCENES.has(name) else OFF_DB)
