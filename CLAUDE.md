# testcardgameproject — Session Notes for Claude

This file is auto-loaded at the start of every session. It exists to bring you up to speed on what this project is, what's been built, and where we left off. Keep it current as work progresses.

## Project pitch

Single-player deckbuilding roguelike prototype in **Godot 4.6** (GL Compatibility renderer). The hook is a two-phase loop:

1. **Card phase** — drag cards from hand onto a play zone. Each card queues a 3D arena modifier (jump pad, platform, cover wall, health pack, ammo crate) into a random unused cell of a 5×5 grid preview. Energy gates plays.
2. **Fight phase** — first-person shooter in a 20×20 arena. The 5×5 grid maps to world cells; queued modifiers spawn as real 3D props. Player vs. one stationary enemy turret with hitscan combat.

Loop today: card → fight → card → fight (no rewards, no map, no run structure yet — those are deferred).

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

- **Autoload `GameState`** (`scripts/game_state.gd`) owns all run state: deck, hand, discard, energy, queued modifiers, phase enum, occupied grid cells, **current room**, **current turret spawns**, **current bat spawns**. Emits `hand_changed`, `energy_changed`, `queue_changed`, `phase_changed`, `room_changed`. **Grid dimensions are now per-room** — there is no global `GRID_W`/`GRID_H` constant; each `RoomShape` reports its own `width()` and `height()` (capped at `MAX_GRID_W = MAX_GRID_H = 50`). `MIN/MAX_TURRETS = 1/3`, `MIN/MAX_BATS = 1/6`. Each card phase rolls one of three encounter compositions: turrets only / bats only / both.
- **`Main`** (`scripts/main.gd`, scene `scenes/main.tscn`) listens to `phase_changed` and swaps in the card_phase or fight_phase scene instance.
- **Cards are Resources** (`extends Resource`, `class_name CardData`). Stored in `resources/cards/*.tres`. Effect kind is an enum; `effect_amount` is generic.
- **Rooms are Resources** (`extends Resource`, `class_name RoomShape`). Stored in `resources/rooms/*.tres`. ASCII `layout` field encodes shape, dimensions, AND per-cell **height**: `.` = void, `0` or `#` = floor h=0, `1` = floor h=1, `2` = floor h=2 (capped by `MAX_CELL_HEIGHT = 2`). The room's `width()`/`height()` come from the layout — count of chars per row × number of rows (trailing blank lines trimmed), capped at `MAX_GRID_W`/`MAX_GRID_H = 50`. Also has `player_spawn_cell`, `enemy_spawn_cell` (legacy single fallback) and `enemy_spawn_candidates: Array[Vector2i]`. `cell_height(cell)` and `max_height()` cached on first call. At each `start_card_phase()` GameState picks a room and rolls turret + bat spawn cells from its candidates (excluding the player spawn).

### Files (scripts)

