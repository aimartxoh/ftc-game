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
		"WASD mover · Q/E girar · Espacio recoger · F soltar · ↑/↓ elevador · C cámara · L idioma · clic: mirar con el ratón",
		"WASD move · Q/E turn · Space intake · F release · ↑/↓ lift · C camera · L language · click: mouse look",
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
