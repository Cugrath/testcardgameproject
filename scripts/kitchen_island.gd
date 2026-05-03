class_name KitchenIsland
extends Node3D

# Kitchen-school platform upgrade. Behaves as a regular Platform (walkable
# static box) and additionally serves food: when the player lands on top of
# the island, every food consumable currently in the room is pulled toward
# the player via FoodConsumable.gather_to_player(). Re-triggers the gather
# any time the player re-enters (after stepping off and back on); no
# cooldown.

const PLATFORM_THICK: float = 0.4
const PLATFORM_DEPTH: float = 3.0
const COUNTER_COLOR := Color(0.92, 0.88, 0.78)
const TRIM_COLOR := Color(1.0, 0.55, 0.40)
# Under-cabinet that drops the island all the way to the floor — solid
# collision (acts as cover/obstacle), inset on every side so the countertop
# overhangs and reads as a real kitchen island. Tuned for fight_phase's
# platform line spawn placing the script origin at floor + 3.0.
const CABINET_INSET: float = 0.3
# Top of the cabinet sits flush with the bottom face of the counter slab
# (script-local y = -PLATFORM_THICK / 2 = -0.2). Bottom of the cabinet
# extends to script-local y = -3.0 (= world floor when the island spawns at
# the standard platform elevation).
const CABINET_TOP_LOCAL_Y: float = -PLATFORM_THICK * 0.5
const CABINET_BOTTOM_LOCAL_Y: float = -3.0
const CABINET_HEIGHT: float = CABINET_TOP_LOCAL_Y - CABINET_BOTTOM_LOCAL_Y  # 2.8
const CABINET_CENTER_LOCAL_Y: float = (CABINET_TOP_LOCAL_Y + CABINET_BOTTOM_LOCAL_Y) * 0.5  # -1.6
const CABINET_COLOR := Color(0.32, 0.20, 0.13)  # dark walnut


func setup(span: float = 2.0) -> void:
	_build_counter(span)
	_build_player_trigger(span)


func _build_counter(span: float) -> void:
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(span, PLATFORM_THICK, PLATFORM_DEPTH)
	col.shape = box
	sb.add_child(col)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(span, PLATFORM_THICK, PLATFORM_DEPTH)
	body.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COUNTER_COLOR
	body.material_override = mat
	sb.add_child(body)
	add_child(sb)
	# Trim strip along the top edge so it reads as a counter rather than a
	# generic platform.
	var trim := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(span - 0.1, 0.08, PLATFORM_DEPTH - 0.1)
	trim.mesh = tm
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = TRIM_COLOR
	tmat.emission_enabled = true
	tmat.emission = TRIM_COLOR
	tmat.emission_energy_multiplier = 0.4
	trim.material_override = tmat
	trim.position = Vector3(0, PLATFORM_THICK * 0.5 + 0.04, 0)
	sb.add_child(trim)
	# Under-cabinet: shares the counter's StaticBody3D so the whole island is
	# one physics body (cheaper + simpler). Inset on every side so the
	# countertop overhangs.
	_build_cabinet(sb, span)


func _build_cabinet(sb: StaticBody3D, span: float) -> void:
	# Clamp inset so very narrow LINE spans still leave a visible cabinet.
	var cab_w: float = maxf(span - CABINET_INSET * 2.0, 0.4)
	var cab_d: float = maxf(PLATFORM_DEPTH - CABINET_INSET * 2.0, 0.4)
	var cab_size := Vector3(cab_w, CABINET_HEIGHT, cab_d)
	var cab_col := CollisionShape3D.new()
	var cab_box := BoxShape3D.new()
	cab_box.size = cab_size
	cab_col.shape = cab_box
	cab_col.position = Vector3(0, CABINET_CENTER_LOCAL_Y, 0)
	sb.add_child(cab_col)
	var cab_mesh := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = cab_size
	cab_mesh.mesh = cm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = CABINET_COLOR
	cmat.roughness = 0.85
	cmat.metallic = 0.0
	cab_mesh.material_override = cmat
	cab_mesh.position = Vector3(0, CABINET_CENTER_LOCAL_Y, 0)
	sb.add_child(cab_mesh)


func _build_player_trigger(span: float) -> void:
	var trigger := Area3D.new()
	trigger.name = "ServeTrigger"
	trigger.collision_layer = 0
	trigger.monitoring = true
	trigger.monitorable = false
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Reach up so a player standing on the counter still overlaps.
	box.size = Vector3(span, 2.4, PLATFORM_DEPTH)
	col.shape = box
	col.position = Vector3(0, PLATFORM_THICK * 0.5 + 1.2, 0)
	trigger.add_child(col)
	trigger.body_entered.connect(_on_serve_trigger_entered)
	add_child(trigger)


func _on_serve_trigger_entered(body: Node) -> void:
	if body == null or not body.is_in_group("player"):
		return
	# Pull every food consumable currently in the room toward the player.
	# Each entity handles its own attract motion + auto-pickup on overlap.
	for f in get_tree().get_nodes_in_group("food_consumable"):
		if f != null and is_instance_valid(f) and f.has_method("gather_to_player"):
			f.gather_to_player()