| File | Role |
|---|---|
| `scripts/game_state.gd` | Autoload singleton — deck/hand/discard, energy, queued mods, phase, grid occupancy, current_room, current_enemy_spawns, current_bat_spawns. HAND_SIZE=5, max_energy=3, MIN/MAX_TURRETS=1/3, MIN/MAX_BATS=1/6. Loads room pool, picks one at random per card phase, then `_roll_spawns()` does a 3-way roll (turrets only / bats only / both) and samples non-overlapping cells from `candidate_enemy_spawns()`. **No grid-size constants here** — relies on `current_room.width()`/`height()` for cell validity. |
| `scripts/room_shape.gd` | `RoomShape` Resource. ASCII `layout` encodes shape, dimensions, and height — `.` = void, `0` / `#` = h=0, `1` = h=1, `2` = h=2 (cap `MAX_CELL_HEIGHT = 2`). `width()` and `height()` are inferred from the layout itself (longest row × non-empty rows, capped by `MAX_GRID_W = MAX_GRID_H = 50`). `valid_cells()`/`is_valid(cell)`/`cell_height(cell)`/`max_height()` cached on first call. Trailing blank layout lines are trimmed automatically so a stray newline at the end of `.tres` doesn't add a phantom row. |
| `scripts/card_data.gd` | `CardData` Resource class. `enum EffectType { JUMP_PAD, PLATFORM, HEALTH_PACK, COVER, AMMO_CRATE }`. |
| `scripts/main.gd` | Phase swapper. |
| `scripts/card_phase.gd` | Card-phase Control. **Rebuilds the grid every time the room changes** — `_apply_room()` calls `_rebuild_grid_for(room)` which reads `room.width()`/`height()`, sets `grid.columns`, sets `PreviewAspect.ratio = w/h` so the preview panel matches the room's aspect, and adds one `GridCell` per cell. Marker font scales down for larger grids (`_marker_font_size_for(max_dim)`: 18→14→10→8 at thresholds 16/22/32). `_grid_by_pos: Dictionary[Vector2i, GridCell]` is used for cell lookup so neither `_refresh_queue_view()` nor any other path needs row-major index math. Paints queued mod glyphs, enemy-spawn "E", bat-spawn "v", player-spawn "P". |
| `scripts/card.gd` | `CardView`. PanelContainer with drag. Recursively sets child `mouse_filter = IGNORE` so drag fires from anywhere on the card. |
| `scripts/grid_cell.gd` | `GridCell` (Panel). One drop target per grid cell. Styles: idle / empty-drag / hover / occupied / occupied-drag / void / enemy-spawn (red) / bat-spawn (orange) / player-spawn (green) plus drag variants. `set_height(value)` sets `modulate = Color(1 + 0.28*h, ...)` so raised cells glow brighter. Emits `cell_drop_requested(cell_pos, hand_index)` on drop. |
| `scripts/play_zone.gd` | Background panel only — no drop logic. Drops land on `GridCell` instances. |
| `scripts/fight_phase.gd` | Fight-phase controller. `CELL_SIZE = 2.0`, `STEP_HEIGHT = 1.2`. **Arena dimensions are dynamic** — `_build_arena()` reads `room.width()`/`height()` and sets `_arena_half_x = w * CELL/2`, `_arena_half_z = h * CELL/2`, used by `_cell_xz()`. So a 30×30 stadium is 60m×60m, a 15×15 room is 30m×30m, etc. `_build_floor()` creates one box per valid cell extending from `FLOOR_BOTTOM_Y = -1.0` up to `cell_height * STEP_HEIGHT`, so the side faces of taller cells form natural step walls; tints lerp slightly lighter with height. `_build_walls()` scales perimeter wall height to `max(4.0, max_h * 1.2 + 6.5)` so a double jump from the tallest platform can't escape. `_cell_to_world(cell)` returns the cell-top y; player, turret, modifier spawns all reuse it. `_spawn_bats()` spawns each bat at `_cell_xz(cell) + Vector3(0, max_h*STEP + 6.0, 0)`. UI label shows "Turrets: N / M   Bats: N / M". `_on_enemy_died` walks both `_turrets` and `_bats` (using `is_instance_valid` for bats since they queue_free) to decide when to end the fight. |
| `scripts/player_controller.gd` | `PlayerController` (`CharacterBody3D`). WASD + mouse look + Esc toggle + jump + LMB rifle + RMB shotgun + V melee. `max_jumps=2` (double jump, refreshes on landing), `jump_velocity=8.57`, `jump_cut_multiplier=0.5` (release jump early for short-hop). `_fire_rifle()` is held-to-fire with `rifle_cooldown=0.15s`, `rifle_damage=20`, costs 1 rifle ammo. `_fire_shotgun()` is held-to-fire with `shotgun_cooldown=0.6s`, fires `shotgun_pellets=8` independent hitscans in a `shotgun_half_angle_deg=10°` cone, each pellet does `shotgun_damage_per_pellet=10` and spawns its own orange tracer; costs 1 shotgun ammo. Both raycasts set `collide_with_areas = true` so bats (Area3D) get hit. Ammo: `rifle_ammo` starts 30 / max 60, `shotgun_ammo` starts 8 / max 16; `add_ammo(rifle, shotgun)` clamps and emits `ammo_changed`. Melee = forward sphere overlap (range=1.0, radius=0.6) for 40 dmg, 1s cooldown, light-blue tracer. `take_damage(amount, source_pos)` applies a 6 m/s knockback + 0.18s WASD lockout. `max_hp=100`. |
| `scripts/enemy_turret.gd` | `EnemyTurret` (`StaticBody3D`). State machine COOLDOWN(0.5s) → CHARGING(1.5s with thin warning beam) → fire damaging shot in current aim direction → COOLDOWN. Yaw lerps toward player at `aim_speed=0.5 rad/s` so dodging sideways outpaces the track. **Yaw-only — no pitch aim**, so a turret on h=2 firing at a player on h=0 (or vice versa) shoots over/under the target. Emergent vertical advantage; revisit if it becomes a problem. Damage roll uses turret's current facing at fire time. `max_hp=50`, `damage=12`, `sight_range=30`. |
| `scripts/enemy_bat.gd` | `EnemyBat` (`Area3D`). Builds its own collider + dark sphere + glowing red eyes in `_ready`. Homes toward `_player.global_position` (no Y offset) at `speed=6.0` (player runs 8 m/s — kiteable). HP=1, dies to any pellet/bullet/melee. **Kamikaze trigger is proximity-based**: when `dist <= contact_radius (1.2m)` the bat calls `_kamikaze()` which damages the player and self-destructs. `body_entered` is a backup trigger — both paths funnel through `_kamikaze()`. Proximity is the load-bearing path because Area3D + capsule collisions can leave the bat hovering inside the player's hitbox without firing `body_entered` reliably. Phases through walls/floors (Area3D, no physics) — fine because they spawn high inside the arena and home toward the player who's also inside; the proximity check guarantees they always die on contact regardless of geometry. Damage numbers are orange. |
| `scripts/ammo_crate.gd` | `AmmoCrate` (`Area3D`). `crate_type` is one of `TYPE_RIFLE` (yellow, +12 rifle), `TYPE_SHOTGUN` (red, +4 shotgun), or `TYPE_BOTH` (orange, +6 rifle / +2 shotgun). Type is rolled per crate at spawn time in `fight_phase._spawn_one()` (`randi() % 3`), so a single Resupply card can drop one of each. Pickup calls `body.add_ammo(...)` then `queue_free()`. |
| `scripts/tracer.gd` | Hitscan visual. Box mesh between two world points, fades over `lifetime` (default 0.08). `setup(from, to, color, thickness?, lifetime?, energy?)`. Rifle = thin yellow (defaults). Shotgun pellets = orange, slightly thicker. Turret damaging shot = thick red. Melee = light-blue. |
| `scripts/damage_number.gd` | Floating damage indicator. `setup(amount, world_pos, color?)` spawns a billboard `Label3D` that rises and fades over 0.9s, then queue_frees. |
| `scripts/jump_pad.gd` | Area3D, sets `body.velocity.y = 14` on entry. |
| `scripts/health_pack.gd` | Area3D, calls `body.heal(30)` then `queue_free()`. |

