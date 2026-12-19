class_name GameSample
extends RigidBody3D
## Una muestra (3.5 × 1.5 × 1.5 in). Se crea por código con GameSample.create().

const COLORS := {
	FieldSpec.SampleColor.YELLOW: Color(0.95, 0.78, 0.15),
	FieldSpec.SampleColor.RED: Color(0.85, 0.18, 0.15),
	FieldSpec.SampleColor.BLUE: Color(0.15, 0.35, 0.85),
}

var color: FieldSpec.SampleColor = FieldSpec.SampleColor.YELLOW
## Ya sumó puntos; no puede volver a puntuar.
var scored := false
## La sujeta un robot ahora mismo.
var held := false
## Tiene clip (la convirtió el human player): se cuelga en las barras del sumergible.
var is_specimen := false
## Colgada en una barra.
var hung := false
## Último robot que la soltó o la colgó (para los comentaristas).
var last_robot: Node = null
## Colgado en la pared de la zona de observación por el human player (espera a un robot).
var on_wall := false


static func create(sample_color: FieldSpec.SampleColor, material: Material) -> GameSample:
	var sample := GameSample.new()
	sample.color = sample_color
	sample.mass = FieldSpec.SAMPLE_MASS
	sample.collision_layer = 4
	sample.collision_mask = 1 | 2 | 4
	sample.continuous_cd = true
	sample.add_to_group("samples")

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FieldSpec.SAMPLE_SIZE
	shape.shape = box
	sample.add_child(shape)

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = FieldSpec.SAMPLE_SIZE
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	sample.add_child(mesh_instance)
	return sample


## El human player le pone el clip: una pinza gris encima de la muestra.
## En la garra la muestra no choca con nada: es un cuerpo que se teletransporta cada frame y,
## en Jolt, eso "barre" su camino y lanzaba muestras y robots (un robot salía disparado a 2 m/s
## contra el muro y quedaba fuera del campo).
func set_carried(carried: bool) -> void:
	collision_layer = 0 if carried else 4
	collision_mask = 0 if carried else 1 | 2 | 4


func make_specimen() -> void:
	if is_specimen:
		return
	is_specimen = true
	var clip := MeshInstance3D.new()
	clip.name = "Clip"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(FieldSpec.SAMPLE_SIZE.x * 0.45, 0.012, FieldSpec.SAMPLE_SIZE.z * 1.15)
	clip.mesh = mesh
	clip.position = Vector3(0, FieldSpec.SAMPLE_SIZE.y * 0.5 + 0.006, 0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.82, 0.84, 0.88)
	material.metallic = 0.4
	material.roughness = 0.35
	clip.material_override = material
	add_child(clip)


func can_score_for(alliance: FieldSpec.Alliance) -> bool:
	return color == FieldSpec.SampleColor.YELLOW or color == FieldSpec.sample_color_for(alliance)
