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


func can_score_for(alliance: FieldSpec.Alliance) -> bool:
	return color == FieldSpec.SampleColor.YELLOW or color == FieldSpec.sample_color_for(alliance)
