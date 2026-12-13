extends Node
## Estado global de la partida: rol, compras del mecánico, programa del autónomo.

enum Role { MECHANIC, PROGRAMMER, MARKETING, DRIVER, HUMAN_PLAYER }

## Roles jugables en este borrador. El resto los hace la IA.
const PLAYABLE_ROLES: Array[Role] = [Role.MECHANIC, Role.PROGRAMMER, Role.DRIVER]

var role: Role = Role.DRIVER
## En modo demostración el match corre solo detrás del menú: sin HUD y con cámara orbitando.
var attract_mode := false
var team_number := "90417"  # Ficticio.
var team_name := "Engranes del Valle"  # Ficticio.
## Piezas compradas: id de PartCatalog -> cantidad.
var purchases: Dictionary = PartCatalog.DEFAULT_BUILD.duplicate()
## Programa del autónomo (lista de bloques). Vacío = autónomo por defecto (estacionarse).
var program: Array = []


func robot_stats() -> RobotStats:
	return PartCatalog.build_stats(purchases)
