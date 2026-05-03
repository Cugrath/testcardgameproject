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
const RADIUS: float = 2.4
const HEIGHT: float = 0.04
const TRIGGER_HEIGHT: float = 2.4  # tall trigger so jumping enemies still count
const FADE_TIME: float = 1.0
const SURFACE_OFFSET: float = 0.02  # nudge above the surface to avoid z-fight

# CardData.PaintColor (1=Purple, 2=Gold, 3=Red). Drives the disc tint AND the
# status applied to overlapping enemies. Set via setup() before the surface
# enters the tree; defaults to Purple to preserve old call sites.
@export var paint_color: int = CardData.PaintColor.PURPLE
@export var color: Color = PURPLE

var _t: float = 0.0
var _apply_timer: float = 0.0
var _fading: bool = false
var _mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("paint_surface")
	# Painted surfaces also count toward the player's feng shui (Red Paint)
	# stack — joining a kind-specific group lets player_controller scan for
	# the count cheaply each tick.
	if paint_color == CardData.PaintColor.RED:
		add_to_group("red_paint_surface")
	collision_layer = 0
	collision_mask = 1
	# Deferred — Area3D refuses live property writes while the physics server
	# is mid-signal, and PaintCan spawns these from inside a body_entered
	# handler. monitoring defaults to true so we only need to flip monitorable.
	set_deferred("monitorable", false)
	color = StatusEffects.color_for_paint_choice(paint_color)
	_conform_to_surface()
	_build_visuals()


# Setter helper used by spawners (PaintCan, Spray Paint weapon) to lock the
# color before _ready runs. Setting `paint_color` directly works too — this
# is just nicer at the call site.
func setup(pc: int) -> void:
	paint_color = pc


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
	shape.radius = RADIUS
	shape.height = TRIGGER_HEIGHT
	col.shape = shape
	col.position = Vector3(0, TRIGGER_HEIGHT * 0.5, 0)
	add_child(col)
	# Flat thin paint disc — low emission, high alpha so it reads as paint
	# stuck to the surface rather than a glowing magic circle.
	var mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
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
