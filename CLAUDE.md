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

- **Autoload `GameState`** (`scripts/game_state.gd`) owns all run state: deck, hand, discard, energy, queued modifiers, phase enum, occupied grid cells, **current room**. Emits `hand_changed`, `energy_changed`, `queue_changed`, `phase_changed`, `room_changed`. `GRID_W = GRID_H = 15`.
- **`Main`** (`scripts/main.gd`, scene `scenes/main.tscn`) listens to `phase_changed` and swaps in the card_phase or fight_phase scene instance.
- **Cards are Resources** (`extends Resource`, `class_name CardData`). Stored in `resources/cards/*.tres`. Effect kind is an enum; `effect_amount` is generic.
- **Rooms are Resources** (`extends Resource`, `class_name RoomShape`). Stored in `resources/rooms/*.tres`. ASCII `layout` field (`#` valid, `.` void) defines a 15×15 floor mask, plus `player_spawn_cell` and `enemy_spawn_cell` (`Vector2i`). At each `start_card_phase()` GameState picks one at random.

### Files (scripts)

| File | Role |
|---|---|
| `scripts/game_state.gd` | Autoload singleton — deck/hand/discard, energy, queued mods, phase, grid occupancy, current_room. HAND_SIZE=5, GRID_W=GRID_H=15, max_energy=3. Loads room pool from `ROOM_PATHS` and picks one at random per card phase. |
| `scripts/room_shape.gd` | `RoomShape` Resource. 15×15 ASCII `layout` (`#` valid, `.` void) with `player_spawn_cell` / `enemy_spawn_cell`. `valid_cells()` and `is_valid(cell)` cached on first call. |
| `scripts/card_data.gd` | `CardData` Resource class. `enum EffectType { JUMP_PAD, PLATFORM, HEALTH_PACK, COVER, AMMO_CRATE }`. |
| `scripts/main.gd` | Phase swapper. |
| `scripts/card_phase.gd` | Card-phase Control. Builds 5×5 grid out of `GridCell` instances, refreshes hand, paints queued mod glyphs, broadcasts drag begin/end to cells, Start Fight button. Grid path: `$Layout/PlayZone/Inner/PreviewAspect/PreviewPanel/GridMargin/Grid`. |
| `scripts/card.gd` | `CardView`. PanelContainer with drag. Recursively sets child `mouse_filter = IGNORE` so drag fires from anywhere on the card. |
| `scripts/grid_cell.gd` | `GridCell` (Panel). One drop target per grid cell. Stylebox swaps for idle / empty-drag / hover / occupied / occupied-drag. Emits `cell_drop_requested(cell_pos, hand_index)` on drop. |
| `scripts/play_zone.gd` | Background panel only — no drop logic. Drops land on `GridCell` instances. |
| `scripts/fight_phase.gd` | Fight-phase controller. Builds floor + walls procedurally from `GameState.current_room` (one floor tile per valid cell, one wall segment per boundary edge with an invalid neighbor). `CELL_SIZE = 2.0`, arena = 30×30 max. Spawns player at `room.player_spawn_cell`, enemy at `room.enemy_spawn_cell`, faces player at the enemy via atan2. |
| `scripts/player_controller.gd` | `PlayerController` (`CharacterBody3D`). WASD + mouse look + Esc toggle + jump + LMB hitscan. Spawns yellow tracer. `damage_per_shot=20`, `max_hp=100`. |
| `scripts/enemy_turret.gd` | `EnemyTurret` (`StaticBody3D`). State machine COOLDOWN(0.5s) → CHARGING(1.5s with thin warning beam) → fire damaging shot in current aim direction → COOLDOWN. Yaw lerps toward player at `aim_speed=1.5 rad/s` so dodging sideways outpaces the track. Damage roll uses turret's current facing at fire time, so cover or dodging during the charge actually saves the player. `max_hp=50`, `damage=12`, `sight_range=30`. |
| `scripts/tracer.gd` | Hitscan visual. Box mesh between two world points, fades over `lifetime` (default 0.08). `setup(from, to, color, thickness?, lifetime?, energy?)` — defaults match the original thin player tracer. Turret damaging shot uses thicker (0.25), longer (0.25s), brighter (energy 6) variant. |
| `scripts/jump_pad.gd` | Area3D, sets `body.velocity.y = 14` on entry. |
| `scripts/health_pack.gd` | Area3D, calls `body.heal(30)` then `queue_free()`. |

