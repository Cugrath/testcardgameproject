class_name CrockPot
extends Node3D

# Kitchen-school jump pad upgrade. Acts as a regular jump pad (no cooldown
# on bouncing). The pot continuously cooks: every COOLDOWN_NORMAL seconds
# (or COOLDOWN_POWERED when in range of an electrify source) it spawns a
# Meat consumable into "stored" state — sitting above the pot but not
# attracting to the player. Two release paths:
#   - Player jumps on the pot → lid opens + meat flies to them.
#   - Kitchen Island gathers all food → meat flies across the map to them.
#
# Above the pot floats a clockwise radial-fill timer (visible during
# cooldown) and a small bone+meat icon (visible when ready). Both billboard
# to the camera via the radial_fill.gdshader vertex stage / Sprite3D.
#
# Powerable: joins group "powerable" so Generator (or future electrify
# sources) can flip the cooldown to its faster value via set_powered(bool).

const COOLDOWN_NORMAL: float = 10.0
const COOLDOWN_POWERED: float = 5.0

# Lid animation timings + open angle (negative X-rotation tilts the lid
# backward over the hinge — see _build_visuals for hinge geometry).
const LID_OPEN_DURATION: float = 0.20
const LID_HOLD_DURATION: float = 0.45
const LID_CLOSE_DURATION: float = 0.25
const LID_OPEN_ANGLE_RAD: float = -1.45  # ~-83°, lid stands almost vertical

const POT_BODY_HEIGHT: float = 1.2
const POT_BODY_RADIUS: float = 0.825
const LID_RADIUS: float = 0.87
const LID_THICKNESS: float = 0.12
# Hinge sits on the back rim of the pot (-Z relative to local origin).
const HINGE_OFFSET_Z: float = -LID_RADIUS

const STORED_MEAT_OFFSET := Vector3(0.0, 2.1, 0.0)
const TIMER_OFFSET := Vector3(0.0, 3.0, 0.0)
const TIMER_WORLD_SIZE: float = 1.05
const TIMER_TEX_RES: int = 256
const ICON_OFFSET := Vector3(0.0, 3.0, 0.0)  # shares slot with timer; swap by visibility

const JUMP_PAD_SCENE := preload("res://scenes/jump_pad.tscn")

var _jump_pad: Area3D
var _lid: Node3D                   # hinge pivot — rotated around X to open
var _powered: bool = false
var _meat_cooldown_remaining: float = 0.0
var _meat_cooldown_max: float = COOLDOWN_NORMAL
var _stored_meat: FoodConsumable = null
var _lid_tween: Tween
# HUD pieces above the pot.
var _timer_sprite: Sprite3D
var _timer_viewport: SubViewport
var _timer_control: TimerControl
var _meat_icon: Node3D
# Cook Up tier — every unique Cook Up source that hits this pot bumps the
# tier (capped at MAX_COOKUP_TIER). The next-spawned meat inherits the pot's
# current tier, so heating an empty pot once gives all subsequent spawns +1.
var _cookup_tier: int = 0
var _cookup_sources: Dictionary = {}


# Inner Control that draws the radial fill via Godot's 2D vector pipeline.
# Lives inside a SubViewport whose texture is then displayed on a Sprite3D
# with built-in billboard. Vector draws are naturally smooth (no pixel
# rasterisation cost on our side), and queue_redraw is only called when
# `progress` actually changes — so the SubViewport only re-renders on
# progress deltas, not every frame.
class TimerControl extends Control:
	const FILL_COLOR := Color(1.0, 0.85, 0.30, 0.95)
	const BG_COLOR := Color(0.05, 0.10, 0.20, 0.70)
	const RING_COLOR := Color(0.0, 0.0, 0.0, 0.90)
	const SEGMENTS: int = 96  # smooth-circle resolution
	var progress: float = 0.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var center := Vector2(w * 0.5, h * 0.5)
		var radius: float = min(w, h) * 0.46
		# Background disc.
		draw_circle(center, radius, BG_COLOR)
		# Wedge fill — fan triangles from center along clockwise arc.
		if progress > 0.0:
			var pts: PackedVector2Array = PackedVector2Array()
			pts.append(center)
			var slices: int = max(4, int(round(SEGMENTS * progress)))
			for i in slices + 1:
				var t: float = float(i) / float(slices) * progress
				# Start at -PI/2 (12 o'clock), increase clockwise (positive rotation
				# in Godot's 2D coords because Y axis points down).
				var ang: float = -PI * 0.5 + t * TAU
				pts.append(center + Vector2(cos(ang), sin(ang)) * radius)
			draw_colored_polygon(pts, FILL_COLOR)
		# Outer ring outline.
		draw_arc(center, radius, 0.0, TAU, SEGMENTS, RING_COLOR, max(2.0, radius * 0.04), true)
		# Center hub dot.
		draw_circle(center, max(3.0, radius * 0.10), RING_COLOR)

	func set_progress(p: float) -> void:
		if abs(p - progress) < 0.001:
			return
		progress = p
		queue_redraw()


