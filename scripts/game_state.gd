extends Node

signal hand_changed
signal energy_changed
signal queue_changed
signal phase_changed(phase: int)
signal room_changed(room: RoomShape)
signal player_stats_changed
signal map_changed
signal gold_changed
signal selected_wave_changed(wave_index: int)

enum Phase { INTRO, MAP, CARD, FIGHT, REWARD, UPGRADE, PASSIVE, REST, SHOP, GAME_OVER }

const HAND_SIZE: int = 5
const STARTING_DECK_PATHS: Array[String] = [
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/health_pack.tres",
]
const REWARD_CARD_PATHS: Array[String] = [
	# Basic starters (kept available so a fresh deck can refill).
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/health_pack.tres",
	# School-specific placeholder upgrades — same effects as base for now,
	# differentiated only by name + school glyph until each school gets its
	# own designed card list.
	"res://resources/cards/jump_pad_construction.tres",
	"res://resources/cards/jump_pad_decor.tres",
	"res://resources/cards/jump_pad_gardening.tres",
	"res://resources/cards/jump_pad_kitchen.tres",
	"res://resources/cards/cover_construction.tres",
	"res://resources/cards/cover_decor.tres",
	"res://resources/cards/cover_gardening.tres",
	"res://resources/cards/cover_kitchen.tres",
	"res://resources/cards/platform_construction.tres",
	"res://resources/cards/platform_decor.tres",
	"res://resources/cards/platform_gardening.tres",
	"res://resources/cards/platform_kitchen.tres",
	"res://resources/cards/ammo_crate_construction.tres",
	"res://resources/cards/ammo_crate_decor.tres",
	"res://resources/cards/ammo_crate_gardening.tres",
	"res://resources/cards/ammo_crate_kitchen.tres",
]
const REWARD_OPTION_COUNT: int = 3
const RARITY_WEIGHTS: Array[float] = [10.0, 5.0, 2.0, 1.0]
const PASSIVE_OPTION_COUNT: int = 4

const PASSIVE_PATHS: Array[String] = [
	"res://resources/passives/tougher_hide.tres",
	"res://resources/passives/sharp_strikes.tres",
	"res://resources/passives/light_feet.tres",
	"res://resources/passives/deeper_pockets.tres",
	"res://resources/passives/sleight_of_hand.tres",
	"res://resources/passives/electric_damage.tres",
	"res://resources/passives/fire_damage.tres",
	"res://resources/passives/fast_draw.tres",
	"res://resources/passives/battle_trance.tres",
]

# Per-enemy gold rewards (kill bonuses on top of the per-fight base).
const GOLD_PER_FIGHT_BASE: int = 10
const GOLD_PER_TURRET: int = 30
const GOLD_PER_BAT: int = 15
const GOLD_PER_CRAWLER: int = 36
const GOLD_PER_ELITE: int = 90
const GOLD_PER_BOSS: int = 300
const GOLD_ELITE_FIGHT_MULT: float = 2.0  # extra on top of per-kill bonuses
const GOLD_BOSS_FIGHT_BASE: int = 100

# Shop pricing (rarity-indexed for cards/passives, flat for removal/heal).
const CARD_PRICES: Array[int] = [50, 90, 140, 200]
const PASSIVE_PRICES: Array[int] = [80, 130, 200, 280]
const REMOVE_CARD_PRICE: int = 75
const SHOP_HEAL_PRICE: int = 50
const SHOP_HEAL_AMOUNT: int = 30

# Reward-screen pricing. Each card's discount is rolled independently from
# REWARD_DISCOUNT_RATES so a single reward can show e.g. 25% / 50% / 75% off
# different cards. Removal at the reward screen is cheaper than the shop
# (which is REMOVE_CARD_PRICE = 75) because the shop is the "premium" venue.
const REWARD_DISCOUNT_RATES: Array[float] = [0.25, 0.33, 0.50, 0.75]
const REWARD_REMOVE_PRICE: int = 50

const ROOM_PATHS: Array[String] = [
	"res://resources/rooms/square.tres",
	"res://resources/rooms/wide_hall.tres",
	"res://resources/rooms/l_shape.tres",
	"res://resources/rooms/plus_shape.tres",
	"res://resources/rooms/notched.tres",
	"res://resources/rooms/arena_20.tres",
	"res://resources/rooms/corridors.tres",
	"res://resources/rooms/stadium.tres",
	"res://resources/rooms/h_room.tres",
	"res://resources/rooms/i_room.tres",
	"res://resources/rooms/rounded.tres",
	"res://resources/rooms/pit_arena.tres",
	"res://resources/rooms/coliseum.tres",
]

var current_phase: int = Phase.INTRO
var max_energy: int = 3
var energy: int = 3

# Run-wide state.
var run_active: bool = false
var gold: int = 0
var passives_owned: Array[PassiveData] = []
var current_map: RunMap
var current_node: Vector2i = Vector2i(-1, -1)
var pending_node_type: int = -1  # RunMap.NodeType currently being entered
var is_elite_fight: bool = false
var is_boss_fight: bool = false
var run_complete: bool = false
var current_act: int = 1  # 1..MAX_ACTS; clearing the act-MAX_ACTS boss wins.

const MAX_ACTS: int = 3
# Per-act enemy stat multipliers (compound). Act 1 = 1.0; act 2 = 1.4; act 3 = 1.96 HP / etc.
const ACT_HP_MULT_PER_STEP: float = 1.4
const ACT_SPEED_MULT_PER_STEP: float = 1.15

# Grenade Launcher: per-fight flag. Set when card spawns, cleared at fight end.
var grenade_launcher_active: bool = false
var grenade_launcher_damage: int = 60
var grenade_launcher_blast_radius: float = 5.0

# Tesla Rifle: per-fight beam-mode flag. Set when card spawns, cleared at end.
var tesla_rifle_active: bool = false
var tesla_rifle_damage: int = 8
var tesla_rifle_ammo_per_n_ticks: int = 5  # 1 ammo per N tick fires

# Flamethrower: per-fight flag that swaps the SHOTGUN button (RMB) for a cone
# spray. Range/damage/ammo cost are tuned in fight_phase when the card spawns.
var flamethrower_active: bool = false
var flamethrower_damage: int = 5
var flamethrower_range: float = 8.0
var flamethrower_cone_deg: float = 25.0
var flamethrower_ammo_per_n_ticks: int = 8