### Files (scenes & resources)

- `scenes/main.tscn` — root scene. Contains `Main` node + UI layer. Set as project main scene.
- `scenes/card_phase.tscn` — Control. Layout: TopBar (Energy/Deck/Discard/Queue labels) → PlayZone (visual only) → HandPanel (centered HBoxContainer) → BottomBar (StartFightButton). Grid lives at `PlayZone/Inner/PreviewAspect/PreviewPanel/GridMargin/Grid`; cells are added programmatically in `card_phase.gd._build_grid()`.
- `scenes/card.tscn` — PanelContainer 140×200. Header has CostLabel + TitleLabel (left-aligned, `font_size=11`, ellipsis trim). ArtRect with placeholder ColorRect. EffectLabel + DescLabel.
- `scenes/fight_phase.tscn` — Node3D. Sun + WorldEnvironment, ModifiersRoot, SpawnRoot, UI CanvasLayer (HpLabel, EnemyHpLabel, StatusLabel, Crosshair). The `Arena` node (Floor + Walls) is built procedurally in `_ready()` from the current room shape.
- `scenes/jump_pad.tscn`, `scenes/health_pack.tscn` — modifier scenes.
- `resources/cards/*.tres` — 5 cards: jump_pad, platform, health_pack, cover, ammo_crate. Starter deck (in `game_state.gd`): 2× jump_pad, 3× platform, 1× health_pack, 2× cover, 2× ammo_crate.
- `resources/rooms/*.tres` — 5 starter rooms: `square` (full 15×15), `wide_hall` (E-W corridor 15×5), `l_shape` (L-bend, top-right corner cut), `plus_shape` (cross), `notched` (15×15 with bottom-right 5×6 cut).

### Project settings

- Window: **maximized windowed** (`display/window/size/mode = 2`). Viewport 1920×1080. Stretch mode `canvas_items` / aspect `expand`.
- Autoload: `GameState="*res://scripts/game_state.gd"`.
- Input actions: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `shoot` (LMB).

## Known issues & quirks

- **Ammo Crate is inert** in fight phase. Card exists, queues a marker on the grid, doesn't do anything when spawned. Wire it up when we add a real ammo system.
- **Tracer visual was test-bumped to 0.5s during dev** — has been **reverted to 0.08s** as of this session end. Don't bump it for "verification" — capture frames at high rate or use a separate test.
- **Owner-tree timing trap (already fixed, but watch for it):** When building a scene via `execute_editor_script`, you must `add_child` a parent BEFORE setting `owner = ed` on its descendants. Setting owner first silently fails to pack children. This bit us when the player fell to y=-8638 because a missing collision wasn't packed.
- **Player default forward is -Z**, but turret is at +Z. `_spawn_player()` sets `_player.rotation.y = PI` so player faces enemy.
- **Yaw-from-direction formula:** Default Node3D forward is `(0, 0, -1)`. After yaw θ around Y, forward becomes `(-sin θ, 0, -cos θ)`. To face a target with delta `(dx, _, dz)`, use `atan2(-dx, -dz)` — *not* `atan2(dx, -dz)` (sign error on x flips left/right). Both `enemy_turret.gd._aim_at_player` and `fight_phase.gd._spawn_player` had this bug; both fixed. Verified with simulated player positions in all four cardinal directions.
- **`mouse_filter = STOP` on root + recursive `IGNORE` on descendants** is the load-bearing pattern that makes the whole card area draggable. Don't blindly add Control children without applying the same pattern.

## Pending / not yet done

- Telegraphed turret combat + yaw bugfix + dodge tuning (session 3) is uncommitted as of session end. Affects: `scripts/enemy_turret.gd`, `scripts/tracer.gd`, `scripts/fight_phase.gd`, `scripts/player_controller.gd`, `CLAUDE.md`.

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
