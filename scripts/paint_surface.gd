class_name PaintSurface
extends Area3D

# Painted surface patch. Currently only Purple paint exists (placed by Paint
# Can on player jump). On spawn it raycasts down to find the floor (or wall,
# if the spawner aimed it at one) and conforms to the surface — sits flush
# with the geometry, oriented so the disc lies on the surface even on slopes.
#
# Mechanics:
#   - Periodically applies the PURPLE_PAINT status to overlapping enemies.
#     The status carries the slow effect; the apply-damage table in
#     StatusEffects.APPLY_DAMAGE deals the one-shot damage on the FRESH
#     apply only — re-applying while the status is still active just
#     refreshes the timer with no extra damage. Keeps the puddle from
#     grinding enemies down with a per-tick DoT.
#
# Color is exposed so future paint cards can use other colors. For now only
# purple is wired (PURPLE_PAINT status).

const PURPLE := Color(0.65, 0.30, 0.95)
const GOLD := Color(1.00, 0.85, 0.30)
const RED := Color(0.95, 0.25, 0.30)

const LIFETIME: float = 8.0
const APPLY_INTERVAL: float = 0.5
const DEFAULT_RADIUS: float = 2.4
const HEIGHT: float = 0.04
const TRIGGER_HEIGHT: float = 2.4  # tall trigger so jumping enemies still count
const FADE_TIME: float = 1.0
const SURFACE_OFFSET: float = 0.02  # nudge above the surface to avoid z-fight

# CardData.PaintColor (1=Purple, 2=Gold, 3=Red). Drives the disc tint AND the
# status applied to overlapping enemies. Set via setup() before the surface
# enters the tree; defaults to Purple to preserve old call sites.
@export var paint_color: int = CardData.PaintColor.PURPLE
@export var color: Color = PURPLE
# Allow per-spawn radius scaling (e.g. spray paint shrinks the puddle when
# the player is close to the surface). Defaults to DEFAULT_RADIUS.
@export var radius: float = DEFAULT_RADIUS
# When true, _ready skips the downward raycast conform pass and uses the
# manually-set transform (used by spray paint where we already know the hit
# point + normal from the firing raycast).
var _skip_conform: bool = false
# Optional pre-set normal for manual orient mode. Defaults to UP.
var _manual_normal: Vector3 = Vector3.UP

var _t: float = 0.0
var _apply_timer: float = 0.0
var _fading: bool = false
var _mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("paint_surface")
	collision_layer = 0
	collision_mask = 1
	# Deferred — Area3D refuses live property writes while the physics server
	# is mid-signal, and PaintCan spawns these from inside a body_entered
	# handler. monitoring defaults to true so we only need to flip monitorable.
	set_deferred("monitorable", false)
	# Orientation + group membership are deferred to the next frame so callers
	# that call setup() / setup_at_hit() AFTER add_child still get their
	# choices honored. Without this, the manual-orient path (Spray Paint hit
	# normal) would lose the rotation because _ready already ran the
	# downward-conform path.
	call_deferred("_finalize_orientation")
	_build_visuals()


# Runs one frame after _ready (deferred), giving spawners a chance to set
# `paint_color`, `radius`, and either `_skip_conform` + `_manual_normal` (via
# setup_at_hit) or nothing (the conform path). Centralizes init so order of
# operations in the spawner doesn't matter.
func _finalize_orientation() -> void:
	color = StatusEffects.color_for_paint_choice(paint_color)
	# Late-binding the group join too — paint_color may have changed between
	# _ready and now (Spray Paint stamps its color via setup_at_hit).
	if paint_color == CardData.PaintColor.RED and not is_in_group("red_paint_surface"):
		add_to_group("red_paint_surface")
	# Resize the disc + collision to match the (possibly updated) radius.
	_apply_radius_to_visuals()
	# Repaint the disc material — _build_visuals ran in _ready with the
	# default color (Purple), so without this the puddle would never match
	# the picked paint color.
	if _mat != null:
		_mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
		_mat.emission = color
	if _skip_conform:
		_apply_manual_orient()
	else:
		_conform_to_surface()