# --- Weapon-card slot system (Nail Gun, Spray Paint, Watering Can, Blow Torch)
# Each can override the rifle slot (LMB) or the shotgun slot (RMB) for the
# duration of the current fight. The player_controller fire dispatch reads
# rifle_slot_override / shotgun_slot_override and routes the fire button to
# the matching _fire_X function. 0 means "default" (rifle/shotgun).
# Each weapon also carries its own per-fight ammo pool — playing the card
# refills it to max immediately so the player has a fresh clip.
const WEAPON_SLOT_RIFLE: int = 0
const WEAPON_SLOT_SHOTGUN: int = 1
var rifle_slot_override: int = 0    # 0 or CardData.EffectType.{NAIL_GUN,...}
var shotgun_slot_override: int = 0
const NAIL_GUN_MAX_AMMO: int = 24
const NAIL_GUN_DAMAGE: int = 35
const NAIL_GUN_INTERVAL: float = 0.32
const SPRAY_PAINT_MAX_AMMO: int = 60
const SPRAY_PAINT_DAMAGE: int = 4
const SPRAY_PAINT_AMMO_PER_N: int = 6
const SPRAY_PAINT_RANGE: float = 10.0
const SPRAY_PAINT_CONE_DEG: float = 22.0
# Distance-scaled paint puddle radius — closer to the surface = smaller
# spot, like real spray paint. Min/max anchor the lerp; SPRAY_PAINT_RANGE
# lerps from 0m (NEAR) to range (FAR).
const SPRAY_PAINT_PUDDLE_NEAR_RADIUS: float = 0.25
const SPRAY_PAINT_PUDDLE_FAR_RADIUS: float = 2.4
# Burst (cone visual) lifetime.
const SPRAY_PAINT_BURST_LIFETIME: float = 0.25
# Paint surface spawn cadence: spawn one paint splat every Nth fire tick.
# 1 = every tick (fastest, ~16/sec); higher = slower / cleaner scene.
const SPRAY_PAINT_SURFACE_PER_N_TICKS: int = 1
const WATERING_CAN_MAX_AMMO: int = 80
const WATERING_CAN_DAMAGE_PER_DROPLET: int = 4
# Continuous spray — one droplet per fire tick at ~12 ticks/sec. Ammo is
# consumed every Nth tick so the can drains slower than the visible fire rate.
const WATERING_CAN_INTERVAL: float = 0.08
const WATERING_CAN_AMMO_PER_N: int = 4
# Slight muzzle spread so the spray reads like a hose, not a laser.
const WATERING_CAN_SPREAD_DEG: float = 5.0
# Initial droplet velocity — gravity in WaterProjectile pulls them down,
# limiting effective range without a hard range cap.
const WATERING_CAN_LAUNCH_SPEED: float = 22.0
const BLOW_TORCH_MAX_AMMO: int = 80
const BLOW_TORCH_DAMAGE: int = 5
const BLOW_TORCH_AMMO_PER_N: int = 8
const BLOW_TORCH_RANGE: float = 35.0
# How long each torch ring lives — also defines the apparent travel speed
# (ring travels BLOW_TORCH_RANGE over this duration). Faster = snappier beam.
const BLOW_TORCH_BURST_LIFETIME: float = 0.45
var nail_gun_ammo: int = 0
var spray_paint_ammo: int = 0
var watering_can_ammo: int = 0
var blow_torch_ammo: int = 0
# Spray Paint inherits the played card's paint_color so the surfaces +
# applied status match the chosen tint.
var spray_paint_color: int = CardData.PaintColor.PURPLE

# Damage-up multipliers from passives. Default 1.0 (no boost). Stack
# multiplicatively when the same passive is acquired more than once.
var electric_damage_mult: float = 1.0
var fire_damage_mult: float = 1.0

# Passive-driven stat overlays. Most passives bump player_* fields directly at
# acquisition; these are the ones the rest of the codebase has to read fresh.
var hand_size_bonus: int = 0
var melee_damage_bonus: int = 0
var rifle_damage_bonus: int = 0
var move_speed_bonus: float = 0.0
var dash_cooldown_mult: float = 1.0
var gold_per_kill_bonus: int = 0
var start_full_heal: bool = false

var draw_pile: Array[CardData] = []
var hand: Array[CardData] = []
var discard_pile: Array[CardData] = []
# Each entry stores its target wave_index so the fight phase can spawn mods
# wave-by-wave instead of all at once. Cards from earlier waves persist in the
# world (their nodes were already spawned in those earlier waves).
var queued_modifiers: Array[Dictionary] = []
# Stack of plays this card phase. Used by the Undo button to roll back the
# most recent card play (refunds energy, pulls the modifier out of the queue,
# pops the card off discard, and reinserts it into hand at its original index).
var play_history: Array[Dictionary] = []
# Which wave the player is currently editing in the card phase. New plays
# target this wave; the grid preview shows mods through this wave + this wave's
# enemy spawn cells.
var selected_wave_index: int = 0
# Dev toggle from the map screen — when true, the reachability check in
# enter_map_node is bypassed and every node on the map is clickable.
var dev_free_travel: bool = false
var current_room: RoomShape
var current_enemy_spawns: Array[Vector2i] = []
var current_bat_spawns: Array[Vector2i] = []
var current_crawler_spawns: Array[Vector2i] = []
var current_waves: Array = []
var current_reward_options: Array[CardData] = []
# Parallel to current_reward_options. Each entry is a discount fraction (0.25,
# 0.33, 0.50, or 0.75) rolled at start_reward_phase. UI displays base price
# strikethrough + discounted price in green; buy_reward_card spends the
# discounted amount.
var current_reward_discounts: Array[float] = []
# Per-offer "sold this reward" flags so the reward UI can grey out bought
# cards without removing them from the visible list. Cleared each reward.
var current_reward_sold: Array[bool] = []
# Set by enter_shop_from_reward so complete_side_phase routes back through
# complete_reward_phase (which advances act for boss fights) instead of
# straight to the map.
var pending_reward_completion: bool = false

var player_hp: int = 100
var player_max_hp: int = 100
var player_rifle_ammo: int = 30
var player_max_rifle_ammo: int = 60
var player_shotgun_ammo: int = 8
var player_max_shotgun_ammo: int = 16

# Spawn budgets are lerped from EARLY (act 1, floor 0) to LATE (act 3, top
# floor) as the run progresses. First fight should feel light; act 3 should
# feel packed. Each pair is (min, max) for randi_range.
const WAVES_EARLY := Vector2i(2, 3)
const WAVES_LATE := Vector2i(2, 3)
const TURRETS_EARLY := Vector2i(1, 1)
const TURRETS_LATE := Vector2i(2, 4)
const BAT_CLUSTERS_EARLY := Vector2i(1, 1)
const BAT_CLUSTERS_LATE := Vector2i(1, 3)
const BATS_PER_CLUSTER_EARLY := Vector2i(1, 2)
const BATS_PER_CLUSTER_LATE := Vector2i(2, 4)
const CRAWLER_CLUSTERS_EARLY := Vector2i(1, 1)
const CRAWLER_CLUSTERS_LATE := Vector2i(1, 3)
const CRAWLERS_PER_CLUSTER_EARLY := Vector2i(1, 2)
const CRAWLERS_PER_CLUSTER_LATE := Vector2i(2, 3)

