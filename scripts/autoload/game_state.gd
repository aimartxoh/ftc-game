extends Node
## Estado global de la partida.
## Cada competencia sigue el mismo orden obligatorio: primero se programa el autónomo
## (taller de programación) y después se compite como driver en el match.

## En modo demostración el match corre solo detrás del menú: sin HUD y con cámara orbitando.
var attract_mode := false
var team_number := "90417"  # Ficticio.
var team_name := "Engranes del Valle"  # Ficticio.
## Programa del autónomo (lista de bloques de AutoProgram). Se arma antes de cada match.
var program: Array = []
## Avance de la temporada (regionales, nacional, mundial). Se guarda en user://.
var season := SeasonProgress.load_or_new()
## Resultado del último evento, para mostrarlo en la pantalla de temporada.
var last_result: Dictionary = {}
## false en las pruebas: no tocar el archivo guardado del jugador.
var persist := true


## Robot del equipo. Por ahora uno fijo: chasis mecanum, elevador de 3 etapas, garra y odometría.
func robot_stats() -> RobotStats:
	return RobotStats.new()


func finish_event(score: int, auto_points: int) -> void:
	last_result = season.record(score, auto_points)
	if persist:
		season.save()


func start_next_season() -> void:
	season.next_season()
	last_result = {}
	if persist:
		season.save()


func reset_season() -> void:
	season = SeasonProgress.new()
	last_result = {}
	program = []
	if persist:
		season.save()


## Solo se puede ir al match con un autónomo de al menos un bloque.
func ready_to_compete() -> bool:
	return not program.is_empty()
