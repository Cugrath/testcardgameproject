# Archideck — Session Notes for Claude

Auto-loaded each session. Keep current as work progresses.

## Pitch

Single-player deckbuilding roguelike prototype in **Godot 4.6** (GL Compatibility renderer). The game is a **run** — Slay-the-Spire-style branching node map across **3 acts**. Per-node beats:

1. **Card phase** (FIGHT/ELITE/BOSS only) — drag cards onto a room preview grid. Each queues a 3D arena modifier into one or more cells. LINE cards (`shape_mode = LINE`) anchor at the dragged cell and rotate via mouse-wheel during drag (8 compass dirs). Energy gates plays.
2. **Fight phase** — FPS in a procedural arena. Player vs. 1–N turrets/bats/crawlers across 1–3 waves. Combat: rifle, shotgun, melee, dash, double-jump, wall-run, grapple. HP/ammo carry over; gold rewarded per kill + per fight.
3. **Reward phase** — pick 1 of 3 cards (rarity-weighted), remove a card, or skip. Returns to map.

Other map nodes: **REST** (heal HP or refill ammo), **SHOP** (cards/passives/heal/remove for gold), **UPGRADE** (preview+confirm card upgrade), **PASSIVE** (pick 1 of 4 permanent run buffs). Boss clear → next act; clearing act 3 boss = run complete. Death = run failed.

Inspirations: Slay the Spire fused with arena FPS combat where cards build the level.

## How we work together

- User states a mechanic → I ask clarifying questions → I implement → I run via MCP to surface compile errors. **User does the manual gameplay testing.**
- Most editor work goes through the **`godot-mcp-pro` MCP server**. Permission allowlist in `.claude/settings.local.json`.
- **Git rules**: never modify global git config. Don't commit unless asked.

### MCP gotchas
- `execute_editor_script` doesn't allow nested function defs — wrap in a single `run()`, inline helpers.
- `validate_script` reports false positives on autoloads + `class_name` files. Use `reload_project` + `get_editor_errors` instead.
- `execute_game_script` doesn't support `await`. Drop awaits in cross-frame checks.
- Drag simulator can't trigger Godot's drag threshold. To verify card-play UX, call `GameState.play_card(idx)` directly.

## Architecture

