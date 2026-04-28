extends Node

signal hand_changed
signal energy_changed
signal queue_changed
signal phase_changed(phase: int)
signal room_changed(room: RoomShape)
signal player_stats_changed
signal map_changed
signal gold_changed

enum Phase { INTRO, MAP, CARD, FIGHT, REWARD, UPGRADE, PASSIVE, REST, SHOP, GAME_OVER }

const HAND_SIZE: int = 5
const STARTING_DECK_PATHS: Array[String] = [
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/health_pack.tres",
	"res://resources/cards/health_pack.tres",
]
const REWARD_CARD_PATHS: Array[String] = [
	"res://resources/cards/jump_pad.tres",
	"res://resources/cards/platform.tres",
	"res://resources/cards/health_pack.tres",
	"res://resources/cards/cover.tres",
	"res://resources/cards/ammo_crate.tres",
	"res://resources/cards/explosive_barrel.tres",
	"res://resources/cards/time_slow_bubble.tres",
	"res://resources/cards/grappling_hook.tres",
	"res://resources/cards/decoy_player.tres",
	"res://resources/cards/enemy_converter.tres",
	"res://resources/cards/tesla_coil.tres",
	"res://resources/cards/heal_turret.tres",
	"res://resources/cards/black_hole.tres",
	"res://resources/cards/grenade_launcher.tres",
	"res://resources/cards/banner.tres",
	"res://resources/cards/scarab.tres",
	"res://resources/cards/tesla_rifle.tres",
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
	"res://resources/passives/surge.tres",
	"res://resources/passives/fast_draw.tres",
	"res://resources/passives/battle_trance.tres",
]

# Per-enemy gold rewards (kill bonuses on top of the per-fight base).
const GOLD_PER_FIGHT_BASE: int = 10
const GOLD_PER_TURRET: int = 10
const GOLD_PER_BAT: int = 5
const GOLD_PER_CRAWLER: int = 12
const GOLD_PER_ELITE: int = 30
const GOLD_PER_BOSS: int = 100
const GOLD_ELITE_FIGHT_MULT: float = 2.0  # extra on top of per-kill bonuses
const GOLD_BOSS_FIGHT_BASE: int = 100

# Shop pricing (rarity-indexed for cards/passives, flat for removal/heal).
const CARD_PRICES: Array[int] = [50, 90, 140, 200]
const PASSIVE_PRICES: Array[int] = [80, 130, 200, 280]
const REMOVE_CARD_PRICE: int = 75
const SHOP_HEAL_PRICE: int = 50
const SHOP_HEAL_AMOUNT: int = 30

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
var queued_modifiers: Array[Dictionary] = []
var current_room: RoomShape
var current_enemy_spawns: Array[Vector2i] = []
var current_bat_spawns: Array[Vector2i] = []
var current_crawler_spawns: Array[Vector2i] = []
var current_waves: Array = []
var current_reward_options: Array[CardData] = []

var player_hp: int = 100
var player_max_hp: int = 100
var player_rifle_ammo: int = 30
var player_max_rifle_ammo: int = 60
var player_shotgun_ammo: int = 8
var player_max_shotgun_ammo: int = 16

const MIN_TURRETS: int = 1
const MAX_TURRETS: int = 3
const MIN_BAT_CLUSTERS: int = 1
const MAX_BAT_CLUSTERS: int = 2
const MIN_BATS_PER_CLUSTER: int = 1
const MAX_BATS_PER_CLUSTER: int = 3
const MIN_CRAWLER_CLUSTERS: int = 1
const MAX_CRAWLER_CLUSTERS: int = 2
const MIN_CRAWLERS_PER_CLUSTER: int = 1
const MAX_CRAWLERS_PER_CLUSTER: int = 2
const MIN_WAVES: int = 1
const MAX_WAVES: int = 3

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
	gold = 0
	passives_owned.clear()
	queued_modifiers.clear()
	hand.clear()
	draw_pile.clear()
	discard_pile.clear()
	is_elite_fight = false
	is_boss_fight = false
	grenade_launcher_active = false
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
	# reachable; otherwise must be in neighbors of current_node.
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


# Side-screens (passive/rest/shop/upgrade) all return to the map afterward.
func complete_side_phase() -> void:
	# Clear the pending node type so map view can re-enable selection.
	pending_node_type = -1
	start_map_phase()


func start_game_over_phase(victory: bool) -> void:
	current_phase = Phase.GAME_OVER
	run_complete = victory
	run_active = false
	phase_changed.emit(current_phase)


