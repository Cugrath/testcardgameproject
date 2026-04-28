# testcardgameproject — Session Notes for Claude

This file is auto-loaded at the start of every session. It exists to bring you up to speed on what this project is, what's been built, and where we left off. Keep it current as work progresses.

## Project pitch

Single-player deckbuilding roguelike prototype in **Godot 4.6** (GL Compatibility renderer). The hook is a three-phase loop:

1. **Card phase** — drag cards from hand onto the room preview grid. Each card queues a 3D arena modifier (jump pad, platform, cover wall, health pack, ammo crate, explosive barrel, time-slow bubble, grappling hook anchor, decoy player, enemy converter) into one or more cells. Multi-cell line cards (`shape_mode = LINE`) are anchored at the dragged cell and orient via mouse-wheel during drag (8 directions). Energy gates plays. Grid sizes are per-room (up to 50×50, currently 15×15 to 30×30).
2. **Fight phase** — first-person shooter in a procedurally-built arena from the chosen room. Player vs. 1–N turrets and 1–N bats across **1–3 waves**. Combat: rifle, shotgun, melee, dash, double-jump, wall-run, grapple. HP and ammo carry over between fights inside a run.
3. **Reward phase** — after a fight, pick one of three rolled cards (rarity-weighted), remove a card from your deck, or skip. Returns to card phase.