func setup() -> void:
	add_to_group("powerable")
	# Crock Pot exposes cook_up() so any external Cook Up source (Blow Torch,
	# future Cook Up cards) can find + improve it via the food_producer group.
	add_to_group("food_producer")
	_build_visuals()
	_build_jump_pad()
	_build_timer_hud()
	_build_meat_icon()
	# Cooldown starts at 0 → first meat spawns on the next _process tick.
	_meat_cooldown_remaining = 0.0
	_meat_cooldown_max = _current_cooldown_target()


func _build_visuals() -> void:
	# Pot body — slightly tapered cylinder.
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = POT_BODY_RADIUS
	cyl.bottom_radius = POT_BODY_RADIUS - 0.05
	cyl.height = POT_BODY_HEIGHT
	body.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.20, 0.18)
	mat.metallic = 0.6
	mat.roughness = 0.5
	body.material_override = mat
	body.position = Vector3(0, POT_BODY_HEIGHT * 0.5, 0)
	add_child(body)
	# Lid hinge: a Node3D positioned at the back rim of the pot top. Rotating
	# its X axis swings the lid backward + up over the hinge.
	_lid = Node3D.new()
	_lid.position = Vector3(0, POT_BODY_HEIGHT + 0.075, HINGE_OFFSET_Z)
	add_child(_lid)
	var lid_mesh := MeshInstance3D.new()
	var lcyl := CylinderMesh.new()
	lcyl.top_radius = LID_RADIUS
	lcyl.bottom_radius = LID_RADIUS
	lcyl.height = LID_THICKNESS
	lid_mesh.mesh = lcyl
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.40, 0.30, 0.25)
	lmat.metallic = 0.7
	lid_mesh.material_override = lmat
	lid_mesh.position = Vector3(0, 0, LID_RADIUS)
	_lid.add_child(lid_mesh)
	var knob := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.105
	ks.height = 0.21
	knob.mesh = ks
	knob.material_override = lmat
	knob.position = Vector3(0, LID_THICKNESS * 0.5 + 0.105, LID_RADIUS)
	_lid.add_child(knob)


func _build_jump_pad() -> void:
	_jump_pad = JUMP_PAD_SCENE.instantiate()
	_jump_pad.position = Vector3(0, 0, 0)
	# Hide the default cyan ring — pot has its own body/lid visuals.
	var mesh_node := _jump_pad.get_node_or_null("Mesh")
	if mesh_node is MeshInstance3D:
		(mesh_node as MeshInstance3D).visible = false
	add_child(_jump_pad)
	_jump_pad.player_jumped.connect(_on_player_jumped)


