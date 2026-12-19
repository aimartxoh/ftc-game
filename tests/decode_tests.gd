extends RefCounted
## Temporada 2 (CIFRA, basada en DECODE 2025-26): reglas puras y medidas del campo.

var r: SceneTree


func _init(runner: SceneTree) -> void:
	r = runner


## Puntos de la tabla 10-2 del manual de DECODE.
func test_decode_points() -> bool:
	var p := DecodeRules.POINTS
	r.check_eq([p["leave"], p["classified"], p["overflow"], p["depot"], p["pattern"]], [3, 3, 1, 1, 2], "puntos")
	r.check_eq([p["base_partial"], p["base_full"], p["base_both"]], [5, 10, 10], "base")
	r.check_eq(DecodeRules.motif_for_tag(22), "PGP", "AprilTag 22 = PGP")
	r.check_eq(DecodeRules.ramp_colors("GPP"), "GPPGPPGPP", "el MOTIF se repite 3 veces en la rampa")
	return true


## La rampa guarda 9; la décima es OVERFLOW. El patrón cuenta 2 por posición que coincide.
func test_decode_ramp_and_pattern() -> bool:
	r.check_eq(DecodeRules.classify(8), "classified", "cabe la novena")
	r.check_eq(DecodeRules.classify(9), "overflow", "la décima rebosa")
	r.check_eq(DecodeRules.pattern_points("GPPGPPGPP", "GPP"), 18, "rampa perfecta = 18")
	r.check_eq(DecodeRules.pattern_points("PPG", "GPP"), 2, "solo coincide la del medio")
	r.check_eq(DecodeRules.pattern_points("", "PPG"), 0, "rampa vacía")
	return true


## Base: completa si todo el chasis cabe en el cuadro de 18 in, parcial si toca; los dos = +10.
func test_decode_base_and_rp() -> bool:
	var red := FieldSpec.Alliance.RED
	var c := DecodeSpec.base_center(red)
	var half := 0.2
	r.check_eq(DecodeRules.base_state(c, red, half), "full", "centrado = completa")
	r.check_eq(DecodeRules.base_state(c + Vector3(0.3, 0, 0), red, half), "partial", "a medias = parcial")
	r.check_eq(DecodeRules.base_state(Vector3.ZERO, red, half), "", "lejos = nada")
	r.check_eq(DecodeRules.base_events(["full", "full"]), ["base_full", "base_full", "base_both"], "los dos")
	var rp := DecodeRules.ranking_points(
		{"won": 1, "movement": 16, "through_square": 40, "pattern": 10}, Tournament.Level.REGIONAL
	)
	r.check_eq(rp["total"], 5, "ganar 3 + MOVEMENT + GOAL")
	r.check(not rp["pattern"], "PATTERN pide 18 en un regional")
	var tie := DecodeRules.ranking_points({"won": 0, "pattern": 22}, Tournament.Level.WORLDS)
	r.check_eq(tie["total"], 2, "empate 1 + PATTERN")
	return true


## Medidas: cada portería en una esquina del fondo, rampa por el muro contrario, zonas en su lugar.
func test_decode_field_layout() -> bool:
	var red := FieldSpec.Alliance.RED
	var blue := FieldSpec.Alliance.BLUE
	r.check(DecodeSpec.goal_corner(red).z < 0 and DecodeSpec.goal_corner(blue).z > 0, "porterías cruzadas")
	r.check(DecodeSpec.goal_corner(red).x < 0, "al fondo (lejos del público)")
	r.check(DecodeSpec.loading_zone_center(red).z > 0 and DecodeSpec.loading_zone_center(red).x > 0,
		"zona de carga roja en la esquina del público, junto al área roja")
	var slot0 := DecodeSpec.ramp_slot(red, 0)
	var slot8 := DecodeSpec.ramp_slot(red, 8)
	r.check(slot8.y > slot0.y and slot8.x < slot0.x, "la rampa baja hacia la compuerta")
	r.check(slot8.x > DecodeSpec.ramp_start_x(), "las 9 caben en la rampa")
	r.check(DecodeSpec.in_launch_zone(Vector3(-1.0, 0, 0.2)), "el fondo es zona de lanzamiento")
	r.check(not DecodeSpec.in_launch_zone(Vector3(0.5, 0, 1.2)), "a media cancha de lado, no")
	r.check(DecodeSpec.in_launch_zone(Vector3(1.7, 0, 0.0)), "el triángulo chico del público, sí")
	r.check_eq(DecodeSpec.spike_centers(red).size(), 3, "3 marcas por lado")
	r.check_eq(DecodeSpec.PURPLE_ARTIFACTS + DecodeSpec.GREEN_ARTIFACTS, 36, "36 pelotas")
	return true