Loop today: card → fight → reward → card → fight → reward → … (no map / run structure yet — that's the next big system).

Inspirations: Slay-the-Spire-style deckbuilding fused with arena FPS combat where the cards are the level designer.

## How we work together

- User states a mechanic → I ask clarifying questions before building → I implement + test → I summarize next steps.
- Most editor work goes through the **`godot-mcp-pro` MCP server** (execute_editor_script, set_input_action, set_project_setting, etc.). The MCP can drive the editor headlessly.
- **Permission allowlist** is in `.claude/settings.local.json` — covers all `mcp__godot-mcp-pro__*` tools plus standard file ops. User is tired of approving things; don't add new permission prompts unless necessary.
- **Git rules**: never modify global git config. Per-commit identity if needed via `git -c user.email=… -c user.name=…`. Don't commit unless asked.
- **MCP gotcha — `execute_editor_script` doesn't allow nested function defs.** Wraps everything in a single `run()`. Inline all helpers.
- **MCP gotcha — `validate_script` reports false positives** for autoloads ("Identifier not found: GameState"). Code works at runtime; ignore.
- **MCP gotcha — drag simulator can't trigger Godot's drag threshold.** To verify card-play UX, call `GameState.play_card(idx)` directly via `execute_game_script`, or have the user test manually.

## Current state — what's built

### Architecture

- **Autoload `GameState`** (`scripts/game_state.gd`) owns all run state: deck/hand/discard, energy, queued modifiers, phase enum (`CARD`/`FIGHT`/`REWARD`), occupied grid cells, current room, **current waves** (`Array[Dictionary]` of `{turret_cells, bat_cells}`), `current_enemy_spawns`/`current_bat_spawns` (mirror of wave 0 for the card-phase preview), `current_reward_options`, plus carryover player stats (`player_hp`, `player_max_hp`, `player_rifle_ammo`, `player_max_rifle_ammo`, `player_shotgun_ammo`, `player_max_shotgun_ammo`). Emits `hand_changed`, `energy_changed`, `queue_changed`, `phase_changed`, `room_changed`, `player_stats_changed`. Constants: `HAND_SIZE = 5`, `max_energy = 3`, `MIN/MAX_TURRETS = 1/3`, `MIN/MAX_BAT_CLUSTERS = 1/2` × `MIN/MAX_BATS_PER_CLUSTER = 1/3`, `MIN/MAX_WAVES = 1/3`, `REWARD_OPTION_COUNT = 3`, `RARITY_WEIGHTS = [10, 5, 2, 1]` (Normal/Uncommon/Rare/UltraRare). **Grid dimensions are per-room** — each `RoomShape` reports its own `width()`/`height()` capped at 50.
- **`Main`** (`scripts/main.gd`, scene `scenes/main.tscn`) listens to `phase_changed` and swaps in the card_phase, fight_phase, or reward_phase node. Reward phase uses a script-only `Control` (`reward_phase.gd`) with no .tscn — instantiated directly via `set_script`.
- **Cards are Resources** (`extends Resource`, `class_name CardData`). Stored in `resources/cards/*.tres`. Fields: `cost`, `effect_type` (`EffectType` enum, 10 values), `effect_amount`, `rarity` (`Rarity` enum: `NORMAL`/`UNCOMMON`/`RARE`/`ULTRA_RARE`), `shape_mode` (`SCATTER` or `LINE`), `cell_count` (used by LINE cards to set the line length).
- **Rooms are Resources** (`extends Resource`, `class_name RoomShape`). Stored in `resources/rooms/*.tres`. ASCII `layout` field encodes shape, dimensions, AND per-cell **height**: `.` = void, `0` or `#` = floor h=0, `1` = floor h=1, `2` = floor h=2 (capped by `MAX_CELL_HEIGHT = 2`). `width()`/`height()` come from the layout itself, capped at `MAX_GRID_W`/`MAX_GRID_H = 50`. Also has `player_spawn_cell`, `enemy_spawn_cell` (legacy single fallback) and `enemy_spawn_candidates: Array[Vector2i]`. `cell_height(cell)` and `max_height()` cached on first call. At each `start_card_phase()` GameState picks a room and rolls a **wave plan** — 1–3 waves, each with non-overlapping turret/bat cells across all waves combined.

### Files (scripts)

| File | Role |
|---|---|
| `scripts/game_state.gd` | Autoload singleton. Deck/hand/discard, energy, queued mods, three-phase enum (`CARD`/`FIGHT`/`REWARD`), grid occupancy, current_room, **current_waves** + first-wave mirror in `current_enemy_spawns`/`current_bat_spawns` (used by the card preview), `current_reward_options`, carryover player stats. Loads room pool + reward card pool. `_roll_spawns()` builds a `randi_range(MIN_WAVES, MAX_WAVES)` wave plan via `_roll_wave()` (3-way turrets-only/bats-only/both roll, drawing from `candidate_enemy_spawns()` minus player spawn minus cells used by other waves). Reward roll: `_weighted_pick_card()` uses `RARITY_WEIGHTS` for biased sampling without replacement. `play_card_at(idx, anchor, direction = 0)` handles both LINE and SCATTER cards (LINE walks `direction_vector(d)` × `cell_count` from anchor, SCATTER drops first cell at anchor and scatters the rest randomly). `save_player_stats(player)` snapshots HP/ammo at fight end (full-heal on death so reward phase still gets HUD); `apply_to_player(player)` writes them back at next fight start. |
| `scripts/room_shape.gd` | `RoomShape` Resource. ASCII `layout` encodes shape, dimensions, and height — `.` = void, `0` / `#` = h=0, `1` = h=1, `2` = h=2 (cap `MAX_CELL_HEIGHT = 2`). `width()`/`height()` inferred from the layout (longest row × non-empty rows, capped by `MAX_GRID_W = MAX_GRID_H = 50`). `valid_cells()`/`is_valid(cell)`/`cell_height(cell)`/`max_height()` cached on first call. Trailing blank layout lines are trimmed automatically. |
| `scripts/card_data.gd` | `CardData` Resource class. `EffectType { JUMP_PAD, PLATFORM, HEALTH_PACK, COVER, AMMO_CRATE, EXPLOSIVE_BARREL, TIME_SLOW_BUBBLE, GRAPPLING_HOOK, DECOY_PLAYER, ENEMY_CONVERTER }`. `Rarity { NORMAL, UNCOMMON, RARE, ULTRA_RARE }`. `ShapeMode { SCATTER, LINE }`. `cell_count` is used by LINE cards (e.g. cover_3 = 3 cells in a line). `effect_label()` returns the short tag for the queue marker. |
| `scripts/main.gd` | Phase swapper. Card and Fight phases instantiate scenes; Reward phase instantiates a script-only `Control` (`reward_phase.gd`) — no .tscn for it. |
| `scripts/card_phase.gd` | Card-phase Control. **Rebuilds the grid every time the room changes** — `_apply_room()` calls `_rebuild_grid_for(room)`, sets `grid.columns = w`, `PreviewAspect.ratio = w/h`, adds one `GridCell` per cell. Marker font scales down for larger grids (`_marker_font_size_for(max_dim)`: 18→14→10→8 at thresholds 16/22/32). `_grid_by_pos: Dictionary[Vector2i, GridCell]` lookup. **Drag-time line-card rotation:** while a `LINE` card is being dragged, mouse-wheel up/down rotates `_drag_direction` through 8 compass directions; `_refresh_shape_preview()` paints the projected line of cells with green/red tint based on validity. Builds three overlay UIs at startup: `_view_deck_button` opens a deck viewer (`_build_deck_viewer` / `_populate_deck_viewer`), `_dev_button` opens a dev panel (`_build_dev_panel` / `_populate_dev_panel`) with `+ Deck` / `+ Hand` buttons for every card in `REWARD_CARD_PATHS`, and a top-left `PlayerStatsHUD` instance. Paints queued-mod glyphs, enemy-spawn "E", bat-spawn "v", player-spawn "P". |
| `scripts/card.gd` | `CardView`. PanelContainer with drag. Recursively sets child `mouse_filter = IGNORE` so drag fires from anywhere on the card. Header shows cost + name; rarity is reflected via colored frame styleboxes. |
| `scripts/grid_cell.gd` | `GridCell` (Panel). One drop target per grid cell. Styles: idle / empty-drag / hover / occupied / occupied-drag / void / enemy-spawn (red) / bat-spawn (orange) / player-spawn (green) / shape-preview valid (bright green) / shape-preview invalid (red). `set_height(value)` brightens raised cells. Emits `cell_drop_requested(cell_pos, hand_index)` on drop and `cell_hover_changed(pos, hovering)` so card_phase can drive the line-shape preview. |
| `scripts/play_zone.gd` | Background panel only — no drop logic. Drops land on `GridCell` instances. |
| `scripts/fight_phase.gd` | Fight-phase controller. `CELL_SIZE = 2.0`, `STEP_HEIGHT = 1.2`, `WALL_MIN_HEIGHT = 25.0`, `WALL_JUMP_MARGIN = 20.0` (taller walls now to contain dash + double-jump + grapple verticality). Arena is procedurally built from `GameState.current_room`; floor and wall meshes/shapes are now **shared per cell-height and per wall-orientation** to keep build cost flat regardless of arena size. `_spawn_modifiers()` walks `GameState.queued_modifiers` and dispatches per `EffectType` (`_spawn_one` for SCATTER, `_spawn_line` for LINE — places one big oriented box for cover/platform line cards). **Wave loop:** `_spawn_wave(index)` reads `GameState.current_waves[index]` and instantiates turrets + bats; `_advance_wave()` is `await`-driven (1.0s pause between waves), continues until `current_waves` is exhausted, then calls `_show_battle_result("BATTLE WON", …)`, snapshots player stats, waits 1.5s, calls `GameState.end_fight_phase()` (which routes to reward phase). UI: signal-driven HP bar (listens to `player.hp_changed`) and ammo panel (listens to `player.ammo_changed`); damage flash uses a Tween created in `_on_player_damaged`. `_collect_converter_cells()` reads queued ENEMY_CONVERTER cells so any spawn cell that overlaps gets `set_friendly(true)` instead of being added to the hostile list. |
| `scripts/player_controller.gd` | `PlayerController` (`CharacterBody3D`). Movement: WASD + mouse look + Esc toggle + Space jump (double-jump, jump-cut on release) + LMB rifle + RMB shotgun + V melee + Shift dash + Q grapple. **Dash:** `dash_speed = 28`, `dash_duration = 0.18s`, `dash_cooldown = 0.8s`; **dash-jump** is the high-mobility combo — pressing jump during a dash extends `_dash_timer` to `dash_jump_extend_to = 0.35s` and multiplies horizontal speed by `dash_jump_speed_mult = 1.4`, gravity re-enables so it arcs. **Wall-run:** entered automatically when airborne + above `wallrun_min_speed = 4.0` + side-raycast hits a near-vertical wall; tilts camera by `wallrun_camera_tilt_deg = 10°` and slowly climbs at `wallrun_climb_speed = 1.5`; jump while wall-running is a wall-jump that pushes off the wall normal. **Grapple:** Q toggles. While not grappling, a forward raycast at `grapple_range = 50` highlights nearby `grapple_anchor`-group nodes (throttled to 0.08s). Pressing Q grapples to the highlighted anchor → velocity is set to `dir * grapple_speed = 30` until within `grapple_arrive_distance = 1.5`. Jump during grapple cancels and gives a fresh jump. **FOV feedback:** `_update_camera_fov()` lerps to `default + boost` based on state (dash +22, wallrun +14, grapple +18). **Combat:** rifle (held-to-fire 0.15s cooldown, 20 dmg), shotgun (0.6s, 8 pellets in 10° cone, 10 dmg/pellet), melee (`melee_range = 3.5`, `melee_cone_half_angle_deg = 45°`, 40 dmg, 0.4s cooldown — much wider arc than the original implementation, plus a procedural slash mesh visual via `melee_slash.gd`). All hitscans `collide_with_areas = true` to hit bats. Hits spawn `impact_effect.gd` blast spheres tinted yellow for surfaces, red for enemies. `take_damage(amount, source_pos)` applies knockback + `_knockback_timer = 0.18s` lockout. Emits `hp_changed`, `ammo_changed`, `damaged`, `died`. `max_hp = 100` default; carryover from `GameState` overrides on spawn. |
| `scripts/enemy_turret.gd` | `EnemyTurret` (`StaticBody3D`). State machine COOLDOWN(0.5s) → CHARGING(1.5s warning beam) → fire → COOLDOWN. **Aims yaw + pitch** (clamped to ±~90°) at `aim_speed = 0.5 rad/s`. Targeting via `_select_target()`: hostile turrets prefer nearest decoy (in aggro radius) over player; friendly turrets target nearest hostile enemy. Targeting throttled to every 0.15s, with immediate refresh if target dies. Warning beam visual ray throttled to 10Hz (caches *distance* so the beam still pivots smoothly with the turret's current basis). `apply_slow(delta_count)` is called by `time_slow_bubble.gd` on entry/exit; nonzero `_slow_count` quarters the effective tick rate. `set_friendly(true)` makes it a green ally with stronger stats (`aim_speed = 2.5`, `charge_time = 0.5`, `damage = 20`, `sight_range = 50`). `max_hp = 50`, `damage = 12`. Death tilts the body into wreckage (collider stays as cover). |
| `scripts/enemy_bat.gd` | `EnemyBat` (`CharacterBody3D` w/ `MOTION_MODE_FLOATING`). Builds its own collider + dark sphere + glowing red eyes. **No longer a kamikaze** — now a swooper. `attack_cooldown_duration = 0.6s`; on contact (`dist <= contact_radius = 1.2`) it bites for `contact_damage = 7`, then retreats for the cooldown, then re-engages. `swoop_far/swoop_near` define a hover ramp: at long range hovers `hover_height` above the target, dives as it gets close. Targeting same shape as turret (decoys-first via group, then player; throttled 0.15s). `apply_slow` works the same way. `set_friendly(true)` makes it a green ally with HP 3, speed 12, damage 12. HP=1 by default — dies to any hit. Damage numbers orange. |
| `scripts/ammo_crate.gd` | `AmmoCrate` (`Area3D`). `crate_type` ∈ `TYPE_RIFLE` (yellow, +12 rifle), `TYPE_SHOTGUN` (red, +4 shotgun), `TYPE_BOTH` (orange, +6 rifle / +2 shotgun). Type rolled at spawn (`randi() % 3`). Pickup calls `body.add_ammo(...)` then `queue_free()`. |
| `scripts/explosive_barrel.gd` | `ExplosiveBarrel` (`StaticBody3D`). HP=1, single-hit explodes. `_explode()` damages every `enemy`-group node in `radius = 6m` for `damage = 50` (one-shots most enemies), spawns an `impact_effect.gd` blast and queue_frees. Yellow-striped red cylinder visual. Triggered by player hits, NOT by other barrels chaining. |
| `scripts/time_slow_bubble.gd` | `TimeSlowBubble` (`Area3D`, `radius = 5m`). On `body_entered` calls `body.apply_slow(1)`; on `body_exited` `apply_slow(-1)`. `EnemyTurret` and `EnemyBat` interpret nonzero slow count as ¼-speed processing. Translucent blue glowing sphere. Permanent — no expiry. |
| `scripts/grappling_hook_anchor.gd` | `GrapplingHookAnchor` (`StaticBody3D`, group `grapple_anchor`). Cyan glowing torus + a Label3D `[Q]` that becomes visible when the player's forward raycast highlights it. `set_highlighted(value)` bumps emission. Used by `player_controller._update_grapple_highlight` and `_try_grapple`. |
| `scripts/decoy_player.gd` | `DecoyPlayer` (`StaticBody3D`, group `decoy`, takes damage). HP=80, `aggro_radius = 12m`. Enemies inside the radius target the decoy instead of the real player; outside they fall back to the player. Pale-blue glowing capsule + faint translucent aggro sphere visual. Enemies still take damage from the player while attacking the decoy. |
| `scripts/tracer.gd` | Hitscan visual. Box mesh between two world points; fade now done via Tween (no `_process`). `setup(from, to, color, thickness?, lifetime?, energy?)`. Rifle = thin yellow. Shotgun pellets = orange, slightly thicker. Turret damaging shot = thick red. Melee tracer (when used) = light-blue. |
| `scripts/melee_slash.gd` | Procedural arc mesh for the melee swing. Builds an `ImmediateMesh` triangle strip across `half_angle` (matches `melee_cone_half_angle_deg = 45°`) at `melee_range = 3.5`, with a slight roll and vertical taper for shape. Fades via Tween. Light-blue, additive feel. |
| `scripts/impact_effect.gd` | Bullet/explosion impact puff. Sphere mesh that scales up from `START_SCALE = 0.04` to `max_scale` and fades to alpha 0 over `LIFETIME = 0.3s` via Tween. Yellow tint for surface impacts, red for enemy hits, orange for explosions. |
| `scripts/damage_number.gd` | Floating billboard damage indicator. `Label3D` that rises + drifts + fades over 0.9s via Tween. Color overrides per source: orange for bats, blue for decoy, red default. |
| `scripts/player_stats_hud.gd` | Reusable `HBoxContainer` HUD piece used by both the card phase and reward phase. Shows HP bar + Rifle bar + Shotgun bar bound to `GameState.player_*` fields, refreshed on `player_stats_changed`. |
| `scripts/reward_phase.gd` | Reward phase Control (script-only — no .tscn). Reads `GameState.current_reward_options`, builds a 3-card row with "Add to Deck" buttons, plus "Remove a Card" (opens a deck-wide grid where you click a card to delete) and "Skip Rewards". Any of the three resolutions calls `GameState.complete_reward_phase()` which transitions back to card phase. Top-left `PlayerStatsHUD` so HP/ammo state is visible during the choice. |
| `scripts/jump_pad.gd` | Area3D, sets `body.velocity.y = 14` on entry. |
| `scripts/health_pack.gd` | Area3D, calls `body.heal(30)` then `queue_free()`. |

### Files (scenes & resources)

- `scenes/main.tscn` — root scene. Contains `Main` node + UI layer. Set as project main scene.
- `scenes/card_phase.tscn` — Control. Layout: TopBar (Energy/Deck/Discard/Queue labels) → PlayZone (visual only) → HandPanel (centered HBoxContainer) → BottomBar (StartFightButton). Grid lives at `PlayZone/Inner/PreviewAspect/PreviewPanel/GridMargin/Grid`; cells are added programmatically in `card_phase.gd._build_grid()`.
- `scenes/card.tscn` — PanelContainer 140×200. Header has CostLabel + TitleLabel (left-aligned, `font_size=11`, ellipsis trim). ArtRect with placeholder ColorRect. EffectLabel + DescLabel.
- `scenes/fight_phase.tscn` — Node3D. Sun + WorldEnvironment, ModifiersRoot, SpawnRoot, UI CanvasLayer (DamageFlash full-screen ColorRect, HpLabel, EnemyHpLabel, StatusLabel, Crosshair, **AmmoPanel** with RifleLabel/RifleBar/ShotgunLabel/ShotgunBar bottom-right). `fight_phase.gd` listens to `player.damaged` and bumps `DamageFlash.color.a` to `FLASH_PEAK=0.45`, decay now via Tween created on each hit. The `Arena` node (Floor + Walls) is built procedurally in `_ready()` from the current room shape, with per-cell heights from `RoomShape.cell_height()` and shared box shape/mesh per height + per wall orientation. `_hp_bar` (top-left) and `_wave_label` (top-center "Wave N / M" indicator) are added programmatically in `_build_extra_ui()`.
- `scenes/jump_pad.tscn`, `scenes/health_pack.tscn`, `scenes/enemy_turret.tscn`, `scenes/player.tscn` — referenced via preload in `fight_phase.gd`. (Bats, ammo crates, explosive barrels, time-slow bubbles, grappling-hook anchors, and decoys have no .tscn — their scripts build visuals + colliders in `_ready` and are spawned via `Script.new()`.)
- `resources/cards/*.tres` — 10 cards: `jump_pad`, `platform` (LINE, multi-cell), `health_pack`, `cover` (LINE, multi-cell), `ammo_crate`, `explosive_barrel`, `time_slow_bubble`, `grappling_hook`, `decoy_player`, `enemy_converter`. Starter deck (in `game_state.gd.STARTING_DECK_PATHS`, 7 cards): jump_pad, cover, platform, 2× ammo_crate, 2× health_pack. The reward pool (`REWARD_CARD_PATHS`) is the full 10-card pool with rarity-weighted sampling.
- `resources/rooms/*.tres` — 8 starter rooms.
  - **15×15** (close-quarters set): `square` (open arena with a stepped pyramid in the center: ring of h=1 around a 3×3 h=2 plateau), `wide_hall` (corridor with a h=1 cover block and a h=2 cover block on opposite sides), `l_shape` (h=1 plateau in the top arm, h=2 cover in the bottom corridor), `plus_shape` (cross with stepped pyramid where the arms meet — single h=2 cell at center), `notched` (mostly flat with a stepped 3×3 platform in the L's inside corner).
  - **20×20+** (larger set, added 2026-04-27): `arena_20` (20×20 open arena with four 4×4 stepped pyramids in the corners, player spawns at center), `corridors` (30×12 long hall with three 4×4 raised pillars marching down the middle), `stadium` (30×30 large open arena with a single big stepped pyramid in the center — 12×12 h=1 ring, 8×8 h=2 plateau).

### Project settings

- Window: **maximized windowed** (`display/window/size/mode = 2`). Viewport 1920×1080. Stretch mode `canvas_items` / aspect `expand`.
- Autoload: `GameState="*res://scripts/game_state.gd"`.
- Input actions: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `shoot` (LMB rifle), `shotgun` (RMB), `melee` (V), `dash` (Shift), `grapple` (Q).

## Known issues & quirks

- **Turret aim is now yaw + pitch.** Earlier sessions kept yaw-only aim as emergent vertical advantage; commit `22e7766` added clamped pitch aim so turrets can hit cross-height targets. Aim still lerps at `aim_speed = 0.5 rad/s` for both axes — sidestepping in close still beats the track. If you reintroduce a "no pitch" turret variant, do it as a flag, don't roll back the formula.
- **Bats phase through walls/floors.** Bats are `CharacterBody3D` w/ `MOTION_MODE_FLOATING` and don't actually use physics collision against the arena (they ignore wall collisions to home in 3D). Fine in practice — they spawn high above their cell and dive toward the player who's inside; they never have reason to fly outward.
- **`validate_script` MCP false positive on `class_name` files** — calls return "Class \"X\" hides a global script class." for files like `enemy_turret.gd`, `enemy_bat.gd`, etc. The validator wraps the script into a temp file that re-registers the class. **Same shape as the autoload false positive**, ignore. Use `reload_project` + `get_editor_errors` for a real check.
- **Tracer visual was test-bumped to 0.5s during dev** — has been **reverted to 0.08s** as of this session end. Don't bump it for "verification" — capture frames at high rate or use a separate test.
- **Owner-tree timing trap (already fixed, but watch for it):** When building a scene via `execute_editor_script`, you must `add_child` a parent BEFORE setting `owner = ed` on its descendants. Setting owner first silently fails to pack children. This bit us when the player fell to y=-8638 because a missing collision wasn't packed.
- **Player default forward is -Z**, but turret is at +Z. `_spawn_player()` sets `_player.rotation.y = PI` so player faces enemy.
- **Yaw-from-direction formula:** Default Node3D forward is `(0, 0, -1)`. After yaw θ around Y, forward becomes `(-sin θ, 0, -cos θ)`. To face a target with delta `(dx, _, dz)`, use `atan2(-dx, -dz)` — *not* `atan2(dx, -dz)` (sign error on x flips left/right). Both `enemy_turret.gd._aim_at_player` and `fight_phase.gd._spawn_player` had this bug; both fixed. Verified with simulated player positions in all four cardinal directions.
- **`mouse_filter = STOP` on root + recursive `IGNORE` on descendants** is the load-bearing pattern that makes the whole card area draggable. Don't blindly add Control children without applying the same pattern.

## Pending / not yet done

- **Up next: new cards.** User is ready to start adding new card designs after the optimization pass + doc backfill landed. No specific cards committed to yet — wait for the user to name what they want.
- **Map / run structure** — still deferred. Reward phase exists, but there's no node graph or progression between fights yet; you just loop card → fight → reward forever.

## Pre-optimization feature batch (commit `22e7766`, session 2026-04-27, fourth pass)

This is a retroactive write-up of the large undocumented commit `22e7766 Pre-optimization snapshot: cards, waves, movement, rewards`. Several systems landed in one go; details below for each. I wasn't in the room for the actual implementation — these notes are derived from reading the code, the diff, and the commit message.

### Rarity + reward phase
- `CardData.Rarity { NORMAL, UNCOMMON, RARE, ULTRA_RARE }`. Sampling weights `[10, 5, 2, 1]`.
- New `Phase.REWARD` between fight and next card phase. After `BATTLE WON`, `fight_phase` calls `GameState.end_fight_phase()` → `start_reward_phase()` rolls 3 cards (rarity-weighted, no replacement) into `current_reward_options` → `Main` swaps to a script-built `Control` with `reward_phase.gd`.
- Reward UI: 3 card panels + buttons "Add to Deck" / "Remove a Card" / "Skip Rewards". Remove opens an overlay grid of every card in the run (draw + hand + discard via `GameState.full_deck()`); clicking Remove on a card calls `GameState.remove_card(card)` which finds and pops the first match across all three piles.
- `GameState.complete_reward_phase()` clears the options and calls `start_card_phase()` to loop.

### Multi-cell line cards + scrollwheel rotation
- `CardData.ShapeMode { SCATTER, LINE }` and `cell_count`. Existing `cover` and `platform` cards are now LINE with `cell_count = 3`.
- `GameState.play_card_at(idx, anchor, direction = 0)`: for LINE cards, walks `anchor + direction_vector(d) * i` for `i in cell_count` and validates every cell. `direction_vector(d)` maps 0..7 to the 8 compass directions (N/NE/E/SE/S/SW/W/NW).
- `card_phase.gd._input` listens for mousewheel during drag and rotates `_drag_direction`. `_refresh_shape_preview` paints a green/red projection of where the line will land.
- `fight_phase._spawn_line(effect_type, cells)` collapses LINE cells into one big oriented box (cover = `span × 2 × 0.4`, platform = `span × 0.4 × 2`) rotated to match the line direction. SCATTER falls through to `_spawn_one(effect_type, pos)` per cell.

### Multi-wave fights
- `GameState.current_waves: Array[Dictionary]` ; `_roll_spawns(room)` rolls `randi_range(MIN_WAVES, MAX_WAVES)` waves, each with non-overlapping cells across all waves combined (the `used` dictionary tracks cells already claimed). Wave 0's cells are mirrored to `current_enemy_spawns` / `current_bat_spawns` so the card-phase preview still shows where wave 1 will start.
- `fight_phase._spawn_wave(index)` reads `GameState.current_waves[index]`, instantiates turrets/bats, shows the "Wave N / M" indicator. `_advance_wave()` is `await`-driven (1.0s pause between waves). After the last wave is cleared: `_show_battle_result("BATTLE WON", …)` → 1.5s → `GameState.end_fight_phase()`.
- Wave-to-wave: the world (modifiers, dropped pickups, the player) persists. Only enemies are re-instantiated per wave.

### Dash + dash-jump
- `dash_speed = 28`, `dash_duration = 0.18s`, `dash_cooldown = 0.8s`. Shift to dash. Dash direction = current move input projected to world space; falls back to forward.
- `dash_jump_speed_mult = 1.4`, `dash_jump_extend_to = 0.35s`. Jumping during dash multiplies horizontal speed and re-enables gravity so it arcs.

### Wall-run + camera-tilt feedback
- Auto-entered if airborne + `hspeed > wallrun_min_speed` + a side raycast hits a near-vertical wall the player is moving toward. Climbs at `wallrun_climb_speed = 1.5`, runs at the player's `speed` along the tangent.
- Camera roll lerps to ±10° based on which side the wall is on (`wallrun_camera_tilt_deg = 10°`).
- Jump while wall-running = `_wall_jump()` which pushes off the wall normal at `walljump_push_speed = 6.0`.
- `wallrun_cooldown = 0.3s` after exit prevents instant re-attach to the same wall.

### FOV feedback
- `_default_fov` cached in `_ready`. `_update_camera_fov` lerps toward `default + boost` per active state: dash +22, wallrun +14, grapple +18. `fov_lerp_speed = 8.0`.

### Grapple hook anchor + Q indicator
- New card `grappling_hook` spawns a `GrapplingHookAnchor` Static body 5m above the cell.
- `player_controller._update_grapple_highlight` (throttled to 0.08s) raycasts forward `grapple_range = 50m`. If the hit collider is in `grapple_anchor` group, calls `set_highlighted(true)` on it (shows the `[Q]` Label3D and brightens the ring).
- Q while highlighted: `_try_grapple` sets `_is_grappling = true` and `_grapple_target_pos = anchor + Vector3(0, grapple_above_offset, 0)`. `_process_grapple` sets velocity to `dir.normalized() * grapple_speed`. Ends when within `grapple_arrive_distance = 1.5m`. Jump cancels and gives a fresh upward boost.

### Expanded card pool (5 new cards)
- `explosive_barrel`: spawns a 1-HP barrel; one shot/hit = 50 dmg AOE in 6m radius.
- `time_slow_bubble`: 5m radius `Area3D`, slows enemies in it via `apply_slow(±1)` (¼ tick rate).
- `grappling_hook`: spawns a `GrapplingHookAnchor` 5m up.
- `decoy_player`: 80-HP capsule, draws aggro from enemies in 12m. Enemies still take damage from the player while attacking it.
- `enemy_converter`: special — placed cells override the spawn list. Any enemy that would spawn on a converter cell is `set_friendly(true)` instead of being added to the hostile list (`fight_phase._collect_converter_cells` reads queued ENEMY_CONVERTER cells before spawning a wave). Friendly enemies attack hostiles, share visuals/group via `friendly_enemy` group.

### HUD HP bar + stat carryover
- `player_stats_hud.gd` (`HBoxContainer`) shows HP, Rifle, Shotgun bars/labels. Used in card phase (top-left) and reward phase (top-left).
- `GameState.save_player_stats(player)` snapshots HP/ammo at fight end; if hp ≤ 0, restores to max so the next fight starts alive (this is the temporary fix until we have proper run-end on death). `apply_to_player(player)` writes the saved stats to the new player instance on fight start. Both fire `player_stats_changed` / `hp_changed` / `ammo_changed`.
- Fight phase HP bar (top-left, programmatically built in `_build_extra_ui()`) listens for `player.hp_changed` directly.

### Turret pitch aim + friendly enemy buffs
- `enemy_turret._aim_at_target()` now lerps both `rotation.y` (yaw) and `rotation.x` (pitch, clamped to ±~90°) toward the target.
- `set_friendly(true)` on a turret retunes it to be a beneficial ally: faster aim (2.5 rad/s), faster fire (charge_time = 0.5s, fire_interval = 0.3s), more damage (20), longer sight (50). On a bat: speed 12, contact_damage 12, max_hp 3.

### Dev panel for adding cards
- `card_phase.gd._build_dev_button` adds a "Dev" button to the bottom bar; opens a centered overlay listing every card in `REWARD_CARD_PATHS` with `+ Deck` and `+ Hand` buttons. Useful for testing new cards without rolling rewards.

### Pitfalls observed in this commit
- **`reward_phase.gd` is script-only, no .tscn.** `main.gd` builds a fresh `Control`, sets the script, and adds it. Don't accidentally make a .tscn for it — keeps the loader simple.
- **`hp_changed`/`ammo_changed` emitted from `_ready`** of player. `fight_phase` connects in `_spawn_player` AFTER `_ready` runs on the player (because `add_child` runs `_ready` synchronously), so the early emits are missed and the bar/ammo would show 0. Workaround: `apply_to_player()` re-emits `hp_changed` and `ammo_changed` after writing the saved stats. Don't change this without checking the order of operations.

## Optimization pass (session 2026-04-27, third pass)

Three categories of hot-path work, all sitting in the working tree on top of commit `22e7766 Pre-optimization snapshot`. Validation: the four effects scripts validate; project reload reports 0 editor errors. `validate_script` on `enemy_turret.gd` / `enemy_bat.gd` returns the known false-positive `Class "X" hides a global script class.` because the validator sandboxes the script into a temp file that re-registers the `class_name` — same shape as the autoload false positive already documented below. Ignore.

### Per-tick throttling (already in `22e7766` working tree before this session)
- `enemy_bat.gd` and `enemy_turret.gd` — `_select_target()` was being called every physics tick. Now throttled to every `0.15s` via `_target_update_timer`, with an immediate refresh when the target becomes null/dead/`is_dead()`. Both files use the same `TARGET_UPDATE_INTERVAL = 0.15` constant.
- `fight_phase.gd` — removed per-frame `_process()` entirely. UI is now signal-driven: added `hp_changed` and `ammo_changed` listeners on the player. Damage flash decay runs via a `Tween` created in `_on_player_damaged` (killed and recreated on each new hit so overlapping hits restart cleanly) instead of being lerped in `_process`. Renamed `_refresh_ui` → `_update_enemy_count_label`; called only on wave spawn and on `_on_enemy_died`, not per frame.
- `player_controller.gd` — `_update_grapple_highlight()` was running every physics tick. Now throttled to every `0.08s` via `_grapple_highlight_timer` (`GRAPPLE_HIGHLIGHT_INTERVAL`). Still snappy enough to feel reactive.

### Tween-based effect fades (this session)
- `tracer.gd`, `damage_number.gd`, `impact_effect.gd`, `melee_slash.gd` no longer use `_process`. Each `setup()` builds the visuals and then creates a single `Tween` (`create_tween().set_parallel(true)`) that animates fade/transform/scale and queue-frees the node on chain completion.
- Pattern: `tw.tween_property(...)` for each animated property in parallel, then `tw.chain().tween_callback(queue_free)`. No member fields needed for `_elapsed`/`_lifetime`/`_material` once the Tween owns the animation.
- `damage_number.gd` precomputes the end position (`start + drift*LIFETIME + rise*LIFETIME` on Y) and tweens `global_position` directly, plus a parallel modulate fade.
- `melee_slash.gd` tweens both `albedo_color` and `emission` in parallel to the same fade color so the slash dims uniformly.
- Why this matters: a shotgun burst spawns 8 tracers + 8 impact effects + N damage numbers + maybe a melee slash on top of that, all alive simultaneously. The old code ran `_process` on every one every frame; native Tween interpolation removes the scripted per-frame call overhead.

### Shared box shapes/meshes in arena build (this session)
- `fight_phase.gd._build_floor` previously created a unique `BoxShape3D` and `BoxMesh` per cell (900 of each on the 30×30 stadium). Now caches one shape + mesh + material per height level (`MAX_CELL_HEIGHT + 1 = 3` per type), keyed by `cell_height`, and each `CollisionShape3D`/`MeshInstance3D` reuses the cached resource. Center-Y per height is precomputed into a `PackedFloat32Array`.
- `fight_phase.gd._build_walls` previously created a unique shape+mesh per wall segment (~120 segments on the stadium). Now caches one X-aligned shape+mesh and one Z-aligned shape+mesh; `_add_wall_segment` takes the pre-built shape+mesh as parameters.
- Net: 30×30 stadium drops from ~1020 unique resources at arena build to ~10 (3 floor shapes + 3 floor meshes + 3 floor mats + 2 wall shapes + 2 wall meshes + 1 wall mat). Reduces the build hitch and total memory.

### Throttled turret warning beam raycast (this session)
- `enemy_turret.gd._update_warning_beam` previously ran a physics raycast (`_visual_endpoint()`) every physics tick during the 1.5s charge state. With three turrets all charging that's 180 raycasts/sec just for the beam visual.
- Now caches *distance* (`_warn_beam_distance: float`), not position, and refreshes via `_measure_visual_distance()` at 10Hz (`WARN_BEAM_RAYCAST_INTERVAL = 0.1`). Each frame the endpoint is recomputed as `from + (-global_transform.basis.z) * _warn_beam_distance` — so the beam still tracks the turret's current rotation per-frame; only the wall-hit check is throttled. Initial sample is taken in `_begin_charge()` so the first frame of charge has a valid distance.
- Distance, not position, is the load-bearing detail: caching the position would cause the beam to visually snap to a stale aim direction as the turret rotates between samples. Caching the distance lets the beam pivot smoothly while the wall-clip check lags by up to 100ms (imperceptible — turret rotates ~3° in 100ms).
- Alpha and emission-energy lerp during charge are unchanged (still recomputed every frame from `_state_timer`).

### Things deliberately not optimized
- Camera FOV/roll lerps in `player_controller.gd` — already cheap and the lerp-when-at-target check would be a wash.
- Group-query results from `get_tree().get_nodes_in_group("decoy")` inside `_select_target` — would need a manager singleton, marginal gain at current entity counts.
- `_occupied_cells` lookup in `game_state.gd` — only used during card phase, worst case ~2500 cells × ~5 occupied = 12500 ops on rare card play, not a hot path.

## Variable grid sizes + bigger rooms + bat fix (session 2026-04-27, second pass)

### Bat stuck-outside-arena fix
- The previous bat used `body_entered` as the only kamikaze trigger and targeted `player.position + (0, 1, 0)`. With certain capsule offsets, the bat could hover at the chest-height target without ever crossing the capsule collider, leaving an alive bat that the player couldn't kill.
- New behavior: target = `player.global_position` (no Y offset, descend all the way to the player) and **proximity-based kamikaze**: if distance ≤ `contact_radius = 1.2m`, call `_kamikaze()` which deals contact damage and self-destructs. `body_entered` still fires for the same kamikaze path but is now a redundant backup.
- Tested: a 1-bat fight resolves on first contact. Player HP went 100 → 93 (= contact_damage 7) and the bat was gone.

### Per-room grid dimensions
- Dropped global `GRID_W = GRID_H = 15` constants from `game_state.gd` and `card_phase.gd`. Dimensions now come from `RoomShape.width()` / `RoomShape.height()`, derived from the layout string itself (longest row × non-empty rows).
- New `RoomShape.MAX_GRID_W = MAX_GRID_H = 50` cap. Rooms can be any size up to 50×50; layouts with rows of varying lengths are tolerated (shorter rows are padded with void implicitly because cells outside `_valid_set` are not playable).
- `card_phase.gd._rebuild_grid_for(room)` queue_frees old cells, sets `grid.columns = room.width()` and `PreviewAspect.ratio = w/h`, then adds one `GridCell` per cell. Stored in `_grid_by_pos: Dictionary[Vector2i, GridCell]` for cell-pos lookups in `_refresh_queue_view()` (no more index math).
- `_marker_font_size_for(max_dim)` scales markers down for bigger grids: 18 → 14 → 10 → 8 at thresholds 16 / 22 / 32. Stays readable at 30×30; will need a smaller minimum cell size or marker rework if we go to 50×50.
- `fight_phase.gd` reads `room.width()`/`height()` once in `_build_arena()` to set `_arena_half_x` / `_arena_half_z`. Everything else (`_cell_xz`, walls, spawn positions) flows from those.
- Trailing blank lines in `RoomShape.layout` are trimmed in `_build_cache()` so the trailing `\n"` quote in `.tres` files doesn't add a phantom row.

### Three larger rooms
- `arena_20.tres` — 20×20 with four 4×4 stepped pyramids in the corners, player spawns at center (10, 10).
- `corridors.tres` — 30×12 long hall with three 4×4 raised pillars (h=1 ring, h=2 center) marching across the middle. Player spawns at far-left edge.
- `stadium.tres` — 30×30 large open arena with a single big stepped pyramid in the center (12×12 h=1 ring, 8×8 h=2 plateau). Player spawns in a corner.
- Performance verified at 30×30: 900 floor boxes (1800 collider+mesh nodes) + 240 wall children build cleanly. 50×50 should also work but font sizing on the card preview gets tight; recommend keeping most rooms ≤ 30 and using 40+ for showcase arenas.

### Pitfalls hit during this pass
- **MCP `await` still doesn't work**: same gotcha as last session. Tests inside `execute_game_script` can't `await` so any cross-frame check has to drop the await and trust the next call to read fresh state.
- **`queue_free` is deferred**: counting `grid.get_child_count()` immediately after a rebuild includes the freshly-added cells AND the old cells still pending deletion (they only leave the tree at end of frame). Don't read child counts as ground truth in the same frame as a rebuild.

## Vertical terrain + bat swarm + shotgun (session 2026-04-27)

Three combat additions in one pass.

### Heights
- `RoomShape.layout` now encodes per-cell height: `.` = void, `0`/`#` = h=0 (back-compat), `1` = h=1, `2` = h=2 (cap = `MAX_CELL_HEIGHT = 2`). `cell_height(cell)` and `max_height()` return cached values.
- Each of the 5 starter rooms got a vertical motif (see scenes & resources section).
- `fight_phase.gd._build_floor()` makes each cell a box from `FLOOR_BOTTOM_Y = -1.0` to `cell_height * STEP_HEIGHT` (`STEP_HEIGHT = 1.2`). Side faces of taller cells form natural step walls — no extra geometry needed for inner level transitions.
- `fight_phase.gd._build_walls()` scales the perimeter wall to `max(WALL_MIN_HEIGHT, max_h * STEP + WALL_JUMP_MARGIN)` = `max(4.0, max_h * 1.2 + 6.5)`. From a h=2 platform (top y=2.4) a double jump peaks at ~5.7m; the wall caps at 8.9m. Margin verified.
- `_cell_to_world(cell)` returns y = `cell_height * STEP`; player/turret/modifier spawns reuse it so they all land on the right surface.
- Card-phase preview: `GridCell.set_height(value)` sets `modulate = Color(1 + 0.28*h, ...)` — raised cells visibly brighten in the grid. Stylebox is unchanged so spawn/void colors still read.
- **Step-jump tuning:** at `jump_velocity = 8.57`, single jump peak ≈ 1.67m. STEP=1.2m clears with margin; STEP=2.4m (h=2 from h=0) needs the double jump.

### Bat swarm
- `enemy_bat.gd` is a self-building `Area3D`. HP=1, contact_damage=7, speed=6 m/s. Player at 8 m/s outpaces — kiteable as required.
- Behavior: home in 3D toward `player.global_position + Vector3(0, 1, 0)` every physics tick. On `body_entered` with a player-group body, deal damage and self-destruct (kamikaze). Single hit (any pellet/rifle/melee) kills.
- `body_entered` fires because the player is `CharacterBody3D` (a body), and the bat's `Area3D.monitoring = true`.
- For the player's hitscans to detect bats, `player_controller.gd._hitscan()` and `_melee()` set `query.collide_with_areas = true`. Turret raycasts are unchanged (still bodies-only) — they shouldn't hit bats.
- Spawn position: `_cell_xz(cell) + Vector3(0, max_h * STEP + 6.0, 0)` — high above the spawn cell. Bats descend naturally as they home.
- Each bat spawns its own dark sphere + glowing red eyes; visuals are local (no shared scene file). Spawn via `BAT_SCRIPT.new()` from fight_phase.

### 3-way encounter roll
- `GameState._roll_spawns(room)`: `randi() % 3` decides turrets only / bats only / both. Each composition rolls its own count (turrets 1-3, bats 1-6) from non-overlapping cells in `candidate_enemy_spawns()` (excluding `player_spawn_cell`). Bat pool excludes turret cells when possible, falls back to overlap if the candidate pool is exhausted.
- `current_enemy_spawns` (turrets) and `current_bat_spawns` (bats) are separate fields on GameState.
- Card-phase preview: bat spawns get an orange-tinted stylebox (`_style_bat_spawn`) and a "v" marker; turret spawns keep red + "E"; queue glyph still wins over either if a card is placed there.
- Fight-end check: `_on_enemy_died` walks both `_turrets` (uses `e.hp > 0`) and `_bats` (uses `is_instance_valid`, since bats queue_free on death) before calling `end_fight_phase()`.

### Shotgun + ammo
- New input action `shotgun` (RMB, button_index=2) in `project.godot`.
- LMB rifle now has a `rifle_cooldown = 0.15s` (was uncapped). Damage unchanged at 20, but each shot consumes 1 of `rifle_ammo` (start 30, max 60).
- RMB shotgun: `shotgun_cooldown = 0.6s`, fires 8 pellets in a 10°-half-angle cone, 10 dmg each. Each pellet is an independent hitscan with its own orange tracer. Costs 1 of `shotgun_ammo` (start 8, max 16). Point-blank all-pellet hit ≈ 80 dmg (one-shots a turret, plenty of overkill on a bat).
- Both rifle and shotgun read `Input.is_action_pressed` in `_physics_process` so they're held-to-fire (gated by their cooldown timers).
- HUD: `UI/AmmoPanel` in fight_phase.tscn has labels + ProgressBars for rifle (yellow text) and shotgun (red text), bottom-right. `fight_phase._update_ammo_ui()` syncs values and max each frame.
- `Player.add_ammo(rifle, shotgun)` clamps and emits `ammo_changed`.
- Ammo Crate is no longer inert. `ammo_crate.gd` (Area3D, self-building visuals) has `crate_type ∈ {TYPE_RIFLE, TYPE_SHOTGUN, TYPE_BOTH}`. `fight_phase._spawn_one()` rolls `randi() % 3` per crate at spawn, so the Resupply card's two crates can be different types. Pickup amounts: rifle +12, shotgun +4, both +6 rifle / +2 shotgun.
- Color codes: rifle = yellow, shotgun = red, both = orange.

### Pitfalls hit during this pass
- **`basis` is a Node3D property**: in `player_controller._fire_shotgun()` I declared `var basis := camera.global_transform.basis` and Godot warned about shadowing. Renamed to `cam_basis`. Always avoid `basis`/`transform`/`position`/`rotation`/`scale`/`name` as local variable names on Node3D scripts — they all shadow base properties.
- **MCP `execute_game_script` doesn't support `await`**: the wrapper isn't async. Tests that need to wait a frame have to drop the await and just use the existing scene state.
- **GDScript class instances via `Script.new()`**: `BAT_SCRIPT.new()` and `AMMO_CRATE_SCRIPT.new()` work because the script's `extends Area3D` line drives the type. The returned object IS an Area3D with the script attached — no need for a .tscn file when visuals are simple enough to build in `_ready()`.

## Combat feel pass (session 2026-04-26)

- **Double jump**: `PlayerController.max_jumps = 2`. `_jumps_used` resets when `is_on_floor()`. Each press uses full `jump_velocity = 7.0` so peak ≈ 2× normal — high enough to reach the 3.2m platform tops with margin.
- **Variable jump height**: on `is_action_just_released("jump")` with `velocity.y > 0`, multiply velocity.y by `jump_cut_multiplier = 0.5`. Tap → small hop, hold → full jump. Applies to both jumps in the double-jump sequence.
- **Jump tuning**: `jump_velocity = 8.57` (= 7.0 × √1.5) so each peak is 1.5× what it was before. Single held peak ≈ 1.67m, double held peak ≈ 3.33m — just clears the 3.2m floating platform tops.
- **Melee (V)**: `_melee()` does a `PhysicsShapeQueryParameters3D` sphere overlap (radius 0.6) at `camera + forward * 1.0`. Excludes self, dedupes colliders, calls `take_damage(40)` on each. 1.0s cooldown via `_melee_timer`. Visual is a short light-blue tracer from the camera to the hit point. Input action `melee` bound to V key, added via `set_input_action` MCP.
- **Player damage feedback**: `take_damage` signature is now `(amount, source_pos := Vector3.ZERO)` — turret passes its `global_position`. Player gets a 6 m/s velocity bump in the (player − source) direction, and a `_knockback_timer = 0.18s` lockout so WASD doesn't clobber the impulse on the very next physics tick. `damaged(amount, source_pos)` signal fires; `fight_phase.gd` bumps `DamageFlash.color.a` to 0.45 and decays it at 2.5/s in `_process`.
- **Enemy damage feedback**: Turret duplicates its body+eye materials in `_ready` (so flashes don't leak across instances). On hit: `_hit_flash_timer = 0.12s` lerps both materials toward white. Damage number spawned 2.4m above turret via `damage_number.gd` (Label3D, billboard, fixed_size, rises 1.6 m/s, fades over 0.9s).
- **Wreckage on death**: turret is NOT freed. `_become_wreckage()` swaps body to dark gray (no emission), kills the eye glow, tilts the body via `rotation`. `_dead` already short-circuits `_physics_process`, and the collider is untouched, so the wreckage stays as cover. The shared `EnemyTurret._enemies` "alive" check in fight_phase uses `e.hp > 0` so wreckage doesn't keep the fight from ending.

## Multi-turret rooms (session 2026-04-26)

- Each `RoomShape` now has `enemy_spawn_candidates: Array[Vector2i]` (curated 7-8 cells per room). Legacy `enemy_spawn_cell` is kept as fallback inside `candidate_enemy_spawns()`.
- `GameState._roll_enemy_spawns(room)` picks a `randi_range(1, 3)` random subset of the in-room candidates (excluding `player_spawn_cell`). Result stored in `GameState.current_enemy_spawns` and refreshed every `start_card_phase()`.
- `fight_phase.gd._spawn_enemies()` instantiates one `EnemyTurret` per spawn cell, tracks them in `_enemies`. `_on_enemy_died` walks the array and only triggers `end_fight_phase()` when no turret has hp > 0. UI HP label is now "Turrets: N / M alive".
- `card_phase.gd._apply_room()` flags spawn cells via `cell.set_enemy_spawn(true)` and shows them with a red-tinted stylebox + "E" marker. `_refresh_queue_view()` repaints E on cells without queued mods; queue glyph wins if both apply.
- Spawn cells are NOT excluded from `_is_cell_playable` — you can still drop a wall on a turret spawn (and it'll spawn the wall on top of the turret in the 3D arena). Same trade-off as before; revisit if it stops being funny.

## Telegraphed turret combat (session 2026-04-25, third pass)

- Two-state turret loop: `COOLDOWN` (0.5s breather) → `CHARGING` (1.5s charge with thin warning beam) → fire. Charge time exposed as `charge_time` export so it can be tuned.
- Aim is a clamped yaw lerp around Y at `aim_speed = 0.5 rad/s` (~29°/s). Player at `speed = 8` m/s (bumped from 6) outpaces tracking at typical 6-10m engagement ranges (verified by sim: 1.5s sidestep at 10m → 7° off-aim ≈ 2m miss; at 6m → 20° off-aim ≈ 5m miss). Aim damping persists through both states.
- Damage check at fire time uses a raycast along the turret's *current* forward (`-global_transform.basis.z`), not the player's position. Cover during charge blocks the ray; out-running the aim makes the shot miss visually too. Visual ray excludes the player so the beam continues past them and ends on the wall behind, which keeps the player camera from being engulfed by the beam volume.
- Warning beam: 0.04-thick box, alpha lerps 0.25→0.65 and emission 0.6→3.0 over the charge so it visibly "powers up". Color `(1.0, 0.3, 0.3)`.
- Damaging shot: reuses `tracer.gd` with `thickness=0.25, lifetime=0.25s, energy=6.0`. Visually distinct from the player's thin yellow tracer.
- Helper `EnemyTurret._raycast_aim(exclude_player: bool)` consolidates the two ray variants (visual vs damage).
- Yaw bug fix: my first pass used `atan2(diff.x, -diff.z)`, which has a sign error on x — the turret rotated the wrong way. Default Node3D forward is `(0, 0, -1)`; after yaw θ, forward is `(-sin θ, 0, -cos θ)`, so the correct formula is `atan2(-diff.x, -diff.z)`. Same bug existed in `fight_phase.gd._spawn_player()` for the player's initial facing (masked by mouse-look). Both fixed and verified by simulating the player at the four cardinal positions.
- Dodge balance: `player.speed` 6→8, `aim_speed` 1.5→0.5. With the original 1.5 rad/s, perpendicular sidestep was impossible beyond ~4m range; the new pair makes "rush in close + circle strafe" the intended counter to the turret.

## Variable room shapes (session 2026-04-25, second pass)

- `RoomShape` resource picked at random each card phase from `GameState.ROOM_PATHS`. Validation: `GameState._is_cell_playable(cell)` rejects out-of-bounds, void, or already-occupied cells.
- Card phase: all 225 cells built once; `_apply_room()` toggles each cell's `is_void` flag. Void cells use a near-black "void" stylebox, switch `mouse_filter = IGNORE`, and `_can_drop_data` returns false.
- Fight phase floor: one `StaticBody3D` named `Floor` with a CollisionShape3D + MeshInstance3D pair per valid cell (shared `BoxShape3D`/`BoxMesh`/material). One wall body named `Walls` with one segment per boundary edge whose neighbor is invalid (covers perimeter and L/notch interior corners).
- `CELL_SIZE = 2.0`, arena half-extents = `GRID * CELL / 2 = 15`. Cell-to-world: `((x + 0.5) * 2 - 15, 0, (y + 0.5) * 2 - 15)`.
- Modifier sizes (3-unit platform, 2.5×0.4 cover) were left at their pre-refactor values; they now extend beyond their assigned cell. Visually fine but expect overlap if the player places two structures in adjacent cells.
- Spawn-cell collisions are NOT excluded from `_is_cell_playable` — the player can drop a modifier directly on the enemy or their own spawn cell. Intentional for now; revisit if it's annoying.

## Targeted card placement (session 2026-04-25)

- Each grid cell is a `GridCell` Panel with its own `_can_drop_data` / `_drop_data`. Drop emits `cell_drop_requested(cell_pos, hand_index)` → `card_phase.gd._on_cell_drop()` → `GameState.play_card_at(idx, anchor)`.
- `GameState.play_card_at(idx, anchor)` validates idx, energy, in-bounds, unoccupied, then anchors first cell to `anchor`. For multi-cell cards (`effect_amount > 1`, e.g. ammo_crate=2) the remaining cells use the existing `_pick_random_empty_cell()` fallback.
- `GameState.play_card(idx)` is preserved as a random-anchor convenience that picks a random empty cell and forwards to `play_card_at` — useful from `execute_game_script` for tests since the MCP can't trigger real drag events.
- Drag visual feedback: `card_phase.gd._notification(NOTIFICATION_DRAG_BEGIN/END)` calls `set_drag_active()` on every cell. Cells swap stylebox: empty=green, hovered-empty=bright green, occupied=red. Hover state driven by `mouse_entered`/`mouse_exited`.
- `play_zone.gd` no longer has drop callbacks — drops only land on cells. Dropping in the play zone outside any cell silently rejects.
- Grid layout bug fix: previous `card_phase.tscn` had an empty floating `MarginContainer` and the `Grid` as siblings under `PreviewPanel`. Restructured to nest `Grid` inside `GridMargin`, and cells now use `SIZE_EXPAND_FILL` so they fill the AspectRatioContainer.

## Possible next mechanics (not yet chosen)

User picks the order; these are the candidates still open after the snapshot batch landed:

1. **More cards** — explicitly the next thing the user wants to work on. Awaiting card ideas.
2. **Card art slots populated** — placeholder shapes per effect type so cards visually distinguish themselves beyond their color/text.
3. **Map / run structure** — Slay-the-Spire-style node graph between encounters. Reward phase exists; map does not.
4. **Run end / death state** — currently if you die, `save_player_stats` restores you to max HP for the next fight. Real death/run-restart UI is missing.
5. **More enemy variety** — only turret + bat. A melee charger, a sniper, a flying ranged type, etc.
6. **Boss encounters** — would slot naturally into the wave system as a special wave-3 spawn.
7. **Card synergies / keyword tags** — e.g. cards that buff each other, conditional rarity, etc.

Already done from older versions of this list: real ammo system, multiple enemies, encounter rewards.

## File map quick reference

```
testcardgameproject/
├── CLAUDE.md                       ← this file
├── project.godot
├── .claude/settings.local.json     ← MCP allowlist
├── .gitignore
├── scenes/
│   ├── main.tscn
│   ├── card_phase.tscn
│   ├── card.tscn
│   ├── fight_phase.tscn
│   ├── enemy_turret.tscn
│   ├── player.tscn
│   ├── jump_pad.tscn
│   └── health_pack.tscn
├── scripts/
│   ├── game_state.gd                 (autoload)
│   ├── card_data.gd                  (Resource: rarity, shape_mode, effect)
│   ├── room_shape.gd                 (Resource: ASCII layout + heights)
│   ├── main.gd                       (3-phase swapper)
│   ├── card_phase.gd                 (grid, hand, line-card preview, dev panel, deck viewer)
│   ├── card.gd                       (drag source CardView)
│   ├── grid_cell.gd                  (drop target Panel)
│   ├── play_zone.gd                  (background only)
│   ├── reward_phase.gd               (3-card pick / remove / skip)
│   ├── player_stats_hud.gd           (reusable HP/ammo bar)
│   ├── fight_phase.gd                (arena build, wave loop, UI signals)
│   ├── player_controller.gd          (movement: walk/jump/dash/wallrun/grapple, combat: rifle/shotgun/melee)
│   ├── enemy_turret.gd               (yaw+pitch aim, charge → fire, friendly mode)
│   ├── enemy_bat.gd                  (swooper w/ attack cooldown, friendly mode)
│   ├── ammo_crate.gd                 (Area3D, 3 type variants)
│   ├── explosive_barrel.gd           (1-HP AOE)
│   ├── time_slow_bubble.gd           (Area3D, applies slow ±1)
│   ├── grappling_hook_anchor.gd      (StaticBody3D, group "grapple_anchor")
│   ├── decoy_player.gd               (StaticBody3D, group "decoy")
│   ├── tracer.gd                     (hitscan beam, Tween fade)
│   ├── melee_slash.gd                (procedural arc mesh, Tween fade)
│   ├── impact_effect.gd              (impact puff, Tween scale+fade)
│   ├── damage_number.gd              (billboard Label3D, Tween rise+fade)
│   ├── jump_pad.gd
│   └── health_pack.gd
└── resources/
    ├── cards/
    │   ├── jump_pad.tres
    │   ├── platform.tres                  (LINE, cell_count=3)
    │   ├── health_pack.tres
    │   ├── cover.tres                     (LINE, cell_count=3)
    │   ├── ammo_crate.tres
    │   ├── explosive_barrel.tres
    │   ├── time_slow_bubble.tres
    │   ├── grappling_hook.tres
    │   ├── decoy_player.tres
    │   └── enemy_converter.tres
    └── rooms/
        ├── square.tres                    (15×15)
        ├── wide_hall.tres                 (15×15)
        ├── l_shape.tres                   (15×15)
        ├── plus_shape.tres                (15×15)
        ├── notched.tres                   (15×15)
        ├── arena_20.tres                  (20×20)
        ├── corridors.tres                 (30×12)
        └── stadium.tres                   (30×30)
```
