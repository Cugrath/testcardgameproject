class_name PaintCan
extends Node3D

# Decor-school jump pad upgrade. Acts as a regular jump pad. When the player
# jumps off it, releases a Purple Paint splatter:
#   - Spawns a PaintSurface (damaging slow zone) on the floor under the pad.
#   - Applies the PURPLE_PAINT status to enemies in nearby radius (inflicts
#     the slow even before they walk through the puddle).
#
# Cooldown is intentionally absent — the player can re-trigger every jump.
# Paint surfaces stack visually if jumped in quick succession; they all fade
# out on their own.

const PAINT_RELEASE_RADIUS: float = 6.0
# 3x3 cell coverage centered on the can — adjacent + diagonal cells get a
# paint surface each (9 surfaces total). Cell pitch matches fight_phase's
# CELL_SIZE (3m post-1.5x scale) so the puddles align with the grid.
const PAINT_CELL_PITCH: float = 3.0

const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")
const PAINT_SURFACE_SCRIPT := preload("res://scripts/paint_surface.gd")

var _jump_pad: Area3D
# Source card's paint color (1=Purple, 2=Gold, 3=Red). Set by fight_phase from
# the card's stored paint_color before the can spawns. Defaults to Purple so
# legacy/unset cards still work.
var _paint_color: int = CardData.PaintColor.PURPLE


func setup(paint_color: int = CardData.PaintColor.PURPLE) -> void:
	_paint_color = paint_color
	if _paint_color == CardData.PaintColor.UNSET:
		_paint_color = CardData.PaintColor.PURPLE
	_build_visuals()
	_build_jump_pad()


func _build_visuals() -> void:
	# Paint can — a short cylinder with a purple band.
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.675
	cyl.bottom_radius = 0.675
	cyl.height = 1.05
	body.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.85, 0.88)
	mat.metallic = 0.6
	body.material_override = mat
	body.position = Vector3(0, 0.525, 0)
	add_child(body)
	var band := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.69
	bcyl.bottom_radius = 0.69
	bcyl.height = 0.27
	band.mesh = bcyl
	var paint_color_rgb: Color = StatusEffects.color_for_paint_choice(_paint_color)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = paint_color_rgb
	bmat.emission_enabled = true
	bmat.emission = paint_color_rgb
	bmat.emission_energy_multiplier = 1.0
	band.material_override = bmat
	band.position = Vector3(0, 0.6, 0)
	add_child(band)


func _build_jump_pad() -> void:
	_jump_pad = JUMP_PAD_SCENE.instantiate()
	_jump_pad.position = Vector3(0, 0, 0)
	# Hide the default cyan ring — paint can has its own visuals.
	var mesh_node := _jump_pad.get_node_or_null("Mesh")
	if mesh_node is MeshInstance3D:
		(mesh_node as MeshInstance3D).visible = false
	add_child(_jump_pad)
	_jump_pad.player_jumped.connect(_on_player_jumped)


func _on_player_jumped(_body: Node) -> void:
	_release_paint()


func _release_paint() -> void:
	# 3x3 cell coverage — one PaintSurface per adjacent + diagonal cell, plus
	# the center cell under the can. Surfaces parented to the scene root so
	# they persist if this PaintCan is somehow freed mid-fight.
	# PaintSurface extends Area3D — must instantiate via PaintSurface.new()
	# so the body_entered / get_overlapping_bodies machinery actually exists.
	var parent := get_parent()
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var ps := PaintSurface.new()
			ps.paint_color = _paint_color
			parent.add_child(ps)
			ps.global_position = global_position + Vector3(
				float(dx) * PAINT_CELL_PITCH,
				0.05,
				float(dz) * PAINT_CELL_PITCH
			)
	# Apply the paint status to enemies in release radius — the puddles still
	# damage on overlap, but the status sticks even if they wander out.
	var origin: Vector3 = global_position
	var status_kind: int = StatusEffects.status_for_paint_color(_paint_color)
	for h in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(h) or not (h is Node3D):
			continue
		if h.has_method("is_dead") and h.is_dead():
			continue
		var d: float = origin.distance_to((h as Node3D).global_position)
		if d <= PAINT_RELEASE_RADIUS and h.has_method("apply_status"):
			h.apply_status(status_kind)
