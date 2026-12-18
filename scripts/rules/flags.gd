class_name Flags
extends RefCounted
## Banderas de los equipos en el Mundial (pedido del usuario, 2026-12-18: en las finales
## internacionales cada equipo representa a su país). Banderas de flag-icons (MIT).

## Países y su peso aproximado en un Mundial de FTC (muchos de EUA; el resto de varios países).
## Es una mezcla inventada para el juego, no la lista real de ningún año.
const WEIGHTS := {
	"us": 36, "mx": 6, "ca": 5, "cn": 5, "ro": 4, "br": 4, "tw": 3, "es": 3, "in": 3, "il": 2, "eg": 2,
	"ng": 2, "kz": 2, "cy": 2, "gb": 2, "au": 2, "cl": 2, "co": 2, "de": 1, "nl": 1, "pe": 1, "jp": 1,
	"kr": 1, "ly": 1, "za": 1, "ma": 1, "vn": 1, "gt": 1,
}
const NAMES := {
	"us": "Estados Unidos", "mx": "México", "ca": "Canadá", "cn": "China", "ro": "Rumania", "br": "Brasil",
	"tw": "Taiwán", "es": "España", "in": "India", "il": "Israel", "eg": "Egipto", "ng": "Nigeria",
	"kz": "Kazajistán", "cy": "Chipre", "gb": "Reino Unido", "au": "Australia", "cl": "Chile",
	"co": "Colombia", "de": "Alemania", "nl": "Países Bajos", "pe": "Perú", "jp": "Japón",
	"kr": "Corea del Sur", "ly": "Libia", "za": "Sudáfrica", "ma": "Marruecos", "vn": "Vietnam",
	"gt": "Guatemala",
}


static func pick(rng: RandomNumberGenerator) -> String:
	var total := 0
	for code: String in WEIGHTS:
		total += int(WEIGHTS[code])
	var roll := rng.randi_range(1, total)
	for code: String in WEIGHTS:
		roll -= int(WEIGHTS[code])
		if roll <= 0:
			return code
	return "us"


static func texture(code: String) -> Texture2D:
	var path := "res://assets/flags/%s.svg" % code
	return load(path) as Texture2D if not code.is_empty() and ResourceLoader.exists(path) else null


## Bandera chica para poner junto al número del equipo (vacía si no tiene país).
static func icon(code: String, height := 16.0) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture(code)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(height * 4.0 / 3.0, height)
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.tooltip_text = String(NAMES.get(code, code.to_upper()))
	rect.mouse_filter = Control.MOUSE_FILTER_PASS
	return rect