# Floating clockwise radial-fill timer above the pot. Pipeline:
#   Control._draw (vector, smooth) → SubViewport (256² render target)
#   → Sprite3D (built-in billboard) → world.
# Vector drawing means crisp edges at any on-screen size, and the SubViewport
# only re-renders when the Control calls queue_redraw — which TimerControl
# does only on actual progress deltas. CPU cost per frame is one float
# compare in set_progress; the SubViewport sits idle otherwise.
func _build_timer_hud() -> void:
	_timer_viewport = SubViewport.new()
	_timer_viewport.size = Vector2i(TIMER_TEX_RES, TIMER_TEX_RES)
	_timer_viewport.transparent_bg = true
	# UPDATE_ALWAYS — when a Sprite3D consumes a SubViewport's texture (vs.
	# a SubViewportContainer), the viewport's "visibility" check fails and
	# UPDATE_WHEN_VISIBLE never fires a render. Force renders so the texture
	# stays populated. Cost is one 256² 2D render per frame which only does
	# real work when TimerControl.queue_redraw was called.
	_timer_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_timer_viewport.handle_input_locally = false
	add_child(_timer_viewport)
	_timer_control = TimerControl.new()
	_timer_control.size = Vector2(TIMER_TEX_RES, TIMER_TEX_RES)
	_timer_viewport.add_child(_timer_control)
	# Force the initial draw so the texture has content from frame 1 — without
	# this, set_progress(0) on the first refresh no-ops (value unchanged) and
	# the first visible state would be a blank texture for one frame.
	_timer_control.queue_redraw()
	_timer_sprite = Sprite3D.new()
	_timer_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_timer_sprite.shaded = false
	_timer_sprite.no_depth_test = true
	_timer_sprite.transparent = true
	_timer_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_timer_sprite.pixel_size = TIMER_WORLD_SIZE / float(TIMER_TEX_RES)
	_timer_sprite.position = TIMER_OFFSET
	_timer_sprite.texture = _timer_viewport.get_texture()
	_timer_sprite.visible = false  # hidden when meat is ready
	add_child(_timer_sprite)


# Tiny placeholder meat-on-bone icon shown above the pot when meat is ready.
# Pink-brown sphere (the meat) with a small white bone sticking out the side.
# Whole assembly billboards via Sprite3D-style lookat in _process.
func _build_meat_icon() -> void:
	_meat_icon = Node3D.new()
	_meat_icon.position = ICON_OFFSET
	add_child(_meat_icon)
	var meat_mesh := MeshInstance3D.new()
	var meat_sphere := SphereMesh.new()
	meat_sphere.radius = 0.27
	meat_sphere.height = 0.45
	meat_mesh.mesh = meat_sphere
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(0.85, 0.30, 0.30)
	mmat.emission_enabled = true
	mmat.emission = Color(0.85, 0.30, 0.30)
	mmat.emission_energy_multiplier = 0.6
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	meat_mesh.material_override = mmat
	_meat_icon.add_child(meat_mesh)
	# Bone — thin white cylinder offset to the side, with rounded ends
	# (small spheres) for the classic cartoon-bone silhouette.
	var bone := MeshInstance3D.new()
	var bone_mesh := CylinderMesh.new()
	bone_mesh.top_radius = 0.06
	bone_mesh.bottom_radius = 0.06
	bone_mesh.height = 0.48
	bone.mesh = bone_mesh
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.95, 0.92, 0.82)
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bone.material_override = bmat
	bone.position = Vector3(0.30, 0, 0)
	bone.rotation.z = PI * 0.5
	_meat_icon.add_child(bone)
	for sx in [-1.0, 1.0]:
		var nub := MeshInstance3D.new()
		var ns := SphereMesh.new()
		ns.radius = 0.105
		ns.height = 0.21
		nub.mesh = ns
		nub.material_override = bmat
		nub.position = Vector3(0.30 + sx * 0.27, 0, 0)
		_meat_icon.add_child(nub)
	_meat_icon.visible = false


func _on_player_jumped(_body: Node) -> void:
	# Always animate the lid (gives feedback even when the pot is empty).
	_play_lid_animation()
	# If meat is ready, send it flying to the player. The released signal
	# will fire `_on_stored_meat_released` which restarts the cooldown.
	if _stored_meat != null and is_instance_valid(_stored_meat):
		_stored_meat.gather_to_player()


func _play_lid_animation() -> void:
	if _lid_tween != null and _lid_tween.is_valid():
		_lid_tween.kill()
	_lid_tween = create_tween()
	_lid_tween.tween_property(_lid, "rotation:x", LID_OPEN_ANGLE_RAD, LID_OPEN_DURATION)
	_lid_tween.tween_interval(LID_HOLD_DURATION)
	_lid_tween.tween_property(_lid, "rotation:x", 0.0, LID_CLOSE_DURATION)


