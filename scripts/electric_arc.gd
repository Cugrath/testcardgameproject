class_name ElectricArc
extends Node3D

# A flickering electric arc rendered between two world points. The arc is a
# zigzag chain of small box segments whose midpoint jitters every frame, with
# a cyan glow tint. Used by Generator (and later, any electrify visual).
#
# Usage: instantiate, parent under any node, call update_endpoints(a, b) every
# frame the arc should be visible. Hide via `visible = false` (no need to
# free + re-create). On removal, queue_free.

const SEGMENT_COUNT: int = 6
const ARC_THICKNESS: float = 0.06
const ARC_JITTER: float = 0.18
const ARC_COLOR := Color(0.65, 0.95, 1.0)

var _segments: Array[MeshInstance3D] = []


func _ready() -> void:
	for i in SEGMENT_COUNT:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(ARC_THICKNESS, ARC_THICKNESS, 1.0)
		m.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = ARC_COLOR
		mat.emission_enabled = true
		mat.emission = ARC_COLOR
		mat.emission_energy_multiplier = 3.0
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.85
		m.material_override = mat
		add_child(m)
		_segments.append(m)


# Recompute the arc's segment positions/orientations between `a` and `b`.
# Call once per frame while the arc should be visible. Each segment connects
# two consecutive points along the zigzag path; the path is jittered with a
# fresh random offset per call so the arc visually crackles.
func update_endpoints(a: Vector3, b: Vector3) -> void:
	if _segments.is_empty():
		return
	var n: int = SEGMENT_COUNT
	var prev: Vector3 = a
	for i in n:
		var t: float = float(i + 1) / float(n)
		var base: Vector3 = a.lerp(b, t)
		var jitter := Vector3(
			randf_range(-ARC_JITTER, ARC_JITTER),
			randf_range(-ARC_JITTER, ARC_JITTER),
			randf_range(-ARC_JITTER, ARC_JITTER)
		)
		var here: Vector3 = b if i == n - 1 else base + jitter
		_orient_segment(_segments[i], prev, here)
		prev = here


func _orient_segment(seg: MeshInstance3D, p0: Vector3, p1: Vector3) -> void:
	var mid: Vector3 = (p0 + p1) * 0.5
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length < 0.001:
		seg.visible = false
		return
	seg.visible = true
	seg.global_position = mid
	# Default forward is -Z. Rotate the segment's -Z axis to align with `diff`.
	# Use look_at with an UP fallback if diff is vertical.
	var up: Vector3 = Vector3.UP
	if abs(diff.normalized().dot(up)) > 0.99:
		up = Vector3.RIGHT
	seg.look_at(p1, up)
	seg.scale = Vector3(1.0, 1.0, length)
