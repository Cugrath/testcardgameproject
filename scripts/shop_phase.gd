extends Node3D

# 3D walkable shop. Replaces the old Control-based 2D shop while preserving
# the same functions: 3 randomized card offers, 2 randomized passive offers,
# +HP heal, remove-a-card, leave to map.
#
# Layout: a small enclosed room. Player spawns near the south wall, looks
# north. Pedestals line the back + side walls. An "Exit" pad sits behind the
# player so leaving is just walking back into it.
#
# Mouse-look + WASD + jump. No combat — this is a chill browse phase. Look
# at a pedestal and press E to buy / interact. The "Remove a Card" pedestal
# pops the existing 2D card grid as an overlay (the easiest way to keep the
# deck-wide pick UX).

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

# Room geometry.
const ROOM_HALF_X: float = 11.0
const ROOM_HALF_Z: float = 11.0
const ROOM_HEIGHT: float = 5.5
const WALL_THICK: float = 0.4
const FLOOR_COLOR := Color(0.20, 0.15, 0.10)
const WALL_COLOR := Color(0.32, 0.24, 0.16)
const CEILING_COLOR := Color(0.10, 0.08, 0.06)
const PEDESTAL_COLOR := Color(0.55, 0.42, 0.22)
const EXIT_PAD_COLOR := Color(0.95, 0.55, 0.20)

const RARITY_COLORS: Array[Color] = [
	Color(0.78, 0.82, 0.92),
	Color(0.55, 0.95, 0.55),
	Color(0.45, 0.70, 1.00),
	Color(0.95, 0.55, 1.00),
]
const RARITY_NAMES: Array[String] = ["Normal", "Uncommon", "Rare", "Ultra Rare"]

# Interaction tuning. Look-ray is short; player has to actually approach a
# pedestal rather than buy from across the room.
const INTERACT_RANGE: float = 3.5

# Player tuning. Lighter than fight-phase player — no combat.
const PLAYER_SPEED: float = 6.5
const PLAYER_JUMP: float = 6.5
const PLAYER_GRAVITY: float = 22.0
const MOUSE_SENSITIVITY: float = 0.003
const PLAYER_RADIUS: float = 0.4
const PLAYER_HEIGHT: float = 1.6
const CAMERA_HEIGHT: float = 1.55

var _card_offers: Array[CardData] = []
var _passive_offers: Array[PassiveData] = []
var _player: CharacterBody3D
var _camera: Camera3D
var _player_yaw: float = 0.0
var _player_pitch: float = 0.0
var _pedestals: Array[Node3D] = []
var _focused: Node3D = null
var _interactions_blocked: bool = false  # true while a 2D overlay is open

# UI.
var _ui: CanvasLayer
var _gold_label: Label
var _prompt_label: Label
var _stats_hud: HBoxContainer
var _crosshair: ColorRect
var _remove_overlay: Control = null


func _ready() -> void:
	_roll_offers()
	_build_environment()
	_build_player()
	_build_pedestals()
	_build_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not GameState.gold_changed.is_connected(_on_gold_changed):
		GameState.gold_changed.connect(_on_gold_changed)
	_refresh_gold_label()


func _exit_tree() -> void:
	# Mouse goes back to visible for whatever 2D phase we're swapping to.
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _roll_offers() -> void:
	_card_offers = GameState.roll_reward_options(3)
	_passive_offers = GameState.roll_passive_options(2)


# --- World build -------------------------------------------------------------

