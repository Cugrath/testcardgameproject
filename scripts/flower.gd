class_name Flower
extends Node3D

# Gardening-school jump pad upgrade. Acts as a regular jump pad. Visually
# 1×1 footprint with a 3×3 petal halo so the player can find it at a glance.
# Joins the "plant" group so Sprinkler / future water sources can target it.
#
# Plant requires Soil to fully activate — the cell is checked at setup. If
# Soil is present the flower can be Watered (apply_water boosts launch
# velocity for WATER_BUFF_DURATION seconds). Without Soil it still works as
# a vanilla jump pad — we don't punish the player for placement order.

const BASE_LAUNCH: float = 21.0
const WATERED_LAUNCH: float = 33.0
# Watered plants stay buffed for the rest of the fight (per design). Use a
# sentinel value the Sprinkler can refresh against without the buff ever
# countdown ticking it back down.
const WATER_BUFF_DURATION: float = INF
# 3x3 cell footprint = 9m diameter circular jump pad (cells are 3m wide
# after the 1.5x scale). Petals ring the outer edge; center disc + jump pad
# collision span the full footprint so the player bounces from anywhere
# inside the 3x3 area.
const FOOTPRINT_RADIUS: float = 4.2
const PETAL_RADIUS: float = 3.75
const PETAL_COUNT: int = 8
const CENTER_DISC_RADIUS: float = 1.5
const PETAL_SPHERE_RADIUS: float = 0.825

const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")

var _jump_pad: Area3D
var _watered_remaining: float = 0.0
var _on_soil: bool = false
var _petal_meshes: Array[MeshInstance3D] = []
var _petal_default_color: Color = Color(1.0, 0.55, 0.85)
var _petal_watered_color: Color = Color(0.55, 0.85, 1.0)


func setup(soil_present: bool = false) -> void:
	_on_soil = soil_present
	add_to_group("plant")
	_build_visuals()
	_build_jump_pad()


func _build_visuals() -> void:
	# Stem — short stub centered under the disc; visually-only.
	var stem := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.15
	sm.bottom_radius = 0.15
	sm.height = 0.6
	stem.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.20, 0.55, 0.25)
	stem.material_override = smat
	stem.position = Vector3(0, 0.3, 0)
	add_child(stem)
	# Center disc — wide jump-pad surface filling the inner 3x3 footprint.
	var center := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = CENTER_DISC_RADIUS
	disc.bottom_radius = CENTER_DISC_RADIUS
	disc.height = 0.15
	center.mesh = disc
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 0.85, 0.35)
	cmat.emission_enabled = true
	cmat.emission = Color(1.0, 0.85, 0.35)
	cmat.emission_energy_multiplier = 0.8
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	center.material_override = cmat
	center.position = Vector3(0, 0.675, 0)
	add_child(center)
	# Petals ring the outer edge of the 3x3 footprint.
	for i in PETAL_COUNT:
		var angle: float = TAU * float(i) / float(PETAL_COUNT)
		var petal := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = PETAL_SPHERE_RADIUS
		sphere.height = PETAL_SPHERE_RADIUS * 1.3
		petal.mesh = sphere
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = _petal_default_color
		pmat.emission_enabled = true
		pmat.emission = _petal_default_color
		pmat.emission_energy_multiplier = 0.4
		petal.material_override = pmat
		petal.position = Vector3(cos(angle) * PETAL_RADIUS, 0.675, sin(angle) * PETAL_RADIUS)
		add_child(petal)
		_petal_meshes.append(petal)


# Override the default JumpPad scene's collision to span the full 3x3
# footprint. Each shape resource is freshly created (vs. modifying the
# .tscn's shared sub_resource) so other JumpPad instances in the scene stay
# at their original 1x1 size. The default cyan-ring mesh is hidden — the
# flower's own petals + center disc are the visuals.
func _build_jump_pad() -> void:
	_jump_pad = JUMP_PAD_SCENE.instantiate()
	_jump_pad.position = Vector3(0, 0, 0)
	if "launch_velocity" in _jump_pad:
		_jump_pad.launch_velocity = BASE_LAUNCH
	# Bigger collision: 3x3 cell box centered on the pad, kept thin vertically.
	var col := _jump_pad.get_node_or_null("Collision")
	if col is CollisionShape3D:
		var box := BoxShape3D.new()
		box.size = Vector3(FOOTPRINT_RADIUS * 2.0, 0.4, FOOTPRINT_RADIUS * 2.0)
		(col as CollisionShape3D).shape = box
	var mesh_node := _jump_pad.get_node_or_null("Mesh")
	if mesh_node is MeshInstance3D:
		(mesh_node as MeshInstance3D).visible = false
	add_child(_jump_pad)


# Called by Sprinkler / future water sources. Boosts the flower's launch
# velocity for the next WATER_BUFF_DURATION seconds. Only effective if the
# flower was placed on Soil.
func apply_water() -> void:
	if not _on_soil:
		return
	_watered_remaining = WATER_BUFF_DURATION
	if _jump_pad != null and "launch_velocity" in _jump_pad:
		_jump_pad.launch_velocity = WATERED_LAUNCH
	_recolor_petals(_petal_watered_color)


func _process(delta: float) -> void:
	# Watered = rest-of-fight, so the timer is INF and the countdown branch
	# is dead code. Keep the block trivially cheap (early return) so the
	# behaviour matches the per-frame contract on other plant cards.
	if _watered_remaining <= 0.0 or _watered_remaining == INF:
		return
	_watered_remaining -= delta
	if _watered_remaining <= 0.0:
		if _jump_pad != null and "launch_velocity" in _jump_pad:
			_jump_pad.launch_velocity = BASE_LAUNCH
		_recolor_petals(_petal_default_color)


func _recolor_petals(c: Color) -> void:
	for petal in _petal_meshes:
		var mat := petal.material_override as StandardMaterial3D
		if mat != null:
			mat.albedo_color = c
			mat.emission = c