var _room_pool: Array[RoomShape] = []


func _ready() -> void:
	_load_room_pool()
	start_intro_phase()


func start_intro_phase() -> void:
	current_phase = Phase.INTRO
	run_active = false
	run_complete = false
	phase_changed.emit(current_phase)


# Begin a fresh run: clear deck/passives/gold, generate map, enter MAP phase.
func begin_run() -> void:
	run_active = true
	run_complete = false
	# Card-play economy starts at $200. Gold is the only currency now — buying
	# in shops, paying card-play costs, and reward bonuses all flow through it.
	gold = 200
	passives_owned.clear()
	queued_modifiers.clear()
	play_history.clear()
	hand.clear()
	draw_pile.clear()
	current_reward_options.clear()
	current_reward_discounts.clear()
	current_reward_sold.clear()
	pending_reward_completion = false
	discard_pile.clear()
	is_elite_fight = false
	is_boss_fight = false
	grenade_launcher_active = false
	tesla_rifle_active = false
	flamethrower_active = false
	clear_weapon_slot_overrides()
	electric_damage_mult = 1.0
	fire_damage_mult = 1.0
	pending_node_type = -1
	current_node = Vector2i(-1, -1)
	current_act = 1
	_load_starting_deck()
	# Apply START_FULL_HEAL & MAX_HP-style passives to base stats *before* the
	# first fight. Right now player_max_hp is the only one that needs to be set
	# pre-game; per-fight passives apply during apply_to_player.
	player_max_hp = 100
	player_hp = player_max_hp
	player_max_rifle_ammo = 60
	player_rifle_ammo = 30
	player_max_shotgun_ammo = 16
	player_shotgun_ammo = 8
	max_energy = 3
	hand_size_bonus = 0
	melee_damage_bonus = 0
	rifle_damage_bonus = 0
	move_speed_bonus = 0.0
	dash_cooldown_mult = 1.0
	gold_per_kill_bonus = 0
	start_full_heal = false
	current_map = RunMap.generate(current_act)
	gold_changed.emit()
	player_stats_changed.emit()
	map_changed.emit()
	start_map_phase()


# Boss cleared: advance to the next act (or end the run if act 3 cleared).
func advance_act() -> void:
	if current_act >= MAX_ACTS:
		start_game_over_phase(true)
		return
	current_act += 1
	is_boss_fight = false
	is_elite_fight = false
	pending_node_type = -1
	current_node = Vector2i(-1, -1)
	current_map = RunMap.generate(current_act)
	map_changed.emit()
	start_map_phase()


# Per-act stat multipliers — applied in fight_phase._apply_act_scaling on every
# spawned enemy (and stacked with elite multipliers, since both are buffs).
func act_hp_mult() -> float:
	return pow(ACT_HP_MULT_PER_STEP, current_act - 1)


func act_speed_mult() -> float:
	return pow(ACT_SPEED_MULT_PER_STEP, current_act - 1)


# Per-act tinting for arena floor/walls and enemies. Act 1 is the "neutral"
# base palette; later acts shift toward cooler / more sinister hues.
func act_arena_tint() -> Color:
	match current_act:
		1: return Color(1.0, 1.0, 1.0)
		2: return Color(0.62, 0.85, 1.05)  # cool blue-teal
		3: return Color(0.85, 0.55, 1.05)  # purple/magenta
	return Color(1, 1, 1)


func act_enemy_tint() -> Color:
	match current_act:
		1: return Color(1.0, 1.0, 1.0)
		2: return Color(0.55, 1.05, 0.85)  # poison teal-green
		3: return Color(1.05, 0.55, 0.55)  # sickly red
	return Color(1, 1, 1)


func start_map_phase() -> void:
	current_phase = Phase.MAP
	phase_changed.emit(current_phase)


# Map node selected. Branch by type. Sets pending_node_type so downstream
# phases know which side-screen / fight variant to launch.
func enter_map_node(pos: Vector2i) -> void:
	if current_map == null:
		return
	if not current_map.nodes.has(pos):
		return
	# Validate reachability from current position. First-floor (y=0) is always
	# reachable; otherwise must be in neighbors of current_node. The dev
	# free-travel toggle short-circuits this so any node is selectable.
	if not dev_free_travel:
		if current_node.x >= 0:
			if not (current_map.neighbors(current_node) as Array).has(pos):
				return
		else:
			if pos.y != 0:
				return
	current_node = pos
	pending_node_type = current_map.type_at(pos)
	is_elite_fight = false
	is_boss_fight = false
	match pending_node_type:
		RunMap.NodeType.FIGHT:
			start_card_phase()
		RunMap.NodeType.ELITE:
			is_elite_fight = true
			start_card_phase()
		RunMap.NodeType.BOSS:
			is_boss_fight = true
			start_card_phase()
		RunMap.NodeType.UPGRADE:
			start_upgrade_phase()
		RunMap.NodeType.PASSIVE:
			start_passive_phase()
		RunMap.NodeType.REST:
			start_rest_phase()
		RunMap.NodeType.SHOP:
			start_shop_phase()
		_:
			start_map_phase()


func start_upgrade_phase() -> void:
	current_phase = Phase.UPGRADE
	phase_changed.emit(current_phase)


func start_passive_phase() -> void:
	current_phase = Phase.PASSIVE
	phase_changed.emit(current_phase)


func start_rest_phase() -> void:
	current_phase = Phase.REST
	phase_changed.emit(current_phase)


func start_shop_phase() -> void:
	current_phase = Phase.SHOP
	phase_changed.emit(current_phase)


# Side-screens (passive/rest/shop/upgrade) normally return to the map. The
# one exception is the shop-from-reward flow: enter_shop_from_reward sets
# pending_reward_completion, and on shop exit we hand back to
# complete_reward_phase (which advances act for boss fights, or routes to map
# for everyone else). Removes the need to special-case act advancement here.
func complete_side_phase() -> void:
	pending_node_type = -1
	if pending_reward_completion:
		pending_reward_completion = false
		complete_reward_phase()
		return
	start_map_phase()


func start_game_over_phase(victory: bool) -> void:
	current_phase = Phase.GAME_OVER
	run_complete = victory
	run_active = false
	phase_changed.emit(current_phase)


func _load_starting_deck() -> void:
	# Standard deckbuilder draw/discard cycle: starting cards live in draw_pile,
	# get drawn into hand at the start of each card phase, and move to discard
	# when played. Reshuffles when draw_pile empties.
	hand.clear()
	draw_pile.clear()
	discard_pile.clear()
	for p in STARTING_DECK_PATHS:
		var res := load(p)
		if res is CardData:
			draw_pile.append(res)
		else:
			push_warning("Missing or invalid card resource: %s" % p)
	draw_pile.shuffle()


