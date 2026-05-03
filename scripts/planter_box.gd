class_name PlanterBox
extends Node3D

# Gardening-school platform upgrade. Behaves as a regular Platform (walkable
# static box) and additionally marks every cell it covers as Soil — Plant
# cards spawned on a Soil cell get their full plant features (waterable
# buffs, etc.). Cells are reported back to fight_phase via mark_soil(cell).

const PLATFORM_THICK: float = 0.4
const PLATFORM_DEPTH: float = 3.0
const SOIL_COLOR := Color(0.42, 0.28, 0.18)
const RIM_COLOR := Color(0.55, 0.40, 0.25)


func setup(span: float = 2.0, soil_cells: Array = []) -> void:
	_build_box(span)
	# Defer the soil mark to next frame so fight_phase has finished its spawn
	# pass before queries land — keeps the order-of-operations loose for any
	# Plant cards spawning on the same wave.
	for c in soil_cells:
		_register_soil_cell(c)


func _build_box(span: float) -> void:
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(span, PLATFORM_THICK, PLATFORM_DEPTH)
	col.shape = box
	sb.add_child(col)
	# Box body — soil-tinted with a darker rim mesh on top so it reads as
	# "filled with dirt" rather than just a brown block.
	var body_mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(span, PLATFORM_THICK, PLATFORM_DEPTH)
	body_mesh.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = RIM_COLOR
	body_mesh.material_override = bmat
	sb.add_child(body_mesh)
	add_child(sb)
	var soil := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(span - 0.3, 0.09, PLATFORM_DEPTH - 0.3)
	soil.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = SOIL_COLOR
	smat.roughness = 1.0
	soil.material_override = smat
	soil.position = Vector3(0, PLATFORM_THICK * 0.5, 0)
	sb.add_child(soil)


func _register_soil_cell(cell: Vector2i) -> void:
	# Walk up the parent chain to find fight_phase (which owns the soil dict).
	var p: Node = self
	while p != null:
		if p.has_method("mark_soil"):
			p.mark_soil(cell)
			return
		p = p.get_parent()