func _build_environment() -> void:
	# Floor.
	var floor := _make_box(Vector3(ROOM_HALF_X * 2.0, WALL_THICK, ROOM_HALF_Z * 2.0), FLOOR_COLOR)
	floor.position = Vector3(0, -WALL_THICK * 0.5, 0)
	add_child(floor)
	# Ceiling.
	var ceiling := _make_box(Vector3(ROOM_HALF_X * 2.0, WALL_THICK, ROOM_HALF_Z * 2.0), CEILING_COLOR)
	ceiling.position = Vector3(0, ROOM_HEIGHT + WALL_THICK * 0.5, 0)
	add_child(ceiling)
	# 4 walls.
	var nx := _make_box(Vector3(ROOM_HALF_X * 2.0, ROOM_HEIGHT, WALL_THICK), WALL_COLOR)
	nx.position = Vector3(0, ROOM_HEIGHT * 0.5, -ROOM_HALF_Z - WALL_THICK * 0.5)
	add_child(nx)
	var sx := _make_box(Vector3(ROOM_HALF_X * 2.0, ROOM_HEIGHT, WALL_THICK), WALL_COLOR)
	sx.position = Vector3(0, ROOM_HEIGHT * 0.5, ROOM_HALF_Z + WALL_THICK * 0.5)
	add_child(sx)
	var wz := _make_box(Vector3(WALL_THICK, ROOM_HEIGHT, ROOM_HALF_Z * 2.0), WALL_COLOR)
	wz.position = Vector3(-ROOM_HALF_X - WALL_THICK * 0.5, ROOM_HEIGHT * 0.5, 0)
	add_child(wz)
	var ez := _make_box(Vector3(WALL_THICK, ROOM_HEIGHT, ROOM_HALF_Z * 2.0), WALL_COLOR)
	ez.position = Vector3(ROOM_HALF_X + WALL_THICK * 0.5, ROOM_HEIGHT * 0.5, 0)
	add_child(ez)

	# Lighting: a warm key from above + a soft fill so corners aren't black.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 0.9
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(35.0), 0.0)
	add_child(sun)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.08, 0.06, 0.04)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.45, 0.35)
	environment.ambient_light_energy = 0.55
	env.environment = environment
	add_child(env)
	# A few accent lamps at the wall midpoints to give the room some character.
	for offset in [Vector3(0, ROOM_HEIGHT - 0.6, -ROOM_HALF_Z + 0.5),
				   Vector3(0, ROOM_HEIGHT - 0.6, ROOM_HALF_Z - 0.5),
				   Vector3(-ROOM_HALF_X + 0.5, ROOM_HEIGHT - 0.6, 0),
				   Vector3(ROOM_HALF_X - 0.5, ROOM_HEIGHT - 0.6, 0)]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.78, 0.40)
		lamp.light_energy = 1.6
		lamp.omni_range = 7.0
		lamp.position = offset
		add_child(lamp)


func _make_box(size: Vector3, color: Color) -> StaticBody3D:
	var sb := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	col.shape = box_shape
	sb.add_child(col)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mesh.material_override = mat
	sb.add_child(mesh)
	return sb


# --- Player ------------------------------------------------------------------

func _build_player() -> void:
	_player = CharacterBody3D.new()
	_player.add_to_group("player")
	_player.collision_layer = 1
	_player.collision_mask = 1
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = PLAYER_RADIUS
	capsule.height = PLAYER_HEIGHT
	col.shape = capsule
	col.position = Vector3(0, PLAYER_HEIGHT * 0.5, 0)
	_player.add_child(col)
	_camera = Camera3D.new()
	_camera.position = Vector3(0, CAMERA_HEIGHT, 0)
	_camera.fov = 75.0
	_player.add_child(_camera)
	# Spawn in the middle of the south side of the room, looking north.
	_player.position = Vector3(0, 0.05, ROOM_HALF_Z - 2.5)
	_player_yaw = 0.0
	_player_pitch = 0.0
	add_child(_player)


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	if _interactions_blocked:
		# Freeze movement while a 2D overlay (remove-card picker) is open.
		_player.velocity = Vector3.ZERO
		return
	var grounded := _player.is_on_floor()
	if not grounded:
		_player.velocity.y -= PLAYER_GRAVITY * delta
	if Input.is_action_just_pressed("jump") and grounded:
		_player.velocity.y = PLAYER_JUMP
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var local := Vector3(input_dir.x, 0, input_dir.y)
	var world_dir := (_player.transform.basis * local)
	world_dir.y = 0.0
	if world_dir.length() > 0.001:
		world_dir = world_dir.normalized()
	_player.velocity.x = world_dir.x * PLAYER_SPEED
	_player.velocity.z = world_dir.z * PLAYER_SPEED
	_player.move_and_slide()
	_update_focused_pedestal()


func _input(event: InputEvent) -> void:
	if _interactions_blocked:
		# Mouse look + interact disabled while overlay open. Esc handled via the
		# overlay's cancel button.
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_player_yaw -= event.relative.x * MOUSE_SENSITIVITY
		_player_pitch -= event.relative.y * MOUSE_SENSITIVITY
		_player_pitch = clamp(_player_pitch, -PI / 2.0 + 0.05, PI / 2.0 - 0.05)
		_player.rotation.y = _player_yaw
		if _camera != null:
			_camera.rotation.x = _player_pitch
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E:
			_try_interact()
		elif event.keycode == KEY_ESCAPE:
			# Esc toggles mouse capture (cheap pause). Doesn't leave the shop.
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


