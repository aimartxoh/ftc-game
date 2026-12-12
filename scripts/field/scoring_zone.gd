class_name ScoringZone
extends Area3D
## Zona que detecta muestras (canastas, zona de red) o robots (estacionar, ascenso).
## Lleva la cuenta de cuánto tiempo lleva cada cuerpo dentro.

var event := ""
var alliance: FieldSpec.Alliance = FieldSpec.Alliance.RED
var _time_inside: Dictionary[Node3D, float] = {}


static func create(
	zone_event: String, zone_alliance: FieldSpec.Alliance, shape: Shape3D, detects_mask: int
) -> ScoringZone:
	var zone := ScoringZone.new()
	zone.event = zone_event
	zone.alliance = zone_alliance
	zone.name = "%s_%s" % [zone_event, FieldSpec.Alliance.keys()[zone_alliance].to_lower()]
	zone.collision_layer = 0
	zone.collision_mask = detects_mask
	zone.monitorable = false
	var collision := CollisionShape3D.new()
	collision.shape = shape
	zone.add_child(collision)
	return zone


func _ready() -> void:
	body_entered.connect(func(body: Node3D) -> void: _time_inside[body] = 0.0)
	body_exited.connect(func(body: Node3D) -> void: _time_inside.erase(body))


func _physics_process(delta: float) -> void:
	for body: Node3D in _time_inside.keys():
		if not is_instance_valid(body):
			_time_inside.erase(body)
			continue
		_time_inside[body] += delta


## Muestras que llevan al menos `min_seconds` dentro, sueltas y sin puntuar.
func settled_samples(min_seconds: float) -> Array[GameSample]:
	var result: Array[GameSample] = []
	for body: Node3D in _time_inside:
		var sample := body as GameSample
		if sample and not sample.held and not sample.scored and _time_inside[body] >= min_seconds:
			result.append(sample)
	return result


func contains(body: Node3D) -> bool:
	return _time_inside.has(body)
