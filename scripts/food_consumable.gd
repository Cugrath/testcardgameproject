class_name FoodConsumable
extends Area3D

# Player-pickup food entity. Three kinds:
#   - MEAT     → applies a Damage Buff to the player on pickup.
#   - VEGGIES  → applies a Speed Buff to the player on pickup.
#   - FRUIT    → instant heal on pickup.
#
# Visually a small floating colored cube (placeholder until art lands), bobs
# to read as alive, attracts toward the player when in range — same pattern
# as ammo_pickup.gd. Joins the "food_consumable" group so Kitchen Island can
# enumerate everything in the room and pull it to the player.
#
# Kitchen / Cook Up support is stubbed via the cook_up() method — improves
# the consumable's effect when designed Cook Up cards land.

const ATTRACT_RANGE: float = 12.0
const ATTRACT_SPEED_MIN: float = 6.0
const ATTRACT_SPEED_MAX: float = 27.0
const FLOAT_FREQ: float = 3.0
const FLOAT_AMPLITUDE: float = 0.10
const FLOOR_CLEARANCE: float = 0.6
const FLOOR_PROBE_DISTANCE: float = 12.0
const FLOOR_PROBE_INTERVAL: float = 0.2
const FLOOR_PROBE_REPROBE_DIST: float = 0.4

const MEAT_COLOR := Color(0.85, 0.30, 0.30)
const VEGGIES_COLOR := Color(0.55, 1.0, 0.55)
const FRUIT_COLOR := Color(1.0, 0.55, 0.85)

enum Kind { MEAT, VEGGIES, FRUIT }

# Emitted the first time the consumable is released from its containing
# entity (e.g. Crock Pot) — used by container nodes to react with their own
# animations + start their next-spawn cooldown. Fires before the consumable
# starts moving toward the player.
signal released()

@export var kind: int = Kind.MEAT
# Cook Up tier (0..MAX_COOKUP_TIER). Each tier scales the buff potency AND
# duration by COOKUP_PER_TIER_MULT (1.25). Used in two places:
#   - On producer cards (Crock Pot, future Veggie/Fruit producers) to mark
#     how cooked the next-spawned consumable is.
#   - On the consumable itself, used at pickup to apply the right tier-
#     scaled buff to the player.
@export var cookup_tier: int = 0
const MAX_COOKUP_TIER: int = 3
const COOKUP_PER_TIER_MULT: float = 1.25
# Per-source cookup tracking — instance ids of every Cook Up source that has
# cooked this entity. A given source can only contribute once; a second pass
# from the same source no-ops. When the set's size exceeds the current tier,
# the tier bumps. Capped at MAX_COOKUP_TIER.
var _cookup_sources: Dictionary = {}
# Visual badge above the consumable showing tier — a single Label3D ("+",
# "++", "+++") that floats above the cube. Hidden at tier 0.
var _tier_label: Label3D

var _player: Node3D
var _consumed: bool = false
var _t: float = 0.0
var _base_y: float = 0.0
var _mat: StandardMaterial3D
var _floor_y_cached: float = -1e9
var _floor_probe_timer: float = 0.0
var _last_probe_xz: Vector2 = Vector2.ZERO
# Kitchen Island gather mode — once set, the consumable ignores attract range
# and full-speeds toward the player regardless of distance.
var _force_attract: bool = false
# Held inside a container (Crock Pot etc.) — disables attract behavior so
# the meat sits in place until the container releases it. Bobbing + auto-
# pickup-on-overlap still work, so a player walking onto the container can
# grab directly. Container sets this true at spawn; release()/gather_to_player
# both flip it false + emit the released signal.
var _held_in_container: bool = false
var _released_emitted: bool = false


func _ready() -> void:
	add_to_group("food_consumable")
	collision_layer = 0
	collision_mask = 1
	# Deferred — same physics-server lock guard as PaintSurface. Crock Pot
	# spawns these from inside a body_entered handler. monitoring defaults
	# to true so we only need to flip monitorable.
	set_deferred("monitorable", false)
	body_entered.connect(_on_body_entered)
	_build_visuals()
	_base_y = global_position.y


func _build_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.825
	col.shape = shape
	add_child(col)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.48, 0.48, 0.48)
	mesh.mesh = box
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = _color_for_kind()
	_mat.emission_enabled = true
	_mat.emission = _color_for_kind()
	_mat.emission_energy_multiplier = 2.5
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = _mat
	add_child(mesh)
	# Tier badge — floats above the consumable showing how cooked it is.
	# Hidden until tier > 0.
	_tier_label = Label3D.new()
	_tier_label.font_size = 36
	_tier_label.outline_size = 6
	_tier_label.modulate = Color(1.0, 0.85, 0.30)
	_tier_label.outline_modulate = Color(0, 0, 0, 1)
	_tier_label.shaded = false
	_tier_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tier_label.no_depth_test = true
	_tier_label.pixel_size = 0.005
	_tier_label.position = Vector3(0, 0.6, 0)
	_tier_label.visible = false
	add_child(_tier_label)
	_refresh_tier_visual()


