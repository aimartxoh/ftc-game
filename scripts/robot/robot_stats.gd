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