- **Autoload `GameState`** (`scripts/game_state.gd`) owns *all* state — phase enum, deck/hand/discard, energy, queued modifiers, run state (gold, passives_owned, current_map, current_node, is_elite_fight, is_boss_fight, run_complete, current_act), per-fight spawns + waves, reward options, player stat carryover. Phase enum (10): `INTRO, MAP, CARD, FIGHT, REWARD, UPGRADE, PASSIVE, REST, SHOP, GAME_OVER`. Boots into INTRO. `begin_run()` starts at act 1; `advance_act()` regens map after boss clear or wins run if past `MAX_ACTS = 3`. Signals: `hand_changed`, `energy_changed`, `queue_changed`, `phase_changed`, `room_changed`, `player_stats_changed`, `map_changed`, `gold_changed`. Constants: `HAND_SIZE = 5`, `max_energy = 3`, `RARITY_WEIGHTS = [10,5,2,1]`, `PASSIVE_OPTION_COUNT = 4`, `MAX_ACTS = 3`, `ACT_HP_MULT_PER_STEP = 1.4`, `ACT_SPEED_MULT_PER_STEP = 1.15` (compound), gold per-kill `[turret 10 / bat 5 / crawler 12 / elite +30 / boss 100]` + base 10/fight + boss base 100 + elite-fight ×2.0 mult, shop prices `CARD_PRICES = [50,90,140,200]`, `PASSIVE_PRICES = [80,130,200,280]`, `REMOVE_CARD_PRICE = 75`, `SHOP_HEAL_PRICE = 50` for `SHOP_HEAL_AMOUNT = 30`. Per-act tints: `act_arena_tint()` / `act_enemy_tint()` (act 1 white / act 2 blue-teal / act 3 purple-red).
- **`Main`** (`scripts/main.gd`, `scenes/main.tscn`) listens to `phase_changed`, swaps the active phase node. Card + Fight = .tscn-instanced; **all other phases are script-only Controls** (no .tscn) — `Main` builds a fresh `Control`, sets the script via `set_script`, adds it.
- **CardData** (Resource, `class_name CardData`) at `resources/cards/*.tres`. Fields: `cost`, `effect_type` (17 values: `JUMP_PAD, PLATFORM, HEALTH_PACK, COVER, AMMO_CRATE, EXPLOSIVE_BARREL, TIME_SLOW_BUBBLE, GRAPPLING_HOOK, DECOY_PLAYER, ENEMY_CONVERTER, TESLA_COIL, HEAL_TURRET, BLACK_HOLE, GRENADE_LAUNCHER, BANNER, SCARAB, TESLA_RIFLE`), `effect_amount`, `rarity`, `shape_mode`, `cell_count`, `upgraded_path`, `is_upgraded`. The `is_upgraded` flag is propagated through `queued_modifiers` so spawn handlers branch on it.
- **RoomShape** (Resource) — ASCII `layout` encodes shape, dimensions, per-cell height (`.` void / `0` `#` h=0 / `1` h=1 / `2` h=2; cap `MAX_CELL_HEIGHT = 2`).
- **PassiveData** (Resource) at `resources/passives/*.tres`. `acquire_passive(p)` immediately mutates the relevant GameState field; `apply_to_player(player)` re-applies per-fight overlays (move_speed, melee/rifle dmg, dash cooldown, full-heal) when a fight starts.
- **RunMap** (Resource). `RunMap.generate(act)` returns a graph: `floors` (rolled), `nodes: Dict[Vector2i, NodeType]`, `edges: Dict[Vector2i, Array[Vector2i]]`, `columns` (instance var, was const). `NodeType { FIGHT, ELITE, REST, SHOP, UPGRADE, PASSIVE, BOSS }`.

### Run loop

```
INTRO → (begin_run) → MAP →
  ├─ FIGHT/ELITE → CARD → FIGHT → REWARD → MAP
  ├─ BOSS        → CARD → FIGHT → REWARD → advance_act → MAP (act+1) | GAME_OVER (run complete)
  ├─ UPGRADE / PASSIVE / REST / SHOP → MAP
Player death in fight → GAME_OVER (failed)
GAME_OVER → INTRO
```

`enter_map_node(pos)` is the dispatcher: validates reachability (floor 0 if no current_node, else neighbor of current), sets `pending_node_type` + elite/boss flags, calls `start_*_phase()`. Side phases call `complete_side_phase()` to return to MAP. `complete_reward_phase()` routes to `advance_act()` if `is_boss_fight`, else MAP.

## Map generation

- `ACT_BASE_COLUMNS = 5`, `ENTRY_NODES = 3`, `ACT_BASE_MIN/MAX_FLOORS = 7/9`. Act 2/3 widen: `ACT_FLOOR_BUMP_PER_ACT = 2` (act 2 = 9–11 floors, act 3 = 11–13), `ACT_COLUMN_BUMP_AT_ACT_2 = 1` (act 2+ has 6 cols).
- Generation: pick 3 distinct columns at floor 0, walk `ENTRY_NODES + 2` paths upward (column ±1 per step, clamped), shared nodes form branches.
- Boss centered at top floor, connected from every floor `floors-2` node.
- Type assignment per floor:
  - **0**: shuffled from `[REST, SHOP, UPGRADE, PASSIVE]` (entry choice flavor).
  - **1**: ALL FIGHT (invariant).
  - **floors-2**: ALL REST (StS pre-boss recovery).
  - **floors-1**: BOSS.
  - **2 .. floors-3**: weighted random `FIGHT 45 / ELITE 10 / REST 8 / SHOP 6 / UPGRADE 16 / PASSIVE 15`. No double REST/SHOP. No ELITE before floor 4.

## Passives (8)

