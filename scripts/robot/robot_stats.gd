class_name RobotStats
extends Resource
## Estadísticas del robot. Más adelante saldrán de las piezas compradas en la tienda.

@export var max_speed := 1.4  ## m/s
@export var acceleration := 5.0  ## m/s²
@export var turn_speed := 3.2  ## rad/s
@export var turn_acceleration := 14.0  ## rad/s²
@export var lift_max_height := 1.25  ## m sobre el suelo, desde la base de la garra
@export var lift_speed := 0.9  ## m/s
@export var intake_reach := 0.32  ## m delante del centro del chasis, con el brazo recogido
## Extensión horizontal de la garra (corredera hacia adelante), para alcanzar el centro
## del sumergible sin meter el chasis. APROX: el reglamento limita el robot a 42 in de largo.
@export var extension_max := 0.30  ## m
@export var extension_speed := 0.8  ## m/s
@export var mass := 12.0  ## kg, APROX
@export var can_strafe := true  ## Mecanum sí; chasis tanque solo avanza y retrocede.
## Qué tan exacto es el autónomo (1 = perfecto). Sin odometría las distancias se desvían.
@export var auto_precision := 0.99
## Lo que sigue sale de las piezas montadas en el taller de ingeniería (`PartsCatalog.stats_for`).
## Los valores por defecto son el robot completo de siempre (el que usan los robots de la IA).
@export var has_claw := true
## Lado del brazo con la garra: -1 adelante, 1 atrás.
@export var claw_side := -1
## Caja donde la garra puede tomar una muestra (ancho, alto, largo).
@export var intake_size := Vector3(0.26, 0.3, 0.22)
@export var lift_stages := 4
@export var stage_length := 0.38
## Gancho de ascenso: lado (-1 adelante, 1 atrás, 0 sin gancho) y cuánto sube el tubo.
@export var hook_side := 1
@export var hook_max_extension := 0.85
## Piezas montadas ({lugar: pieza}); vacío = robot de la IA sin detalle de piezas.
@export var parts := {}
@export var hook_speed := 1.0  ## multiplica la velocidad del gancho
## Qué tan seguido cierra bien la garra (1 = siempre). Baja si la garra se rompe en un choque.
@export var grip := 1.0
