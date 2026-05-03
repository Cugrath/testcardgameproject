class_name Chandelier
extends Node3D

# Decor-school platform upgrade. On placement, charms one nearby enemy
# (permanent — Charm flips faction). Hangs from a chain that the player can
# shoot once; on chain break, the chandelier drops onto enemies below for
# heavy AoE damage and a brief impact visual.
#
# Layout: chandelier mesh hangs at HANG_HEIGHT above its spawn cell. Chain
# (a thin StaticBody3D + visual) goes from the chandelier up to a ceiling
# anchor point. The chain alone is the shootable target — its take_damage
# triggers the drop. Once the chandelier lands, the entity persists for a
# moment (impact splash) then frees itself.

const HANG_HEIGHT: float = 9.0
const CHAIN_HP: int = 1  # any single shot drops it
const DROP_DAMAGE: int = 80
const DROP_RADIUS: float = 6.0
const DROP_FALL_SPEED: float = 33.0
const IMPACT_LIFETIME: float = 0.6
const BODY_COLOR := Color(0.95, 0.85, 0.45)
const CHAIN_COLOR := Color(0.50, 0.40, 0.20)

const IMPACT_SCRIPT := preload("res://scripts/impact_effect.gd")

var _falling: bool = false
var _landed: bool = false
var _chain: ChandelierChain
var _body_mesh: MeshInstance3D
var _body_static: StaticBody3D
var _ceiling_y: float = 0.0


# Inner shootable chain. Joins hostile_enemy so the player's hitscan finds
# it. take_damage triggers the chandelier drop.
class ChandelierChain:
	extends StaticBody3D
	signal broken
	var hp: int = 1
	var _broken: bool = false

	func _ready() -> void:
		add_to_group("enemy")
		add_to_group("hostile_enemy")
		collision_layer = 1
		collision_mask = 0

	func take_damage(_amount: int, _attacker: Node = null) -> void:
		if _broken:
			return
		hp -= _amount
		if hp <= 0:
			_broken = true
			broken.emit()

	func is_dead() -> bool:
		return _broken

	func aim_height() -> float:
		return 0.0

	func apply_slow(_d: int) -> void:
		pass

	func apply_status(_kind: int) -> bool:
		# Statuses on the chain are no-ops — it's an inanimate object.
		return false


func setup() -> void:
	_build_visuals()
	_chain.broken.connect(_on_chain_broken)
	# fight_phase spawns modifiers BEFORE the wave's enemies are added to the
	# tree, so calling _charm_nearest_in_room synchronously here would find
	# zero hostiles. Defer to the end of the frame — by then _spawn_wave has
	# attached the enemies and the hostile_enemy group is populated.
	call_deferred("_charm_nearest_in_room")


func _build_visuals() -> void:
	# Find ceiling above spawn point so the chain hangs from a real surface
	# (or fall back to HANG_HEIGHT * 1.5 if no ceiling).
	var space := get_world_3d().direct_space_state
	var ceiling_query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 0.1, 0),
		global_position + Vector3(0, HANG_HEIGHT * 2.5, 0)
	)
	var hit := space.intersect_ray(ceiling_query) if space != null else {}
	_ceiling_y = float(hit.position.y) - 0.1 if hit.has("position") else global_position.y + HANG_HEIGHT * 1.5
	var hang_y: float = global_position.y + HANG_HEIGHT
	# Chain — visible cylinder + a slim shootable static body around it.
	var chain_visual := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.075
	cyl.bottom_radius = 0.075
	cyl.height = max(_ceiling_y - hang_y - 0.6, 0.75)
	chain_visual.mesh = cyl
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = CHAIN_COLOR
	cmat.metallic = 0.6
	cmat.roughness = 0.4
	chain_visual.material_override = cmat
	chain_visual.position = Vector3(0, (HANG_HEIGHT + (_ceiling_y - global_position.y)) * 0.5, 0)
	add_child(chain_visual)
	_chain = ChandelierChain.new()
	var ccol := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(0.45, max(_ceiling_y - hang_y - 0.6, 0.75), 0.45)
	ccol.shape = cbox
	_chain.add_child(ccol)
	_chain.position = Vector3(0, (HANG_HEIGHT + (_ceiling_y - global_position.y)) * 0.5, 0)
	add_child(_chain)
	# Chandelier body — wide flat disc with hanging crystals (sphere studs).
	_body_static = StaticBody3D.new()
	var body_col := CollisionShape3D.new()
	var body_box := BoxShape3D.new()
	body_box.size = Vector3(3.3, 0.6, 3.3)
	body_col.shape = body_box
	_body_static.add_child(body_col)
	_body_mesh = MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(3.3, 0.6, 3.3)
	_body_mesh.mesh = bmesh
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = BODY_COLOR
	bmat.emission_enabled = true
	bmat.emission = BODY_COLOR
	bmat.emission_energy_multiplier = 0.6
	bmat.metallic = 0.5
	_body_mesh.material_override = bmat
	_body_static.add_child(_body_mesh)
	_body_static.position = Vector3(0, HANG_HEIGHT, 0)
	add_child(_body_static)
	# Crystals — small spheres dangling under the body.
	for cx in [-1.05, 0.0, 1.05]:
		for cz in [-1.05, 0.0, 1.05]:
			var crystal := MeshInstance3D.new()
			var smesh := SphereMesh.new()
			smesh.radius = 0.15
			smesh.height = 0.30
			crystal.mesh = smesh
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(1.0, 0.95, 0.70)
			sm.emission_enabled = true
			sm.emission = Color(1.0, 0.95, 0.70)
			sm.emission_energy_multiplier = 1.2
			crystal.material_override = sm
			crystal.position = Vector3(cx, HANG_HEIGHT - 0.6, cz)
			add_child(crystal)