func _load_room_pool() -> void:
	_room_pool.clear()
	for p in ROOM_PATHS:
		var res := load(p)
		if res is RoomShape:
			_room_pool.append(res)
		else:
			push_warning("Missing or invalid room resource: %s" % p)


func _pick_random_room() -> RoomShape:
	# Bosses spawn in act-specific arenas with predictable, open geometry. Right
	# now act 1 has a custom round room; later acts fall back to the regular
	# pool until they get their own.
	if is_boss_fight:
		var path := _boss_room_path_for_act(current_act)
		if path != "":
			var room := load(path)
			if room is RoomShape:
				return room
	if _room_pool.is_empty():
		return null
	return _room_pool[randi() % _room_pool.size()]


func _boss_room_path_for_act(act: int) -> String:
	if act == 1:
		return "res://resources/rooms/boss_arena_act1.tres"
	return ""


func _difficulty_progress() -> float:
	# 0.0 at the very first room, 1.0 at the act-3 boss. Used to lerp every
	# spawn-budget range from EARLY → LATE so the run feels light at the start
	# and packed near the end.
	var floor_idx: float = max(float(current_node.y), 0.0)
	var floors: float = 1.0
	if current_map != null:
		floors = float(maxi(current_map.floors, 1))
	var act_progress: float = (current_act - 1) + (floor_idx / floors)
	return clampf(act_progress / float(MAX_ACTS), 0.0, 1.0)


func _scaled_count(early: Vector2i, late: Vector2i) -> int:
	var p: float = _difficulty_progress()
	var lo: int = int(round(lerpf(float(early.x), float(late.x), p)))
	var hi: int = int(round(lerpf(float(early.y), float(late.y), p)))
	return randi_range(lo, hi)


func _roll_spawns(room: RoomShape) -> void:
	current_enemy_spawns.clear()
	current_bat_spawns.clear()
	current_crawler_spawns.clear()
	current_waves.clear()
	if room == null:
		return
	# Boss fights spawn one custom enemy and skip the regular wave roll. Push a
	# single empty wave so fight_phase's wave count math + win check still work;
	# fight_phase replaces the spawn for boss-flagged fights.
	if is_boss_fight:
		current_waves.append({"turret_cells": [], "bat_cells": [], "crawler_cells": []})
		return
	var wave_count: int = _scaled_count(WAVES_EARLY, WAVES_LATE)
	var used: Dictionary = {}
	for i in wave_count:
		var wave: Dictionary = _roll_wave(room, used)
		for c in wave.get("turret_cells", []):
			used[c] = true
		for c in wave.get("bat_cells", []):
			used[c] = true
		for c in wave.get("crawler_cells", []):
			used[c] = true
		current_waves.append(wave)
	if not current_waves.is_empty():
		var first: Dictionary = current_waves[0]
		current_enemy_spawns.assign(first.get("turret_cells", []))
		current_bat_spawns.assign(first.get("bat_cells", []))
		current_crawler_spawns.assign(first.get("crawler_cells", []))


func _roll_wave(room: RoomShape, used: Dictionary) -> Dictionary:
	var turret_cells: Array[Vector2i] = []
	var bat_cells: Array[Vector2i] = []
	var crawler_cells: Array[Vector2i] = []
	var pool: Array[Vector2i] = []
	for c in room.candidate_enemy_spawns():
		if c == room.player_spawn_cell:
			continue
		if used.has(c):
			continue
		pool.append(c)
	if pool.is_empty():
		return {"turret_cells": turret_cells, "bat_cells": bat_cells, "crawler_cells": crawler_cells}
	# 7 non-empty subsets over {turrets, bats, crawlers}: bit 0=turrets, 1=bats, 2=crawlers.
	var subset: int = randi_range(1, 7)
	var has_turrets: bool = (subset & 1) != 0
	var has_bats: bool = (subset & 2) != 0
	var has_crawlers: bool = (subset & 4) != 0
	if has_turrets:
		var count: int = mini(_scaled_count(TURRETS_EARLY, TURRETS_LATE), pool.size())
		turret_cells = _pick_highground_turret_cells(pool, room, count)
	if has_bats:
		var bp: Array[Vector2i] = []
		for c in pool:
			if not turret_cells.has(c):
				bp.append(c)
		if bp.is_empty():
			bp = pool.duplicate()
		bp.shuffle()
		var cluster_count: int = mini(_scaled_count(BAT_CLUSTERS_EARLY, BAT_CLUSTERS_LATE), bp.size())
		for i in cluster_count:
			var cluster_cell: Vector2i = bp[i]
			var bats_in_cluster: int = _scaled_count(BATS_PER_CLUSTER_EARLY, BATS_PER_CLUSTER_LATE)
			for j in bats_in_cluster:
				bat_cells.append(cluster_cell)
	if has_crawlers:
		var cp: Array[Vector2i] = []
		for c in pool:
			if not turret_cells.has(c) and not bat_cells.has(c):
				cp.append(c)
		if cp.is_empty():
			cp = pool.duplicate()
		cp.shuffle()
		var cl_count: int = mini(_scaled_count(CRAWLER_CLUSTERS_EARLY, CRAWLER_CLUSTERS_LATE), cp.size())
		for i in cl_count:
			var cluster_cell: Vector2i = cp[i]
			var crawlers_in_cluster: int = _scaled_count(CRAWLERS_PER_CLUSTER_EARLY, CRAWLERS_PER_CLUSTER_LATE)
			for j in crawlers_in_cluster:
				crawler_cells.append(cluster_cell)
	return {"turret_cells": turret_cells, "bat_cells": bat_cells, "crawler_cells": crawler_cells}


# Greedy turret placement: prefer high-elevation cells, then break ties with
# spread (avoid placing two turrets within Chebyshev distance 1 of each other).
# If high-ground options run out, fall back to the next tier; if every remaining
# cell is adjacent to an already-picked one, allow the cluster.
func _pick_highground_turret_cells(pool: Array[Vector2i], room: RoomShape, count: int) -> Array[Vector2i]:
	var picked: Array[Vector2i] = []
	if count <= 0 or pool.is_empty() or room == null:
		return picked
	var sorted: Array[Vector2i] = pool.duplicate()
	sorted.shuffle()  # randomize within ties before sorting
	sorted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return room.cell_height(a) > room.cell_height(b))
	while picked.size() < count and not sorted.is_empty():
		var chosen_idx: int = -1
		for i in sorted.size():
			var c: Vector2i = sorted[i]
			var clusters: bool = false
			for p in picked:
				if absi(c.x - p.x) <= 1 and absi(c.y - p.y) <= 1:
					clusters = true
					break
			if not clusters:
				chosen_idx = i
				break
		# Every remaining cell is adjacent to an existing pick — allow cluster
		# by taking the highest remaining (front of list).
		if chosen_idx < 0:
			chosen_idx = 0
		picked.append(sorted[chosen_idx])
		sorted.remove_at(chosen_idx)
	return picked