# --- Pedestals ---------------------------------------------------------------

func _build_pedestals() -> void:
	# 3 cards lined up against the north wall.
	var card_z: float = -ROOM_HALF_Z + 2.6
	for i in _card_offers.size():
		var x: float = -4.0 + 4.0 * i
		var ped := _make_card_pedestal(_card_offers[i])
		ped.position = Vector3(x, 0, card_z)
		add_child(ped)
		_pedestals.append(ped)

	# 2 passives flanking the east wall.
	for i in _passive_offers.size():
		var ped := _make_passive_pedestal(_passive_offers[i])
		ped.position = Vector3(ROOM_HALF_X - 2.4, 0, -3.0 + 4.0 * i)
		add_child(ped)
		_pedestals.append(ped)

	# Heal + remove pedestals on the west wall.
	var heal_ped := _make_service_pedestal(
		"heal",
		"Heal Station",
		"Restore +%d HP" % GameState.SHOP_HEAL_AMOUNT,
		GameState.SHOP_HEAL_PRICE,
		Color(0.30, 0.95, 0.45)
	)
	heal_ped.position = Vector3(-ROOM_HALF_X + 2.4, 0, -3.0)
	add_child(heal_ped)
	_pedestals.append(heal_ped)

	var remove_ped := _make_service_pedestal(
		"remove",
		"Forge Brazier",
		"Remove a card from your deck",
		GameState.REMOVE_CARD_PRICE,
		Color(1.00, 0.40, 0.30)
	)
	remove_ped.position = Vector3(-ROOM_HALF_X + 2.4, 0, 3.0)
	add_child(remove_ped)
	_pedestals.append(remove_ped)

	# Exit pad just south of the player spawn — turn around to leave.
	var exit_pad := _make_exit_pad()
	exit_pad.position = Vector3(0, 0, ROOM_HALF_Z - 0.8)
	add_child(exit_pad)
	_pedestals.append(exit_pad)


# Pedestals are a StaticBody3D base + a stack of meshes + a Label3D for the
# floating name/price. We tag each with metadata used by _try_interact.
func _make_pedestal_base(color: Color = PEDESTAL_COLOR) -> StaticBody3D:
	var sb := _make_box(Vector3(1.4, 1.0, 1.4), color)
	# Box pivot is centered, so offset up by half its height to sit on the floor.
	for c in sb.get_children():
		if c is CollisionShape3D or c is MeshInstance3D:
			c.position.y = 0.5
	return sb


func _make_label_3d(text: String, color: Color, height: float) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 1)
	label.outline_size = 8
	label.font_size = 36
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.no_depth_test = false
	label.position = Vector3(0, height, 0)
	return label


func _make_card_pedestal(card: CardData) -> StaticBody3D:
	var ped := _make_pedestal_base()
	ped.set_meta("kind", "card")
	ped.set_meta("card", card)
	var rarity_color: Color = RARITY_COLORS[clampi(card.rarity, 0, RARITY_COLORS.size() - 1)]
	var price: int = GameState.CARD_PRICES[clampi(card.rarity, 0, GameState.CARD_PRICES.size() - 1)]
	ped.set_meta("price", price)
	ped.set_meta("sold", false)
	# Card-shaped placeholder above the pedestal: a thin rounded box tinted by rarity.
	var card_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 1.3, 0.06)
	card_mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = rarity_color * 0.7 + Color(0.15, 0.12, 0.10, 0)
	mat.emission_enabled = true
	mat.emission = rarity_color
	mat.emission_energy_multiplier = 0.4
	card_mesh.material_override = mat
	card_mesh.position = Vector3(0, 1.85, 0)
	ped.add_child(card_mesh)
	# Label: card name + rarity + price.
	var label_text := "%s\n%s\n%d g" % [card.display_name, RARITY_NAMES[clampi(card.rarity, 0, RARITY_NAMES.size() - 1)], price]
	var label := _make_label_3d(label_text, Color(1.0, 0.95, 0.85), 2.85)
	ped.add_child(label)
	ped.set_meta("label", label)
	return ped