| File | Rarity | Effect |
|---|---|---|
| `tougher_hide` | Normal | +20 max HP |
| `sharp_strikes` | Uncommon | +15 melee damage |
| `light_feet` | Uncommon | +1 m/s move speed |
| `deeper_pockets` | Uncommon | +5 gold per kill |
| `sleight_of_hand` | Rare | +1 hand size |
| `surge` | Rare | +1 max energy |
| `fast_draw` | Rare | dash cooldown × 0.75 |
| `battle_trance` | Ultra Rare | +25 max HP, full heal + ammo each fight |

`PassiveType` enum: `MAX_HP_BONUS, MAX_RIFLE_AMMO_BONUS, MAX_SHOTGUN_AMMO_BONUS, MELEE_DAMAGE_BONUS, RIFLE_DAMAGE_BONUS, MOVE_SPEED_BONUS, DASH_COOLDOWN_MULT, HAND_SIZE_BONUS, MAX_ENERGY_BONUS, GOLD_PER_KILL_BONUS, START_FULL_HEAL`. `MAX_RIFLE_AMMO_BONUS` and `MAX_SHOTGUN_AMMO_BONUS` are vestigial — no `.tres` references them, but removing them would renumber the enum and invalidate the other `.tres` files.

## Card upgrades

Every base card has a hand-authored `_plus.tres` linked via `upgraded_path`. Upgrade UI shows the full deck; clicking Upgrade opens a **side-by-side preview modal** (current | → | upgraded) with Confirm/Cancel. `GameState.upgrade_card(base)` swaps the first matching instance across hand/draw/discard.

| Base | +Variant change |
|---|---|
| jump_pad | cost 1→0, scatter 1→2 |
| platform | cost 1→0, cell_count 2→3 |
| health_pack | cost 2→1, scatter 1→2 |
| cover | cost 1→0, cell_count 2→4 |
| ammo_crate | cost 2→1, scatter 2→3 |
| explosive_barrel | cost 2→1, scatter 1→2 |
| time_slow_bubble | cost 2→1, scatter 1→2 |
| grappling_hook | cost 1→0, scatter 1→2 |
| decoy_player | cost 2→1, scatter 1→2 |
| enemy_converter | cost 3→1, scatter 1→2 |
| tesla_coil | cost 2→1, **chains to a 2nd target** |
| heal_turret | cost 3→2, **6s→4s, heal 25→35** |
| black_hole | **6m→9m, pull 18→26 m/s** |
| grenade_launcher | cost 2→1, **dmg 60→90, blast 5m→7.5m** |
| banner | **8m→12m, stronger buffs** |
| scarab | **2 friendly bats** |
| tesla_rifle | cost 2→1, **dmg 8→14, ammo 1/5→1/7 ticks** |

## Card placement model

- **Stacking allowed.** `_is_cell_playable(cell)` only rejects out-of-bounds/void; same cell can have multiple queued mods. Card grid stacks up to 3 glyphs per cell, then "+".
- 3D world spawn stacks vertically. `fight_phase._spawn_modifiers()` tracks per-cell offset; PLATFORM (+3.2m) and COVER (+2.0m) push the next mod onto their top. Volume mods (jump pad, time bubble, decoy, anchor, barrel, ammo crate, health pack) ride current stack height but don't push.
- LINE cards average floor height across cells so the box sits flat across slopes; subsequent stacks use the line top as floor.
- **AoE preview overlay** during drag: `card_phase._refresh_aoe_preview()` lights cells within `card.aoe_radius() / 2m` of hover with `card.aoe_color()` (time slow 5m blue, decoy 12m blue, barrel 6m orange, tesla coil 12m cyan, black hole 6m purple, banner 8m yellow). Per-cell `ColorRect` underlay in `grid_cell.gd`.

## Elite enemies (stub)

`is_elite_fight` flag set when entering an ELITE node. `_apply_elite(enemy)` runs after spawn: HP ×1.5 (×2 boss), speed ×1.25, calls `enemy.set_elite(true)` for orange tint. Unique abilities are TODO. Gold reward includes per-elite kill bonus + per-fight multiplier.