func _load_starting_deck() -> void:
	draw_pile.clear()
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
	if _room_pool.is_empty():
		return null
	return _room_pool[randi() % _room_pool.size()]


func _roll_spawns(room: RoomShape) -> void:
	current_enemy_spawns.clear()
	current_bat_spawns.clear()
	current_crawler_spawns.clear()
	current_waves.clear()
	if room == null:
		return
	var wave_count: int = randi_range(MIN_WAVES, MAX_WAVES)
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
		current_enemy_spawns = (first.get("turret_cells", []) as Array[Vector2i]).duplicate()
		current_bat_spawns = (first.get("bat_cells", []) as Array[Vector2i]).duplicate()
		current_crawler_spawns = (first.get("crawler_cells", []) as Array[Vector2i]).duplicate()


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
		var tp := pool.duplicate()
		tp.shuffle()
		var count: int = mini(randi_range(MIN_TURRETS, MAX_TURRETS), tp.size())
		for i in count:
			turret_cells.append(tp[i])
	if has_bats:
		var bp: Array[Vector2i] = []
		for c in pool:
			if not turret_cells.has(c):
				bp.append(c)
		if bp.is_empty():
			bp = pool.duplicate()
		bp.shuffle()
		var cluster_count: int = mini(randi_range(MIN_BAT_CLUSTERS, MAX_BAT_CLUSTERS), bp.size())
		for i in cluster_count:
			var cluster_cell: Vector2i = bp[i]
			var bats_in_cluster: int = randi_range(MIN_BATS_PER_CLUSTER, MAX_BATS_PER_CLUSTER)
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
		var cl_count: int = mini(randi_range(MIN_CRAWLER_CLUSTERS, MAX_CRAWLER_CLUSTERS), cp.size())
		for i in cl_count:
			var cluster_cell: Vector2i = cp[i]
			var crawlers_in_cluster: int = randi_range(MIN_CRAWLERS_PER_CLUSTER, MAX_CRAWLERS_PER_CLUSTER)
			for j in crawlers_in_cluster:
				crawler_cells.append(cluster_cell)
	return {"turret_cells": turret_cells, "bat_cells": bat_cells, "crawler_cells": crawler_cells}


func start_card_phase() -> void:
	current_phase = Phase.CARD
	energy = max_energy
	queued_modifiers.clear()
	current_room = _pick_random_room()
	_roll_spawns(current_room)
	_discard_hand()
	draw_cards(HAND_SIZE + hand_size_bonus)
	room_changed.emit(current_room)
	energy_changed.emit()
	queue_changed.emit()
	phase_changed.emit(current_phase)


func start_fight_phase() -> void:
	current_phase = Phase.FIGHT
	_discard_hand()
	phase_changed.emit(current_phase)


func end_fight_phase() -> void:
	start_reward_phase()


func start_reward_phase() -> void:
	current_phase = Phase.REWARD
	current_reward_options = roll_reward_options(REWARD_OPTION_COUNT)
	phase_changed.emit(current_phase)


func complete_reward_phase() -> void:
	current_reward_options.clear()
	# Boss reward → advance to the next act (or end run if final act).
	if is_boss_fight:
		advance_act()
		return
	is_elite_fight = false
	pending_node_type = -1
	start_map_phase()


func roll_reward_options(count: int) -> Array[CardData]:
	var pool: Array[CardData] = []
	for p in REWARD_CARD_PATHS:
		var res := load(p)
		if res is CardData:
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
	draw_pile.append(card)
	draw_pile.shuffle()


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
	if card.cost > energy:
		return false

	var cells: Array[Vector2i] = []
	if card.shape_mode == CardData.ShapeMode.LINE and card.cell_count > 1:
		var dir_vec: Vector2i = direction_vector(direction)
		for i in card.cell_count:
			cells.append(anchor + dir_vec * i)
		for c in cells:
			if not _is_cell_playable(c):
				return false
		energy -= card.cost
	else:
		if not _is_cell_playable(anchor):
			return false
		energy -= card.cost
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
	})
	hand.remove_at(idx)
	discard_pile.append(card)
	energy_changed.emit()
	queue_changed.emit()
	hand_changed.emit()
	return true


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


func upgrade_card(base: CardData) -> bool:
	if base == null or base.upgraded_path.is_empty():
		return false
	var upgraded_res := load(base.upgraded_path)
	if not (upgraded_res is CardData):
		return false
	# Replace the first matching base card across hand/draw/discard.
	if not _replace_card(base, upgraded_res):
		return false
	return true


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