func start_card_phase() -> void:
	current_phase = Phase.CARD
	# Energy is vestigial — kept so legacy passive code that bumps max_energy
	# doesn't blow up — but card-play cost is paid in gold now.
	energy = max_energy
	queued_modifiers.clear()
	play_history.clear()
	selected_wave_index = 0
	current_room = _pick_random_room()
	_roll_spawns(current_room)
	# Discard last fight's hand and draw a fresh hand from the deck. HAND_SIZE
	# is the base draw count; sleight_of_hand passive boosts it via
	# hand_size_bonus. draw_cards reshuffles discard into draw when empty.
	_discard_hand()
	draw_cards(HAND_SIZE + hand_size_bonus)
	room_changed.emit(current_room)
	energy_changed.emit()
	# Refresh the money HUD via gold_changed (card UI listens for this).
	gold_changed.emit()
	hand_changed.emit()
	queue_changed.emit()
	phase_changed.emit(current_phase)


func start_fight_phase() -> void:
	current_phase = Phase.FIGHT
	# Restore wave-0 spawn previews so any code reading current_*_spawns during
	# the fight (player facing, etc.) sees the actual first-wave layout, not
	# whichever wave the player happened to have selected in card phase.
	selected_wave_index = 0
	if not current_waves.is_empty():
		var wave: Dictionary = current_waves[0]
		# .assign() copies elements while preserving the destination's typed
		# array — handles the case where the dict stored an untyped [] (boss
		# fights push empty arrays without type info).
		current_enemy_spawns.assign(wave.get("turret_cells", []))
		current_bat_spawns.assign(wave.get("bat_cells", []))
		current_crawler_spawns.assign(wave.get("crawler_cells", []))
	# Hand persists across phases now — cards live there for the whole run.
	phase_changed.emit(current_phase)


func end_fight_phase() -> void:
	start_reward_phase()


func start_reward_phase() -> void:
	current_phase = Phase.REWARD
	current_reward_options = roll_reward_options(REWARD_OPTION_COUNT)
	# Roll a fresh discount per card. Equal-weighted across the 4 rates so a
	# reward roll can show e.g. 25% / 50% / 75% on three different cards.
	current_reward_discounts.clear()
	current_reward_sold.clear()
	for _c in current_reward_options:
		current_reward_discounts.append(REWARD_DISCOUNT_RATES[randi() % REWARD_DISCOUNT_RATES.size()])
		current_reward_sold.append(false)
	phase_changed.emit(current_phase)


func reward_card_base_price(idx: int) -> int:
	if idx < 0 or idx >= current_reward_options.size():
		return 0
	var card: CardData = current_reward_options[idx]
	return CARD_PRICES[clampi(card.rarity, 0, CARD_PRICES.size() - 1)]


func reward_card_discount(idx: int) -> float:
	if idx < 0 or idx >= current_reward_discounts.size():
		return 0.0
	return current_reward_discounts[idx]


func reward_card_price(idx: int) -> int:
	# Discounted price the player actually pays. Rounded to int; we floor via
	# round() so a 25% discount on $50 lands on $38 instead of $37.5 → int($37).
	var base: int = reward_card_base_price(idx)
	var discount: float = reward_card_discount(idx)
	return int(round(float(base) * (1.0 - discount)))


func reward_card_sold(idx: int) -> bool:
	if idx < 0 or idx >= current_reward_sold.size():
		return false
	return current_reward_sold[idx]


func buy_reward_card(idx: int) -> bool:
	if idx < 0 or idx >= current_reward_options.size():
		return false
	if current_reward_sold[idx]:
		return false
	var price: int = reward_card_price(idx)
	if not spend_gold(price):
		return false
	add_card(current_reward_options[idx])
	current_reward_sold[idx] = true
	return true


# Reward-screen "Go to Shop" button hands off to the regular shop scene but
# arms a flag so complete_side_phase (the shop's exit path) routes back through
# complete_reward_phase. That preserves the boss → advance_act behavior and
# clears reward state once, in one place.
func enter_shop_from_reward() -> void:
	pending_reward_completion = true
	start_shop_phase()


func complete_reward_phase() -> void:
	current_reward_options.clear()
	current_reward_discounts.clear()
	current_reward_sold.clear()
	# Boss reward → advance to the next act (or end run if final act).
	if is_boss_fight:
		advance_act()
		return
	is_elite_fight = false
	pending_node_type = -1
	start_map_phase()


func roll_reward_options(count: int) -> Array[CardData]:
	var pool: Array[CardData] = []
	# Boss reward: filter to rare-or-better so every option is at least Rare.
	var min_rarity: int = CardData.Rarity.RARE if is_boss_fight else 0
	for p in REWARD_CARD_PATHS:
		var res := load(p)
		if res is CardData and res.rarity >= min_rarity:
			pool.append(res)
	var result: Array[CardData] = []
	var available: Array[CardData] = pool.duplicate()
	for i in count:
		if available.is_empty():
			break
		var picked: CardData = _weighted_pick_card(available)
		if picked == null:
			break
		result.append(picked)
		available.erase(picked)
	return result


func _weighted_pick_card(cards: Array[CardData]) -> CardData:
	var total: float = 0.0
	for c in cards:
		total += _rarity_weight(c.rarity)
	if total <= 0.0:
		return null
	var roll: float = randf() * total
	var cum: float = 0.0
	for c in cards:
		cum += _rarity_weight(c.rarity)
		if roll <= cum:
			return c
	return cards[cards.size() - 1]


func _rarity_weight(rarity: int) -> float:
	if rarity < 0 or rarity >= RARITY_WEIGHTS.size():
		return RARITY_WEIGHTS[0]
	return RARITY_WEIGHTS[rarity]


func add_card(card: CardData) -> void:
	if card == null:
		return
	# Reward + shop cards join the deck (draw_pile) so they're eligible for the
	# next card phase's draw. Goes to draw rather than discard so the player
	# sees the new card sooner.
	draw_pile.append(card)
	hand_changed.emit()


# Dev-panel helper: drops a card straight into the current hand without
# touching the deck. Used by the in-game card-test UI; not for normal gameplay.
func add_card_to_hand(card: CardData) -> void:
	if card == null:
		return
	hand.append(card)
	hand_changed.emit()


