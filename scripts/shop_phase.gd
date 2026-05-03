extends Node3D

# 3D walkable warehouse store with item-pickup shopping mechanics.
#
# Layout: rectangular Home-Depot-style big-box. Front zone (high +Z) holds:
#   - "Basic" section in the front-right with low (1.2m) walls — contains all
#     7 offerings (3 random cards / 2 random passives / heal voucher /
#     remove-card voucher).
#   - "Checkout" zone in the front-left — long counter, total-display screen,
#     Checkout button.
#   - Open central area — wire-mesh shopping cart spawn + player spawn + exit pad.
# Back of store: 4 themed locked aisles (Construction / Decor / Gardening /
# Kitchen) extending in -Z, blocked by caution tape with prop previews.
#
# Shopping flow:
#   1. Press E on a floating item (card / passive / voucher) on a pedestal to
#      pick it up. Item is reparented to the camera and floats in front.
#   2. Optionally press E on a shopping cart to grab it (cart follows player).
#      With cart grabbed and an item in hand, looking at the basket + E drops
#      the item into the cart.
#   3. Take items to the front-left checkout counter. Holding an item + E on
#      the counter places it flat. Walking up to the counter with a cart full
#      of items auto-stages each into the counter at 0.5s intervals.
#   4. Press E on the Checkout button — funds are deducted and items applied
#      (cards added to deck, passives acquired, heal applied, etc).
#   5. Walking onto the exit pad pops a 3-option modal: Continue (auto-refund),
#      Check out (process everything held + cart + counter), Go back (cancel).
#
# Pedestals restock if you place an item back where it came from (E on the
# source pedestal while holding the matching item).

const CARD_SCENE := preload("res://scenes/card.tscn")
const PLAYER_STATS_HUD_SCRIPT := preload("res://scripts/player_stats_hud.gd")

# --- Layout ------------------------------------------------------------------

const STORE_HALF_X: float = 22.0
const STORE_HALF_Z: float = 22.0
const STORE_HEIGHT: float = 9.0
const WALL_THICK: float = 0.4
# Expanded front zone so item placement no longer clips into the aisle area.
const FRONT_ZONE_DEPTH: float = 14.0
const FRONT_ZONE_Z_INNER: float = STORE_HALF_Z - FRONT_ZONE_DEPTH  # = 8.0

# Aisle constants (locked themed sections in the back).
const AISLE_COUNT: int = 4
const AISLE_WIDTH: float = 7.6
const SHELF_THICK: float = 1.6
const SHELF_HEIGHT: float = 4.4

# Basic section (front-right): low-walled mini section perpendicular to the
# main aisles. Walls are 1.2m so the player can see over them. Open on the -X
# side toward the central walking area.
const BASIC_X_MIN: float = 5.0
const BASIC_X_MAX: float = 19.0
const BASIC_Z_MIN: float = 9.0
const BASIC_Z_MAX: float = 21.0
const BASIC_WALL_HEIGHT: float = 1.2

# Checkout zone (front-left): long counter along the +Z (front) wall + a
# checkout button on top. Open on the -Z side toward the central area.
const CHECKOUT_X_MIN: float = -19.0
const CHECKOUT_X_MAX: float = -5.0
const COUNTER_LENGTH: float = 9.0
const COUNTER_DEPTH: float = 1.6
const COUNTER_HEIGHT: float = 1.0
const COUNTER_X_CENTER: float = -12.0
const COUNTER_Z_CENTER: float = STORE_HALF_Z - COUNTER_DEPTH * 0.5 - 0.6

# Cart spawn — central front zone, near the player's spawn so it's easy to grab.
const CART_SPAWN_POS := Vector3(-2.0, 0.0, 17.0)

# --- Visual palette ----------------------------------------------------------

const FLOOR_COLOR := Color(0.55, 0.55, 0.57)
const WALL_COLOR := Color(0.86, 0.84, 0.80)
const CEILING_COLOR := Color(0.18, 0.18, 0.20)
const BEAM_COLOR := Color(0.28, 0.30, 0.34)
const SHELF_COLOR := Color(0.30, 0.32, 0.36)
const SHELF_TRIM := Color(0.85, 0.55, 0.10)
const CAUTION_TAPE_COLOR := Color(1.00, 0.85, 0.10)
const COMING_SOON_COLOR := Color(1.00, 0.40, 0.30)
const SECTION_SIGN_BG := Color(0.95, 0.62, 0.10)
const SECTION_SIGN_FG := Color(1.00, 1.00, 1.00)
const PEDESTAL_COLOR := Color(0.55, 0.42, 0.22)
const BASIC_WALL_COLOR := Color(0.78, 0.74, 0.66)
const COUNTER_COLOR := Color(0.72, 0.66, 0.55)
const COUNTER_TRIM := Color(0.40, 0.32, 0.22)
const CART_FRAME := Color(0.55, 0.58, 0.62)
const CART_HANDLE := Color(0.85, 0.20, 0.18)
const EXIT_PAD_COLOR := Color(0.95, 0.55, 0.20)
# Door mounted flat against the south wall — replaces the old floor pad.
const EXIT_DOOR_W: float = 1.6
const EXIT_DOOR_H: float = 2.4
const EXIT_DOOR_T: float = 0.10
const EXIT_DOOR_FRAME_THICK: float = 0.12
const EXIT_DOOR_FRAME_DEPTH: float = 0.06
const EXIT_DOOR_COLOR := Color(0.45, 0.30, 0.18)
const EXIT_DOOR_FRAME_COLOR := Color(0.92, 0.88, 0.78)
const EXIT_DOOR_HANDLE_COLOR := Color(0.85, 0.75, 0.30)
const CHECKOUT_BTN_COLOR := Color(0.30, 0.85, 0.35)
const CHECKOUT_BTN_DISABLED := Color(0.50, 0.30, 0.25)

const AISLE_NAMES: Array[String] = ["Construction", "Decor", "Gardening", "Kitchen"]
const AISLE_NUMBERS: Array[String] = ["1", "2", "3", "4"]
const AISLE_TINTS: Array[Color] = [
	Color(0.95, 0.62, 0.20),
	Color(0.85, 0.55, 0.95),
	Color(0.40, 0.85, 0.45),
	Color(0.55, 0.78, 0.95),
]

const RARITY_COLORS: Array[Color] = [
	Color(0.78, 0.82, 0.92),
	Color(0.55, 0.95, 0.55),
	Color(0.45, 0.70, 1.00),
	Color(0.95, 0.55, 1.00),
]
const RARITY_NAMES: Array[String] = ["Normal", "Uncommon", "Rare", "Ultra Rare"]

# --- Interaction tuning ------------------------------------------------------

const INTERACT_RANGE: float = 3.5
const PREVIEW_RANGE: float = 4.5
const CARD_VIEWPORT_SIZE := Vector2i(280, 400)
const CARD_PIXEL_SIZE: float = 0.0036
# Where a held item floats in camera-local space + how much to shrink it.
# Tucked into the bottom-right corner of the view — far enough below + right
# of the crosshair that it never blocks the player's aim or what they're
# walking toward. Scale brings the held item down so a card-sized sprite is
# a small thumbnail instead of filling the screen.
const HELD_OFFSET := Vector3(0.42, -0.32, -0.65)
const HELD_SCALE: float = 0.36

# Cart auto-stage timing.
const CART_STAGE_INTERVAL: float = 0.5

# --- Player tuning -----------------------------------------------------------

const PLAYER_SPEED: float = 14
const PLAYER_JUMP: float = 6.5
const PLAYER_GRAVITY: float = 22.0
const MOUSE_SENSITIVITY: float = 0.003
const PLAYER_RADIUS: float = 0.4
const PLAYER_HEIGHT: float = 1.6
const CAMERA_HEIGHT: float = 1.55
const CART_FOLLOW_OFFSET: float = 1.4   # how far in front of player the cart sits
const CART_FOLLOW_LERP: float = 12.0    # how snappy the cart catches up

# --- State -------------------------------------------------------------------

var _card_offers: Array[CardData] = []
var _passive_offers: Array[PassiveData] = []
var _player: CharacterBody3D
var _camera: Camera3D
var _player_yaw: float = 0.0
var _player_pitch: float = 0.0
var _interactions_blocked: bool = false
# All pedestals (so we can find empty ones for restock).
var _pedestals: Array[Node3D] = []
# All items that exist this shop visit (for cleanup + bookkeeping).
var _items: Array[Node3D] = []
# All raycast-targetable nodes (for prompt + interaction). Each has set_meta("kind", ...).
var _focused: Node3D = null
var _held_item: Node3D = null
# Cart in the world (always exists). When the player has grabbed it,
# _cart_grabbed is true and the cart follows the player.
var _cart: Node3D
var _cart_grabbed: bool = false
# Counter + checkout button refs.
var _counter: Node3D
var _checkout_button: Node3D
var _counter_total_label: Label3D
# Auto-stage queue: items pending transfer from cart to counter.
var _stage_queue: Array[Node3D] = []
var _stage_timer: float = 0.0

# UI.
var _ui: CanvasLayer
var _gold_label: Label
var _prompt_label: Label
var _desc_label: Label
var _stats_hud: HBoxContainer
var _crosshair: ColorRect
var _remove_overlay: Control = null
# Card preview overlay.
var _preview_overlay: Control
var _preview_base_slot: PanelContainer
var _preview_upgraded_slot: PanelContainer
var _preview_base_view: Control = null
var _preview_upgraded_view: Control = null
# Exit confirmation modal.
var _exit_modal: Control = null
# Pending card-to-remove (set when remove voucher is picked up).
var _pending_remove_card: CardData = null


func _ready() -> void:
	_roll_offers()
	_build_environment()
	_build_basic_section()
	_build_checkout_zone()
	_build_cart()
	_build_player()
	_build_pedestals_and_items()
	_build_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not GameState.gold_changed.is_connected(_on_gold_changed):
		GameState.gold_changed.connect(_on_gold_changed)
	_refresh_gold_label()
	_refresh_counter_total()


func _exit_tree() -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _roll_offers() -> void:
	_card_offers = GameState.roll_reward_options(3)
	_passive_offers = GameState.roll_passive_options(2)


# --- World shell -------------------------------------------------------------

func _build_environment() -> void:
	_build_shop_shell()
	_build_aisle_shelves()
	for i in AISLE_COUNT:
		_build_locked_aisle(i)
	_build_lighting()


func _aisle_group_width() -> float:
	return float(AISLE_COUNT) * AISLE_WIDTH + float(AISLE_COUNT - 1) * SHELF_THICK


func _aisle_center_x(idx: int) -> float:
	var gw: float = _aisle_group_width()
	return -gw * 0.5 + AISLE_WIDTH * 0.5 + float(idx) * (AISLE_WIDTH + SHELF_THICK)