# Charm the nearest hostile in the ROOM — no distance cap, per design. Skips
# our own chain (it's in hostile_enemy so the player can shoot it). Iterates
# the whole hostile_enemy group once; cheap even for large fights.
func _charm_nearest_in_room() -> void:
	var origin: Vector3 = global_position
	var nearest: Node3D = null
	var best_d: float = INF
	for h in get_tree().get_nodes_in_group("hostile_enemy"):
		if not is_instance_valid(h) or not (h is Node3D):
			continue
		if h == _chain:
			continue
		if h.has_method("is_dead") and h.is_dead():
			continue
		var d: float = origin.distance_to((h as Node3D).global_position)
		if d < best_d:
			best_d = d
			nearest = h
	if nearest != null and nearest.has_method("set_friendly"):
		# Charm = faction flip. Permanent per design.
		nearest.set_friendly(true)
		# Also stamp the Charm status so the icon shows above the (now-friendly)
		# unit's head — useful to identify charmed allies vs. native friendlies.
		if nearest.has_method("apply_status"):
			nearest.apply_status(StatusEffects.Kind.CHARM)


func _on_chain_broken() -> void:
	if _falling or _landed:
		return
	_falling = true


func _process(delta: float) -> void:
	if _landed:
		return
	if not _falling:
		return
	# Free-fall the body until it hits the floor (or +0.3 above origin Y).
	var floor_y: float = global_position.y + 0.6
	_body_static.position.y -= DROP_FALL_SPEED * delta
	if _body_static.position.y <= floor_y:
		_body_static.position.y = floor_y
		_landed = true
		_apply_drop_damage()
		_spawn_impact_visual()
		# Linger briefly so the impact splash plays out, then free everything.
		await get_tree().create_timer(IMPACT_LIFETIME).timeout
		queue_free()


func _apply_drop_damage() -> void:
	var origin: Vector3 = _body_static.global_position
	# Hit BOTH hostile and friendly groups — chain drop kills the charmed
	# unit too, per design.
	for grp in ["hostile_enemy", "friendly_enemy"]:
		for e in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(e) or not (e is Node3D):
				continue
			if e == _chain:
				continue
			if e.has_method("is_dead") and e.is_dead():
				continue
			var d: float = origin.distance_to((e as Node3D).global_position)
			if d <= DROP_RADIUS and e.has_method("take_damage"):
				e.take_damage(DROP_DAMAGE)


func _spawn_impact_visual() -> void:
	var impact := Node3D.new()
	impact.set_script(IMPACT_SCRIPT)
	get_parent().add_child(impact)
	if impact.has_method("setup"):
		impact.setup(_body_static.global_position, Color(1.0, 0.85, 0.30, 0.85), DROP_RADIUS)