func _color_for_kind() -> Color:
	match kind:
		Kind.MEAT: return MEAT_COLOR
		Kind.VEGGIES: return VEGGIES_COLOR
		Kind.FRUIT: return FRUIT_COLOR
	return Color(1, 1, 1)


# Tier-tracked Cook Up. `source_id` uniquely identifies the Cook Up source
# (typically a node instance_id). Repeat calls with the same source_id no-op.
# Tier is the size of the unique-source set, capped at MAX_COOKUP_TIER.
func cook_up(source_id: int = 0) -> void:
	if _cookup_sources.has(source_id):
		return
	_cookup_sources[source_id] = true
	var new_tier: int = mini(MAX_COOKUP_TIER, _cookup_sources.size())
	if new_tier > cookup_tier:
		cookup_tier = new_tier
		_refresh_tier_visual()


# Per-tier multiplier applied to BOTH buff strength and buff duration on
# pickup. tier 0 → 1.0; tier 1 → 1.25; tier 2 → 1.5625; tier 3 → 1.953125.
func tier_mult() -> float:
	return pow(COOKUP_PER_TIER_MULT, float(cookup_tier))


func _refresh_tier_visual() -> void:
	if _tier_label == null:
		return
	if cookup_tier <= 0:
		_tier_label.visible = false
		return
	_tier_label.visible = true
	# "+" / "++" / "+++" — clamped to MAX_COOKUP_TIER.
	_tier_label.text = "+".repeat(mini(cookup_tier, MAX_COOKUP_TIER))
	# Brighter glow on the consumable itself so cooked food reads at a glance.
	if _mat != null:
		_mat.emission_energy_multiplier = 2.5 + 1.5 * float(cookup_tier)


# Container hand-off — caller sets this true on a freshly spawned consumable
# to keep it sitting in place inside the container. Bobbing + walk-over
# pickup still work (so a player standing right on top of the container can
# grab it directly). gather_to_player()/release() flip it back to false.
func set_held_in_container(value: bool) -> void:
	_held_in_container = value


# Called by Kitchen Island to pull every food in the room to the player.
# Also emits `released` once so the container can react (Crock Pot opens
# its lid + restarts cooldown).
func gather_to_player() -> void:
	_held_in_container = false
	_force_attract = true
	if not _released_emitted:
		_released_emitted = true
		released.emit()


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	_t += delta
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _player == null:
		return
	var to_player := _player.global_position + Vector3(0, 1.0, 0) - global_position
	var dist := to_player.length()
	# Held consumables don't attract — they sit in their container until
	# released. They still bob (handled below) so they read as alive.
	var attracting: bool = (not _held_in_container) and (_force_attract or dist <= ATTRACT_RANGE)
	if attracting:
		var t: float = 1.0 - clamp(dist / ATTRACT_RANGE, 0.0, 1.0)
		var spd: float = lerpf(ATTRACT_SPEED_MIN, ATTRACT_SPEED_MAX, t)
		if _force_attract:
			spd = ATTRACT_SPEED_MAX
		if dist > 0.001:
			var step: Vector3 = to_player.normalized() * spd * delta
			if step.length() > dist:
				step = to_player
			global_position += step
			_base_y = global_position.y
	_floor_probe_timer -= delta
	var current_xz := Vector2(global_position.x, global_position.z)
	var moved := current_xz.distance_to(_last_probe_xz) > FLOOR_PROBE_REPROBE_DIST
	var should_probe: bool = false
	if _floor_y_cached <= -1e9:
		should_probe = true
	elif _floor_probe_timer <= 0.0 and (attracting or moved):
		should_probe = true
	if should_probe:
		var fy: float = _sense_floor_y()
		if fy > -1e9:
			_floor_y_cached = fy
		_floor_probe_timer = FLOOR_PROBE_INTERVAL
		_last_probe_xz = current_xz
	if _floor_y_cached > -1e9:
		var min_y: float = _floor_y_cached + FLOOR_CLEARANCE
		if _base_y < min_y:
			_base_y = min_y
	global_position.y = _base_y + sin(_t * FLOAT_FREQ) * FLOAT_AMPLITUDE
	rotate_y(delta * 1.5)


func _sense_floor_y() -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.5, 0)
	var to := global_position + Vector3(0, -FLOOR_PROBE_DISTANCE, 0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [self]
	var hit := space.intersect_ray(query)
	if hit.has("position"):
		return float(hit.position.y)
	return -1e9


func _on_body_entered(body: Node) -> void:
	if _consumed:
		return
	if body == null or not body.is_in_group("player"):
		return
	# Each kind routes to its own buff API on the player. The cooked_mult
	# scales the buff potency uniformly — applying through duration for
	# meat/veggies, through heal amount for fruit.
	match kind:
		Kind.MEAT:
			if body.has_method("apply_meat_buff"):
				body.apply_meat_buff(cookup_tier)
		Kind.VEGGIES:
			if body.has_method("apply_veggie_buff"):
				body.apply_veggie_buff(cookup_tier)
		Kind.FRUIT:
			if body.has_method("apply_fruit_heal"):
				body.apply_fruit_heal(cookup_tier)
	_consumed = true
	queue_free()