func _build_shop_shell() -> void:
	var floor_body := _make_box(Vector3(STORE_HALF_X * 2.0, WALL_THICK, STORE_HALF_Z * 2.0), FLOOR_COLOR)
	floor_body.position = Vector3(0, -WALL_THICK * 0.5, 0)
	add_child(floor_body)
	var ceiling := _make_box(Vector3(STORE_HALF_X * 2.0, WALL_THICK, STORE_HALF_Z * 2.0), CEILING_COLOR)
	ceiling.position = Vector3(0, STORE_HEIGHT + WALL_THICK * 0.5, 0)
	add_child(ceiling)
	# Perimeter walls.
	var w_north := _make_box(Vector3(STORE_HALF_X * 2.0, STORE_HEIGHT, WALL_THICK), WALL_COLOR)
	w_north.position = Vector3(0, STORE_HEIGHT * 0.5, -STORE_HALF_Z - WALL_THICK * 0.5)
	add_child(w_north)
	var w_south := _make_box(Vector3(STORE_HALF_X * 2.0, STORE_HEIGHT, WALL_THICK), WALL_COLOR)
	w_south.position = Vector3(0, STORE_HEIGHT * 0.5, STORE_HALF_Z + WALL_THICK * 0.5)
	add_child(w_south)
	var w_west := _make_box(Vector3(WALL_THICK, STORE_HEIGHT, STORE_HALF_Z * 2.0), WALL_COLOR)
	w_west.position = Vector3(-STORE_HALF_X - WALL_THICK * 0.5, STORE_HEIGHT * 0.5, 0)
	add_child(w_west)
	var w_east := _make_box(Vector3(WALL_THICK, STORE_HEIGHT, STORE_HALF_Z * 2.0), WALL_COLOR)
	w_east.position = Vector3(STORE_HALF_X + WALL_THICK * 0.5, STORE_HEIGHT * 0.5, 0)
	add_child(w_east)
	# Steel beams + corner columns.
	for i in 5:
		var t: float = float(i) / 4.0
		var z: float = lerpf(-STORE_HALF_Z + 2.0, STORE_HALF_Z - 2.0, t)
		var beam := _make_box(Vector3(STORE_HALF_X * 2.0, 0.4, 0.5), BEAM_COLOR)
		beam.position = Vector3(0, STORE_HEIGHT - 0.5, z)
		add_child(beam)
	for cx in [-STORE_HALF_X + 1.0, STORE_HALF_X - 1.0]:
		for cz in [-STORE_HALF_Z + 1.0, STORE_HALF_Z - 1.0]:
			var col_post := _make_box(Vector3(0.6, STORE_HEIGHT, 0.6), BEAM_COLOR)
			col_post.position = Vector3(cx, STORE_HEIGHT * 0.5, cz)
			add_child(col_post)
	# Front-of-store banner spans the central area, between Basic + Checkout.
	var banner := _make_label_3d_simple(
		"ARCHIDECK DEPOT",
		Color(1.0, 0.85, 0.30),
		Vector3(0, STORE_HEIGHT - 2.6, FRONT_ZONE_Z_INNER + 1.0),
		56,
		0.0
	)
	add_child(banner)


func _build_aisle_shelves() -> void:
	var gw: float = _aisle_group_width()
	var aisle_z_back: float = -STORE_HALF_Z + 1.0
	var aisle_z_front: float = FRONT_ZONE_Z_INNER
	var shelf_length: float = aisle_z_front - aisle_z_back
	var shelf_z_center: float = (aisle_z_front + aisle_z_back) * 0.5
	for i in AISLE_COUNT - 1:
		var x: float = -gw * 0.5 + AISLE_WIDTH + (AISLE_WIDTH + SHELF_THICK) * float(i) + SHELF_THICK * 0.5
		_make_shelving_row(Vector3(x, 0, shelf_z_center), Vector3(SHELF_THICK, SHELF_HEIGHT, shelf_length))
	for x in [-gw * 0.5 - SHELF_THICK * 0.5, gw * 0.5 + SHELF_THICK * 0.5]:
		_make_shelving_row(Vector3(x, 0, shelf_z_center), Vector3(SHELF_THICK, SHELF_HEIGHT, shelf_length))


func _make_shelving_row(center: Vector3, size: Vector3) -> void:
	var frame := _make_box(size, SHELF_COLOR)
	frame.position = center + Vector3(0, size.y * 0.5, 0)
	add_child(frame)
	for level in 4:
		var plank_y: float = (size.y / 4.0) * (float(level) + 0.5)
		var plank := _make_box(Vector3(size.x * 1.05, 0.06, size.z * 0.95), SHELF_TRIM)
		plank.position = center + Vector3(0, plank_y, 0)
		add_child(plank)


func _build_locked_aisle(idx: int) -> void:
	var x: float = _aisle_center_x(idx)
	var entry_z: float = FRONT_ZONE_Z_INNER
	_build_overhead_aisle_sign(idx, x, entry_z)
	# Two flat caution-tape stripes — flat (no zigzag) so prop previews stay readable.
	var tape_width: float = AISLE_WIDTH - 0.6
	for y in [1.0, 1.7]:
		var stripe := _make_box(Vector3(tape_width, 0.10, 0.06), CAUTION_TAPE_COLOR)
		stripe.position = Vector3(x, y, entry_z)
		var mesh: MeshInstance3D = stripe.get_child(1)
		if mesh is MeshInstance3D:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = CAUTION_TAPE_COLOR
			mat.emission_enabled = true
			mat.emission = CAUTION_TAPE_COLOR
			mat.emission_energy_multiplier = 0.5
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mesh.material_override = mat
		add_child(stripe)
	var placard := _make_box(Vector3(1.6, 1.2, 0.08), Color(0.95, 0.92, 0.85))
	placard.position = Vector3(x, 0.7, entry_z - 1.1)
	add_child(placard)
	var placard_label := _make_label_3d_simple(
		"COMING SOON",
		COMING_SOON_COLOR,
		Vector3(x, 0.85, entry_z - 1.05),
		36,
		0.0
	)
	add_child(placard_label)
	_build_aisle_props(idx, x)


func _build_overhead_aisle_sign(idx: int, x: float, entry_z: float) -> void:
	var sign_h: float = 1.4
	var sign_y: float = STORE_HEIGHT - 2.0
	var body := _make_box(Vector3(AISLE_WIDTH - 0.4, sign_h, 0.18), SECTION_SIGN_BG)
	body.position = Vector3(x, sign_y, entry_z + 0.3)
	var body_mesh: MeshInstance3D = body.get_child(1)
	if body_mesh is MeshInstance3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SECTION_SIGN_BG
		mat.emission_enabled = true
		mat.emission = SECTION_SIGN_BG
		mat.emission_energy_multiplier = 0.5
		body_mesh.material_override = mat
	add_child(body)
	for sx in [-AISLE_WIDTH * 0.3, AISLE_WIDTH * 0.3]:
		var cable := _make_box(Vector3(0.06, STORE_HEIGHT - sign_y - sign_h * 0.5, 0.06), Color(0.18, 0.18, 0.22))
		cable.position = Vector3(x + sx, (sign_y + sign_h * 0.5 + STORE_HEIGHT) * 0.5, entry_z + 0.3)
		add_child(cable)
	var aisle_num := _make_label_3d_simple(
		AISLE_NUMBERS[idx],
		SECTION_SIGN_FG,
		Vector3(x - AISLE_WIDTH * 0.35, sign_y + 0.05, entry_z + 0.40),
		78,
		0.0
	)
	add_child(aisle_num)
	var name_lbl := _make_label_3d_simple(
		AISLE_NAMES[idx].to_upper(),
		SECTION_SIGN_FG,
		Vector3(x + 0.6, sign_y + 0.05, entry_z + 0.40),
		54,
		0.0
	)
	add_child(name_lbl)


func _build_aisle_props(idx: int, x: float) -> void:
	match AISLE_NAMES[idx]:
		"Construction": _build_construction_props(x)
		"Decor": _build_decor_props(x)
		"Gardening": _build_gardening_props(x)
		"Kitchen": _build_kitchen_props(x)


const AISLE_PROP_Z_NEAR: float = FRONT_ZONE_Z_INNER - 2.5
const AISLE_PROP_Z_FAR: float = -STORE_HALF_Z + 3.0


func _build_construction_props(x: float) -> void:
	for i in 3:
		var z: float = lerpf(AISLE_PROP_Z_NEAR - 1.0, AISLE_PROP_Z_FAR + 4.0, float(i) / 2.0)
		var stack := _make_box(Vector3(2.4, 0.5, 0.6), Color(0.62, 0.42, 0.20))
		stack.position = Vector3(x + AISLE_WIDTH * 0.3, 0.25, z)
		add_child(stack)
		var top_stack := _make_box(Vector3(2.4, 0.3, 0.55), Color(0.55, 0.36, 0.18))
		top_stack.position = Vector3(x + AISLE_WIDTH * 0.3, 0.65, z)
		add_child(top_stack)
	_make_sawhorse(Vector3(x - AISLE_WIDTH * 0.25, 0, AISLE_PROP_Z_NEAR - 1.0))
	_make_sawhorse(Vector3(x - AISLE_WIDTH * 0.20, 0, AISLE_PROP_Z_NEAR - 3.0))
	for i in 3:
		var can := _make_box(Vector3(0.45, 0.50, 0.45), Color(0.70, 0.70, 0.74))
		can.position = Vector3(x - AISLE_WIDTH * 0.3 + i * 0.6, 0.25, AISLE_PROP_Z_FAR + 1.5)
		add_child(can)
		var lid := _make_box(Vector3(0.46, 0.06, 0.46), [Color(0.90, 0.30, 0.20), Color(0.20, 0.55, 0.90), Color(0.30, 0.85, 0.40)][i])
		lid.position = Vector3(x - AISLE_WIDTH * 0.3 + i * 0.6, 0.53, AISLE_PROP_Z_FAR + 1.5)
		add_child(lid)
	var ladder := _make_box(Vector3(0.6, 3.6, 0.18), Color(0.85, 0.55, 0.25))
	ladder.position = Vector3(x + AISLE_WIDTH * 0.32, 1.8, -2.0)
	ladder.rotation.x = deg_to_rad(-12.0)
	add_child(ladder)
	var tb := _make_box(Vector3(0.7, 0.4, 0.4), Color(0.85, 0.20, 0.18))
	tb.position = Vector3(x, 0.2, AISLE_PROP_Z_NEAR - 4.5)
	add_child(tb)
	var hat_base := _make_box(Vector3(0.32, 0.06, 0.32), Color(0.95, 0.65, 0.10))
	hat_base.position = Vector3(x + 0.1, 0.06, AISLE_PROP_Z_NEAR - 4.5)
	add_child(hat_base)


func _make_sawhorse(base: Vector3) -> void:
	var beam := _make_box(Vector3(1.3, 0.10, 0.18), Color(0.55, 0.36, 0.20))
	beam.position = base + Vector3(0, 0.85, 0)
	add_child(beam)
	for sx in [-0.55, 0.55]:
		for sz in [-0.18, 0.18]:
			var leg := _make_box(Vector3(0.08, 0.85, 0.08), Color(0.45, 0.30, 0.16))
			leg.position = base + Vector3(sx, 0.4, sz)
			leg.rotation = Vector3(deg_to_rad(8.0 * sign(sz)), 0, deg_to_rad(8.0 * sign(sx)))
			add_child(leg)


func _build_decor_props(x: float) -> void:
	_make_floor_lamp(Vector3(x - AISLE_WIDTH * 0.30, 0, AISLE_PROP_Z_NEAR - 1.5), Color(0.95, 0.85, 0.65))
	_make_floor_lamp(Vector3(x + AISLE_WIDTH * 0.30, 0, AISLE_PROP_Z_FAR + 2.5), Color(0.85, 0.65, 0.95))
	for i in 3:
		var z: float = lerpf(AISLE_PROP_Z_NEAR - 0.5, AISLE_PROP_Z_FAR + 4.0, float(i) / 2.0)
		var frame := _make_box(Vector3(0.06, 1.0, 0.8), Color(0.45, 0.30, 0.20))
		frame.position = Vector3(x + AISLE_WIDTH * 0.45, 1.7, z)
		add_child(frame)
		var art_color: Color = [Color(0.45, 0.65, 0.85), Color(0.85, 0.55, 0.30), Color(0.65, 0.45, 0.85)][i]
		var art := _make_box(Vector3(0.04, 0.85, 0.65), art_color)
		art.position = Vector3(x + AISLE_WIDTH * 0.45 - 0.02, 1.7, z)
		add_child(art)
	for i in 2:
		var vase := _make_box(Vector3(0.32, 0.85, 0.32), [Color(0.92, 0.85, 0.65), Color(0.30, 0.45, 0.55)][i])
		vase.position = Vector3(x - AISLE_WIDTH * 0.30 + i * 0.6, 0.42, -1.0)
		add_child(vase)
	for i in 3:
		var pillow := _make_box(Vector3(0.55, 0.18, 0.40), [Color(0.85, 0.65, 0.75), Color(0.65, 0.85, 0.78), Color(0.85, 0.85, 0.65)][i])
		pillow.position = Vector3(x, 0.10 + i * 0.2, AISLE_PROP_Z_FAR + 1.0)
		add_child(pillow)
	var clock := _make_box(Vector3(0.06, 0.8, 0.8), Color(0.85, 0.85, 0.85))
	clock.position = Vector3(x + AISLE_WIDTH * 0.45, 3.2, AISLE_PROP_Z_FAR + 5.0)
	add_child(clock)


