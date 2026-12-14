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
## Público al terminar: rugido con el zumbido final, porra y plática de fondo después del
## anuncio del ganador (sintetizados: tools/make_crowd_after.py).
const ROAR_DELAY := 0.7
const CHANT_DELAY := 3.0
const CHATTER_DB := -9.0

var clock: MatchClock
var muted := false
## Último sonido que sonó (para las pruebas).
var last_cue := ""
## Todos los sonidos que sonaron, en orden (para las pruebas).
var cues: Array[String] = []
var _player: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _chatter: AudioStreamPlayer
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
	_chatter = AudioStreamPlayer.new()
	_chatter.volume_db = CHATTER_DB
	add_child(_chatter)
	clock.phase_changed.connect(_on_phase_changed)


func _physics_process(_delta: float) -> void:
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
		MatchClock.Phase.TRANSITION:
			_play(_player, "auto_end_buzzers.ogg")
		MatchClock.Phase.TELEOP:
			_play(_player, "teleop_start_bells.ogg")
		MatchClock.Phase.ENDED:
			_play(_player, "match_end_buzzer.ogg")
			_later(ROAR_DELAY, func() -> void: _play(_crowd, "crowd_roar.ogg"))
		MatchClock.Phase.STOPPED:
			_voice.stop()
			_player.stop()
			_play(_player, "match_stopped_foghorn.wav")


## Público festejando al anunciar al ganador (sintetizado: tools/make_crowd_cheer.py); luego la
## porra ("¡VA-MOS!" con aplausos) y la gente platicando hasta que se cierra el partido.
func play_cheer() -> void:
	_play(_voice, "crowd_cheer.ogg")
	_later(CHANT_DELAY, func() -> void:
		_play(_crowd, "crowd_chant.ogg")
		_play_chatter())


func _play_chatter() -> void:
	var stream := load(DIR + "crowd_chatter.ogg") as AudioStreamOggVorbis
	stream.loop = true
	_play(_chatter, "crowd_chatter.ogg", stream)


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