func _make_passive_pedestal(p: PassiveData) -> StaticBody3D:
	var ped := _make_pedestal_base()
	ped.set_meta("kind", "passive")
	ped.set_meta("passive", p)
	var rarity_color: Color = RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)]
	var price: int = GameState.PASSIVE_PRICES[clampi(p.rarity, 0, GameState.PASSIVE_PRICES.size() - 1)]
	ped.set_meta("price", price)
	ped.set_meta("sold", false)
	# Glowing orb above the pedestal.
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	orb.mesh = sphere
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = rarity_color
	orb_mat.emission_enabled = true
	orb_mat.emission = rarity_color
	orb_mat.emission_energy_multiplier = 3.0
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = orb_mat
	orb.position = Vector3(0, 1.55, 0)
	ped.add_child(orb)
	var label_text := "%s\n%s\n%d g" % [p.display_name, RARITY_NAMES[clampi(p.rarity, 0, RARITY_NAMES.size() - 1)], price]
	var label := _make_label_3d(label_text, Color(1.0, 0.95, 0.85), 2.4)
	ped.add_child(label)
	ped.set_meta("label", label)
	return ped


func _make_service_pedestal(kind: String, title: String, subtitle: String, price: int, accent: Color) -> StaticBody3D:
	var ped := _make_pedestal_base(PEDESTAL_COLOR.lerp(accent, 0.25))
	ped.set_meta("kind", kind)
	ped.set_meta("price", price)
	ped.set_meta("sold", false)
	# Service marker: a tall thin emissive cylinder so it reads from across the room.
	var marker := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.18
	cyl.height = 1.2
	marker.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = accent
	mat.emission_enabled = true
	mat.emission = accent
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = mat
	marker.position = Vector3(0, 1.6, 0)
	ped.add_child(marker)
	var label_text := "%s\n%s\n%d g" % [title, subtitle, price]
	var label := _make_label_3d(label_text, accent.lerp(Color(1, 1, 1), 0.4), 2.7)
	ped.add_child(label)
	ped.set_meta("label", label)
	return ped


func _make_exit_pad() -> StaticBody3D:
	# Low orange pad — walking onto it is the trigger; pressing E also exits.
	var pad := _make_box(Vector3(2.2, 0.12, 2.2), EXIT_PAD_COLOR)
	for c in pad.get_children():
		if c is CollisionShape3D or c is MeshInstance3D:
			c.position.y = 0.06
		if c is MeshInstance3D:
			var m := StandardMaterial3D.new()
			m.albedo_color = EXIT_PAD_COLOR
			m.emission_enabled = true
			m.emission = EXIT_PAD_COLOR
			m.emission_energy_multiplier = 2.5
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			c.material_override = m
	pad.set_meta("kind", "exit")
	pad.set_meta("price", 0)
	pad.set_meta("sold", false)
	var label := _make_label_3d("Exit Shop\n(stand on pad or press E)", Color(1.0, 0.85, 0.45), 1.6)
	pad.add_child(label)
	pad.set_meta("label", label)
	# Trigger Area3D so the player can simply walk into the pad to leave.
	var trigger := Area3D.new()
	trigger.collision_layer = 0
	trigger.monitoring = true
	trigger.monitorable = false
	var tcol := CollisionShape3D.new()
	var tbox := BoxShape3D.new()
	tbox.size = Vector3(2.0, 1.5, 2.0)
	tcol.shape = tbox
	tcol.position = Vector3(0, 0.75, 0)
	trigger.add_child(tcol)
	trigger.body_entered.connect(_on_exit_pad_entered)
	pad.add_child(trigger)
	return pad


func _on_exit_pad_entered(body: Node) -> void:
	if body == _player and not _interactions_blocked:
		_leave_shop()


# --- Focus + interact --------------------------------------------------------

func _update_focused_pedestal() -> void:
	# Use a forward raycast from the camera to pick out a focused pedestal.
	# Simpler than rolling a generic Area3D + collision-mask system, and the
	# player intent ("looking at the heal stand") matches the ray model.
	if _camera == null:
		_set_focused(null)
		return
	var space := get_world_3d().direct_space_state
	var from: Vector3 = _camera.global_position
	var dir: Vector3 = -_camera.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * INTERACT_RANGE)
	query.exclude = [_player]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)
	var target: Node3D = null
	if hit and hit.has("collider"):
		var c: Node = hit.collider
		# Pedestal is a StaticBody3D, but its collision shape is a child — both
		# our ray and overlap test need to climb to the pedestal node. Currently
		# pedestals are top-level StaticBody3Ds, so collider IS the pedestal.
		if c is Node3D and c.has_meta("kind"):
			target = c
	_set_focused(target)