func _make_floor_lamp(base: Vector3, shade_color: Color) -> void:
	var pole := _make_box(Vector3(0.10, 1.8, 0.10), Color(0.18, 0.18, 0.20))
	pole.position = base + Vector3(0, 0.9, 0)
	add_child(pole)
	var shade := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.64
	shade.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = shade_color
	mat.emission_enabled = true
	mat.emission = shade_color
	mat.emission_energy_multiplier = 1.4
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.material_override = mat
	shade.position = base + Vector3(0, 1.95, 0)
	add_child(shade)


func _build_gardening_props(x: float) -> void:
	for i in 4:
		var z: float = lerpf(AISLE_PROP_Z_NEAR - 1.0, AISLE_PROP_Z_FAR + 2.0, float(i) / 3.0)
		var off_x: float = AISLE_WIDTH * 0.25 if i % 2 == 0 else -AISLE_WIDTH * 0.25
		_make_potted_plant(Vector3(x + off_x, 0, z))
	for i in 3:
		var bag := _make_box(Vector3(0.9, 0.25, 0.55), Color(0.30, 0.20, 0.12))
		bag.position = Vector3(x - AISLE_WIDTH * 0.32, 0.13 + i * 0.27, AISLE_PROP_Z_FAR + 4.0)
		add_child(bag)
	var can_body := _make_box(Vector3(0.45, 0.35, 0.30), Color(0.30, 0.55, 0.85))
	can_body.position = Vector3(x + AISLE_WIDTH * 0.30, 0.20, AISLE_PROP_Z_NEAR - 3.0)
	add_child(can_body)
	var spout := _make_box(Vector3(0.30, 0.08, 0.08), Color(0.30, 0.55, 0.85))
	spout.position = Vector3(x + AISLE_WIDTH * 0.30 + 0.30, 0.30, AISLE_PROP_Z_NEAR - 3.0)
	add_child(spout)
	for i in 2:
		var planter := _make_box(Vector3(1.2, 0.30, 0.55), Color(0.55, 0.36, 0.22))
		planter.position = Vector3(x, 0.15, AISLE_PROP_Z_NEAR - 5.0 - i * 1.2)
		add_child(planter)
		var soil := _make_box(Vector3(1.15, 0.08, 0.50), Color(0.20, 0.45, 0.18))
		soil.position = Vector3(x, 0.34, AISLE_PROP_Z_NEAR - 5.0 - i * 1.2)
		add_child(soil)
	var gnome_body := _make_box(Vector3(0.30, 0.50, 0.30), Color(0.85, 0.65, 0.50))
	gnome_body.position = Vector3(x + AISLE_WIDTH * 0.32, 0.25, AISLE_PROP_Z_FAR + 0.5)
	add_child(gnome_body)
	var gnome_hat := MeshInstance3D.new()
	var hat_mesh := CylinderMesh.new()
	hat_mesh.top_radius = 0.0
	hat_mesh.bottom_radius = 0.20
	hat_mesh.height = 0.40
	gnome_hat.mesh = hat_mesh
	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.90, 0.30, 0.20)
	gnome_hat.material_override = hat_mat
	gnome_hat.position = Vector3(x + AISLE_WIDTH * 0.32, 0.70, AISLE_PROP_Z_FAR + 0.5)
	add_child(gnome_hat)


func _make_potted_plant(base: Vector3) -> void:
	var pot := MeshInstance3D.new()
	var pot_mesh := CylinderMesh.new()
	pot_mesh.top_radius = 0.32
	pot_mesh.bottom_radius = 0.24
	pot_mesh.height = 0.50
	pot.mesh = pot_mesh
	var pot_mat := StandardMaterial3D.new()
	pot_mat.albedo_color = Color(0.55, 0.30, 0.20)
	pot.material_override = pot_mat
	pot.position = base + Vector3(0, 0.25, 0)
	add_child(pot)
	var leaves := MeshInstance3D.new()
	var leaf_mesh := SphereMesh.new()
	leaf_mesh.radius = 0.45
	leaf_mesh.height = 0.90
	leaves.mesh = leaf_mesh
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.20, 0.55, 0.22)
	leaves.material_override = leaf_mat
	leaves.position = base + Vector3(0, 0.85, 0)
	add_child(leaves)


func _build_kitchen_props(x: float) -> void:
	_make_pot(Vector3(x - AISLE_WIDTH * 0.30, 0, AISLE_PROP_Z_NEAR - 1.0), 0.40, 0.42, Color(0.85, 0.85, 0.88))
	_make_pot(Vector3(x - AISLE_WIDTH * 0.20, 0, AISLE_PROP_Z_NEAR - 2.5), 0.30, 0.32, Color(0.75, 0.20, 0.18))
	_make_pot(Vector3(x + AISLE_WIDTH * 0.25, 0, AISLE_PROP_Z_NEAR - 4.5), 0.36, 0.36, Color(0.40, 0.55, 0.85))
	_make_pan(Vector3(x + AISLE_WIDTH * 0.32, 0.85, -1.0))
	_make_pan(Vector3(x - AISLE_WIDTH * 0.32, 1.85, AISLE_PROP_Z_FAR + 4.0))
	var blender_body := _make_box(Vector3(0.45, 0.55, 0.45), Color(0.18, 0.18, 0.22))
	blender_body.position = Vector3(x, 0.28, AISLE_PROP_Z_FAR + 1.5)
	add_child(blender_body)
	var pitcher := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 0.18
	pmesh.bottom_radius = 0.18
	pmesh.height = 0.48
	pitcher.mesh = pmesh
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.85, 0.92, 0.95, 0.7)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pitcher.material_override = pmat
	pitcher.position = Vector3(x, 0.80, AISLE_PROP_Z_FAR + 1.5)
	add_child(pitcher)
	var block := _make_box(Vector3(0.40, 0.55, 0.30), Color(0.45, 0.30, 0.18))
	block.position = Vector3(x + AISLE_WIDTH * 0.30, 0.28, AISLE_PROP_Z_NEAR - 5.5)
	block.rotation.x = deg_to_rad(-10.0)
	add_child(block)
	for i in 3:
		var board := _make_box(Vector3(0.45, 0.04, 0.65), [Color(0.78, 0.55, 0.30), Color(0.92, 0.85, 0.65), Color(0.55, 0.35, 0.20)][i])
		board.position = Vector3(x - AISLE_WIDTH * 0.32, 0.45 + i * 0.05, AISLE_PROP_Z_FAR + 0.5 + i * 0.1)
		board.rotation.z = deg_to_rad(20.0)
		add_child(board)
	var rack := _make_box(Vector3(0.55, 0.35, 0.40), Color(0.65, 0.65, 0.70))
	rack.position = Vector3(x, 0.18, AISLE_PROP_Z_NEAR - 6.5)
	add_child(rack)


func _make_pot(base: Vector3, radius: float, height: float, body_color: Color) -> void:
	var body := MeshInstance3D.new()
	var bmesh := CylinderMesh.new()
	bmesh.top_radius = radius
	bmesh.bottom_radius = radius * 0.92
	bmesh.height = height
	body.mesh = bmesh
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = body_color
	bmat.metallic = 0.4
	bmat.roughness = 0.4
	body.material_override = bmat
	body.position = base + Vector3(0, height * 0.5, 0)
	add_child(body)
	var lid := MeshInstance3D.new()
	var lmesh := CylinderMesh.new()
	lmesh.top_radius = radius * 0.95
	lmesh.bottom_radius = radius * 0.95
	lmesh.height = 0.06
	lid.mesh = lmesh
	lid.material_override = bmat
	lid.position = base + Vector3(0, height + 0.04, 0)
	add_child(lid)


func _make_pan(base: Vector3) -> void:
	var body := MeshInstance3D.new()
	var dmesh := CylinderMesh.new()
	dmesh.top_radius = 0.30
	dmesh.bottom_radius = 0.30
	dmesh.height = 0.06
	body.mesh = dmesh
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.18, 0.18, 0.22)
	pmat.metallic = 0.6
	pmat.roughness = 0.3
	body.material_override = pmat
	body.position = base + Vector3(0, 0.03, 0)
	add_child(body)
	var handle := _make_box(Vector3(0.45, 0.06, 0.10), Color(0.30, 0.20, 0.14))
	handle.position = base + Vector3(0.50, 0.05, 0)
	add_child(handle)


func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.98, 0.95)
	sun.light_energy = 0.25
	sun.rotation = Vector3(deg_to_rad(-75.0), 0.0, 0.0)
	add_child(sun)
	var env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.12, 0.13, 0.16)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.80, 0.85)
	environment.ambient_light_energy = 0.85
	env.environment = environment
	add_child(env)
	for z_t in 5:
		var z: float = lerpf(-STORE_HALF_Z + 4.0, STORE_HALF_Z - 4.0, float(z_t) / 4.0)
		for x in [-STORE_HALF_X * 0.6, -STORE_HALF_X * 0.2, STORE_HALF_X * 0.2, STORE_HALF_X * 0.6]:
			var lamp := OmniLight3D.new()
			lamp.light_color = Color(1.0, 0.96, 0.85)
			lamp.light_energy = 1.4
			lamp.omni_range = 12.0
			lamp.position = Vector3(x, STORE_HEIGHT - 1.2, z)
			add_child(lamp)
	for z_t in 5:
		var z: float = lerpf(-STORE_HALF_Z + 4.0, STORE_HALF_Z - 4.0, float(z_t) / 4.0)
		var fixture := MeshInstance3D.new()
		var fmesh := BoxMesh.new()
		fmesh.size = Vector3(STORE_HALF_X * 1.2, 0.10, 0.40)
		fixture.mesh = fmesh
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(1.0, 0.98, 0.92)
		fmat.emission_enabled = true
		fmat.emission = Color(1.0, 0.98, 0.92)
		fmat.emission_energy_multiplier = 2.0
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fixture.material_override = fmat
		fixture.position = Vector3(0, STORE_HEIGHT - 0.85, z)
		add_child(fixture)


# --- Basic section (front-right) ---------------------------------------------

# Low-walled mini section with the 7 pedestals. Walls only on N/S/E sides
# (open on -X side toward the central area). Walls are BASIC_WALL_HEIGHT
# (1.2m) so the player sees over them. Overhead "BASIC" sign matches the
# Home-Depot-style aisle signs.
func _build_basic_section() -> void:
	var x_min := BASIC_X_MIN
	var x_max := BASIC_X_MAX
	var z_min := BASIC_Z_MIN
	var z_max := BASIC_Z_MAX
	var center_x: float = (x_min + x_max) * 0.5
	var center_z: float = (z_min + z_max) * 0.5
	var width_x: float = x_max - x_min
	var width_z: float = z_max - z_min
	# South wall (low z).
	var ws := _make_box(Vector3(width_x, BASIC_WALL_HEIGHT, WALL_THICK), BASIC_WALL_COLOR)
	ws.position = Vector3(center_x, BASIC_WALL_HEIGHT * 0.5, z_min - WALL_THICK * 0.5)
	add_child(ws)
	# North wall (high z).
	var wn := _make_box(Vector3(width_x, BASIC_WALL_HEIGHT, WALL_THICK), BASIC_WALL_COLOR)
	wn.position = Vector3(center_x, BASIC_WALL_HEIGHT * 0.5, z_max + WALL_THICK * 0.5)
	add_child(wn)
	# East wall (high x).
	var we := _make_box(Vector3(WALL_THICK, BASIC_WALL_HEIGHT, width_z + WALL_THICK * 2), BASIC_WALL_COLOR)
	we.position = Vector3(x_max + WALL_THICK * 0.5, BASIC_WALL_HEIGHT * 0.5, center_z)
	add_child(we)
	# Overhead "BASIC" sign mounted to the ceiling above the section's open side.
	var sign_y: float = STORE_HEIGHT - 2.0
	var sign_body := _make_box(Vector3(width_x * 0.7, 1.2, 0.18), SECTION_SIGN_BG)
	sign_body.position = Vector3(center_x, sign_y, x_min + 0.3)  # placeholder; corrected below
	# Center the sign over the open (-X) edge of the section so it reads from outside.
	sign_body.position = Vector3(x_min + 0.4, sign_y, center_z)
	# Make it emissive.
	var body_mesh: MeshInstance3D = sign_body.get_child(1)
	if body_mesh is MeshInstance3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = SECTION_SIGN_BG
		mat.emission_enabled = true
		mat.emission = SECTION_SIGN_BG
		mat.emission_energy_multiplier = 0.5
		body_mesh.material_override = mat
	add_child(sign_body)
	# "BASIC" text on the sign — readable from the central area (-X side). Text
	# faces +basis.z; we want it facing -X. yaw = atan2(-1, 0) = -π/2.
	var name_lbl := _make_label_3d_simple(
		"BASIC",
		SECTION_SIGN_FG,
		Vector3(x_min + 0.30, sign_y + 0.05, center_z),
		60,
		-PI / 2.0
	)
	add_child(name_lbl)