func remove_card(card: CardData) -> bool:
	if card == null:
		return false
	var idx: int = draw_pile.find(card)
	if idx >= 0:
		draw_pile.remove_at(idx)
		return true
	idx = discard_pile.find(card)
	if idx >= 0:
		discard_pile.remove_at(idx)
		return true
	idx = hand.find(card)
	if idx >= 0:
		hand.remove_at(idx)
		return true
	return false


func draw_cards(n: int) -> void:
	for i in n:
		if draw_pile.is_empty():
			_reshuffle_discard()
		if draw_pile.is_empty():
			break
		hand.append(draw_pile.pop_back())
	hand_changed.emit()


func _reshuffle_discard() -> void:
	draw_pile.append_array(discard_pile)
	discard_pile.clear()
	draw_pile.shuffle()


func _discard_hand() -> void:
	discard_pile.append_array(hand)
	hand.clear()
	hand_changed.emit()


func play_card(idx: int) -> bool:
	var anchor := _pick_random_valid_cell()
	if anchor.x < 0:
		return false
	return play_card_at(idx, anchor)


func play_card_at(idx: int, anchor: Vector2i, direction: int = 0) -> bool:
	if idx < 0 or idx >= hand.size():
		return false
	var card: CardData = hand[idx]
	# Cards cost dollars (paid from gold). The card stays in hand after play so
	# the player can replay the same card multiple times in one card phase as
	# long as they can afford the cost each time. The whole hand is discarded
	# and a fresh draw happens at the start of the NEXT card phase.
	if card.cost > gold:
		return false

	# Weapon cards take a separate slot-picker path (`play_weapon_card_at`) so
	# we don't double-spend gold. Direct play_card_at calls on weapon cards are
	# refused — the card UI is expected to detect is_weapon_card() and route to
	# the picker instead.
	if card.is_weapon_card():
		return false

	# Plant cards HARD-require a queued Soil source on the same cell, in this
	# wave or earlier. Without it the play is refused — no gold deducted.
	# Plants without soil have no effect, so we block instead of letting the
	# player burn dollars.
	#
	# We branch on effect_type rather than the "Plants" keyword because the
	# keyword is overloaded: Sprinkler / Watering Can also list "Plants" in
	# their text ("Waters nearby Plants") even though they aren't plants
	# themselves. effect_type is the authoritative "this card IS a plant"
	# signal — _is_plant_effect maps it.
	if _is_plant_effect(card.effect_type):
		if not _has_keyword_at_cell(anchor, "Soil", selected_wave_index):
			return false

	# Energy-boost cards (kept under the same enum) now grant gold instead.
	# effect_amount is the dollar amount gained. Net change = effect_amount - cost.
	if card.effect_type == CardData.EffectType.ENERGY_BOOST:
		gold = gold - card.cost + int(card.effect_amount)
		play_history.append({
			"card": card,
			"gold_refund": card.cost - int(card.effect_amount),
			"queue_pop": false,
			"wave_index": selected_wave_index,
		})
		gold_changed.emit()
		# hand_changed for the playable-state recompute on every card view.
		hand_changed.emit()
		return true

	var cells: Array[Vector2i] = []
	if card.shape_mode == CardData.ShapeMode.LINE and card.cell_count > 1:
		var dir_vec: Vector2i = direction_vector(direction)
		for i in card.cell_count:
			cells.append(anchor + dir_vec * i)
		for c in cells:
			if not _is_cell_playable(c):
				return false
		gold -= card.cost
	else:
		if not _is_cell_playable(anchor):
			return false
		gold -= card.cost
		cells.append(anchor)
		# Avoid intra-card duplicates only; cross-card stacking is allowed.
		var local_used: Dictionary = {anchor: true}
		for i in range(1, card.effect_amount):
			var cell := _pick_random_valid_cell(local_used)
			if cell.x < 0:
				break
			local_used[cell] = true
			cells.append(cell)

	queued_modifiers.append({
		"type": card.effect_type,
		"label": card.effect_label(),
		"cells": cells,
		"direction": direction,
		"shape_mode": int(card.shape_mode),
		"is_upgraded": card.is_upgraded,
		"wave_index": selected_wave_index,
		# Paint cards carry their chosen color through to the spawn handler so
		# the surface tint + applied status match what the player picked.
		# Non-paint cards just default to UNSET.
		"paint_color": card.paint_color,
	})
	# Card stays in hand — undo just refunds gold + pops the queued modifier.
	play_history.append({
		"card": card,
		"gold_refund": card.cost,
		"queue_pop": true,
		"wave_index": selected_wave_index,
	})
	gold_changed.emit()
	queue_changed.emit()
	hand_changed.emit()
	return true


func select_wave(idx: int) -> void:
	if idx < 0 or idx >= current_waves.size():
		return
	if idx == selected_wave_index:
		return
	selected_wave_index = idx
	# Update spawn-cell previews to mirror the now-active wave so the grid
	# shows the right enemy markers when the player tabs around. .assign()
	# preserves the destination's typed-array signature.
	var wave: Dictionary = current_waves[idx]
	current_enemy_spawns.assign(wave.get("turret_cells", []))
	current_bat_spawns.assign(wave.get("bat_cells", []))
	current_crawler_spawns.assign(wave.get("crawler_cells", []))
	selected_wave_changed.emit(idx)


