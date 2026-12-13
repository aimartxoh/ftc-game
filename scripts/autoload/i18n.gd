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
		+ " · E/Q estirar/recoger brazo (bajarlo sobre la barra cuelga el espécimen)"
		+ " · Retroceso detener · C cámara · V pintura · L idioma · clic: mirar",
		"WASD move · left/right arrows turn · Space intake · F release · lower onto the bar to hang · up/down arrows lift"
		+ " · E/Q extend/retract arm"
		+ " · Backspace stop · C camera · V paint · L language · click: look",
	],
	"CONTROLS_PAD": [
		"Control: stick izq. mover · stick der. girar · A recoger · B soltar · RB/LB elevador"
		+ " · RT/LT estirar/recoger brazo · Back cámara · Y detener",
		"Gamepad: left stick move · right stick turn · A intake · B release · RB/LB lift"
		+ " · RT/LT extend/retract arm · Back camera · Y stop",
	],
	"FINAL_SCORE": ["Puntuación final", "Final score"],
	"RESTART": ["Enter / Start: ver resultados del evento", "Enter / Start: see the event results"],
	"EVENT_net_zone": ["Zona de red", "Net zone"],
	"EVENT_low_basket": ["Canasta baja", "Low basket"],
	"EVENT_high_basket": ["Canasta alta", "High basket"],
	"EVENT_low_chamber": ["Barra baja", "Low chamber"],
	"EVENT_high_chamber": ["Barra alta", "High chamber"],
	"EVENT_ascent_2": ["Ascenso nivel 2", "Level 2 ascent"],
	"EVENT_ascent_3": ["Ascenso nivel 3", "Level 3 ascent"],
	"EVENT_park": ["Estacionado", "Parked"],
	"EVENT_ascent_1": ["Ascenso nivel 1", "Level 1 ascent"],
	"AUTO_POINTS": ["Autónomo: %d", "Auto: %d"],
	"BTN_BACK": ["< Menú", "< Menu"],
	"PROG_TITLE": ["Paso 1 de 2 · Programa el autónomo", "Step 1 of 2 · Program the autonomous"],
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
	"BLOCK_RAISE_ARM": ["Subir brazo", "Raise arm"],
	"BLOCK_LOWER_ARM": ["Bajar brazo", "Lower arm"],
	"BLOCK_EXTEND_ARM": ["Estirar brazo a (cm)", "Extend arm to (cm)"],
	"BLOCK_INTAKE": ["Recoger muestra", "Pick up sample"],
	"BLOCK_RELEASE": ["Soltar muestra", "Release sample"],
	"BLOCK_WAIT": ["Esperar", "Wait"],
	"LIFT_DOWN": ["abajo", "down"],
	"LIFT_LOW": ["canasta baja", "low basket"],
	"LIFT_HIGH": ["canasta alta", "high basket"],
	"LIFT_CHAMBER_HIGH": ["barra alta", "high chamber"],
	"LIFT_CHAMBER_LOW": ["barra baja", "low chamber"],
	"LIFT_WALL": ["pared (especímenes)", "wall (specimens)"],
	"MENU_TITLE": ["ROBOTS DE TEMPORADA", "ROBOT SEASON"],
	"MENU_SUBTITLE": [
		"Temporadas · 3 regionales, nacional y mundial · Primero programas, luego manejas",
		"Seasons · 3 regionals, nationals and worlds · Program first, then drive",
	],
	"MENU_FOOTER": [
		"Borrador 1 · L: idioma",
		"Draft 1 · L: language",
	],
	"TELEOP_POINTS": ["Manual: %d", "Teleop: %d"],
	"MENU_START": ["Empezar temporada", "Start season"],
	"STEP_1_TITLE": ["1 · Programa el autónomo", "1 · Program the autonomous"],
	"STEP_1_DESC": [
		"Arma con bloques lo que hará tu robot solo en los primeros 30 s y pruébalo en el campo de práctica.",
		"Build with blocks what your robot does on its own in the first 30 s and test it on the practice field.",
	],
	"STEP_2_TITLE": ["2 · Compite como driver", "2 · Compete as the driver"],
	"STEP_2_DESC": [
		"Tu programa corre en el autónomo; después manejas el robot tú en los 2 minutos del periodo manual.",
		"Your program runs in the autonomous; then you drive the robot for the 2-minute teleop.",
	],
	"BTN_TO_MATCH": ["Ir al match como driver >", "Go to the match as driver >"],
	"PROG_NEED_BLOCK": [
		"Añade al menos un bloque: sin autónomo no se compite.",
		"Add at least one block: no autonomous, no match.",
	],
	"AUTO_NOTE_PROGRAM": ["Autónomo: corre el programa que armaste", "Autonomous: your block program is running"],
	"MENU_CONTINUE": ["Continuar temporada", "Continue season"],
	"SEASON_1_TITLE": ["Temporada 1 · %s", "Season 1 · %s"],
	"SEASON_2_TITLE": ["Temporada 2 · %s", "Season 2 · %s"],
	"SEASON_RULES": [
		"3 regionales: quedar entre los 4 primeros o ganar el Premio Autónomo da pase al nacional."
		+ " En el nacional, los 4 primeros van al mundial.",
		"3 regionals: a top-4 finish or the Autonomous Award earns a spot at nationals."
		+ " At nationals, the top 4 go to worlds.",
	],
	"EVENT_REGIONAL": ["Regional %d", "Regional %d"],
	"EVENT_NATIONAL": ["Nacional", "Nationals"],
	"EVENT_WORLDS": ["Mundial", "Worlds"],
	"EVENT_NONE": ["-", "-"],
	"EVENT_CURRENT": ["siguiente", "next"],
	"RESULT_PLACE": ["lugar %d de %d", "place %d of %d"],
	"RESULT_SCORE": ["Alianza roja: %d puntos (%d en el autónomo)", "Red alliance: %d points (%d in the autonomous)"],
	"RESULT_AWARD": ["Ganaron el Premio Autónomo", "You won the Autonomous Award"],
	"RESULT_ADVANCED": ["¡Clasificaron!", "You qualified!"],
	"RESULT_NOT_ADVANCED": ["No clasificaron en este evento", "You did not qualify at this event"],
	"SEASON_NEXT_EVENT": [
		"Siguiente evento: %s. Primero programa el autónomo; luego compites como driver.",
		"Next event: %s. Program the autonomous first, then compete as the driver.",
	],
	"SEASON_NOT_BUILT": ["El campo de %s todavía está en construcción.", "The %s field is still under construction."],
	"SEASON_OVER_WORLDS": ["Temporada terminada: llegaron al mundial.", "Season over: you made it to worlds."],
	"SEASON_OVER_OUT": [
		"Temporada terminada: no clasificaron más lejos.",
		"Season over: you did not advance further.",
	],
	"BTN_MENU": ["< Menú", "< Menu"],
	"BTN_BACK_SEASON": ["< Temporada", "< Season"],
	"BTN_RESET_SEASON": ["Reiniciar progreso", "Reset progress"],
	"BTN_PROGRAM_EVENT": ["Programar el autónomo >", "Program the autonomous >"],
	"BTN_NEXT_SEASON": ["Empezar la siguiente temporada >", "Start the next season >"],
	"BTN_COMING_SOON": ["Próximamente", "Coming soon"],
	"PHASE_STOPPED": ["DETENIDO", "STOPPED"],
	"MATCH_STOPPED": [
		"Match detenido (no cuenta) · Enter: volver a jugarlo",
		"Match stopped (does not count) · Enter: replay it",
	],
	"HINT_RAISE": ["Sube el brazo por encima de la barra", "Raise the arm above the bar"],
	"HINT_APPROACH": ["Acércate hasta tocar la barra", "Move in until you touch the bar"],
	"HINT_LOWER_HIGH": ["Baja el brazo para colgar en la barra alta", "Lower the arm to hang on the high bar"],
	"HINT_LOWER_LOW": ["Baja el brazo para colgar en la barra baja", "Lower the arm to hang on the low bar"],
	"HINT_GRAB": ["Espacio: tomar el espécimen", "Space: grab the specimen"],
	"HINT_WALL_HEIGHT": [
		"Pon la garra a la altura del clip (~0.19 m) y tócalo despacio",
		"Put the claw at clip height (~0.19 m) and touch it gently",
	],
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