# --- Checkout zone (front-left) ----------------------------------------------

func _build_checkout_zone() -> void:
	# Counter — long box along the +Z wall.
	_counter = _make_box(Vector3(COUNTER_LENGTH, COUNTER_HEIGHT, COUNTER_DEPTH), COUNTER_COLOR)
	_counter.position = Vector3(COUNTER_X_CENTER, COUNTER_HEIGHT * 0.5, COUNTER_Z_CENTER)
	_counter.set_meta("kind", "counter")
	_counter.set_meta("items", [])
	add_child(_counter)
	# Counter trim (a thin colored strip along the front edge).
	var trim := _make_box(Vector3(COUNTER_LENGTH, 0.04, 0.06), COUNTER_TRIM)
	trim.position = Vector3(COUNTER_X_CENTER, COUNTER_HEIGHT - 0.02, COUNTER_Z_CENTER - COUNTER_DEPTH * 0.5 - 0.02)
	add_child(trim)
	# Total-display screen on the right end of the counter.
	var screen := _make_box(Vector3(0.06, 0.9, 1.4), Color(0.10, 0.12, 0.16))
	var screen_x: float = COUNTER_X_CENTER + COUNTER_LENGTH * 0.5 - 0.6
	screen.position = Vector3(screen_x, COUNTER_HEIGHT + 0.5, COUNTER_Z_CENTER)
	add_child(screen)
	_counter_total_label = Label3D.new()
	_counter_total_label.text = "TOTAL\n$0"
	_counter_total_label.modulate = Color(0.30, 0.95, 0.40)
	_counter_total_label.outline_modulate = Color(0, 0, 0, 1)
	_counter_total_label.outline_size = 6
	_counter_total_label.font_size = 36
	_counter_total_label.pixel_size = 0.005
	_counter_total_label.shaded = false
	_counter_total_label.position = Vector3(screen_x - 0.05, COUNTER_HEIGHT + 0.5, COUNTER_Z_CENTER)
	# Text faces -X (toward player who approaches from -X side of the counter).
	# Label3D text-facing direction is +basis.z, so set basis.z to -X via yaw=-π/2.
	_counter_total_label.rotation.y = -PI / 2.0
	add_child(_counter_total_label)
	# Checkout button — a green box on top of the counter near the screen.
	_checkout_button = _make_box(Vector3(0.6, 0.18, 0.6), CHECKOUT_BTN_COLOR)
	_checkout_button.position = Vector3(screen_x - 1.6, COUNTER_HEIGHT + 0.09, COUNTER_Z_CENTER)
	_checkout_button.set_meta("kind", "checkout")
	# Make it emissive so it glows.
	var btn_mesh: MeshInstance3D = _checkout_button.get_child(1)
	if btn_mesh is MeshInstance3D:
		var bm := StandardMaterial3D.new()
		bm.albedo_color = CHECKOUT_BTN_COLOR
		bm.emission_enabled = true
		bm.emission = CHECKOUT_BTN_COLOR
		bm.emission_energy_multiplier = 1.0
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		btn_mesh.material_override = bm
	add_child(_checkout_button)
	# Floating "CHECKOUT" label above the button.
	var btn_label := Label3D.new()
	btn_label.text = "CHECKOUT"
	btn_label.modulate = Color(0.95, 1.0, 0.95)
	btn_label.outline_modulate = Color(0, 0, 0, 1)
	btn_label.outline_size = 6
	btn_label.font_size = 28
	btn_label.pixel_size = 0.005
	btn_label.shaded = false
	btn_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	btn_label.position = Vector3(screen_x - 1.6, COUNTER_HEIGHT + 0.55, COUNTER_Z_CENTER)
	add_child(btn_label)
	# Big "CHECKOUT" overhead sign.
	var ovr_y: float = STORE_HEIGHT - 2.0
	var ovr := _make_box(Vector3(COUNTER_LENGTH * 0.7, 1.2, 0.18), Color(0.30, 0.85, 0.45))
	ovr.position = Vector3(COUNTER_X_CENTER, ovr_y, COUNTER_Z_CENTER - 1.2)
	var ovr_mesh: MeshInstance3D = ovr.get_child(1)
	if ovr_mesh is MeshInstance3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.30, 0.85, 0.45)
		mat.emission_enabled = true
		mat.emission = Color(0.30, 0.85, 0.45)
		mat.emission_energy_multiplier = 0.5
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ovr_mesh.material_override = mat
	add_child(ovr)
	var ovr_lbl := _make_label_3d_simple(
		"CHECKOUT",
		Color(1, 1, 1),
		Vector3(COUNTER_X_CENTER, ovr_y + 0.05, COUNTER_Z_CENTER - 1.10),
		54,
		PI  # face -Z (toward player approaching from -Z)
	)
	add_child(ovr_lbl)


# --- Cart --------------------------------------------------------------------

func _build_cart() -> void:
	# Cart origin = back-of-cart (handle position). Basket + wheels extend in
	# +X local (forward of the handle). When the cart is grabbed and the cart's
	# origin is teleported to the player's position, the basket sits in front
	# and never overlaps the player capsule, so movement isn't blocked.
	_cart = Node3D.new()
	_cart.set_meta("kind", "cart")
	_cart.set_meta("items", [])
	_cart.set_meta("grabbed", false)
	_cart.position = CART_SPAWN_POS
	add_child(_cart)
	var basket_w: float = 1.2
	var basket_l: float = 1.5
	var basket_h: float = 0.7
	var basket_y: float = 0.7
	# Basket starts BASKET_FRONT_OFFSET forward of the cart origin so the
	# player capsule (radius 0.4m) sits comfortably behind it.
	var basket_front: float = 0.7
	var basket_back: float = basket_front + basket_l
	var basket_center_x: float = (basket_front + basket_back) * 0.5
	# Cart visual elements use _make_visual_box (no collision) — only the
	# dedicated cart_collider has collision, so disabling it on grab really
	# does free the player from the cart's footprint.
	var bottom := _make_visual_box(Vector3(basket_l, 0.06, basket_w), CART_FRAME)
	bottom.position = Vector3(basket_center_x, basket_y, 0)
	_cart.add_child(bottom)
	for side_z in [-basket_w * 0.5, basket_w * 0.5]:
		for tx in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var post := _make_visual_box(Vector3(0.04, basket_h, 0.04), CART_FRAME)
			post.position = Vector3(basket_front + tx * basket_l, basket_y + basket_h * 0.5, side_z)
			_cart.add_child(post)
		var rim := _make_visual_box(Vector3(basket_l, 0.05, 0.05), CART_FRAME)
		rim.position = Vector3(basket_center_x, basket_y + basket_h, side_z)
		_cart.add_child(rim)
	for side_x in [basket_front, basket_back]:
		for tx in [0.0, 0.5, 1.0]:
			var post := _make_visual_box(Vector3(0.04, basket_h, 0.04), CART_FRAME)
			post.position = Vector3(side_x, basket_y + basket_h * 0.5, -basket_w * 0.5 + tx * basket_w)
			_cart.add_child(post)
		var rim := _make_visual_box(Vector3(0.05, 0.05, basket_w), CART_FRAME)
		rim.position = Vector3(side_x, basket_y + basket_h, 0)
		_cart.add_child(rim)
	var handle := _make_visual_box(Vector3(0.04, 0.04, basket_w + 0.2), CART_HANDLE)
	handle.position = Vector3(0.0, basket_y + basket_h + 0.1, 0)
	_cart.add_child(handle)
	for side_z in [-basket_w * 0.5 - 0.05, basket_w * 0.5 + 0.05]:
		var hpost := _make_visual_box(Vector3(0.04, 0.5, 0.04), CART_HANDLE)
		hpost.position = Vector3(0.0, basket_y + basket_h * 0.5 + 0.05, side_z)
		_cart.add_child(hpost)
	# Wheels at front + back of basket footprint.
	for x_pos in [basket_front + 0.1, basket_back - 0.1]:
		for sz in [-1, 1]:
			var wheel := MeshInstance3D.new()
			var wmesh := CylinderMesh.new()
			wmesh.top_radius = 0.10
			wmesh.bottom_radius = 0.10
			wmesh.height = 0.08
			wheel.mesh = wmesh
			var wmat := StandardMaterial3D.new()
			wmat.albedo_color = Color(0.10, 0.10, 0.12)
			wheel.material_override = wmat
			wheel.position = Vector3(x_pos, 0.10, sz * (basket_w * 0.5 - 0.05))
			wheel.rotation = Vector3(deg_to_rad(90.0), 0, 0)
			_cart.add_child(wheel)
	# Solid collider covering basket + slight margin. Sits entirely in +X half
	# of cart-local space, so it never overlaps the player capsule when the
	# cart is grabbed (cart origin = player position).
	var cart_collider := StaticBody3D.new()
	var cc := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(basket_l + 0.2, basket_h + 0.4, basket_w + 0.2)
	cc.shape = cb
	cc.position = Vector3(basket_center_x, basket_y + basket_h * 0.5, 0)
	cart_collider.add_child(cc)
	cart_collider.set_meta("kind", "cart_proxy")
	cart_collider.set_meta("cart", _cart)
	_cart.add_child(cart_collider)
	_cart.set_meta("collider", cart_collider)
	# Basket trigger (Area3D) for "drop into cart" raycast targeting.
	var basket_trigger := Area3D.new()
	var btc := CollisionShape3D.new()
	var btb := BoxShape3D.new()
	btb.size = Vector3(basket_l, basket_h * 0.7, basket_w)
	btc.shape = btb
	btc.position = Vector3(basket_center_x, basket_y + basket_h * 0.5, 0)
	basket_trigger.add_child(btc)
	basket_trigger.collision_layer = 0
	basket_trigger.monitorable = true
	basket_trigger.monitoring = false
	basket_trigger.set_meta("kind", "cart_basket")
	basket_trigger.set_meta("cart", _cart)
	_cart.add_child(basket_trigger)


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
	# Spawn near the back of the front zone, facing the center / aisles.
	_player.position = Vector3(0, 0.05, STORE_HALF_Z - 4.0)
	_player_yaw = 0.0
	_player_pitch = 0.0
	_player.rotation = Vector3(0, _player_yaw, 0)
	add_child(_player)


# --- Pedestals + items -------------------------------------------------------