func _set_focused(target: Node3D) -> void:
	if target == _focused:
		_refresh_prompt()
		return
	_focused = target
	_refresh_prompt()


func _try_interact() -> void:
	if _focused == null:
		return
	var kind: String = _focused.get_meta("kind", "")
	match kind:
		"card": _buy_card(_focused)
		"passive": _buy_passive(_focused)
		"heal": _buy_heal(_focused)
		"remove": _open_remove_overlay(_focused)
		"exit": _leave_shop()


func _mark_pedestal_sold(ped: Node3D, sold_text: String = "SOLD") -> void:
	ped.set_meta("sold", true)
	var label = ped.get_meta("label", null)
	if label is Label3D:
		label.text = "%s\n[%s]" % [label.text, sold_text]
		label.modulate = Color(0.55, 0.55, 0.55)
	# Dim the pedestal mesh to communicate the sold state.
	for c in ped.get_children():
		if c is MeshInstance3D:
			var mat: Material = c.material_override
			if mat is StandardMaterial3D:
				var dimmed := mat as StandardMaterial3D
				dimmed.albedo_color = dimmed.albedo_color * 0.4
				dimmed.emission_energy_multiplier = max(0.0, dimmed.emission_energy_multiplier * 0.2)


# --- Buy actions -------------------------------------------------------------

func _buy_card(ped: Node3D) -> void:
	if bool(ped.get_meta("sold", false)):
		return
	var card: CardData = ped.get_meta("card")
	var price: int = int(ped.get_meta("price", 0))
	if not GameState.spend_gold(price):
		return
	GameState.add_card(card)
	_mark_pedestal_sold(ped)
	_refresh_prompt()


func _buy_passive(ped: Node3D) -> void:
	if bool(ped.get_meta("sold", false)):
		return
	var p: PassiveData = ped.get_meta("passive")
	var price: int = int(ped.get_meta("price", 0))
	if not GameState.spend_gold(price):
		return
	GameState.acquire_passive(p)
	_mark_pedestal_sold(ped)
	_refresh_prompt()


func _buy_heal(ped: Node3D) -> void:
	if bool(ped.get_meta("sold", false)):
		return
	var price: int = int(ped.get_meta("price", 0))
	if GameState.player_hp >= GameState.player_max_hp:
		# Don't burn gold on a no-op heal.
		return
	if not GameState.spend_gold(price):
		return
	GameState.player_hp = mini(GameState.player_hp + GameState.SHOP_HEAL_AMOUNT, GameState.player_max_hp)
	GameState.player_stats_changed.emit()
	_mark_pedestal_sold(ped)
	_refresh_prompt()


func _leave_shop() -> void:
	# Releasing capture before swap so the next phase's UI is interactive.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.complete_side_phase()


# --- Remove-card overlay (2D) ------------------------------------------------

