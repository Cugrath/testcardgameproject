class_name AmmoPickup
extends Area3D

const RIFLE_COLOR := Color(1.0, 0.92, 0.45)
const SHOTGUN_COLOR := Color(1.0, 0.55, 0.40)
const ATTRACT_RANGE: float = 15.0
const ATTRACT_SPEED_MIN: float = 9.0
const ATTRACT_SPEED_MAX: float = 33.0
const FLOAT_FREQ: float = 4.0
const FLOAT_AMPLITUDE: float = 0.08
# Minimum clearance above whatever floor sits below us. Without this the
# pickup can sink because the player center sits at the floor and the
# pickup's "go to player + 1m" target descends as it gets close.
const FLOOR_CLEARANCE: float = 0.6
const FLOOR_PROBE_DISTANCE: float = 12.0
# Floor sensing is the most expensive thing this script does. Cap to ~5 Hz
# (60 Hz * N pickups would dominate per-frame raycasts otherwise). When the
# pickup is idle (player out of range) and we already have a cached floor,
# skip the probe entirely — the floor under us isn't going to change.
const FLOOR_PROBE_INTERVAL: float = 0.2
# Max horizontal drift since the last probe before we force a re-probe even
# while idle (covers the case where something nudges the pickup).
const FLOOR_PROBE_REPROBE_DIST: float = 0.4

enum Kind { RIFLE, SHOTGUN }

@export var kind: int = Kind.RIFLE
@export var rifle_amount: int = 3
@export var shotgun_amount: int = 1

var _player: Node3D
var _consumed: bool = false
var _t: float = 0.0
var _base_y: float = 0.0
var _mat: StandardMaterial3D
var _floor_y_cached: float = -1e9
var _floor_probe_timer: float = 0.0
var _last_probe_xz: Vector2 = Vector2.ZERO


func _ready() -> void:
	add_to_group("ammo_pickup")
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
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
	box.size = Vector3(0.45, 0.45, 0.45)
	mesh.mesh = box
	_mat = StandardMaterial3D.new()
	var color := RIFLE_COLOR if kind == Kind.RIFLE else SHOTGUN_COLOR
	_mat.albedo_color = color
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 3.0
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = _mat
	add_child(mesh)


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
	var attracting := dist <= ATTRACT_RANGE
	if attracting:
		# Lerp speed up as we close in so the pickup snaps satisfyingly into
		# the player at point-blank distance.
		var t: float = 1.0 - clamp(dist / ATTRACT_RANGE, 0.0, 1.0)
		var spd: float = lerpf(ATTRACT_SPEED_MIN, ATTRACT_SPEED_MAX, t)
		if dist > 0.001:
			var step: Vector3 = to_player.normalized() * spd * delta
			# Don't overshoot.
			if step.length() > dist:
				step = to_player
			global_position += step
			_base_y = global_position.y  # keep float baseline current while moving
	# Floor-sense: never let the bob baseline drop below floor + clearance.
	# Throttled — see FLOOR_PROBE_INTERVAL. While idle with a cached floor
	# value and no horizontal drift, skip the probe entirely.
	_floor_probe_timer -= delta
	var current_xz := Vector2(global_position.x, global_position.z)
	var moved := current_xz.distance_to(_last_probe_xz) > FLOOR_PROBE_REPROBE_DIST
	var should_probe: bool = false
	if _floor_y_cached <= -1e9:
		should_probe = true  # never probed
	elif _floor_probe_timer <= 0.0 and (attracting or moved):
		should_probe = true  # due for refresh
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
	# Gentle bob so the pickup reads as alive.
	global_position.y = _base_y + sin(_t * FLOAT_FREQ) * FLOAT_AMPLITUDE
	rotate_y(delta * 2.0)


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
	# Ammo drops now top up EVERY equipped weapon's pool by 3 (rifle, shotgun,
	# and any of the 4 swap weapons) so swap-weapon players don't starve. The
	# original kind/amount fields are kept for save-compat but the pickup
	# always grants the all-pool amount on collect.
	if body.has_method("add_ammo_all"):
		body.add_ammo_all(3)
	elif body.has_method("add_ammo"):
		# Pre-add_ammo_all fallback — should never hit in practice now that
		# the player exposes add_ammo_all unconditionally.
		if kind == Kind.RIFLE:
			body.add_ammo(rifle_amount, 0)
		else:
			body.add_ammo(0, shotgun_amount)
	_consumed = true
	queue_free()