# Pedestals are short plinths inside Basic. Each holds an "item" Node3D as a
# child — that item is what the player picks up. When the item is taken, the
# pedestal's "item" meta is null. Putting the item back (E on the source
# pedestal while holding the matching item) reattaches it.
func _build_pedestals_and_items() -> void:
	# Card pedestals: 3 in a row along the back of Basic (high z).
	var card_z: float = BASIC_Z_MAX - 2.0
	for i in _card_offers.size():
		var x: float = lerpf(BASIC_X_MIN + 2.5, BASIC_X_MAX - 2.5, float(i) / 2.0)
		var ped := _make_pedestal_node(Vector3(x, 0, card_z), "card")
		var item := _make_card_item(_card_offers[i], ped)
		ped.set_meta("item", item)
		ped.add_child(item)
		_attach_card_viewport_texture(item)
		_pedestals.append(ped)
		_items.append(item)
		add_child(ped)

	# Passive pedestals: 2 along the +X wall.
	var passive_x: float = BASIC_X_MAX - 2.0
	for i in _passive_offers.size():
		var z: float = lerpf(BASIC_Z_MIN + 3.0, BASIC_Z_MAX - 5.0, float(i) / 1.0)
		var ped := _make_pedestal_node(Vector3(passive_x, 0, z), "passive")
		var item := _make_passive_item(_passive_offers[i], ped)
		ped.set_meta("item", item)
		ped.add_child(item)
		_pedestals.append(ped)
		_items.append(item)
		add_child(ped)

	# Heal + Remove vouchers along the front of Basic (low z, near the section opening).
	var service_z: float = BASIC_Z_MIN + 1.5
	var heal_ped := _make_pedestal_node(
		Vector3(BASIC_X_MIN + 3.0, 0, service_z),
		"heal"
	)
	var heal_item := _make_service_item(
		"heal",
		"Heal +%d HP" % GameState.SHOP_HEAL_AMOUNT,
		GameState.SHOP_HEAL_PRICE,
		Color(0.30, 0.95, 0.45),
		heal_ped
	)
	heal_ped.set_meta("item", heal_item)
	heal_ped.add_child(heal_item)
	_pedestals.append(heal_ped)
	_items.append(heal_item)
	add_child(heal_ped)

	var remove_ped := _make_pedestal_node(
		Vector3(BASIC_X_MIN + 6.5, 0, service_z),
		"remove"
	)
	var remove_item := _make_service_item(
		"remove",
		"Remove a Card",
		GameState.REMOVE_CARD_PRICE,
		Color(1.00, 0.40, 0.30),
		remove_ped
	)
	remove_ped.set_meta("item", remove_item)
	remove_ped.add_child(remove_item)
	_pedestals.append(remove_ped)
	_items.append(remove_item)
	add_child(remove_ped)

	# Exit door mounted flush on the south wall (the player approaches from -Z
	# and walks toward +Z to leave). Walking into the trigger or pressing E on
	# the door opens the exit modal.
	var exit_door := _make_exit_door()
	# Door's back face sits against the wall interior (+STORE_HALF_Z); local
	# origin is the door's bottom-center, local +Z is into the wall.
	exit_door.position = Vector3(0, 0, STORE_HALF_Z - EXIT_DOOR_T * 0.5)
	add_child(exit_door)
	_pedestals.append(exit_door)


func _make_pedestal_node(world_pos: Vector3, ped_kind: String) -> StaticBody3D:
	# A short plinth — collision body so the player bumps into it.
	var ped := _make_box(Vector3(0.9, 0.7, 0.9), PEDESTAL_COLOR)
	for c in ped.get_children():
		if c is CollisionShape3D or c is MeshInstance3D:
			c.position.y = 0.35
	ped.position = world_pos
	ped.set_meta("kind", "pedestal")
	ped.set_meta("ped_kind", ped_kind)
	ped.set_meta("item", null)
	return ped


# --- Item builders -----------------------------------------------------------

func _make_card_item(card: CardData, source_ped: Node3D) -> Node3D:
	var item := Node3D.new()
	item.set_meta("kind", "item")
	item.set_meta("item_kind", "card")
	item.set_meta("card", card)
	var price: int = GameState.CARD_PRICES[clampi(card.rarity, 0, GameState.CARD_PRICES.size() - 1)]
	item.set_meta("price", price)
	item.set_meta("source_pedestal", source_ped)
	item.set_meta("state", "pedestal")
	# Sit above the pedestal (ped is 0.7m tall, plus some clearance).
	item.position = Vector3(0, 1.0, 0)
	# SubViewport renders the CardView; Sprite3D shows it.
	var sub := SubViewport.new()
	sub.size = CARD_VIEWPORT_SIZE
	sub.transparent_bg = true
	sub.disable_3d = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	item.add_child(sub)
	var card_view := CARD_SCENE.instantiate()
	card_view.size = Vector2(CARD_VIEWPORT_SIZE.x, CARD_VIEWPORT_SIZE.y)
	card_view.set_card(card, -1)
	sub.add_child(card_view)
	item.set_meta("subviewport", sub)
	var sprite := Sprite3D.new()
	sprite.pixel_size = CARD_PIXEL_SIZE
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.double_sided = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.position = Vector3(0, 0.7, 0)
	# Add a small interactive area for raycasting (Sprite3D doesn't have collision).
	var area := _make_item_area(Vector3(0.6, 1.4, 0.4), Vector3(0, 0.7, 0))
	area.set_meta("item_ref", item)
	item.add_child(area)
	item.add_child(sprite)
	item.set_meta("sprite", sprite)
	# Floating price label.
	var label := _make_billboard_label(
		"%d g" % price,
		RARITY_COLORS[clampi(card.rarity, 0, RARITY_COLORS.size() - 1)].lerp(Color(1, 1, 1), 0.3),
		Vector3(0, 0.0, 0)
	)
	item.add_child(label)
	item.set_meta("label", label)
	return item


func _make_passive_item(p: PassiveData, source_ped: Node3D) -> Node3D:
	var item := Node3D.new()
	item.set_meta("kind", "item")
	item.set_meta("item_kind", "passive")
	item.set_meta("passive", p)
	var price: int = GameState.PASSIVE_PRICES[clampi(p.rarity, 0, GameState.PASSIVE_PRICES.size() - 1)]
	item.set_meta("price", price)
	item.set_meta("source_pedestal", source_ped)
	item.set_meta("state", "pedestal")
	item.position = Vector3(0, 0.9, 0)
	var rarity_color: Color = RARITY_COLORS[clampi(p.rarity, 0, RARITY_COLORS.size() - 1)]
	# Glowing orb.
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.70
	orb.mesh = sphere
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = rarity_color
	orb_mat.emission_enabled = true
	orb_mat.emission = rarity_color
	orb_mat.emission_energy_multiplier = 3.0
	orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orb.material_override = orb_mat
	orb.position = Vector3(0, 0.4, 0)
	item.add_child(orb)
	# Interaction area.
	var area := _make_item_area(Vector3(0.8, 0.8, 0.8), Vector3(0, 0.4, 0))
	area.set_meta("item_ref", item)
	item.add_child(area)
	# Label.
	var label := _make_billboard_label(
		"%s — %d g" % [p.display_name, price],
		rarity_color.lerp(Color(1, 1, 1), 0.3),
		Vector3(0, 1.0, 0)
	)
	item.add_child(label)
	item.set_meta("label", label)
	return item


func _make_service_item(kind: String, title: String, price: int, accent: Color, source_ped: Node3D) -> Node3D:
	var item := Node3D.new()
	item.set_meta("kind", "item")
	item.set_meta("item_kind", kind)
	item.set_meta("price", price)
	item.set_meta("source_pedestal", source_ped)
	item.set_meta("state", "pedestal")
	item.position = Vector3(0, 0.9, 0)
	# Voucher visual: a small flat colored box "card" with an icon.
	var voucher := MeshInstance3D.new()
	var vmesh := BoxMesh.new()
	vmesh.size = Vector3(0.5, 0.7, 0.06)
	voucher.mesh = vmesh
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = accent
	vmat.emission_enabled = true
	vmat.emission = accent
	vmat.emission_energy_multiplier = 1.5
	vmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	voucher.material_override = vmat
	voucher.position = Vector3(0, 0.45, 0)
	item.add_child(voucher)
	var area := _make_item_area(Vector3(0.6, 0.8, 0.2), Vector3(0, 0.45, 0))
	area.set_meta("item_ref", item)
	item.add_child(area)
	var label := _make_billboard_label(
		"%s — %d g" % [title, price],
		accent.lerp(Color(1, 1, 1), 0.3),
		Vector3(0, 1.0, 0)
	)
	item.add_child(label)
	item.set_meta("label", label)
	return item