func _open_remove_overlay(ped: Node3D) -> void:
	if bool(ped.get_meta("sold", false)):
		return
	if _remove_overlay != null and is_instance_valid(_remove_overlay):
		return
	_interactions_blocked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_remove_overlay = Control.new()
	_full_rect(_remove_overlay)
	_remove_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_remove_overlay)
	var backdrop := ColorRect.new()
	_full_rect(backdrop)
	backdrop.color = Color(0, 0, 0, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_remove_overlay.add_child(backdrop)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(960, 640)
	_remove_overlay.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)
	var title := Label.new()
	title.text = "Click Remove on the card you want to delete (%d gold)" % GameState.REMOVE_CARD_PRICE
	title.add_theme_font_size_override("font_size", 20)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(120, 36)
	cancel_btn.pressed.connect(_close_remove_overlay)
	header.add_child(cancel_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	var cards: Array[CardData] = GameState.full_deck()
	cards.sort_custom(func(a: CardData, b: CardData) -> bool: return a.display_name < b.display_name)
	for card in cards:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		grid.add_child(col)
		var view := CARD_SCENE.instantiate()
		col.add_child(view)
		view.set_card(card, -1)
		var btn := Button.new()
		btn.text = "Remove"
		btn.custom_minimum_size = Vector2(140, 32)
		btn.pressed.connect(_on_confirm_remove.bind(card, ped))
		col.add_child(btn)


func _close_remove_overlay() -> void:
	if _remove_overlay != null and is_instance_valid(_remove_overlay):
		_remove_overlay.queue_free()
	_remove_overlay = null
	_interactions_blocked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_confirm_remove(card: CardData, ped: Node3D) -> void:
	if not GameState.spend_gold(GameState.REMOVE_CARD_PRICE):
		_close_remove_overlay()
		return
	GameState.remove_card(card)
	_mark_pedestal_sold(ped)
	_close_remove_overlay()
	_refresh_prompt()


# --- UI overlay --------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 5
	add_child(_ui)

	_stats_hud = HBoxContainer.new()
	_stats_hud.set_script(PLAYER_STATS_HUD_SCRIPT)
	_stats_hud.anchor_left = 0.0
	_stats_hud.anchor_top = 0.0
	_stats_hud.offset_left = 16.0
	_stats_hud.offset_top = 16.0
	_ui.add_child(_stats_hud)

	_gold_label = Label.new()
	_gold_label.add_theme_font_size_override("font_size", 26)
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.30))
	_gold_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_gold_label.add_theme_constant_override("outline_size", 6)
	_gold_label.anchor_left = 1.0
	_gold_label.anchor_top = 0.0
	_gold_label.anchor_right = 1.0
	_gold_label.anchor_bottom = 0.0
	_gold_label.offset_left = -260.0
	_gold_label.offset_top = 16.0
	_gold_label.offset_right = -16.0
	_gold_label.offset_bottom = 56.0
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ui.add_child(_gold_label)

	_prompt_label = Label.new()
	_prompt_label.add_theme_font_size_override("font_size", 22)
	_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.7))
	_prompt_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_prompt_label.add_theme_constant_override("outline_size", 6)
	_prompt_label.anchor_left = 0.0
	_prompt_label.anchor_top = 1.0
	_prompt_label.anchor_right = 1.0
	_prompt_label.anchor_bottom = 1.0
	_prompt_label.offset_left = 0.0
	_prompt_label.offset_top = -120.0
	_prompt_label.offset_right = 0.0
	_prompt_label.offset_bottom = -60.0
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.text = ""
	_ui.add_child(_prompt_label)

	# Crosshair so the player has an aim reference for "what am I looking at".
	_crosshair = ColorRect.new()
	_crosshair.color = Color(1, 1, 1, 0.8)
	_crosshair.custom_minimum_size = Vector2(4, 4)
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.offset_left = -2.0
	_crosshair.offset_top = -2.0
	_crosshair.offset_right = 2.0
	_crosshair.offset_bottom = 2.0
	_ui.add_child(_crosshair)

	# A static "controls" hint on first entry so the player knows how to play.
	var hint := Label.new()
	hint.text = "WASD move  ·  Mouse look  ·  Space jump  ·  E interact  ·  Walk to exit pad to leave"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	hint.add_theme_constant_override("outline_size", 4)
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -34.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(hint)


func _refresh_gold_label() -> void:
	if _gold_label != null:
		_gold_label.text = "Gold: %d" % GameState.gold


func _on_gold_changed() -> void:
	_refresh_gold_label()


func _refresh_prompt() -> void:
	if _prompt_label == null:
		return
	if _focused == null:
		_prompt_label.text = ""
		return
	var kind: String = _focused.get_meta("kind", "")
	var sold: bool = bool(_focused.get_meta("sold", false))
	if sold:
		_prompt_label.text = "[Sold]"
		return
	var price: int = int(_focused.get_meta("price", 0))
	var afford: bool = GameState.gold >= price
	var afford_tag: String = "" if afford else "  (not enough gold)"
	match kind:
		"card":
			var card: CardData = _focused.get_meta("card")
			_prompt_label.text = "[E] Buy %s — %d g%s" % [card.display_name, price, afford_tag]
		"passive":
			var p: PassiveData = _focused.get_meta("passive")
			_prompt_label.text = "[E] Acquire %s — %d g%s" % [p.display_name, price, afford_tag]
		"heal":
			var heal_tag: String = ""
			if GameState.player_hp >= GameState.player_max_hp:
				heal_tag = "  (already at full HP)"
			elif not afford:
				heal_tag = afford_tag
			_prompt_label.text = "[E] Heal +%d HP — %d g%s" % [GameState.SHOP_HEAL_AMOUNT, price, heal_tag]
		"remove":
			_prompt_label.text = "[E] Remove a card — %d g%s" % [price, afford_tag]
		"exit":
			_prompt_label.text = "[E] Leave Shop"


func _full_rect(c: Control) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0
