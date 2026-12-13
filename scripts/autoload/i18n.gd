extends Node
## Textos del juego en español e inglés.
## Las traducciones se registran en código para no depender del importador de CSV.
## Uso: tr("HUD_RED"). Cambiar idioma: I18n.toggle_language() (tecla L).

const SUPPORTED: Array[String] = ["es", "en"]

const MESSAGES := {
	"HUD_RED": ["ROJO", "RED"],
	"HUD_BLUE": ["AZUL", "BLUE"],
	"PHASE_PRE": ["LISTOS", "READY"],
	"PHASE_AUTO": ["AUTÓNOMO", "AUTO"],
	"PHASE_TRANSITION": ["TRANSICIÓN", "TRANSITION"],
	"PHASE_TELEOP": ["MANUAL", "TELEOP"],
	"PHASE_ENDGAME": ["FINAL", "ENDGAME"],
	"PHASE_ENDED": ["FIN DEL MATCH", "MATCH OVER"],
	"PRESS_START": [
		"Enter / Start: empezar el match",
		"Enter / Start: start the match",
	],
	"AUTO_NOTE": [
		"Autónomo: el robot se estaciona solo en la zona de observación",
		"Auto: the robot parks itself in the observation zone",
	],
	"HOLDING": ["Muestra: %s", "Sample: %s"],
	"HOLDING_NONE": ["ninguna", "none"],
	"COLOR_YELLOW": ["amarilla", "yellow"],
	"COLOR_RED": ["roja", "red"],
	"COLOR_BLUE": ["azul", "blue"],
	"LIFT": ["Elevador: %.2f m", "Lift: %.2f m"],
	"CONTROLS_KB": [
		"WASD mover · flechas izq./der. girar · Espacio recoger · F soltar · flechas arriba/abajo elevador"
		+ " · C cámara · V pintura · L idioma · clic: mirar",
		"WASD move · left/right arrows turn · Space intake · F release · up/down arrows lift"
		+ " · C camera · V paint · L language · click: look",
	],
	"CONTROLS_PAD": [
		"Control: stick izq. mover · stick der. girar · A recoger · B soltar · RB/LB elevador · Back cámara",
		"Gamepad: left stick move · right stick turn · A intake · B release · RB/LB lift · Back camera",
	],
	"FINAL_SCORE": ["Puntuación final", "Final score"],
	"RESTART": ["Backspace / Start: reiniciar", "Backspace / Start: restart"],
	"EVENT_net_zone": ["Zona de red", "Net zone"],
	"EVENT_low_basket": ["Canasta baja", "Low basket"],
	"EVENT_high_basket": ["Canasta alta", "High basket"],
	"EVENT_park": ["Estacionado", "Parked"],
	"EVENT_ascent_1": ["Ascenso nivel 1", "Level 1 ascent"],
	"AUTO_POINTS": ["Autónomo: %d", "Auto: %d"],
	"SHOP_TITLE": ["Taller de mecánica", "Mechanic's workshop"],
	"SHOP_BUDGET": ["Presupuesto %s · gastado %s · quedan %s", "Budget %s · spent %s · left %s"],
	"SHOP_STATS": ["Tu robot", "Your robot"],
	"SHOP_INSPECTION": ["Inspección", "Inspection"],
	"INSPECT_OK": ["Pasa la inspección: listo para competir", "Passes inspection: ready to compete"],
	"INSPECT_CHASSIS": ["Falta un chasis", "Missing a chassis"],
	"INSPECT_DRIVE_MOTORS": ["Faltan motores de tracción (se necesitan 4)", "Missing drive motors (4 needed)"],
	"INSPECT_HUB": ["Falta el hub de control", "Missing the control hub"],
	"INSPECT_BATTERY": ["Falta la batería", "Missing the battery"],
	"INSPECT_SWITCH": ["Falta el interruptor principal", "Missing the main power switch"],
	"INSPECT_PORTS": [
		"Más de 4 motores: hace falta un hub de expansión",
		"More than 4 motors: an expansion hub is needed",
	],
	"INSPECT_LIFT_MOTOR": ["El elevador no tiene motor", "The lift has no motor"],
	"INSPECT_INTAKE": ["Falta una garra o un intake para tomar muestras", "Missing a claw or intake to grab samples"],
	"INSPECT_MAX_MOTORS": ["Más de 8 motores: no está permitido", "More than 8 motors: not allowed"],
	"STAT_SPEED": ["Velocidad", "Speed"],
	"STAT_ACCEL": ["Aceleración", "Acceleration"],
	"STAT_LIFT": ["Altura del elevador", "Lift height"],
	"STAT_REACH": ["Alcance de la garra", "Claw reach"],
	"STAT_AUTO": ["Precisión del autónomo", "Autonomous accuracy"],
	"STAT_STRAFE_YES": ["Se desplaza de lado (mecanum)", "Can strafe sideways (mecanum)"],
	"STAT_STRAFE_NO": ["No se desplaza de lado (tanque)", "Cannot strafe (tank)"],
	"STAT_MOTORS": ["Motores: %d de %d permitidos", "Motors: %d of %d allowed"],
	"BTN_BACK": ["< Menú", "< Menu"],
	"BTN_RECOMMENDED": ["Kit recomendado", "Recommended kit"],
	"BTN_EMPTY_CART": ["Vaciar", "Empty"],
	"BTN_TO_TOURNAMENT": ["Ir al torneo >", "Go to the tournament >"],
	"CAT_CHASSIS": ["Chasis", "Chassis"],
	"CAT_MOTORS": ["Motores de tracción", "Drive motors"],
	"CAT_ELECTRONICS": ["Electrónica", "Electronics"],
	"CAT_LIFT": ["Elevador", "Lift"],
	"CAT_INTAKE": ["Garra e intake", "Claw and intake"],
	"CAT_SENSORS": ["Sensores", "Sensors"],
	"CAT_STRUCTURE": ["Estructura", "Structure"],
	"CAT_SPARES": ["Repuestos", "Spares"],
	"PART_CHASSIS_TANK": ["Chasis tanque", "Tank chassis"],
	"PART_DESC_CHASSIS_TANK": [
		"Barato y resistente. Solo avanza, retrocede y gira.",
		"Cheap and sturdy. Only drives forward, back and turns.",
	],
	"PART_CHASSIS_MECANUM": ["Kit de chasis mecanum", "Mecanum chassis kit"],
	"PART_DESC_CHASSIS_MECANUM": [
		"Ruedas mecanum: se desplaza de lado. Más caro.",
		"Mecanum wheels: strafes sideways. More expensive.",
	],
	"PART_MOTOR_HD": ["Motor HD 300 rpm", "HD motor 300 rpm"],
	"PART_DESC_MOTOR_HD": ["Motor de tracción estándar. Se necesitan 4.", "Standard drive motor. You need 4."],
	"PART_MOTOR_FAST": ["Motor 435 rpm", "435 rpm motor"],
	"PART_DESC_MOTOR_FAST": [
		"Más velocidad punta, arranca un poco más lento.",
		"Higher top speed, slightly slower to accelerate.",
	],
	"PART_CONTROL_HUB": ["Hub de control", "Control hub"],
	"PART_DESC_CONTROL_HUB": [
		"El cerebro del robot. Obligatorio. 4 puertos de motor.",
		"The robot's brain. Required. 4 motor ports.",
	],
	"PART_EXPANSION_HUB": ["Hub de expansión", "Expansion hub"],
	"PART_DESC_EXPANSION_HUB": [
		"4 puertos de motor más. Necesario para el motor del elevador.",
		"4 more motor ports. Needed for the lift motor.",
	],
	"PART_BATTERY": ["Batería 12 V", "12 V battery"],
	"PART_DESC_BATTERY": [
		"Obligatoria. Las de sobra sirven de repuesto entre matches.",
		"Required. Extras are spares between matches.",
	],
	"PART_SWITCH": ["Interruptor principal", "Main power switch"],
	"PART_DESC_SWITCH": ["Obligatorio para pasar la inspección.", "Required to pass inspection."],
	"PART_SLIDE_2": ["Corredera lineal de 2 etapas", "2-stage linear slide"],
	"PART_DESC_SLIDE_2": ["Llega a la canasta baja (unos 85 cm).", "Reaches the low basket (about 85 cm)."],
	"PART_SLIDE_3": ["Corredera lineal de 3 etapas", "3-stage linear slide"],
	"PART_DESC_SLIDE_3": ["Llega a la canasta alta (unos 1.25 m).", "Reaches the high basket (about 1.25 m)."],
	"PART_LIFT_MOTOR": ["Motor del elevador", "Lift motor"],
	"PART_DESC_LIFT_MOTOR": ["Mueve la corredera. Con 2 sube más rápido.", "Drives the slide. Two make it faster."],
	"PART_CLAW": ["Garra con servo", "Servo claw"],
	"PART_DESC_CLAW": ["Toma una muestra a la vez. Sencilla.", "Grabs one sample at a time. Simple."],
	"PART_ACTIVE_INTAKE": ["Intake activo con rodillos", "Active roller intake"],
	"PART_DESC_ACTIVE_INTAKE": ["Más alcance para tomar muestras.", "More reach for grabbing samples."],
	"PART_ODOMETRY": ["Odometría de 3 ruedas", "3-wheel odometry"],
	"PART_DESC_ODOMETRY": [
		"El autónomo sabe dónde está: casi no se desvía.",
		"The autonomous knows where it is: barely drifts.",
	],
	"PART_CHANNEL": ["Paquete de perfiles", "Channel pack"],
	"PART_DESC_CHANNEL": ["Refuerza la estructura (aguanta más golpes).", "Reinforces the frame (takes more hits)."],
	"PART_SPARE_SERVO": ["Servo de repuesto", "Spare servo"],
	"PART_DESC_SPARE_SERVO": ["Para cambiarlo en el pit si se quema.", "To swap in the pit if one burns out."],
	"PROG_TITLE": ["Taller de programación · Autónomo", "Programming workshop · Autonomous"],
	"PROG_STATUS": ["Prueba: %.1f s de %.0f s · Puntos: %d", "Test: %.1f s of %.0f s · Points: %d"],
	"PROG_HAT": ["Al empezar el autónomo (30 s)", "When the autonomous starts (30 s)"],
	"PROG_DROP_HINT": ["Arrastra bloques aquí o haz clic en ellos", "Drag blocks here or click them"],
	"PROG_PALETTE": ["Bloques", "Blocks"],
	"PROG_PALETTE_HINT": [
		"Arrastra un bloque al programa o haz clic para añadirlo al final.",
		"Drag a block into the program or click to add it at the end.",
	],
	"PROG_PROGRAM": ["Tu programa", "Your program"],
	"PROG_PREVIEW": ["Campo de práctica", "Practice field"],
	"PROG_TANK_WARNING": [
		"Tu robot es tanque: los bloques de desplazamiento lateral se saltan.",
		"Your robot is a tank: strafe blocks are skipped.",
	],
	"BTN_EXAMPLE": ["Ejemplo", "Example"],
	"BTN_CLEAR": ["Borrar todo", "Clear"],
	"BTN_TEST": ["Probar", "Test"],
	"BTN_RESET": ["Reiniciar", "Reset"],
	"BTN_USE_IN_MATCH": ["Usar en el match >", "Use in the match >"],
	"CAT_BLOCK_MOVE": ["Movimiento", "Movement"],
	"CAT_BLOCK_MECH": ["Mecanismos", "Mechanisms"],
	"CAT_BLOCK_CONTROL": ["Control", "Control"],
	"BLOCK_FORWARD": ["Avanzar", "Drive forward"],
	"BLOCK_BACKWARD": ["Retroceder", "Drive backward"],
	"BLOCK_STRAFE_LEFT": ["Desplazar a la izquierda", "Strafe left"],
	"BLOCK_STRAFE_RIGHT": ["Desplazar a la derecha", "Strafe right"],
	"BLOCK_TURN_LEFT": ["Girar a la izquierda", "Turn left"],
	"BLOCK_TURN_RIGHT": ["Girar a la derecha", "Turn right"],
	"BLOCK_LIFT": ["Elevador a", "Lift to"],
	"BLOCK_INTAKE": ["Recoger muestra", "Pick up sample"],
	"BLOCK_RELEASE": ["Soltar muestra", "Release sample"],
	"BLOCK_WAIT": ["Esperar", "Wait"],
	"LIFT_DOWN": ["abajo", "down"],
	"LIFT_LOW": ["canasta baja", "low basket"],
	"LIFT_HIGH": ["canasta alta", "high basket"],
	"ROLE_NOTE_PROGRAMMER": [
		"Eres el programador: tu autónomo corre en los primeros 30 s; después maneja tu compañero (IA)",
		"You're the programmer: your autonomous runs for 30 s; then your teammate (AI) drives",
	],
	"ROLE_NOTE_MECHANIC": [
		"Eres el mecánico: el robot que armaste compite; lo maneja tu compañero (IA)",
		"You're the mechanic: the robot you built competes; your teammate (AI) drives it",
	],
	"MENU_TITLE": ["ROBOTS DE TEMPORADA", "ROBOT SEASON"],
	"MENU_SUBTITLE": [
		"Temporada 1 · ABISAL · Elige tu rol para esta temporada",
		"Season 1 · ABISAL · Pick your role for this season",
	],
	"ROLE_MECHANIC": ["Mecánico", "Mechanic"],
	"ROLE_PROGRAMMER": ["Programador", "Programmer"],
	"ROLE_MARKETING": ["Marketing", "Marketing"],
	"ROLE_DRIVER": ["Driver", "Driver"],
	"ROLE_HUMAN_PLAYER": ["Human player", "Human player"],
	"ROLE_DESC_MECHANIC": [
		"Diseña y arma el robot; entre matches lo reparas en el pit.",
		"Design and build the robot; fix it in the pit between matches.",
	],
	"ROLE_DESC_PROGRAMMER": [
		"Programa el autónomo y ajusta el control del robot.",
		"Program the autonomous and tune the robot's controls.",
	],
	"ROLE_DESC_MARKETING": [
		"Consigue patrocinios, arma el portafolio y habla con los jueces.",
		"Win sponsors, build the portfolio and talk to the judges.",
	],
	"ROLE_DESC_DRIVER": [
		"Manejas el robot en cada match desde la estación del driver.",
		"Drive the robot in every match from the driver station.",
	],
	"ROLE_DESC_HUMAN_PLAYER": [
		"Enganchas clips y entregas especímenes desde la zona de observación.",
		"Clip samples into specimens from the observation zone.",
	],
	"ROLE_PLAY": ["Jugar", "Play"],
	"ROLE_SOON": ["Próximamente", "Coming soon"],
	"MENU_FOOTER": [
		"Borrador 1 · Jugables: mecánico, programador y driver · L: idioma",
		"Draft 1 · Playable: mechanic, programmer and driver · L: language",
	],
	"TELEOP_POINTS": ["Manual: %d", "Teleop: %d"],
}


func _ready() -> void:
	for i in SUPPORTED.size():
		var translation := Translation.new()
		translation.locale = SUPPORTED[i]
		for key: String in MESSAGES:
			var texts: Array = MESSAGES[key]
			translation.add_message(key, texts[i])
		TranslationServer.add_translation(translation)
	var os_lang := OS.get_locale_language()
	TranslationServer.set_locale("es" if os_lang == "es" else "en")


func toggle_language() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	TranslationServer.set_locale("en" if current == "es" else "es")
