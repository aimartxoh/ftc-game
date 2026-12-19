extends Node
## Murmullo del pabellón (grabación del usuario, `crowd_murmur.ogg`) en todos los momentos fuera
## del partido: temporada, taller, programación, antes del partido (junta de estrategia) y
## después del anuncio del ganador. Es un autoload para que siga sonando sin cortes al cambiar
## de pantalla; cada lugar pide su volumen con `set_level`. En el menú no suena.
## Durante el partido lo cubre el público festejando (`MatchAudio`), así que el partido lo baja.
## En el taller y la programación se le suma el ambiente de un salón lleno (`venue_lobby.ogg`),
## como el pit. Los logros se celebran con `celebrate`: ovación (ascenso, premio, pasar de
## evento) o aplausos para todos después de cada partido. En FIRST siempre se anima y se
## aplaude a todos los equipos (Gracious Professionalism): aquí nunca hay abucheos.

const FILE := "res://assets/audio/crowd_murmur.ogg"
const LOBBY_FILE := "res://assets/audio/venue_lobby.ogg"
const LOBBY_DB := -14.0
## Pantallas de preparación (pit): murmullo + salón.
const PIT_SCENES := ["engineering_workshop", "programming_workshop"]
const CELEBRATIONS := {"ovation": ["crowd_ovation.ogg", -6.0], "clapping": ["crowd_clapping.ogg", -9.0]}
const OFF_DB := -60.0
## Volumen en las pantallas del evento (pit, temporada) y en el campo antes y después del partido.
const PIT_DB := -20.0
const FIELD_DB := -11.0  ## igual que MatchAudio.MURMUR_FIELD_DB
const FADE := 1.5
## Escenas donde se oye el pabellón (las demás, como el menú, quedan en silencio).
const EVENT_SCENES := ["season_hub", "engineering_workshop", "programming_workshop"]

## Lo que se pidió por última vez (para las pruebas).
var target_db := OFF_DB
var lobby_db := OFF_DB
## Última celebración (para las pruebas).
var last_celebration := ""
## Celebraciones ya hechas (p. ej. el cierre de cada evento), para no repetirlas al redibujar.
var celebrated := {}
var _player: AudioStreamPlayer
var _lobby: AudioStreamPlayer
var _celebrate: AudioStreamPlayer
var _lobby_tween: Tween
var _tween: Tween
var _scene: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.volume_db = OFF_DB
	add_child(_player)
	_lobby = AudioStreamPlayer.new()
	_lobby.volume_db = OFF_DB
	add_child(_lobby)
	_celebrate = AudioStreamPlayer.new()
	_celebrate.max_polyphony = 2
	add_child(_celebrate)


## El partido (o cualquier pantalla) pide su volumen; se llega con un fundido.
func set_level(db: float, fade := FADE) -> void:
	target_db = db
	if db > OFF_DB and not _player.playing:
		var stream := (load(FILE) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		stream.loop = true
		_player.stream = stream
		_player.volume_db = OFF_DB
		_play(_player, randf() * stream.get_length())
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_player, "volume_db", db, fade)
	if db <= OFF_DB:
		_tween.tween_callback(_player.stop)


## Al cerrar el juego: soltar los audios (si no, Godot avisa "resources still in use at exit" y
## la prueba de humo del CI falla).
func _exit_tree() -> void:
	for player: AudioStreamPlayer in [_player, _lobby, _celebrate]:
		player.stop()
		player.stream = null


## Sin pantalla (pruebas, CI) no hay salida de audio: no se reproduce. Un bucle sonando al
## cerrar dejaba su grabación "en uso" (el servidor de audio suelta la reproducción en el
## siguiente ciclo, que ya no llega) y la prueba de humo del CI fallaba.
static func _play(player: AudioStreamPlayer, from: float) -> void:
	if DisplayServer.get_name() != "headless":
		player.play(from)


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
	set_lobby(LOBBY_DB if PIT_SCENES.has(name) else OFF_DB)


func set_lobby(db: float, fade := FADE) -> void:
	lobby_db = db
	if db > OFF_DB and not _lobby.playing:
		var stream := (load(LOBBY_FILE) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		stream.loop = true
		_lobby.stream = stream
		_lobby.volume_db = OFF_DB
		_play(_lobby, randf() * stream.get_length())
	if _lobby_tween:
		_lobby_tween.kill()
	_lobby_tween = create_tween()
	_lobby_tween.tween_property(_lobby, "volume_db", db, fade)
	if db <= OFF_DB:
		_lobby_tween.tween_callback(_lobby.stop)


## Celebra un logro: "ovation" o "clapping". Sigue sonando aunque cambie la pantalla.
func celebrate(kind: String) -> void:
	if not CELEBRATIONS.has(kind):
		return
	last_celebration = kind
	_celebrate.stream = load("res://assets/audio/" + String(CELEBRATIONS[kind][0])) as AudioStream
	_celebrate.volume_db = float(CELEBRATIONS[kind][1])
	_play(_celebrate, 0.0)