# Returns the modifiers visible in `wave_idx`'s preview: wave_idx + everything
# placed in earlier waves (which persist in the world).
func modifiers_through_wave(wave_idx: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mod in queued_modifiers:
		if int(mod.get("wave_index", 0)) <= wave_idx:
			result.append(mod)
	return result


# Returns only modifiers placed for `wave_idx` (used by fight_phase to spawn
# wave-by-wave).
func modifiers_for_wave(wave_idx: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for mod in queued_modifiers:
		if int(mod.get("wave_index", 0)) == wave_idx:
			result.append(mod)
	return result


func undo_last_card() -> bool:
	if play_history.is_empty():
		return false
	var entry: Dictionary = play_history.pop_back()
	var gold_refund: int = int(entry.get("gold_refund", 0))
	var queue_pop: bool = bool(entry["queue_pop"])
	if queue_pop and not queued_modifiers.is_empty():
		queued_modifiers.pop_back()
	# Weapon-card plays don't queue a modifier; they set a slot override. Undo
	# tears down that override so the slot reverts to the previous weapon (or
	# the default rifle/shotgun if nothing else was queued in the same slot).
	if entry.get("weapon", false):
		var wave_idx: int = int(entry.get("wave_index", 0))
		var slot: int = int(entry.get("weapon_slot", -1))
		if slot == WEAPON_SLOT_RIFLE:
			rifle_slot_override = _last_weapon_for_slot(WEAPON_SLOT_RIFLE, wave_idx)
		elif slot == WEAPON_SLOT_SHOTGUN:
			shotgun_slot_override = _last_weapon_for_slot(WEAPON_SLOT_SHOTGUN, wave_idx)
	# Card was never removed from hand — only gold + queue need to roll back.
	gold += gold_refund
	gold_changed.emit()
	queue_changed.emit()
	hand_changed.emit()
	return true


# Walk play_history backwards to find the most recent weapon card still
# targeting `slot`. Used by Undo to roll back to whatever weapon was in that
# slot before the most recent play (default 0 = no override).
func _last_weapon_for_slot(slot: int, before_wave: int) -> int:
	for i in range(play_history.size() - 1, -1, -1):
		var entry: Dictionary = play_history[i]
		if not entry.get("weapon", false):
			continue
		if int(entry.get("weapon_slot", -1)) != slot:
			continue
		if int(entry.get("wave_index", 0)) > before_wave:
			continue
		return int(entry.get("weapon_kind", 0))
	return 0


# Played by the card-phase weapon picker. `slot` is WEAPON_SLOT_RIFLE or
# WEAPON_SLOT_SHOTGUN. Sets the slot override + refills the per-weapon ammo
# pool to max + applies the card's paint color (Spray Paint only). Adds an
# undo entry so the player can roll the swap back.
func play_weapon_card(idx: int, slot: int) -> bool:
	if idx < 0 or idx >= hand.size():
		return false
	var card: CardData = hand[idx]
	if not card.is_weapon_card():
		return false
	if card.cost > gold:
		return false
	gold -= card.cost
	# Set slot + refill the weapon's ammo pool. Slot tracks the EffectType so
	# the player_controller fire dispatch can match it cleanly.
	if slot == WEAPON_SLOT_RIFLE:
		rifle_slot_override = card.effect_type
	else:
		shotgun_slot_override = card.effect_type
	match card.effect_type:
		CardData.EffectType.NAIL_GUN: nail_gun_ammo = NAIL_GUN_MAX_AMMO
		CardData.EffectType.SPRAY_PAINT:
			spray_paint_ammo = SPRAY_PAINT_MAX_AMMO
			# Spray Paint inherits the player's chosen paint color (set on the
			# card after the picker UI — defaults to PURPLE if never picked).
			var pc: int = card.paint_color
			if pc == CardData.PaintColor.UNSET:
				pc = CardData.PaintColor.PURPLE
			spray_paint_color = pc
		CardData.EffectType.WATERING_CAN: watering_can_ammo = WATERING_CAN_MAX_AMMO
		CardData.EffectType.BLOW_TORCH: blow_torch_ammo = BLOW_TORCH_MAX_AMMO
	play_history.append({
		"card": card,
		"gold_refund": card.cost,
		"queue_pop": false,
		"wave_index": selected_wave_index,
		"weapon": true,
		"weapon_slot": slot,
		"weapon_kind": int(card.effect_type),
	})
	gold_changed.emit()
	hand_changed.emit()
	queue_changed.emit()
	return true


# Reset all weapon-card slot overrides + ammo pools. Called at fight start
# (clean slate after card phase) and at fight end (so the next card phase
# shows the default rifle/shotgun in the picker again). Does NOT touch the
# legacy single-slot weapon flags (grenade_launcher_active, tesla_rifle_active,
# flamethrower_active) — those still hang off start_card_phase resets.
func clear_weapon_slot_overrides() -> void:
	rifle_slot_override = 0
	shotgun_slot_override = 0
	nail_gun_ammo = 0
	spray_paint_ammo = 0
	watering_can_ammo = 0
	blow_torch_ammo = 0


# Fight-end handler called by fight_phase win/loss paths. Wipes BOTH the new
# slot-override system and the legacy single-flag weapons in one shot so any
# end-of-fight code path only has to call this one function.
func clear_fight_weapons() -> void:
	grenade_launcher_active = false
	tesla_rifle_active = false
	flamethrower_active = false
	clear_weapon_slot_overrides()


# Returns true if any queued modifier on `cell` (in `wave_threshold` or earlier)
# carries `keyword` in its source card's keyword list. Used by the Plants soil
# hard-check in play_card_at.
func _has_keyword_at_cell(cell: Vector2i, keyword: String, wave_threshold: int) -> bool:
	# We didn't snapshot the source card per modifier (queued_modifiers stores
	# only effect_type/cells), so reverse-lookup by effect_type. The mapping
	# from effect_type → source card class is small and stable.
	for mod in queued_modifiers:
		if int(mod.get("wave_index", 0)) > wave_threshold:
			continue
		var cells: Array = mod.get("cells", [])
		if not cells.has(cell):
			continue
		if _effect_provides_keyword(int(mod.get("type", -1)), keyword):
			return true
	return false


# Effect-type → keyword test. Hardcoded since CardData isn't carried on
# queued_modifiers. Add a row when a new keyword-providing effect lands.
func _effect_provides_keyword(effect_type: int, keyword: String) -> bool:
	match keyword:
		"Soil":
			return effect_type == CardData.EffectType.PLANTER_BOX
	return false


# True if this effect represents a Plant card (must be placed on Soil).
# Keep this list in sync as new plant-type cards are designed.
func _is_plant_effect(effect_type: int) -> bool:
	match effect_type:
		CardData.EffectType.FLOWER:
			return true
	return false


func direction_vector(d: int) -> Vector2i:
	match d:
		0: return Vector2i(1, 0)
		1: return Vector2i(1, 1)
		2: return Vector2i(0, 1)
		3: return Vector2i(-1, 1)
		4: return Vector2i(-1, 0)
		5: return Vector2i(-1, -1)
		6: return Vector2i(0, -1)
		7: return Vector2i(1, -1)
	return Vector2i(1, 0)


func _is_cell_playable(cell: Vector2i) -> bool:
	# Stacking is allowed; only bounds + non-void matters.
	if current_room == null or not current_room.is_valid(cell):
		return false
	return true


func save_player_stats(player: Node) -> void:
	if player == null:
		return
	# Death is handled separately (start_game_over_phase). Don't auto-heal here
	# anymore — preserve actual hp so the GAME_OVER screen can read it.
	player_hp = max(player.hp, 0)
	player_max_hp = player.max_hp
	player_rifle_ammo = player.rifle_ammo
	player_max_rifle_ammo = player.max_rifle_ammo
	player_shotgun_ammo = player.shotgun_ammo
	player_max_shotgun_ammo = player.max_shotgun_ammo
	player_stats_changed.emit()


func apply_to_player(player: Node) -> void:
	if player == null:
		return
	# Full-heal passive: restore HP/ammo to max at the start of every fight.
	if start_full_heal:
		player_hp = player_max_hp
		player_rifle_ammo = player_max_rifle_ammo
		player_shotgun_ammo = player_max_shotgun_ammo
	player.max_hp = player_max_hp
	player.hp = player_hp
	player.max_rifle_ammo = player_max_rifle_ammo
	player.rifle_ammo = player_rifle_ammo
	player.max_shotgun_ammo = player_max_shotgun_ammo
	player.shotgun_ammo = player_shotgun_ammo
	# Combat passives applied as overlays on top of player base stats.
	if "speed" in player:
		player.speed = player.speed + move_speed_bonus
	if "melee_damage" in player:
		player.melee_damage = player.melee_damage + melee_damage_bonus
	if "rifle_damage" in player:
		player.rifle_damage = player.rifle_damage + rifle_damage_bonus
	if "dash_cooldown" in player:
		player.dash_cooldown = player.dash_cooldown * dash_cooldown_mult
	if player.has_signal("hp_changed"):
		player.hp_changed.emit(player.hp, player.max_hp)
	if player.has_signal("ammo_changed"):
		player.ammo_changed.emit()


func full_deck() -> Array[CardData]:
	var arr: Array[CardData] = []
	arr.append_array(draw_pile)
	arr.append_array(hand)
	arr.append_array(discard_pile)
	return arr


func add_gold(amount: int) -> void:
	if amount == 0:
		return
	gold = max(gold + amount, 0)
	gold_changed.emit()


func spend_gold(amount: int) -> bool:
	if amount < 0 or gold < amount:
		return false
	gold -= amount
	gold_changed.emit()
	return true


func gold_for_enemy(enemy_kind: String, elite: bool) -> int:
	var base: int = 0
	match enemy_kind:
		"turret": base = GOLD_PER_TURRET
		"bat": base = GOLD_PER_BAT
		"crawler": base = GOLD_PER_CRAWLER
		"boss": base = GOLD_PER_BOSS
	if elite and enemy_kind != "boss":
		base += GOLD_PER_ELITE
	return base + gold_per_kill_bonus


func acquire_passive(p: PassiveData) -> void:
	if p == null:
		return
	passives_owned.append(p)
	# Apply effect immediately to GameState fields. start_full_heal is the only
	# per-fight effect; everything else is a one-shot bump that compounds.
	match p.effect_type:
		PassiveData.PassiveType.MAX_HP_BONUS:
			player_max_hp += int(p.effect_amount)
			player_hp += int(p.effect_amount)
		PassiveData.PassiveType.MAX_RIFLE_AMMO_BONUS:
			player_max_rifle_ammo += int(p.effect_amount)
			player_rifle_ammo += int(p.effect_amount)
		PassiveData.PassiveType.MAX_SHOTGUN_AMMO_BONUS:
			player_max_shotgun_ammo += int(p.effect_amount)
			player_shotgun_ammo += int(p.effect_amount)
		PassiveData.PassiveType.MAX_ENERGY_BONUS:
			max_energy += int(p.effect_amount)
		PassiveData.PassiveType.HAND_SIZE_BONUS:
			hand_size_bonus += int(p.effect_amount)
		PassiveData.PassiveType.MELEE_DAMAGE_BONUS:
			melee_damage_bonus += int(p.effect_amount)
		PassiveData.PassiveType.RIFLE_DAMAGE_BONUS:
			rifle_damage_bonus += int(p.effect_amount)
		PassiveData.PassiveType.MOVE_SPEED_BONUS:
			move_speed_bonus += p.effect_amount
		PassiveData.PassiveType.DASH_COOLDOWN_MULT:
			dash_cooldown_mult *= p.effect_amount
		PassiveData.PassiveType.GOLD_PER_KILL_BONUS:
			gold_per_kill_bonus += int(p.effect_amount)
		PassiveData.PassiveType.START_FULL_HEAL:
			start_full_heal = true
		PassiveData.PassiveType.ELECTRIC_DAMAGE_MULT:
			electric_damage_mult *= p.effect_amount
		PassiveData.PassiveType.FIRE_DAMAGE_MULT:
			fire_damage_mult *= p.effect_amount
			# Battle-trance also bumps max_hp by the amount.
			player_max_hp += int(p.effect_amount)
			player_hp = player_max_hp
	player_stats_changed.emit()


func roll_passive_options(count: int) -> Array[PassiveData]:
	var pool: Array[PassiveData] = []
	for path in PASSIVE_PATHS:
		var res := load(path)
		if res is PassiveData:
			# Don't re-offer passives the player already owns.
			var dup := false
			for owned in passives_owned:
				if owned == res or owned.id == (res as PassiveData).id:
					dup = true
					break
			if not dup:
				pool.append(res)
	var result: Array[PassiveData] = []
	var available: Array[PassiveData] = pool.duplicate()
	for i in count:
		if available.is_empty():
			break
		var picked: PassiveData = _weighted_pick_passive(available)
		if picked == null:
			break
		result.append(picked)
		available.erase(picked)
	return result


func _weighted_pick_passive(items: Array[PassiveData]) -> PassiveData:
	var total: float = 0.0
	for p in items:
		total += _rarity_weight(p.rarity)
	if total <= 0.0:
		return null
	var roll: float = randf() * total
	var cum: float = 0.0
	for p in items:
		cum += _rarity_weight(p.rarity)
		if roll <= cum:
			return p
	return items[items.size() - 1]


func upgrade_card(base: CardData, target_school: int) -> bool:
	if base == null:
		return false
	var path: String = base.upgrade_path_for(target_school)
	if path.is_empty():
		return false
	var upgraded_res := load(path)
	if not (upgraded_res is CardData):
		return false
	# Replace the first matching base card across hand/draw/discard.
	if not _replace_card(base, upgraded_res):
		return false
	return true


# Variant used by callers that need to mutate the upgrade resource before it
# enters the deck — e.g. the paint-color picker stamps the chosen color on a
# DUPLICATE of the .tres so the shared resource doesn't carry it. Call this
# instead of upgrade_card() once you have the customized replacement built.
func upgrade_card_with(base: CardData, replacement: CardData) -> bool:
	if base == null or replacement == null:
		return false
	return _replace_card(base, replacement)


func _replace_card(target: CardData, replacement: CardData) -> bool:
	for arr in [draw_pile, hand, discard_pile]:
		var idx: int = (arr as Array).find(target)
		if idx >= 0:
			arr[idx] = replacement
			return true
	return false


func _pick_random_valid_cell(exclude: Dictionary = {}) -> Vector2i:
	var pool: Array[Vector2i] = []
	if current_room != null:
		for c in current_room.valid_cells():
			if not exclude.has(c):
				pool.append(c)
	if pool.is_empty():
		return Vector2i(-1, -1)
	return pool[randi() % pool.size()]
