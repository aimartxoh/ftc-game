class_name MatchAudio
extends Node
## Sonidos del match, como en un torneo (pedido del usuario):
## inicio = carga de caballería; fin del autónomo = 3 zumbidos; transición (de 0:07 a 0:01) =
## voz "Drivers, pick up your controllers, 3-2-1"; inicio del periodo manual = 3 campanas;
## últimos 20 s = silbato de tren; fin = zumbido de 3 s; match detenido = sirena de niebla.
## Los sonidos salen de la grabación de un timer de match que dio el usuario
## (tools/cut_match_sounds.sh); la sirena no viene ahí y se hace por código (tools/make_match_sounds.py).

const DIR := "res://assets/audio/"
## Segundos que faltan de transición cuando empieza la voz: así el "1" cae a 1 s y la grabación
## termina justo cuando empiezan las campanas (medido en la grabación).
const ANNOUNCE_AT := 5.87
const WHISTLE_AT := 20.0  ## Segundos que faltan del periodo manual.
## Público (grabaciones que dio el usuario, cortadas con tools/cut_crowd_recordings.py): antes y
## después del partido, el murmullo del pabellón (autoload VenueAmbience); durante el partido,
## gente festejando de fondo, un festejo cada vez que alguien anota (más fuerte cuantos más
## puntos) y oleadas de vez en cuando en el periodo manual; al terminar, el rugido, y al anunciar
## al ganador, el festejo y de vuelta el murmullo.
const ROAR_DELAY := 0.7
const MURMUR_BACK := 3.0
const BED_AUTO_DB := -19.0
const BED_TELEOP_DB := -14.0
## Murmullo del pabellón en el campo antes y después del partido; durante el partido queda muy
## abajo (lo cubre el festejo).
const MURMUR_FIELD_DB := -11.0
const MURMUR_LIVE_DB := -30.0
const POP_MIN_DB := -17.0
const POP_MAX_DB := -3.0
const POP_GAP := 0.5
const CHANT_EVERY := Vector2(26.0, 42.0)
const CHANT_DB := -10.0

var clock: MatchClock
var muted := false
## Último sonido que sonó (para las pruebas).
var last_cue := ""
## Todos los sonidos que sonaron, en orden (para las pruebas).
var cues: Array[String] = []
var _player: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _bed: AudioStreamPlayer
var _pops: Array[AudioStreamPlayer] = []
var _sfx: AudioStreamPlayer
var _since_pop := 99.0
var _next_chant := 0.0
var _chanted_endgame := false
var _rng := RandomNumberGenerator.new()
var _announced := false
var _whistled := false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.max_polyphony = 3
	add_child(_player)
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	_crowd = AudioStreamPlayer.new()
	add_child(_crowd)
	_bed = AudioStreamPlayer.new()
	add_child(_bed)
	for k in 2:
		var pop := AudioStreamPlayer.new()
		add_child(pop)
		_pops.append(pop)
	_sfx = AudioStreamPlayer.new()
	_sfx.max_polyphony = 3
	add_child(_sfx)
	clock.phase_changed.connect(_on_phase_changed)
	_venue(MURMUR_FIELD_DB, 1.5)


func _physics_process(delta: float) -> void:
	_since_pop += delta
	if clock.phase == MatchClock.Phase.TELEOP:
		_next_chant -= delta
		if clock.time_left <= 30.0 and not _chanted_endgame:
			_chanted_endgame = true
			_chant()
		elif _next_chant <= 0.0 and clock.time_left > 35.0:
			_chant()
	if clock.phase == MatchClock.Phase.TRANSITION and not _announced and clock.time_left <= ANNOUNCE_AT:
		_announced = true
		_play(_voice, "announcer.ogg")
	elif clock.phase == MatchClock.Phase.TELEOP and not _whistled and clock.time_left <= WHISTLE_AT:
		_whistled = true
		_play(_player, "endgame_whistle.ogg")