func _spawn_stored_meat() -> void:
	# FoodConsumable extends Area3D — instantiate via the class directly so
	# the script's exports + Area3D machinery are properly hooked up before
	# _ready runs.
	var meat := FoodConsumable.new()
	meat.kind = FoodConsumable.Kind.MEAT
	meat.cookup_tier = _cookup_tier
	meat.set_held_in_container(true)
	meat.released.connect(_on_stored_meat_released)
	get_parent().add_child(meat)
	meat.global_position = global_position + STORED_MEAT_OFFSET
	_stored_meat = meat


# Cook Up entry point — called by Blow Torch beam / future Cook Up cards.
# Each unique source_id contributes one tier. Repeat calls from the same
# source no-op. The pot's tier is also pushed onto any meat already sitting
# in storage so the player gets the bump immediately.
func cook_up(source_id: int = 0) -> void:
	if _cookup_sources.has(source_id):
		return
	_cookup_sources[source_id] = true
	var new_tier: int = mini(FoodConsumable.MAX_COOKUP_TIER, _cookup_sources.size())
	if new_tier > _cookup_tier:
		_cookup_tier = new_tier
	# Apply to any meat currently sitting in the pot — calls are idempotent
	# per source so the meat picks up the same tier the pot has.
	if _stored_meat != null and is_instance_valid(_stored_meat):
		_stored_meat.cook_up(source_id)


# Fires once the moment any caller releases the stored meat — player jump,
# Kitchen Island gather, or anything else that calls gather_to_player on it.
# Animates the lid (in case the release didn't come from a jump) and starts
# the next cooldown.
func _on_stored_meat_released() -> void:
	# Lid animation may already be running (player jump path) — kill+restart
	# is fine, the tween code handles that.
	_play_lid_animation()
	_stored_meat = null
	_meat_cooldown_max = _current_cooldown_target()
	_meat_cooldown_remaining = _meat_cooldown_max


func _process(delta: float) -> void:
	# Defensive: if the stored meat got freed without firing released (edge
	# case — e.g. fight ended mid-flight), clear the ref + start cooldown.
	if _stored_meat != null and not is_instance_valid(_stored_meat):
		_stored_meat = null
		_meat_cooldown_max = _current_cooldown_target()
		_meat_cooldown_remaining = _meat_cooldown_max
	# Tick cooldown only when there's no meat sitting in the pot.
	if _stored_meat == null:
		if _meat_cooldown_remaining > 0.0:
			_meat_cooldown_remaining = max(0.0, _meat_cooldown_remaining - delta)
		if _meat_cooldown_remaining <= 0.0:
			_spawn_stored_meat()
	# Update HUD — radial timer fills from 0→1 as cooldown progresses; meat
	# icon shows once meat is ready (i.e. _stored_meat exists).
	_refresh_hud()


# Cooldown duration to use when starting the next cycle. Re-evaluated each
# time so a powered/unpowered transition mid-run picks up cleanly.
func _current_cooldown_target() -> float:
	return COOLDOWN_POWERED if _powered else COOLDOWN_NORMAL


func _refresh_hud() -> void:
	var meat_ready: bool = _stored_meat != null
	if _meat_icon != null:
		_meat_icon.visible = meat_ready
		# Subtle bob so it reads as alive.
		if meat_ready:
			_meat_icon.position.y = ICON_OFFSET.y + sin(Time.get_ticks_msec() * 0.004) * 0.06
	if _timer_sprite != null:
		_timer_sprite.visible = not meat_ready
	if _timer_control != null and not meat_ready:
		var p: float = 0.0
		if _meat_cooldown_max > 0.0:
			p = clampf(1.0 - _meat_cooldown_remaining / _meat_cooldown_max, 0.0, 1.0)
		# set_progress no-ops when the value hasn't shifted, so the
		# SubViewport stays idle most frames.
		_timer_control.set_progress(p)


func set_powered(value: bool) -> void:
	_powered = value
