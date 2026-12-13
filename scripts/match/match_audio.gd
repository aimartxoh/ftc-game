class_name MatchAudio
extends Node
## Sonidos del match, como en un torneo (pedido del usuario):
## inicio = carga de caballería; fin del autónomo = 3 zumbidos; transición (de 0:07 a 0:01) =
## voz "Drivers, pick up your controllers, 3-2-1"; inicio del periodo manual = 3 campanas;
## últimos 20 s = silbato de tren; fin = zumbido de 3 s; match detenido = sirena de niebla.
## Sonidos hechos por código con tools/make_match_sounds.py (no son los oficiales).

const DIR := "res://assets/audio/"
const ANNOUNCE_AT := 7.0  ## Segundos que faltan de transición cuando empieza la voz.
const WHISTLE_AT := 20.0  ## Segundos que faltan del periodo manual.

var clock: MatchClock
var muted := false
## Último sonido que sonó (para las pruebas).
var last_cue := ""
var _player: AudioStreamPlayer
var _voice: AudioStreamPlayer
var _announced := false
var _whistled := false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.max_polyphony = 3
	add_child(_player)
	_voice = AudioStreamPlayer.new()
	add_child(_voice)
	clock.phase_changed.connect(_on_phase_changed)


func _physics_process(_delta: float) -> void:
	if clock.phase == MatchClock.Phase.TRANSITION and not _announced and clock.time_left <= ANNOUNCE_AT:
		_announced = true
		var file := "announcer_es.wav" if TranslationServer.get_locale().begins_with("es") else "announcer_en.wav"
		_play(_voice, file)
	elif clock.phase == MatchClock.Phase.TELEOP and not _whistled and clock.time_left <= WHISTLE_AT:
		_whistled = true
		_play(_player, "endgame_whistle.wav")


func _on_phase_changed(phase: MatchClock.Phase) -> void:
	match phase:
		MatchClock.Phase.AUTO:
			_play(_player, "match_start_charge.wav")
		MatchClock.Phase.TRANSITION:
			_play(_player, "auto_end_buzzers.wav")
		MatchClock.Phase.TELEOP:
			_play(_player, "teleop_start_bells.wav")
		MatchClock.Phase.ENDED:
			_play(_player, "match_end_buzzer.wav")
		MatchClock.Phase.STOPPED:
			_voice.stop()
			_player.stop()
			_play(_player, "match_stopped_foghorn.wav")


func _play(player: AudioStreamPlayer, file: String) -> void:
	last_cue = file
	if muted:
		return
	player.stream = load(DIR + file) as AudioStream
	player.play()