func _on_phase_changed(phase: MatchClock.Phase) -> void:
	match phase:
		MatchClock.Phase.AUTO:
			_play(_player, "match_start_charge.ogg")
			_bed.volume_db = BED_AUTO_DB
			_play_loop(_bed, "crowd_cheer_loop.ogg")
			_venue(MURMUR_LIVE_DB)
		MatchClock.Phase.TRANSITION:
			_play(_player, "auto_end_buzzers.ogg")
		MatchClock.Phase.TELEOP:
			_play(_player, "teleop_start_bells.ogg")
			_next_chant = _rng.randf_range(CHANT_EVERY.x, CHANT_EVERY.y)
			create_tween().tween_property(_bed, "volume_db", BED_TELEOP_DB, 2.0)
		MatchClock.Phase.ENDED:
			create_tween().tween_property(_bed, "volume_db", -40.0, 3.0)
			_crowd.volume_db = 0.0
			_play(_player, "match_end_buzzer.ogg")
			_later(ROAR_DELAY, func() -> void: _play(_crowd, "crowd_roar.ogg"))
		MatchClock.Phase.STOPPED:
			_bed.stop()
			_voice.stop()
			_player.stop()
			_play(_player, "match_stopped_foghorn.wav")
			_venue(MURMUR_FIELD_DB)


## El público festeja una anotación: más fuerte cuantos más puntos (`value`).
func crowd_react(value: int) -> void:
	if _since_pop < POP_GAP:
		return
	_since_pop = 0.0
	var player: AudioStreamPlayer = _pops[0] if not _pops[0].playing else _pops[1]
	player.volume_db = lerpf(POP_MIN_DB, POP_MAX_DB, clampf((value - 2.0) / 28.0, 0.0, 1.0))
	_play(player, "crowd_pop_%d.ogg" % (_rng.randi() % 3 + 1))


## Silbatazo del árbitro al marcar una falta (sintetizado: tools/make_field_sfx.py).
func whistle() -> void:
	_sfx.volume_db = -4.0
	_play(_sfx, "ref_whistle.ogg")


## Golpe que rompe una pieza: golpe seco, aluminio que vibra y algo que se truena.
func crunch() -> void:
	_sfx.volume_db = -2.0
	_play(_sfx, "robot_crunch_%d.ogg" % (_rng.randi() % 3 + 1))


func _chant() -> void:
	_next_chant = _rng.randf_range(CHANT_EVERY.x, CHANT_EVERY.y)
	_crowd.volume_db = CHANT_DB
	_play(_crowd, "crowd_swell.ogg")


func _play_loop(player: AudioStreamPlayer, file: String) -> void:
	var stream := (load(DIR + file) as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
	stream.loop = true
	_play(player, file, stream)


## Público festejando al anunciar al ganador; luego vuelve el murmullo del pabellón hasta que se
## sale del partido.
func play_cheer() -> void:
	_play(_voice, "crowd_cheer.ogg")
	_later(MURMUR_BACK, func() -> void:
		_bed.stop()
		_venue(MURMUR_FIELD_DB)
		celebrate("clapping"))  # aplausos para las dos alianzas, ganen o pierdan


## Ovación o aplausos del pabellón (autoload VenueAmbience: siguen al cambiar de pantalla).
func celebrate(kind: String) -> void:
	last_cue = "celebrate_" + kind
	cues.append(last_cue)
	var venue := get_node_or_null("/root/VenueAmbience")
	if venue and not muted:
		venue.call("celebrate", kind)


## El murmullo es un autoload (sigue entre pantallas); se busca por nombre porque las clases se
## compilan antes de que existan los autoloads cuando el juego corre con --script (pruebas).
func _venue(db: float, fade := 2.5) -> void:
	var venue := get_node_or_null("/root/VenueAmbience")
	if venue and not muted:
		venue.call("set_level", db, fade)


func _later(seconds: float, action: Callable) -> void:
	if is_inside_tree():
		get_tree().create_timer(seconds, false).timeout.connect(action)


func _play(player: AudioStreamPlayer, file: String, stream: AudioStream = null) -> void:
	last_cue = file
	cues.append(file)
	if muted:
		return
	player.stream = stream if stream else load(DIR + file) as AudioStream
	player.play()