### Files (scenes & resources)

- `scenes/main.tscn` — root scene. Contains `Main` node + UI layer. Set as project main scene.
- `scenes/card_phase.tscn` — Control. Layout: TopBar (Energy/Deck/Discard/Queue labels) → PlayZone (visual only) → HandPanel (centered HBoxContainer) → BottomBar (StartFightButton). Grid lives at `PlayZone/Inner/PreviewAspect/PreviewPanel/GridMargin/Grid`; cells are added programmatically in `card_phase.gd._build_grid()`.
- `scenes/card.tscn` — PanelContainer 140×200. Header has CostLabel + TitleLabel (left-aligned, `font_size=11`, ellipsis trim). ArtRect with placeholder ColorRect. EffectLabel + DescLabel.
- `scenes/fight_phase.tscn` — Node3D. Sun + WorldEnvironment, ModifiersRoot, SpawnRoot, UI CanvasLayer (DamageFlash full-screen ColorRect, HpLabel, EnemyHpLabel, StatusLabel, Crosshair, **AmmoPanel** with RifleLabel/RifleBar/ShotgunLabel/ShotgunBar bottom-right). `fight_phase.gd` listens to `player.damaged` and bumps `DamageFlash.color.a` to `FLASH_PEAK=0.45`, then `_process` decays it at `FLASH_DECAY=2.5`/s. The `Arena` node (Floor + Walls) is built procedurally in `_ready()` from the current room shape, with per-cell heights from `RoomShape.cell_height()`.
- `scenes/jump_pad.tscn`, `scenes/health_pack.tscn` — modifier scenes. (Bats and ammo crates have no .tscn — `enemy_bat.gd` and `ammo_crate.gd` build their own visuals/colliders in `_ready` and are spawned via `Script.new()`.)
- `resources/cards/*.tres` — 5 cards: jump_pad, platform, health_pack, cover, ammo_crate. Starter deck (in `game_state.gd`): 2× jump_pad, 3× platform, 1× health_pack, 2× cover, 2× ammo_crate.
- `resources/rooms/*.tres` — 8 starter rooms.
  - **15×15** (close-quarters set): `square` (open arena with a stepped pyramid in the center: ring of h=1 around a 3×3 h=2 plateau), `wide_hall` (corridor with a h=1 cover block and a h=2 cover block on opposite sides), `l_shape` (h=1 plateau in the top arm, h=2 cover in the bottom corridor), `plus_shape` (cross with stepped pyramid where the arms meet — single h=2 cell at center), `notched` (mostly flat with a stepped 3×3 platform in the L's inside corner).
  - **20×20+** (larger set, added 2026-04-27): `arena_20` (20×20 open arena with four 4×4 stepped pyramids in the corners, player spawns at center), `corridors` (30×12 long hall with three 4×4 raised pillars marching down the middle), `stadium` (30×30 large open arena with a single big stepped pyramid in the center — 12×12 h=1 ring, 8×8 h=2 plateau).

### Project settings

- Window: **maximized windowed** (`display/window/size/mode = 2`). Viewport 1920×1080. Stretch mode `canvas_items` / aspect `expand`.
- Autoload: `GameState="*res://scripts/game_state.gd"`.
- Input actions: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `shoot` (LMB rifle), `shotgun` (RMB), `melee` (V).

## Known issues & quirks

- **Turret aim is yaw-only.** With vertical terrain a turret on a high cell shooting at a player on a low cell (or vice versa) will overshoot or undershoot. Currently emergent gameplay (high ground is safe from low turrets, low cover hides you from high turrets); revisit with pitch aim if it becomes too dominant.
- **Bats phase through walls/floors** because they're `Area3D` (no physics body). Fine in practice — they spawn high inside the arena and home toward the player who's also inside; they never have reason to fly outward.
- **Tracer visual was test-bumped to 0.5s during dev** — has been **reverted to 0.08s** as of this session end. Don't bump it for "verification" — capture frames at high rate or use a separate test.
- **Owner-tree timing trap (already fixed, but watch for it):** When building a scene via `execute_editor_script`, you must `add_child` a parent BEFORE setting `owner = ed` on its descendants. Setting owner first silently fails to pack children. This bit us when the player fell to y=-8638 because a missing collision wasn't packed.
- **Player default forward is -Z**, but turret is at +Z. `_spawn_player()` sets `_player.rotation.y = PI` so player faces enemy.
- **Yaw-from-direction formula:** Default Node3D forward is `(0, 0, -1)`. After yaw θ around Y, forward becomes `(-sin θ, 0, -cos θ)`. To face a target with delta `(dx, _, dz)`, use `atan2(-dx, -dz)` — *not* `atan2(dx, -dz)` (sign error on x flips left/right). Both `enemy_turret.gd._aim_at_player` and `fight_phase.gd._spawn_player` had this bug; both fixed. Verified with simulated player positions in all four cardinal directions.
- **`mouse_filter = STOP` on root + recursive `IGNORE` on descendants** is the load-bearing pattern that makes the whole card area draggable. Don't blindly add Control children without applying the same pattern.

## Pending / not yet done

- Nothing in flight as of session end — variable grid sizes, three new larger rooms, and the bat-stuck fix are committed.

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

User picks the order; these are the candidates I've already considered:

1. **Real ammo system** — Ammo Crate becomes meaningful. Player gets a magazine + reload, picks up ammo from spawned crates.
2. **Multiple enemies + arena variety** — more than one turret, maybe a melee/charger type.
3. **Encounter rewards & deckbuilding loop** — between fights, offer card picks. Lays foundation for the actual roguelike run.
4. **Card art slots populated** — placeholder shapes per effect type so cards visually distinguish themselves.
5. **Map / run structure** — Slay-the-Spire-style node graph between encounters.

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
│   ├── jump_pad.tscn
│   └── health_pack.tscn
├── scripts/
│   ├── game_state.gd       (autoload)
│   ├── card_data.gd
│   ├── main.gd
│   ├── card_phase.gd
│   ├── card.gd
│   ├── grid_cell.gd
│   ├── play_zone.gd
│   ├── fight_phase.gd
│   ├── player_controller.gd
│   ├── enemy_turret.gd
│   ├── tracer.gd
│   ├── jump_pad.gd
│   ├── health_pack.gd
│   └── room_shape.gd
└── resources/
    ├── cards/
    │   ├── jump_pad.tres
    │   ├── platform.tres
    │   ├── health_pack.tres
    │   ├── cover.tres
    │   └── ammo_crate.tres
    └── rooms/
        ├── square.tres
        ├── wide_hall.tres
        ├── l_shape.tres
        ├── plus_shape.tres
        └── notched.tres
```