# Re-applies the disc + cylinder collision sizing using the current `radius`.
# Cheap — only the two shape resources need updating.
func _apply_radius_to_visuals() -> void:
	for child in get_children():
		if child is CollisionShape3D:
			var s = child.shape
			if s is CylinderShape3D:
				(s as CylinderShape3D).radius = radius
		elif child is MeshInstance3D:
			var m = child.mesh
			if m is CylinderMesh:
				(m as CylinderMesh).top_radius = radius
				(m as CylinderMesh).bottom_radius = radius


# Generic spawner setup. `pc` = PaintColor enum; optional `r` overrides
# DEFAULT_RADIUS. PaintCan + AoE spawners use this; Spray Paint uses
# setup_at_hit() for surface-aware placement.
func setup(pc: int, r: float = DEFAULT_RADIUS) -> void:
	paint_color = pc
	radius = r


# Spray Paint spawn path — caller already raycast and hit a wall/floor; pass
# the hit position + normal and we'll align flush instead of doing our own
# downward raycast (which would miss for wall hits anyway).
func setup_at_hit(pc: int, r: float, hit_pos: Vector3, hit_normal: Vector3) -> void:
	paint_color = pc
	radius = r
	global_position = hit_pos
	_manual_normal = hit_normal if hit_normal.length_squared() > 0.0001 else Vector3.UP
	_skip_conform = true


func _apply_manual_orient() -> void:
	var n: Vector3 = _manual_normal.normalized()
	global_position = global_position + n * SURFACE_OFFSET
	if not n.is_equal_approx(Vector3.UP):
		var rot := Quaternion(Vector3.UP, n)
		global_transform.basis = Basis(rot)


# Cast down from the spawn position to find the actual floor surface (or
# whatever solid is under us) and snap the entity flush to it, oriented so
# its local +Y matches the surface normal. Lets the paint visually cling to
# slopes / stairs / ramps instead of floating.
func _conform_to_surface() -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var from := global_position + Vector3(0, 0.5, 0)
	var to := global_position + Vector3(0, -8.0, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var hit := space.intersect_ray(query)
	if not hit.has("position"):
		return
	var normal: Vector3 = hit.normal
	if normal.length_squared() < 0.0001:
		normal = Vector3.UP
	normal = normal.normalized()
	global_position = (hit.position as Vector3) + normal * SURFACE_OFFSET
	# Rotate local +Y to align with the surface normal. Identity when already
	# aligned (most common case — flat floor).
	if not normal.is_equal_approx(Vector3.UP):
		var rot := Quaternion(Vector3.UP, normal)
		global_transform.basis = Basis(rot)


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = TRIGGER_HEIGHT
	col.shape = shape
	col.position = Vector3(0, TRIGGER_HEIGHT * 0.5, 0)
	add_child(col)
	# Flat thin paint disc — low emission, high alpha so it reads as paint
	# stuck to the surface rather than a glowing magic circle.
	var mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = HEIGHT
	mesh.mesh = disc
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(color.r, color.g, color.b, 0.95)
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 0.4
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_mat.metallic = 0.0
	_mat.roughness = 0.85
	mesh.material_override = _mat
	mesh.position = Vector3(0, HEIGHT * 0.5, 0)
	add_child(mesh)


func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= LIFETIME and not _fading:
		_fading = true
		var tw := create_tween()
		tw.tween_property(_mat, "albedo_color:a", 0.0, FADE_TIME)
		tw.tween_callback(queue_free)
		return
	if _fading:
		return
	_apply_timer -= delta
	if _apply_timer > 0.0:
		return
	_apply_timer = APPLY_INTERVAL
	_apply_to_overlapping()


func _apply_to_overlapping() -> void:
	# Just refresh the status on overlapping enemies. Damage happens once
	# on the fresh apply (StatusEffects.APPLY_DAMAGE table → enemy's
	# _on_status_applied handler); subsequent refreshes are free.
	var status_kind: int = StatusEffects.status_for_paint_color(paint_color)
	for body in get_overlapping_bodies():
		if body == null or not is_instance_valid(body):
			continue
		if not body.is_in_group("hostile_enemy"):
			continue
		if body.has_method("apply_status"):
			body.apply_status(status_kind)