## Per-fight weapon overrides

Two cards swap the player's primary fire for the duration of one fight:

- **Grenade Launcher**: sets `GameState.grenade_launcher_active = true` + damage/blast vars. `_fire_rifle()` routes to `_fire_grenade()` — costs `GRENADE_AMMO_COST = 4` rifle ammo, launches a `RigidBody3D` at `GRENADE_LAUNCH_SPEED = 16 m/s` and `GRENADE_PITCH_DEG = 18°`. Detonates on contact or `fuse_time = 1.6s`. **Self-detonation guard is two-part**: `ARM_DELAY = 0.05s` blocks contacts during launch + `grenade.ignore_collisions_with(player)` adds a physics exception. Removing either causes instant detonation at the muzzle.
- **Tesla Rifle**: sets `tesla_rifle_active` + damage/ammo-per-N-ticks. `_fire_rifle()` routes to `_fire_tesla_beam()` — fires every `TESLA_BEAM_COOLDOWN = 0.06s` while held, hitscan damage per tick, ammo only consumed every Nth tick (5 base / 7 upgraded).

Both cleared at fight end (win path in `_advance_wave` final-wave branch + loss path in `_on_player_died`).

## Turret combat

Turrets fire a slowable `TurretProjectile` (Area3D, 30 m/s) instead of hitscan. Listens for `area_entered` from `time_slow_bubble` (which now also connects `area_entered`/`area_exited`) → `apply_slow(±1)` → quarters travel speed. Warning beam during charge unchanged; fire produces a brief muzzle-flash tracer. `aim_speed = 1.2 rad/s` (was 0.5).

## Aggression tuning