# A small physics body so a forward raycast can detect "looking at this item."
# The body has set_meta("item_ref", ...) so the focus resolver can climb up.
func _make_item_area(size: Vector3, pos: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = pos
	sb.add_child(col)
	return sb


func _make_billboard_label(text: String, color: Color, pos: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 1)
	label.outline_size = 8
	label.font_size = 32
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.position = pos
	return label


func _attach_card_viewport_texture(item: Node3D) -> void:
	var sub: SubViewport = item.get_meta("subviewport", null)
	var sprite: Sprite3D = item.get_meta("sprite", null)
	if sub == null or sprite == null:
		return
	sprite.texture = sub.get_texture()


# --- Exit pad ----------------------------------------------------------------

func _make_exit_door() -> StaticBody3D:
	# Flat door panel mounted on the south wall. Local origin = door bottom-
	# center on the floor; local -Z faces the room interior (player side).
	# Kind stays "exit_pad" to match the existing focus/E hooks.
	var door := _make_box(Vector3(EXIT_DOOR_W, EXIT_DOOR_H, EXIT_DOOR_T), EXIT_DOOR_COLOR)
	# _make_box centers geometry on its origin; lift so the bottom rests on
	# the floor and reskin the panel mesh as wood.
	for c in door.get_children():
		if c is CollisionShape3D or c is MeshInstance3D:
			c.position.y = EXIT_DOOR_H * 0.5
		if c is MeshInstance3D:
			var m := StandardMaterial3D.new()
			m.albedo_color = EXIT_DOOR_COLOR
			m.roughness = 0.85
			m.metallic = 0.05
			c.material_override = m
	door.set_meta("kind", "exit_pad")

	# Trim around the door (top + two sides) sitting just proud of the panel
	# on the player-facing side.
	var trim_z: float = -EXIT_DOOR_T * 0.5 - EXIT_DOOR_FRAME_DEPTH * 0.5
	var trim_top := _make_door_trim(Vector3(EXIT_DOOR_W + EXIT_DOOR_FRAME_THICK * 2.0, EXIT_DOOR_FRAME_THICK, EXIT_DOOR_FRAME_DEPTH))
	trim_top.position = Vector3(0, EXIT_DOOR_H + EXIT_DOOR_FRAME_THICK * 0.5, trim_z)
	door.add_child(trim_top)
	var trim_l := _make_door_trim(Vector3(EXIT_DOOR_FRAME_THICK, EXIT_DOOR_H, EXIT_DOOR_FRAME_DEPTH))
	trim_l.position = Vector3(-EXIT_DOOR_W * 0.5 - EXIT_DOOR_FRAME_THICK * 0.5, EXIT_DOOR_H * 0.5, trim_z)
	door.add_child(trim_l)
	var trim_r := _make_door_trim(Vector3(EXIT_DOOR_FRAME_THICK, EXIT_DOOR_H, EXIT_DOOR_FRAME_DEPTH))
	trim_r.position = Vector3(EXIT_DOOR_W * 0.5 + EXIT_DOOR_FRAME_THICK * 0.5, EXIT_DOOR_H * 0.5, trim_z)
	door.add_child(trim_r)

	# Brass knob on the player-facing side, right-hand position.
	var handle := MeshInstance3D.new()
	var handle_mesh := SphereMesh.new()
	handle_mesh.radius = 0.08
	handle_mesh.height = 0.16
	handle.mesh = handle_mesh
	var hm := StandardMaterial3D.new()
	hm.albedo_color = EXIT_DOOR_HANDLE_COLOR
	hm.metallic = 0.7
	hm.roughness = 0.25
	handle.material_override = hm
	handle.position = Vector3(EXIT_DOOR_W * 0.5 - 0.18, EXIT_DOOR_H * 0.5, -EXIT_DOOR_T * 0.5 - 0.05)
	door.add_child(handle)

	# EXIT label above the door, facing -Z (toward the player). Per the project
	# Label3D quirk: text faces +basis.z, so to face -Z we yaw by PI.
	var label_z: float = -EXIT_DOOR_T * 0.5 - EXIT_DOOR_FRAME_DEPTH - 0.02
	var label := Label3D.new()
	label.text = "EXIT"
	label.font_size = 64
	label.outline_size = 8
	label.modulate = Color(1.0, 0.85, 0.45)
	label.outline_modulate = Color(0, 0, 0, 1)
	label.shaded = false
	label.pixel_size = 0.005
	label.position = Vector3(0, EXIT_DOOR_H + EXIT_DOOR_FRAME_THICK + 0.55, label_z)
	label.rotation.y = PI
	door.add_child(label)

	var hint := Label3D.new()
	hint.text = "(walk up or press E)"
	hint.font_size = 28
	hint.outline_size = 6
	hint.modulate = Color(0.92, 0.96, 1.0)
	hint.outline_modulate = Color(0, 0, 0, 1)
	hint.shaded = false
	hint.pixel_size = 0.005
	hint.position = Vector3(0, EXIT_DOOR_H + EXIT_DOOR_FRAME_THICK + 0.18, label_z)
	hint.rotation.y = PI
	door.add_child(hint)

	# Trigger area in front of the door — walking into it opens the exit modal.
	var trigger := Area3D.new()
	trigger.collision_layer = 0
	trigger.monitoring = true
	trigger.monitorable = false
	var tcol := CollisionShape3D.new()
	var tbox := BoxShape3D.new()
	tbox.size = Vector3(EXIT_DOOR_W + 0.4, EXIT_DOOR_H, 1.6)
	tcol.shape = tbox
	tcol.position = Vector3(0, EXIT_DOOR_H * 0.5, -EXIT_DOOR_T * 0.5 - 0.8)
	trigger.add_child(tcol)
	trigger.body_entered.connect(_on_exit_pad_entered)
	door.add_child(trigger)

	return door


func _make_door_trim(size: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = EXIT_DOOR_FRAME_COLOR
	mat.roughness = 0.7
	m.material_override = mat
	return m


func _on_exit_pad_entered(body: Node) -> void:
	if body == _player and not _interactions_blocked:
		_open_exit_modal()


# --- Make box helper ---------------------------------------------------------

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


# Decorative box without a collider. Used inside the shopping cart so the
# basket walls / posts / handle don't trap the player when they grab the
# cart (only the dedicated cart_collider needs collision, and it's disabled
# while the cart is grabbed).
func _make_visual_box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	mesh.mesh = box_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mesh.material_override = mat
	return mesh


func _make_label_3d_simple(text: String, color: Color, pos: Vector3, font_size: int, yaw: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.modulate = color
	lbl.outline_modulate = Color(0, 0, 0, 1)
	lbl.outline_size = 10
	lbl.font_size = font_size
	lbl.pixel_size = 0.006
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lbl.shaded = false
	lbl.position = pos
	lbl.rotation.y = yaw
	return lbl


# --- Physics + input ---------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _player == null:
		return
	if _interactions_blocked:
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
	_update_held_item_position()
	_update_cart_follow(delta)
	_update_focus()
	_update_card_preview()
	_update_auto_stage(delta)


func _input(event: InputEvent) -> void:
	if _interactions_blocked:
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
			# Driving the cart? E always releases it — no item interactions
			# allowed with both hands on the handle.
			if _cart_grabbed:
				_release_cart()
			else:
				_try_interact()
		elif event.keycode == KEY_ESCAPE:
			# Esc releases the cart if grabbed; otherwise toggles mouse capture.
			if _cart_grabbed:
				_release_cart()
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


# --- Held item tracking ------------------------------------------------------

func _update_held_item_position() -> void:
	if _held_item == null or _camera == null:
		return
	# Held item floats at HELD_OFFSET in camera-local space, world-positioned.
	var cam_basis: Basis = _camera.global_transform.basis
	_held_item.global_position = _camera.global_position + cam_basis * HELD_OFFSET


# --- Cart following ----------------------------------------------------------

func _update_cart_follow(_delta: float) -> void:
	if not _cart_grabbed or _cart == null or _player == null:
		return
	# Cart origin = player feet position (cart's basket extends forward in
	# +X local). Snap (no lerp) so the cart never overlaps the player capsule
	# during catch-up — overlap was the cause of "cart pushes player back."
	var pos: Vector3 = _player.global_position
	pos.y = 0.0
	_cart.global_position = pos
	# Cart's local +X (basket axis) should align with the player's forward.
	# Player.basis.z = (sin yaw, 0, cos yaw) → forward = (-sin yaw, 0, -cos yaw).
	# Cart.basis.x at rot α = (cos α, 0, -sin α). Setting them equal:
	#   cos α = -sin yaw  AND  sin α = cos yaw  →  α = yaw + π/2.
	_cart.rotation.y = _player_yaw + PI / 2.0


func _grab_cart() -> void:
	if _cart_grabbed:
		return
	_cart_grabbed = true
	_cart.set_meta("grabbed", true)
	# Disable the cart's solid collider while it's being pushed so the basket
	# doesn't fight the player capsule when the player turns/moves quickly.
	_set_cart_collider_disabled(true)
	_refresh_prompt()


func _release_cart() -> void:
	_cart_grabbed = false
	if _cart != null:
		_cart.set_meta("grabbed", false)
		_set_cart_collider_disabled(false)
	_refresh_prompt()


func _set_cart_collider_disabled(disabled: bool) -> void:
	if _cart == null:
		return
	var coll: Node = _cart.get_meta("collider", null)
	if coll == null:
		return
	for c in coll.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = disabled


# --- Focus + interact --------------------------------------------------------

func _update_focus() -> void:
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
		# Resolve the focused logical node. An item's StaticBody3D area carries
		# meta "item_ref" pointing back at the item Node3D — climb up if so.
		if c is Node3D:
			if c.has_meta("item_ref"):
				target = c.get_meta("item_ref")
			elif c.has_meta("kind"):
				target = c
	_set_focused(target)


func _set_focused(target: Node3D) -> void:
	_focused = target
	_refresh_prompt()


func _try_interact() -> void:
	if _focused == null:
		return
	var kind: String = _focused.get_meta("kind", "")
	match kind:
		"item":
			# Pickup-from-anywhere if hands empty, or replacement-on-source-pedestal.
			if _held_item == null:
				_pick_up_item(_focused)
			elif _held_item == _focused:
				# Holding this item already (shouldn't focus), no-op.
				pass
			else:
				# Looking at a different item while holding one — do nothing.
				pass
		"pedestal":
			# Restock if matching held item's source pedestal.
			if _held_item != null:
				var src = _held_item.get_meta("source_pedestal", null)
				if src == _focused:
					_return_held_to_pedestal()
		"cart_proxy":
			# Either grab/release the cart, or drop held item into the cart.
			if _held_item != null:
				_drop_into_cart()
			else:
				if _cart_grabbed:
					_release_cart()
				else:
					_grab_cart()
		"cart_basket":
			# Same as cart_proxy when holding an item — drop into cart.
			if _held_item != null:
				_drop_into_cart()
		"counter":
			# Place held item on the counter, or pick up an item from the counter.
			if _held_item != null:
				_drop_onto_counter(_held_item)
		"checkout":
			_run_checkout()
		"exit_pad":
			_open_exit_modal()


# --- Item state transitions --------------------------------------------------

func _pick_up_item(item: Node3D) -> void:
	if item == null:
		return
	var state: String = item.get_meta("state", "")
	# Special: remove voucher needs a card pre-selected. If picking up a remove
	# item from its pedestal, open the card-pick overlay; the voucher stays
	# tagged with the chosen card.
	if item.get_meta("item_kind", "") == "remove" and state == "pedestal":
		_open_remove_overlay(item)
		return
	# Remove from previous container.
	match state:
		"pedestal":
			var src: Node3D = item.get_meta("source_pedestal", null)
			if src != null:
				src.set_meta("item", null)
		"cart":
			var arr: Array = _cart.get_meta("items", [])
			arr.erase(item)
			_cart.set_meta("items", arr)
			_layout_cart_items()
		"counter":
			var arr: Array = _counter.get_meta("items", [])
			arr.erase(item)
			_counter.set_meta("items", arr)
			_layout_counter_items()
			_refresh_counter_total()
	# Reparent to camera-following root + shrink to held size so it sits in the
	# bottom-right of the view rather than filling the screen.
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	add_child(item)
	item.set_meta("state", "hands")
	item.rotation = Vector3.ZERO
	item.scale = Vector3.ONE * HELD_SCALE
	# Restore billboard for the held card (counter lay-flat disables it).
	var sprite = item.get_meta("sprite", null)
	if sprite is Sprite3D:
		(sprite as Sprite3D).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_held_item = item
	_update_held_item_position()


func _return_held_to_pedestal() -> void:
	if _held_item == null:
		return
	var ped: Node3D = _held_item.get_meta("source_pedestal", null)
	if ped == null:
		return
	if _held_item.get_parent() != null:
		_held_item.get_parent().remove_child(_held_item)
	ped.add_child(_held_item)
	_held_item.position = _initial_item_y_position(_held_item)
	_held_item.rotation = Vector3.ZERO
	_held_item.scale = Vector3.ONE
	var sprite = _held_item.get_meta("sprite", null)
	if sprite is Sprite3D:
		(sprite as Sprite3D).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_held_item.set_meta("state", "pedestal")
	ped.set_meta("item", _held_item)
	# If this was a remove voucher, clear pending remove selection.
	if _held_item.get_meta("item_kind", "") == "remove":
		_pending_remove_card = null
	_held_item = null


func _initial_item_y_position(item: Node3D) -> Vector3:
	# Items are positioned ~0.9-1.0m above the pedestal origin. Use a sensible
	# default — slight variation by kind isn't worth maintaining a lookup.
	if item.get_meta("item_kind", "") == "card":
		return Vector3(0, 1.0, 0)
	return Vector3(0, 0.9, 0)


func _drop_into_cart() -> void:
	if _held_item == null or _cart == null:
		return
	var item := _held_item
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	_cart.add_child(item)
	item.set_meta("state", "cart")
	var arr: Array = _cart.get_meta("items", [])
	arr.append(item)
	_cart.set_meta("items", arr)
	_held_item = null
	_layout_cart_items()


func _drop_onto_counter(item: Node3D) -> void:
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	_counter.add_child(item)
	item.set_meta("state", "counter")
	var arr: Array = _counter.get_meta("items", [])
	arr.append(item)
	_counter.set_meta("items", arr)
	if item == _held_item:
		_held_item = null
	_layout_counter_items()
	_refresh_counter_total()


# --- Cart/counter layout grids -----------------------------------------------

# Cart layout: items stand upright in a grid centered over the basket. The
# basket's center sits +1.45m forward of the cart origin (cart origin = handle),
# so the grid uses an explicit XZ offset.
func _layout_cart_items() -> void:
	var arr: Array = _cart.get_meta("items", [])
	if arr.is_empty():
		return
	# Basket footprint matches _build_cart constants: front=0.7, length=1.5, width=1.2, y=0.7.
	var basket_center := Vector3(0.7 + 1.5 * 0.5, 0.7 + 0.06, 0.0)
	_layout_grid(arr, Vector2(1.5 - 0.2, 1.2 - 0.2), basket_center, false)


# Counter layout: items lay flat (face-up cards, vouchers flat-side-up) in a
# tight grid on top of the counter surface. Cards are rotated so the player —
# who approaches the counter from -Z — reads them right-side up. Counter
# origin is centered in the box; surface y in counter-local = COUNTER_HEIGHT * 0.5.
func _layout_counter_items() -> void:
	var arr: Array = _counter.get_meta("items", [])
	if arr.is_empty():
		return
	var n: int = arr.size()
	var top_y: float = COUNTER_HEIGHT * 0.5 + 0.03
	# Tight pack: small fixed cells with a small gap. 0.55m cell, items fill ~0.42 of that.
	var cell: float = 0.55
	var item_scale: float = 0.42
	var max_cols: int = 8  # 8 × 0.55 = 4.4m, fits well inside the 9m counter
	var cols: int = clampi(n, 1, max_cols)
	var rows: int = int(ceil(float(n) / float(cols)))
	var span_x: float = cell * float(cols)
	var span_z: float = cell * float(rows)
	var x0: float = -span_x * 0.5 + cell * 0.5
	var z0: float = -span_z * 0.5 + cell * 0.5
	for i in n:
		var item: Node3D = arr[i]
		var col: int = i % cols
		var row: int = int(float(i) / float(cols))
		var cx: float = x0 + cell * float(col)
		var cz: float = z0 + cell * float(row)
		item.scale = Vector3.ONE * item_scale
		var sprite = item.get_meta("sprite", null)
		if sprite is Sprite3D:
			(sprite as Sprite3D).billboard = BaseMaterial3D.BILLBOARD_DISABLED
		if item.get_meta("item_kind", "") == "card":
			# Lay flat AND face the player. X=-90 flattens the card; Z=180
			# rotates the top edge to +Z (away from the player at -Z) so the
			# art reads right-side-up. Sprite center sits +Z of item origin
			# after this rotation, so subtract sprite_y * scale from cz to
			# land the visual on the cell.
			item.rotation = Vector3(deg_to_rad(-90.0), 0, deg_to_rad(180.0))
			var sprite_y: float = 0.7
			item.position = Vector3(cx, top_y, cz - sprite_y * item_scale)
		else:
			item.rotation = Vector3.ZERO
			item.position = Vector3(cx, top_y - 0.3 * item_scale, cz)


# Square-ish grid; items shrink uniformly when crowded but stay as large as
# possible. `center_local` is the grid's origin in parent-local space.
# `lay_flat` makes cards rotate -90° around X (face-up on the surface) and
# disables their billboard so they don't snap upright toward the camera.
func _layout_grid(items: Array, area_xz: Vector2, center_local: Vector3, lay_flat: bool) -> void:
	var n: int = items.size()
	if n == 0:
		return
	var cols: int = max(1, int(ceil(sqrt(float(n)))))
	var rows: int = int(ceil(float(n) / float(cols)))
	var cell_w: float = area_xz.x / float(cols)
	var cell_d: float = area_xz.y / float(rows)
	var max_cell: float = min(cell_w, cell_d)
	# Natural item width is ~0.9m. Scale = cell / 0.9, capped at 1.0.
	var item_scale: float = clampf(max_cell / 0.9, 0.18, 1.0)
	for i in n:
		var item: Node3D = items[i]
		var col: int = i % cols
		var row: int = int(float(i) / float(cols))
		var cx: float = -area_xz.x * 0.5 + cell_w * (float(col) + 0.5)
		var cz: float = -area_xz.y * 0.5 + cell_d * (float(row) + 0.5)
		item.scale = Vector3.ONE * item_scale
		var sprite = item.get_meta("sprite", null)
		if lay_flat:
			# Lay-flat: rotate item -90° around X so the sprite (originally at
			# local +Y 0.7) flips into the -Z direction. Compensate by shifting
			# the item +Z by sprite_y * scale so the sprite's center lands on
			# the cell. Disable billboard so the card doesn't snap upright.
			if sprite is Sprite3D:
				(sprite as Sprite3D).billboard = BaseMaterial3D.BILLBOARD_DISABLED
			if item.get_meta("item_kind", "") == "card":
				item.rotation = Vector3(deg_to_rad(-90.0), 0, 0)
				var sprite_y: float = 0.7
				item.position = center_local + Vector3(cx, 0.0, cz + sprite_y * item_scale)
			else:
				item.rotation = Vector3.ZERO
				item.position = center_local + Vector3(cx, -0.3 * item_scale, cz)
		else:
			# Upright (cart): keep cards billboarded toward camera; items just
			# stand on the surface.
			if sprite is Sprite3D:
				(sprite as Sprite3D).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			item.rotation = Vector3.ZERO
			item.position = center_local + Vector3(cx, 0.0, cz)


# --- Auto-stage from cart to counter -----------------------------------------

# Trigger when the player approaches the counter while pushing a cart with
# items. Each item moves cart→counter at CART_STAGE_INTERVAL spacing, with
# (stub) shuffle SFX call.
func _update_auto_stage(delta: float) -> void:
	# Drain the queue.
	if _stage_queue.size() > 0:
		_stage_timer -= delta
		if _stage_timer <= 0.0:
			_stage_timer = CART_STAGE_INTERVAL
			var item: Node3D = _stage_queue.pop_front()
			if is_instance_valid(item):
				_drop_onto_counter(item)
				_play_shuffle_sfx()
	else:
		# Refill the queue if cart is grabbed + has items + player is close to counter.
		if _cart_grabbed and _cart != null:
			var cart_items: Array = _cart.get_meta("items", [])
			if cart_items.size() > 0:
				var dist_to_counter: float = _player.global_position.distance_to(_counter.global_position)
				if dist_to_counter <= 4.0:
					# Move all cart items into the staging queue. They'll drain
					# one at a time at CART_STAGE_INTERVAL.
					for it in cart_items:
						_stage_queue.append(it)
					_cart.set_meta("items", [])
					_stage_timer = CART_STAGE_INTERVAL


func _play_shuffle_sfx() -> void:
	# TODO: hook up an actual card-shuffle audio asset. For now this is a stub
	# so the rest of the pipeline is wired (caller, timing, queue) — drop a
	# real AudioStream into res://audio/shuffle.ogg and play it here.
	pass


# --- Checkout transaction ----------------------------------------------------

func _counter_total_price() -> int:
	var total: int = 0
	var arr: Array = _counter.get_meta("items", [])
	for item in arr:
		total += int(item.get_meta("price", 0))
	return total


func _refresh_counter_total() -> void:
	if _counter_total_label == null:
		return
	var total: int = _counter_total_price()
	var afford: bool = GameState.gold >= total
	_counter_total_label.text = "TOTAL\n$%d" % total
	_counter_total_label.modulate = Color(0.30, 0.95, 0.40) if afford else Color(0.95, 0.40, 0.40)


func _run_checkout() -> void:
	var arr: Array = _counter.get_meta("items", [])
	if arr.is_empty():
		return
	var total: int = _counter_total_price()
	if not GameState.spend_gold(total):
		return
	# Sweep counter once: apply non-paint items immediately; queue paint cards
	# for the picker. Counter is cleared either way — paint cards are still
	# paid for, just deferred-add until color resolves.
	var paint_queue: Array[Node3D] = []
	for item in arr:
		if _item_needs_paint_pick(item):
			paint_queue.append(item)
		else:
			_apply_item_purchase(item)
			item.queue_free()
			_items.erase(item)
	_counter.set_meta("items", [])
	_refresh_counter_total()
	if not paint_queue.is_empty():
		_process_paint_pick_queue(paint_queue, false)


# True if `item` is a deck-bound card with the Paint keyword + UNSET color.
# Centralized so checkout + force-checkout both share the same predicate.
func _item_needs_paint_pick(item: Node3D) -> bool:
	if item == null or not is_instance_valid(item):
		return false
	if item.get_meta("item_kind", "") != "card":
		return false
	var c: CardData = item.get_meta("card", null)
	return c != null and c.is_paint_card() and c.paint_color == CardData.PaintColor.UNSET


# Process paint cards serially via PaintColorPicker. Blocks shop interactions
# (mouse visible, _interactions_blocked = true) until the queue empties, then
# unblocks and re-captures. If `then_complete_phase` is set we also exit the
# shop on completion (used by the exit-modal "Check out and Leave" path).
func _process_paint_pick_queue(queue: Array[Node3D], then_complete_phase: bool) -> void:
	if queue.is_empty():
		_unblock_after_paint_picks(then_complete_phase)
		return
	# Block once on entry — pickers are stacked serially while this is true.
	if not _interactions_blocked:
		_interactions_blocked = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var item: Node3D = queue.pop_front()
	var card: CardData = item.get_meta("card", null)
	if card == null:
		# Shouldn't happen — fall through to next item.
		_process_paint_pick_queue(queue, then_complete_phase)
		return
	var picker := PaintColorPicker.open(_ui, card)
	picker.picked.connect(_on_shop_paint_picked.bind(item, queue, then_complete_phase))


func _on_shop_paint_picked(color: int, item: Node3D, queue: Array[Node3D], then_complete_phase: bool) -> void:
	var card: CardData = item.get_meta("card", null)
	if card != null:
		var painted: CardData = card.duplicate(true) as CardData
		painted.paint_color = color
		GameState.add_card(painted)
	if is_instance_valid(item):
		item.queue_free()
		_items.erase(item)
	# Tail-call the next picker (or unblock if the queue's drained).
	_process_paint_pick_queue(queue, then_complete_phase)


func _unblock_after_paint_picks(then_complete_phase: bool) -> void:
	_interactions_blocked = false
	if then_complete_phase:
		# Same exit handoff the modal "Check out and Leave" path uses — sets
		# mouse visible, complete_side_phase routes back to map / reward.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		GameState.complete_side_phase()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# Used both by checkout and the exit-modal "Check out" path.
func _apply_item_purchase(item: Node3D) -> void:
	var ik: String = item.get_meta("item_kind", "")
	match ik:
		"card":
			GameState.add_card(item.get_meta("card"))
		"passive":
			GameState.acquire_passive(item.get_meta("passive"))
		"heal":
			GameState.player_hp = mini(
				GameState.player_hp + GameState.SHOP_HEAL_AMOUNT,
				GameState.player_max_hp
			)
			GameState.player_stats_changed.emit()
		"remove":
			# The card to remove was selected at pickup time and stored on the
			# item. If somehow null (shouldn't happen since pickup blocks
			# without selection), no-op.
			var card: CardData = item.get_meta("remove_target", null)
			if card != null:
				GameState.remove_card(card)


# Exit-modal "Check out" path. Only purchases items physically placed on the
# checkout counter — items the player is still carrying or pushing in the cart
# are abandoned (the shop unloads on exit anyway). The counter is the explicit
# "I want to buy this" signal; held/cart items shouldn't be silently charged.
func _force_checkout_all() -> bool:
	var counter_items: Array[Node3D] = []
	if _counter != null:
		for it in _counter.get_meta("items", []):
			counter_items.append(it)
	if counter_items.is_empty():
		return true  # nothing on the counter, leave is free
	var total: int = 0
	for it in counter_items:
		total += int(it.get_meta("price", 0))
	if not GameState.spend_gold(total):
		return false
	# Same paint-pick fork as _run_checkout. Cards needing pick are deferred;
	# everything else applies immediately.
	var paint_queue: Array[Node3D] = []
	for it in counter_items:
		if _item_needs_paint_pick(it):
			paint_queue.append(it)
		else:
			_apply_item_purchase(it)
			it.queue_free()
			_items.erase(it)
	if _counter != null:
		_counter.set_meta("items", [])
	_refresh_counter_total()
	if not paint_queue.is_empty():
		# Defer the actual phase exit until the paint queue drains so the
		# pickers don't get torn down with the shop. _process_paint_pick_queue
		# calls complete_side_phase() once everything resolves.
		_process_paint_pick_queue(paint_queue, true)
		# Returning false here would re-show the modal — we WANT the modal
		# closed so the picker has the screen. The caller path
		# (_on_modal_checkout_and_leave) reads this bool to decide; tweak
		# below if needed.
	return true


# --- Card preview overlay ----------------------------------------------------

func _update_card_preview() -> void:
	# Show preview only when the focused item is a card.
	if _preview_overlay == null:
		return
	var show_preview: bool = false
	var card: CardData = null
	if _focused != null and _focused.has_meta("kind"):
		if _focused.get_meta("kind") == "item" and _focused.get_meta("item_kind", "") == "card":
			card = _focused.get_meta("card")
			show_preview = true
	if show_preview and card != null:
		_set_preview_card(card)
		_preview_overlay.visible = true
	else:
		_preview_overlay.visible = false


func _set_preview_card(card: CardData) -> void:
	if _preview_overlay == null:
		return
	# Lazy build the two CardView instances on first show — stored slots, not
	# get_node, since the slot panels live inside intermediate containers.
	if _preview_base_view == null and _preview_base_slot != null:
		_preview_base_view = CARD_SCENE.instantiate()
		_preview_base_slot.add_child(_preview_base_view)
	if _preview_upgraded_view == null and _preview_upgraded_slot != null:
		_preview_upgraded_view = CARD_SCENE.instantiate()
		_preview_upgraded_slot.add_child(_preview_upgraded_view)
	# Always set the base.
	_preview_base_view.set_card(card, -1)
	# Upgraded — show the first available school upgrade (if any). Cards with
	# multiple school upgrades pick one arbitrarily here; the upgrade UI is the
	# place to compare all of them side-by-side.
	var upgraded: CardData = null
	for up_path in card.upgraded_paths.values():
		if up_path is String and not up_path.is_empty():
			var res := load(up_path)
			if res is CardData:
				upgraded = res
				break
	if upgraded != null:
		_preview_upgraded_view.visible = true
		_preview_upgraded_view.set_card(upgraded, -1)
	else:
		_preview_upgraded_view.visible = false


# --- Exit confirmation modal -------------------------------------------------

func _open_exit_modal() -> void:
	if _exit_modal != null and is_instance_valid(_exit_modal):
		return
	_interactions_blocked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_exit_modal = Control.new()
	_full_rect(_exit_modal)
	_exit_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(_exit_modal)
	var backdrop := ColorRect.new()
	_full_rect(backdrop)
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_exit_modal.add_child(backdrop)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(620, 320)
	BlueprintStyle.style_panel(panel)
	_exit_modal.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "Leave Shop?"
	title.add_theme_font_size_override("font_size", 30)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var sub := Label.new()
	# Display total reflects only what's on the counter — items in hand or in
	# the cart aren't auto-purchased on exit (matches _force_checkout_all).
	var total: int = _counter_total_price()
	if total > 0:
		sub.text = "Counter total: $%d.\nWhat do you want to do?" % total
	else:
		sub.text = "Are you sure you want to leave the shop?"
	sub.add_theme_font_size_override("font_size", 16)
	BlueprintStyle.style_label(sub, BlueprintStyle.TEXT_MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sub)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(buttons)
	var continue_btn := Button.new()
	continue_btn.text = "Leave (no purchase)"
	continue_btn.custom_minimum_size = Vector2(220, 44)
	BlueprintStyle.style_button(continue_btn, BlueprintStyle.DANGER)
	continue_btn.pressed.connect(_on_modal_continue_no_checkout)
	buttons.add_child(continue_btn)
	var checkout_btn := Button.new()
	if total > 0:
		checkout_btn.text = "Check out — $%d" % total
		checkout_btn.disabled = GameState.gold < total
	else:
		checkout_btn.text = "Check out"
		checkout_btn.disabled = true
	checkout_btn.custom_minimum_size = Vector2(180, 44)
	BlueprintStyle.style_button(checkout_btn, BlueprintStyle.SUCCESS)
	checkout_btn.pressed.connect(_on_modal_checkout_and_leave)
	buttons.add_child(checkout_btn)
	var back_btn := Button.new()
	back_btn.text = "Go back to shop"
	back_btn.custom_minimum_size = Vector2(170, 44)
	BlueprintStyle.style_button(back_btn)
	back_btn.pressed.connect(_close_exit_modal)
	buttons.add_child(back_btn)


func _close_exit_modal() -> void:
	if _exit_modal != null and is_instance_valid(_exit_modal):
		_exit_modal.queue_free()
	_exit_modal = null
	_interactions_blocked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_modal_continue_no_checkout() -> void:
	# No purchase. Items just disappear (we're leaving the shop anyway).
	_close_exit_modal()
	_leave_shop()


func _on_modal_checkout_and_leave() -> void:
	if _force_checkout_all():
		_close_exit_modal()
		_leave_shop()


func _leave_shop() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.complete_side_phase()


# --- Remove-card overlay (deck picker, used by Remove voucher pickup) --------

func _open_remove_overlay(remove_item: Node3D) -> void:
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
	backdrop.color = Color(0.02, 0.08, 0.20, 0.85)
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
	BlueprintStyle.style_panel(panel)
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
	title.text = "Pick a card to remove (paid at checkout)"
	title.add_theme_font_size_override("font_size", 20)
	BlueprintStyle.style_label(title, BlueprintStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(120, 36)
	BlueprintStyle.style_button(cancel_btn)
	cancel_btn.pressed.connect(_close_remove_overlay)
	header.add_child(cancel_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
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
		btn.text = "Pick"
		btn.custom_minimum_size = Vector2(140, 32)
		BlueprintStyle.style_button(btn, BlueprintStyle.DANGER)
		btn.pressed.connect(_on_pick_remove_target.bind(card, remove_item))
		col.add_child(btn)


func _close_remove_overlay() -> void:
	if _remove_overlay != null and is_instance_valid(_remove_overlay):
		_remove_overlay.queue_free()
	_remove_overlay = null
	_interactions_blocked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_pick_remove_target(card: CardData, remove_item: Node3D) -> void:
	if remove_item == null or not is_instance_valid(remove_item):
		_close_remove_overlay()
		return
	remove_item.set_meta("remove_target", card)
	_pending_remove_card = card
	# Update label to show which card will be removed.
	var lbl: Label3D = remove_item.get_meta("label", null)
	if lbl is Label3D:
		lbl.text = "Remove: %s\n%d g" % [card.display_name, int(remove_item.get_meta("price", 0))]
	_close_remove_overlay()
	# Now actually pick up the item (after closing overlay).
	# Call _pick_up_item directly — but it'll re-route to overlay if state is
	# pedestal + remove. So inline-pick-up here:
	_pick_up_remove_item(remove_item)


func _pick_up_remove_item(item: Node3D) -> void:
	# Same as _pick_up_item but skips the overlay branch (already done).
	var src: Node3D = item.get_meta("source_pedestal", null)
	if src != null:
		src.set_meta("item", null)
	if item.get_parent() != null:
		item.get_parent().remove_child(item)
	add_child(item)
	item.set_meta("state", "hands")
	item.rotation = Vector3.ZERO
	item.scale = Vector3.ONE * HELD_SCALE
	_held_item = item
	_update_held_item_position()


# --- UI ----------------------------------------------------------------------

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
	_gold_label.add_theme_color_override("font_color", BlueprintStyle.ACCENT_GOLD)
	_gold_label.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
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
	_prompt_label.add_theme_color_override("font_color", BlueprintStyle.TEXT)
	_prompt_label.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
	_prompt_label.add_theme_constant_override("outline_size", 6)
	_prompt_label.anchor_left = 0.0
	_prompt_label.anchor_top = 1.0
	_prompt_label.anchor_right = 1.0
	_prompt_label.anchor_bottom = 1.0
	_prompt_label.offset_top = -120.0
	_prompt_label.offset_bottom = -60.0
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.text = ""
	_ui.add_child(_prompt_label)
	# Description line — shows passive effect text (and other multi-line info)
	# above the [E] prompt. Empty by default; populated in _refresh_prompt.
	_desc_label = Label.new()
	_desc_label.add_theme_font_size_override("font_size", 18)
	_desc_label.add_theme_color_override("font_color", BlueprintStyle.ACCENT)
	_desc_label.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
	_desc_label.add_theme_constant_override("outline_size", 5)
	_desc_label.anchor_left = 0.0
	_desc_label.anchor_top = 1.0
	_desc_label.anchor_right = 1.0
	_desc_label.anchor_bottom = 1.0
	_desc_label.offset_top = -170.0
	_desc_label.offset_bottom = -120.0
	_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.text = ""
	_ui.add_child(_desc_label)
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
	var hint := Label.new()
	hint.text = "WASD move  ·  Mouse look  ·  Space jump  ·  E interact  ·  Walk to exit door to leave"
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", BlueprintStyle.TEXT_MUTED)
	hint.add_theme_color_override("font_outline_color", BlueprintStyle.OUTLINE_DARK)
	hint.add_theme_constant_override("outline_size", 4)
	hint.anchor_left = 0.0
	hint.anchor_top = 1.0
	hint.anchor_right = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -34.0
	hint.offset_bottom = -10.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(hint)
	# Card preview overlay — built once, shown/hidden based on focus.
	_build_card_preview_overlay()


func _build_card_preview_overlay() -> void:
	_preview_overlay = Control.new()
	_preview_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_overlay.visible = false
	# Anchored at the right side of the screen, vertically centered. Width
	# fits two standardized 180-wide cards side-by-side with margin + 6px
	# separation; height fits the 300-tall card plus the title row.
	_preview_overlay.anchor_left = 1.0
	_preview_overlay.anchor_top = 0.5
	_preview_overlay.anchor_right = 1.0
	_preview_overlay.anchor_bottom = 0.5
	_preview_overlay.offset_left = -416.0
	_preview_overlay.offset_top = -180.0
	_preview_overlay.offset_right = -16.0
	_preview_overlay.offset_bottom = 180.0
	_ui.add_child(_preview_overlay)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_overlay.add_child(panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(BlueprintStyle.PANEL.r, BlueprintStyle.PANEL.g, BlueprintStyle.PANEL.b, 0.92)
	sb.border_color = BlueprintStyle.BORDER
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.set_corner_radius_all(2)
	panel.add_theme_stylebox_override("panel", sb)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)
	var title := Label.new()
	title.text = "Card Preview (base / +)"
	title.add_theme_font_size_override("font_size", 14)
	BlueprintStyle.style_label(title, BlueprintStyle.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)
	var hbox := HBoxContainer.new()
	hbox.name = "HBox"
	hbox.add_theme_constant_override("separation", 6)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(hbox)
	_preview_base_slot = PanelContainer.new()
	_preview_base_slot.custom_minimum_size = Vector2(180, 300)
	hbox.add_child(_preview_base_slot)
	_preview_upgraded_slot = PanelContainer.new()
	_preview_upgraded_slot.custom_minimum_size = Vector2(180, 300)
	hbox.add_child(_preview_upgraded_slot)


func _refresh_gold_label() -> void:
	if _gold_label != null:
		_gold_label.text = "Gold: %d" % GameState.gold


func _on_gold_changed() -> void:
	_refresh_gold_label()
	_refresh_counter_total()


func _refresh_prompt() -> void:
	if _prompt_label == null:
		return
	# Description defaults to empty; the passive branch below fills it in.
	if _desc_label != null:
		_desc_label.text = ""
	# While driving the cart, the only available action is releasing it.
	if _cart_grabbed:
		_prompt_label.text = "[E or Esc] Release cart"
		return
	if _focused == null:
		_prompt_label.text = ""
		return
	var kind: String = _focused.get_meta("kind", "")
	match kind:
		"item":
			if _held_item == null:
				var ik: String = _focused.get_meta("item_kind", "")
				match ik:
					"card":
						var c: CardData = _focused.get_meta("card")
						_prompt_label.text = "[E] Pick up %s — $%d" % [c.display_name, int(_focused.get_meta("price", 0))]
					"passive":
						var p: PassiveData = _focused.get_meta("passive")
						_prompt_label.text = "[E] Pick up %s — $%d" % [p.display_name, int(_focused.get_meta("price", 0))]
						if _desc_label != null:
							_desc_label.text = p.description
					"heal":
						_prompt_label.text = "[E] Pick up Heal — $%d" % int(_focused.get_meta("price", 0))
					"remove":
						_prompt_label.text = "[E] Pick up Remove voucher — $%d" % int(_focused.get_meta("price", 0))
			elif _held_item == _focused:
				_prompt_label.text = "(currently holding this)"
			else:
				_prompt_label.text = "(hands full — drop or place first)"
		"pedestal":
			if _held_item != null and _held_item.get_meta("source_pedestal", null) == _focused:
				_prompt_label.text = "[E] Put back on pedestal"
			else:
				_prompt_label.text = ""
		"cart_proxy":
			if _held_item != null:
				_prompt_label.text = "[E] Drop into cart"
			elif _cart_grabbed:
				_prompt_label.text = "[E or Esc] Release cart"
			else:
				_prompt_label.text = "[E] Grab cart"
		"cart_basket":
			if _held_item != null:
				_prompt_label.text = "[E] Drop into cart"
			else:
				_prompt_label.text = ""
		"counter":
			if _held_item != null:
				_prompt_label.text = "[E] Place on counter"
			else:
				_prompt_label.text = ""
		"checkout":
			var total: int = _counter_total_price()
			if total <= 0:
				_prompt_label.text = "[E] Checkout (counter is empty)"
			elif GameState.gold < total:
				_prompt_label.text = "[E] Checkout — $%d  ($%d short)" % [total, total - GameState.gold]
			else:
				_prompt_label.text = "[E] Checkout — $%d" % total
		"exit_pad":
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
