extends Node
## Estado global de la partida (rol elegido, modo demostración del menú).

enum Role { MECHANIC, PROGRAMMER, MARKETING, DRIVER, HUMAN_PLAYER }

## Roles jugables en este borrador. El resto los hace la IA.
const PLAYABLE_ROLES: Array[Role] = [Role.DRIVER]

var role: Role = Role.DRIVER
## En modo demostración el match corre solo detrás del menú: sin HUD y con cámara orbitando.
var attract_mode := false
var team_number := "90417"  # Ficticio.
var team_name := "Engranes del Valle"  # Ficticio.
