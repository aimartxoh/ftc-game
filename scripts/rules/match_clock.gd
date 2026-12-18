class_name MatchClock
extends RefCounted
## Reloj del match: 30 s de autónomo, 8 s de transición y 2:00 de manual
## (Competition Manual INTO THE DEEP, sección 10.1). Los últimos 30 s del manual son el final.

signal phase_changed(new_phase: Phase)

## STOPPED: el match se detuvo antes de tiempo (falla del campo); se vuelve a jugar desde cero.
enum Phase { PRE_MATCH, AUTO, TRANSITION, TELEOP, ENDED, STOPPED }

const AUTO_SECONDS := 30.0
const TRANSITION_SECONDS := 8.0
const TELEOP_SECONDS := 120.0
const ENDGAME_SECONDS := 30.0

var phase: Phase = Phase.PRE_MATCH
var time_left := 0.0


func start() -> void:
	if phase == Phase.PRE_MATCH:
		_enter(Phase.AUTO)


## Detiene el match en curso. Devuelve false si no había match corriendo.
func stop() -> bool:
	if phase in [Phase.AUTO, Phase.TRANSITION, Phase.TELEOP]:
		_enter(Phase.STOPPED)
		return true
	return false


func is_running() -> bool:
	return phase in [Phase.AUTO, Phase.TRANSITION, Phase.TELEOP]


func tick(delta: float) -> void:
	if not is_running():
		return
	time_left -= delta
	while time_left <= 0.0 and phase != Phase.ENDED:
		var overflow := -time_left
		_enter(_next(phase))
		if phase != Phase.ENDED:
			time_left -= overflow


## Partido en línea (invitado): sigue al reloj del anfitrión. Si cambió de periodo, entra en él
## (suenan los mismos avisos); si solo se desfasó más de 0.25 s, se corrige. Nunca regresa a un
## periodo anterior (una foto vieja puede llegar después del aviso confiable del cambio).
func sync(host_phase: Phase, host_time_left: float) -> void:
	if host_phase < phase:
		return
	if host_phase != phase:
		_enter(host_phase)
		time_left = host_time_left
	elif absf(time_left - host_time_left) > 0.25:
		time_left = host_time_left


func is_endgame() -> bool:
	return phase == Phase.TELEOP and time_left <= ENDGAME_SECONDS


func driver_controls_enabled() -> bool:
	return phase == Phase.TELEOP


func _enter(new_phase: Phase) -> void:
	phase = new_phase
	time_left = _duration(new_phase)
	phase_changed.emit(new_phase)


func _next(current: Phase) -> Phase:
	match current:
		Phase.AUTO:
			return Phase.TRANSITION
		Phase.TRANSITION:
			return Phase.TELEOP
		_:
			return Phase.ENDED


func _duration(of_phase: Phase) -> float:
	match of_phase:
		Phase.AUTO:
			return AUTO_SECONDS
		Phase.TRANSITION:
			return TRANSITION_SECONDS
		Phase.TELEOP:
			return TELEOP_SECONDS
		_:
			return 0.0