- Turret `aim_speed` 0.5 → 1.2.
- Bat `speed` 6 → 8, `attack_cooldown_duration` 0.6 → 0.4s.
- Crawler `speed` 5.5 → 7, `bite_cooldown` 2.0 → 1.4s.
- Crawler stuck recovery: `STUCK_HOP_VELOCITY` 7 → 9.5 (old peak 1.11m couldn't clear a 1.2m rim → stuck-in-pit), `STUCK_TIME_THRESHOLD` 2.0 → 1.0s.

## Ammo pickups

`scripts/ammo_pickup.gd` (Area3D). Drop chance per kind: turret/crawler 30%, bat 10%, boss 100% (in `fight_phase._maybe_drop_ammo_pickup`). 70/30 rifle/shotgun split per drop. Within `ATTRACT_RANGE = 10m` of player it lerps from 6 m/s at edge to 22 m/s at point-blank, then auto-collects via `body_entered` → `player.add_ammo`. Floor sense (raycast) **throttled to 5 Hz** + skipped while idle if cached — see `FLOOR_PROBE_INTERVAL = 0.2`. `FLOOR_CLEARANCE = 0.6` keeps it above ground.

## Files (scripts)

| File | Role |
|---|---|
| `game_state.gd` | Autoload. Full run state. `start_intro_phase / begin_run / start_map_phase / enter_map_node(pos) / advance_act / start_{upgrade,passive,rest,shop,game_over}_phase / complete_side_phase / complete_reward_phase`. Helpers: `add_gold / spend_gold / gold_for_enemy(kind, elite) / acquire_passive(p) / roll_passive_options(count) / upgrade_card(base)`. `_roll_spawns(room)` builds 1–3 waves via 7-subset bitmask roll over {turrets, bats, crawlers}. `play_card_at(idx, anchor, direction)` handles LINE + SCATTER. `save_player_stats(player)` no longer auto-heals on death. `apply_to_player(player)` writes saved stats + applies per-fight passive overlays. |
| `run_map.gd` | RunMap Resource. `generate(act)` walks paths upward with column ±1 shifts + per-floor type rules + middle-floor weights. `neighbors(pos) / nodes_on_floor(f) / type_at(pos)`. |
| `passive_data.gd` | PassiveData Resource. |
| `main.gd` | Phase swapper. |
| `intro_phase.gd` | Title screen ("Archideck" + "Begin Run"). |
| `map_phase.gd` | Map view. Renders node graph as circles (col/floor → screen; floor 0 bottom, boss top); edges drawn via `_draw()` on a child Control. Letters use legend type colors; bg neutral; locked = muted but still hue-readable. Hovering a node shows its type name above it (`_hover_tooltip` Label). Top bar: PlayerStatsHUD, gold, owned-passives label, View Deck button (read-only deck modal), Act N/3 label. Uses `call_deferred("_place_node_buttons")` because the canvas needs a layout pass first. |
| `upgrade_phase.gd` | Upgrade screen. Deck-wide grid → click Upgrade → side-by-side preview modal → Confirm/Cancel. |
| `passive_phase.gd` | Pick 1 of 4 rarity-tinted passives, take/skip. |
| `rest_phase.gd` | "Restore Health" or "Restore Ammo". |
| `shop_phase.gd` | 3 random cards + 2 random passives + heal + remove-a-card. Buttons gate on `gold >= price`, refresh on `gold_changed`. |
| `game_over_phase.gd` | "RUN COMPLETE" / "RUN FAILED". Returns to INTRO. |
| `reward_phase.gd` | Post-fight 3-card pick / remove / skip → MAP (or `advance_act` for boss). |
| `card_phase.gd` | Card-phase Control — grid rebuild on room change, line/AoE preview, dev panel (includes `_plus` variants for testing) + deck viewer + PlayerStatsHUD. Hand size = `HAND_SIZE + GameState.hand_size_bonus`. |
| `card.gd` | CardView (drag source). |
| `grid_cell.gd` | GridCell (drop target Panel + AoE underlay). |
| `play_zone.gd` | Background panel only. |
| `player_stats_hud.gd` | Reusable HUD: HP / Rifle / Shotgun / Gold. |
| `fight_phase.gd` | Fight controller. NavigationRegion3D arena, shared box shapes/meshes per height + wall orientation, signal-driven UI, wave loop. `_on_hostile_died(kind, who)` awards per-kill gold + drops ammo pickup (kind-based chance) + applies to elite set. `_apply_act_scaling(enemy)` runs BEFORE `_apply_elite(enemy)`. `_advance_wave` awards per-fight gold (elite mult + boss base). `_on_player_died` → `start_game_over_phase(false)` (no auto-heal). Floor + wall + slope + stair materials are tinted by `act_arena_tint()` at build time. |
| `player_controller.gd` | Movement + combat + grab + grenade/tesla weapon overrides + banner buff. Passive bonuses applied via `apply_to_player`. |
| `enemy_turret.gd` | Yaw+pitch aim (1.2 rad/s), charge → fire (TurretProjectile). `set_elite(true)` orange tint. `apply_act_tint(color)`, `apply_banner_buff / clear_banner_buff`. |
| `enemy_bat.gd` | Swooper. speed 8, cooldown 0.4s. `set_elite`, `apply_act_tint`, banner hooks. |
| `enemy_crawler.gd` | Navmesh ground melee, grab. speed 7, bite_cooldown 1.4. `STUCK_HOP_VELOCITY = 9.5` clears single rim, `STUCK_TIME_THRESHOLD = 1.0s`. Friendly + elite modes, `apply_act_tint`, banner hooks. `agent_max_climb = 1.3` doesn't link 2.4m drops — `_try_drop_step` and `_try_step_up` cover both directions. |
| `turret_projectile.gd` | Slowable Area3D, 30 m/s. body_entered → take_damage + impact + free. |
| `tesla_coil.gd` | Static node, periodic zap to nearest hostile. `chains = is_upgraded` hits a 2nd within 6m. |
| `heal_turret.gd` + `heal_orb.gd` | Periodic homing heal orb to player. Player ref cached (avoid per-fire group walk). |
| `black_hole.gd` | Persistent Area3D pulls hostiles toward center. Pull math throttled to 30 Hz with delta accumulation (motion is identical, just fewer ticks). |
| `grenade_projectile.gd` | RigidBody3D grenade, fuse + impact AoE. `ARM_DELAY = 0.05s` + `add_collision_exception_with(player)` prevent self-detonation. |
| `banner.gd` | Static node + child Area3D aura. `apply_banner_buff / clear_banner_buff` on player + friendly_enemy. `_buffed: Dictionary` prevents double-apply. |
| `ammo_pickup.gd` | Homing pickup; floor-sense raycast throttled (5 Hz cap, skipped while idle if cached). |
| `ammo_crate.gd`, `explosive_barrel.gd`, `time_slow_bubble.gd`, `grappling_hook_anchor.gd`, `decoy_player.gd` | Self-building Area3D / StaticBody3D arena modifiers. `time_slow_bubble.gd` listens for both bodies + areas (so it slows projectiles + tesla zaps too). |
| `jump_pad.gd` | Player-only (group check; otherwise grounded enemies bounce forever). |
| `health_pack.gd` | Heal Area3D. |
| `tracer.gd`, `melee_slash.gd`, `impact_effect.gd`, `damage_number.gd` | Tween-based combat visuals. |

## Files (scenes & resources)

- `scenes/main.tscn` — root with `PhaseRoot` for swapping. Project main scene.
- `scenes/card_phase.tscn`, `card.tscn`, `fight_phase.tscn` — phase scenes.
- `scenes/jump_pad.tscn`, `health_pack.tscn`, `enemy_turret.tscn`, `player.tscn` — preloaded by fight_phase.
- `resources/cards/*.tres` — 34 cards: 17 base + 17 `_plus`. Starter deck (`STARTING_DECK_PATHS`, 7): jump_pad, cover, platform, 2× ammo_crate, 2× health_pack. Reward pool (`REWARD_CARD_PATHS`) = 17 base cards.
- `resources/passives/*.tres` — 8 passives.
- `resources/rooms/*.tres` — 13 rooms (15×15: square, wide_hall, l_shape, plus_shape, notched, h_room, i_room, rounded, pit_arena, coliseum; 20×20: arena_20; 30×12: corridors; 30×30: stadium).

## Project settings

- Window: maximized windowed (`display/window/size/mode = 2`). Viewport 1920×1080. Stretch `canvas_items` / aspect `expand`.
- Autoload: `GameState="*res://scripts/game_state.gd"`.
- Inputs: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `shoot` (LMB), `shotgun` (RMB), `melee` (V), `dash` (Shift), `grapple` (Q).

## Gotchas & invariants

### Combat / behavior
- **Bats phase through walls.** Floating-mode CharacterBody3D, no arena collision. Spawns high, dives in.
- **Spawn cells aren't excluded from `_is_cell_playable`.** Modifiers can drop on enemy spawns. Intentional.
- **Turret aim is yaw + pitch** (clamped). Reintroduce no-pitch as a flag, not a rollback.
- **Turret damage check at fire** uses raycast along *current* forward, not target position. Cover during charge blocks; out-running aim misses visually.
- **Crawler navmesh** `agent_max_climb = 1.3` doesn't link 2.4m drops (h=2 → h=0). `_try_drop_step` and `_try_step_up` cover both directions.
- **Jump pad is player-only.** Otherwise grounded enemies bounce forever.

### Run / map
- **`enter_map_node(pos)` validates reachability.** Floor 0 if no current node, else neighbor. Map view also disables non-reachable buttons.
- **`save_player_stats` no longer auto-heals on death.** `_on_player_died` routes to `start_game_over_phase(false)`. Don't reintroduce auto-heal.
- **Boss reward → `advance_act()`.** Reads `is_boss_fight`, generates next act or wins. Clear `is_boss_fight` before re-entering map.
- **`current_phase` defaults to INTRO** so autoload boots title, not an in-progress run.
- **Per-act scaling stacks with elite multipliers.** `_apply_act_scaling` runs BEFORE `_apply_elite`. Reordering makes act-N elites disproportionately strong.
- **Per-fight weapon flags** (`grenade_launcher_active`, `tesla_rifle_active`) cleared in BOTH win path (`_advance_wave` final-wave branch) AND loss path (`_on_player_died`). New end-of-fight code paths must clear them.
- **Grenade self-detonation guard is two-part** (`ARM_DELAY` + `add_collision_exception_with(player)`). Removing either causes instant boom at muzzle.

### Code patterns
- **`mouse_filter = STOP` on root + recursive `IGNORE` on descendants** is load-bearing for card-area drag. New Control children must follow.
- **Yaw-from-direction**: default Node3D forward is `(0, 0, -1)`. Face delta `(dx, _, dz)` via `atan2(-dx, -dz)` — *not* `atan2(dx, -dz)` (sign error on x flips L/R).
- **Player default forward is -Z**, turret is at +Z. `_spawn_player()` sets `rotation.y = PI`.
- **`hp_changed`/`ammo_changed` from player `_ready`** fire before `fight_phase` connects. `apply_to_player()` re-emits both — don't change without checking call order.
- **Reward + intro/map/upgrade/passive/rest/shop/game_over are script-only, no .tscn.** `main.gd` instantiates a fresh Control + sets the script.
- **`Script.new()` for script-only nodes.** Their `extends X` line drives the resulting type.
- **Avoid Node3D property names as locals**: `basis`, `transform`, `position`, `rotation`, `scale`, `name` — use `cam_basis` etc.
- **`queue_free` is deferred.** Don't read child counts as ground truth same-frame.
- **Map view defers button placement** — `call_deferred("_place_node_buttons")` because `_map_canvas.size` is 0 until layout.

### Performance
- **Ammo pickup floor-sense throttled** (5 Hz, skipped while idle if cached). Was 60 Hz × N pickups.
- **Black hole pull math at 30 Hz** with delta accumulation. Identical motion, fewer ticks.
- **Heal turret caches player ref** — avoids per-fire `get_first_node_in_group("player")`.

## Pending

- Elite unique abilities (currently stat-bumped + tinted).
- Boss design (currently a regular fight + BOSS flag → all enemies elite-tier + per-act scaling).
- Card art slots populated.
- More enemy variety beyond turret/bat/crawler.
- Tutorial / first-run UX.
- More cards welcome.

## File map

```
testcardgameproject/
├── CLAUDE.md
├── project.godot
├── .claude/settings.local.json     ← MCP allowlist
├── scenes/
│   ├── main.tscn / card_phase.tscn / card.tscn / fight_phase.tscn
│   ├── enemy_turret.tscn / player.tscn / jump_pad.tscn / health_pack.tscn
├── scripts/
│   ├── game_state.gd                 (autoload — full run state)
│   ├── card_data.gd / room_shape.gd / passive_data.gd / run_map.gd  (Resources)
│   ├── main.gd                       (phase swapper)
│   ├── intro_phase.gd / map_phase.gd / upgrade_phase.gd
│   ├── passive_phase.gd / rest_phase.gd / shop_phase.gd / game_over_phase.gd
│   ├── reward_phase.gd / card_phase.gd / card.gd / grid_cell.gd / play_zone.gd
│   ├── player_stats_hud.gd / fight_phase.gd / player_controller.gd
│   ├── enemy_turret.gd / enemy_bat.gd / enemy_crawler.gd
│   ├── turret_projectile.gd / tesla_coil.gd / heal_turret.gd / heal_orb.gd
│   ├── black_hole.gd / grenade_projectile.gd / banner.gd / ammo_pickup.gd
│   ├── ammo_crate.gd / explosive_barrel.gd / time_slow_bubble.gd
│   ├── grappling_hook_anchor.gd / decoy_player.gd / jump_pad.gd / health_pack.gd
│   ├── tracer.gd / melee_slash.gd / impact_effect.gd / damage_number.gd
└── resources/
    ├── cards/    (34 .tres: 17 base + 17 _plus upgrades)
    ├── passives/ (8 .tres)
    └── rooms/    (13 .tres)
```
