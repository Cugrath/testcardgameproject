# Archideck — Session Notes for Claude

Auto-loaded each session. Keep current as work progresses.

## Pitch

Single-player deckbuilding roguelike prototype in **Godot 4.6** (GL Compatibility renderer). The game is a **run** — Slay-the-Spire-style branching node map across **3 acts**. Per-node beats:

1. **Card phase** (FIGHT/ELITE/BOSS only) — drag cards onto a room preview grid. Each queues a 3D arena modifier into one or more cells. LINE cards (`shape_mode = LINE`) anchor at the dragged cell and rotate via mouse-wheel during drag (8 compass dirs). **Cards cost dollars (paid from gold)**. **Cards stay in hand on play** — the player can replay the same card as many times as they can afford in a single card phase, paying the cost each time. The whole hand discards and a fresh draw of `HAND_SIZE + hand_size_bonus` happens at the *start* of the next card phase (auto-reshuffles `discard_pile` when `draw_pile` is empty). Undo refunds gold + pops the queued modifier. The card phase has **wave tabs** (Wave 1 / Wave 2 / Wave 3 …) so the player can pick which wave each card plays out in; mods placed for a wave spawn at the *start* of that wave during the fight.
2. **Fight phase** — FPS in a procedural arena. Player vs. 1–N turrets/bats/crawlers across **2–3 waves** (boss fights are one custom enemy). Combat: rifle, shotgun, melee, dash, double-jump, wall-run, grapple. HP/ammo carry over; gold rewarded per kill + per fight.
3. **Reward phase** — 3 randomized cards (boss reward forced rare-or-better) shown at **per-card random discounts** (25 / 33 / 50 / 75% off the shop price, rolled independently per card). Player can buy any/all they can afford in one visit, also remove a card for $50, **enter the 3D shop**, or continue to the map. Cards bought here count as deck additions; shop entry from this screen routes back through reward completion (so boss-reward → shop still triggers `advance_act`).

Other map nodes: **REST** (heal HP or refill ammo), **UPGRADE** (preview+confirm card upgrade), **PASSIVE** (pick 1 of 4 permanent run buffs). **Shop is no longer a map node** — it's accessed via a button on the reward screen after every fight. Boss clear → next act; clearing act 3 boss = run complete. Death = run failed.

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

- **Autoload `GameState`** (`scripts/game_state.gd`) owns *all* state — phase enum, draw/hand/discard piles, queued modifiers (tagged with `wave_index`), play history (for Undo), run state (gold, passives_owned, current_map, current_node, is_elite_fight, is_boss_fight, run_complete, current_act, dev_free_travel), per-fight spawns + waves, selected_wave_index, reward options, player stat carryover, per-fight weapon flags (`grenade_launcher_active`, `tesla_rifle_active`, `flamethrower_active`), passive multipliers (`electric_damage_mult`, `fire_damage_mult`). Phase enum (10): `INTRO, MAP, CARD, FIGHT, REWARD, UPGRADE, PASSIVE, REST, SHOP, GAME_OVER`. Boots into INTRO. `begin_run()` starts at act 1 with **gold = 200**; `advance_act()` regens map after boss clear or wins run if past `MAX_ACTS = 3`. Signals: `hand_changed, energy_changed, queue_changed, phase_changed, room_changed, player_stats_changed, map_changed, gold_changed, selected_wave_changed`. Constants: `HAND_SIZE = 5` (base draw count; sleight_of_hand passive boosts via `hand_size_bonus`), `RARITY_WEIGHTS = [10,5,2,1]`, `PASSIVE_OPTION_COUNT = 4`, `MAX_ACTS = 3`, `ACT_HP_MULT_PER_STEP = 1.4`, `ACT_SPEED_MULT_PER_STEP = 1.15` (compound), gold per-kill `[turret 30 / bat 15 / crawler 36 / elite +90 / boss 300]` + base 10/fight + boss base 100 + elite-fight ×2.0 mult, shop prices `CARD_PRICES = [50,90,140,200]`, `PASSIVE_PRICES = [80,130,200,280]`, `REMOVE_CARD_PRICE = 75`, `SHOP_HEAL_PRICE = 50` for `SHOP_HEAL_AMOUNT = 30`. Per-act tints: `act_arena_tint()` / `act_enemy_tint()` (act 1 white / act 2 blue-teal / act 3 purple-red).
- **`Main`** (`scripts/main.gd`, `scenes/main.tscn`) listens to `phase_changed`, swaps the active phase node. Card + Fight = .tscn-instanced. **Shop is script-only `Node3D`** (walkable 3D warehouse store with item-pickup shopping — see `shop_phase.gd` row in the file table). Every other phase (intro/map/reward/upgrade/passive/rest/game_over) is a script-only `Control` — `Main` builds a fresh `Control`, sets the script via `set_script`, adds it.
- **CardData** (Resource, `class_name CardData`) at `resources/cards/*.tres`. Fields: `cost`, `effect_type` (20-value enum kept as-is for index stability — many values are now dormant since the cards that used them were dropped), `effect_amount`, `rarity`, `shape_mode`, `cell_count`, `school` (`School` enum: `BASIC, CONSTRUCTION, DECOR, GARDENING, KITCHEN`), `upgraded_paths` (`Dictionary[int, String]` keyed by School int), `is_upgraded`. Helpers: `has_upgrades()`, `upgrade_path_for(school_int)`, static `school_name(s)`. The active `effect_type` values used by current cards are JUMP_PAD/PLATFORM/HEALTH_PACK/COVER/AMMO_CRATE; everything else is dormant (modifier scripts in `scripts/` still exist but no card spawns them — left in place for re-introduction when designing per-school decks).
- **RoomShape** (Resource) — ASCII `layout` encodes shape, dimensions, per-cell height (`.` void / `0` `#` h=0 / `1` h=1 / `2` h=2; cap `MAX_CELL_HEIGHT = 2`).
- **PassiveData** (Resource) at `resources/passives/*.tres`. `acquire_passive(p)` immediately mutates the relevant GameState field; `apply_to_player(player)` re-applies per-fight overlays (move_speed, melee/rifle dmg, dash cooldown, full-heal) when a fight starts.
- **RunMap** (Resource). `RunMap.generate(act)` returns a graph: `floors` (rolled), `nodes: Dict[Vector2i, NodeType]`, `edges: Dict[Vector2i, Array[Vector2i]]`, `columns` (instance var, was const). `NodeType { FIGHT, ELITE, REST, SHOP, UPGRADE, PASSIVE, BOSS }`. **`SHOP` is reserved for save/numbering stability but never generated** — shop access is offered as a button on the reward screen instead.

### Run loop

```
INTRO → (begin_run) → MAP →
  ├─ FIGHT/ELITE → CARD → FIGHT → REWARD ─┬─→ MAP
  │                                        └─→ SHOP → MAP    (Go to Shop button)
  ├─ BOSS        → CARD → FIGHT → REWARD ─┬─→ advance_act → MAP (act+1) | GAME_OVER
  │                                        └─→ SHOP → advance_act → MAP (act+1) | GAME_OVER
  ├─ UPGRADE / PASSIVE / REST → MAP
Player death in fight → GAME_OVER (failed)
GAME_OVER → INTRO
```

`enter_map_node(pos)` is the dispatcher: validates reachability (floor 0 if no current_node, else neighbor of current; **bypassed if `dev_free_travel`**), sets `pending_node_type` + elite/boss flags, calls `start_*_phase()`. Side phases call `complete_side_phase()` to return to MAP. `complete_reward_phase()` routes to `advance_act()` if `is_boss_fight`, else MAP. Shop entry from reward arms `pending_reward_completion` so `complete_side_phase()` hands off to `complete_reward_phase()` instead of going straight to map (preserves the boss act-advance).

Modified StS draw/discard cycle: cards do NOT leave hand on play. `start_card_phase` calls `_discard_hand()` then `draw_cards(HAND_SIZE + hand_size_bonus)`. `start_fight_phase` does NOT touch the hand (it carries over for the post-fight transition; the next card phase resets it). `_load_starting_deck` populates `draw_pile` and shuffles. `add_card` (rewards/shop) appends to `draw_pile`. **Played cards stay in hand** so the same card can be replayed any number of times in one card phase — gold is deducted each play. `undo_last_card` just refunds gold + pops the queued modifier; the card never left hand to begin with.

## Map generation

- `ACT_BASE_COLUMNS = 5`, `ENTRY_NODES = 3`, `ACT_BASE_MIN/MAX_FLOORS = 7/9`. Act 2/3 widen: `ACT_FLOOR_BUMP_PER_ACT = 2` (act 2 = 9–11 floors, act 3 = 11–13), `ACT_COLUMN_BUMP_AT_ACT_2 = 1` (act 2+ has 6 cols).
- Generation: pick 3 distinct columns at floor 0, walk `ENTRY_NODES + 2` paths upward (column ±1 per step, clamped), shared nodes form branches.
- Boss centered at top floor, connected from every floor `floors-2` node.
- Type assignment per floor:
  - **0**: shuffled from `[REST, UPGRADE, PASSIVE]` (entry choice flavor).
  - **1**: ALL FIGHT (invariant).
  - **floors-2**: ALL REST (StS pre-boss recovery).
  - **floors-1**: BOSS.
  - **2 .. floors-3**: weighted random `FIGHT 51 / ELITE 10 / REST 8 / UPGRADE 16 / PASSIVE 15` (SHOP's old weight 6 was rolled into FIGHT). No double REST. No ELITE before floor 4. SHOP is **not generated** — see reward-phase shop button.

## Difficulty progression

`_difficulty_progress()` returns `0.0` at act-1 floor 0, `1.0` at act-3 boss. `_scaled_count(early, late)` lerps both endpoints of a `randi_range` between `Vector2i` budgets per progress. Spawn pairs:

- Waves: `(2,3)` → `(2,3)` (always 2-3 waves)
- Turrets: `(1,1)` → `(2,4)`
- Bat clusters: `(1,1)` → `(1,3)`, bats per cluster `(1,2)` → `(2,4)`
- Crawler clusters: `(1,1)` → `(1,3)`, crawlers per cluster `(1,2)` → `(2,3)`

Boss fights short-circuit `_roll_spawns` and push a single empty wave; `fight_phase._spawn_wave(0)` swaps in `_spawn_boss()` instead of regular waves. Per-act enemy stat scaling (`_apply_act_scaling`) runs BEFORE `_apply_elite` for stacking.

## Passives (9)

| File | Rarity | Effect |
|---|---|---|
| `tougher_hide` | Normal | +20 max HP |
| `sharp_strikes` | Uncommon | +15 melee damage |
| `light_feet` | Uncommon | +1 m/s move speed |
| `deeper_pockets` | Uncommon | +5 gold per kill |
| `sleight_of_hand` | Rare | +1 hand size |
| `electric_damage` | Rare | ×1.2 to tesla coil + tesla rifle damage |
| `fire_damage` | Rare | ×1.2 to flame turret + flamethrower damage |
| `fast_draw` | Rare | dash cooldown × 0.75 |
| `battle_trance` | Ultra Rare | +25 max HP, full heal + ammo each fight |

`PassiveType` enum: `MAX_HP_BONUS, MAX_RIFLE_AMMO_BONUS, MAX_SHOTGUN_AMMO_BONUS, MELEE_DAMAGE_BONUS, RIFLE_DAMAGE_BONUS, MOVE_SPEED_BONUS, DASH_COOLDOWN_MULT, HAND_SIZE_BONUS, MAX_ENERGY_BONUS, GOLD_PER_KILL_BONUS, START_FULL_HEAL, ELECTRIC_DAMAGE_MULT, FIRE_DAMAGE_MULT`. `MAX_RIFLE_AMMO_BONUS`, `MAX_SHOTGUN_AMMO_BONUS`, and `MAX_ENERGY_BONUS` are vestigial — no `.tres` references them. `MAX_ENERGY_BONUS` was the surge/overcharge passive's hook before the energy mechanic was scrapped in favor of money.

## Card schools

Cards belong to one of five **Schools** (`CardData.School` enum: `BASIC, CONSTRUCTION, DECOR, GARDENING, KITCHEN`). The live set is 19 cards across 5 starters + 12 school upgrades (8 designed, 4 placeholders for Cover) + 2 utility +variants:

- **Basic starters** (3): jump_pad, cover, platform — each upgrades into 4 specialist-school variants.
- **Utility starters** (2): ammo_crate, health_pack — keep their legacy single `_plus` upgrade; school = BASIC.
- **Placeholder upgrades** (12): `<basic>_<school>.tres` for each combo. Inherit the base card's effect/cost/shape; only display_name + school + glyph differ. Marked `is_upgraded = true`. Display name format: `[base_name] [School]` (e.g. "Spring Loaded Construction").

School identity is rendered by:
- `BlueprintStyle.color_for_school(s)` — body tint (~18% blend with the panel) + button accent.
- `BlueprintStyle.glyph_for_school(s)` — single-glyph badge in the card's top-left header slot. Glyphs: BASIC `•`, CONSTRUCTION `▲`, DECOR `✦`, GARDENING `✿`, KITCHEN `♨`.
- Rarity color stays on the border (independent signal).

Each School's mechanical theme is for later card design — placeholders are visually distinct but mechanically identical to their base. The first batch of designed school upgrades (Platform + Jump Pad lines) is described under "Designed school cards" below.

## Designed school cards (first batch)

**Platform upgrades** (`platform_<school>.tres`, LINE 2-cell, all stack-on-able):
- **Generator** (Construction) — `scripts/generator.gd`. Standard platform + Electrify aura. Each frame scans group `powerable` within 4m (= 2 cells), sets `set_powered(true)` on entries in range and `set_powered(false)` on those that drift out, drawing an animated `ElectricArc` mesh per powered target. The Powered branch behavior lives on each powerable card.
- **Chandelier** (Decor) — `scripts/chandelier.gd`. Hangs at `HANG_HEIGHT = 6m` above its line center (no walkable platform under it — `_surface_top_increment` skips this case). On placement, the nearest hostile enemy within `CHARM_RADIUS = 6m` is `set_friendly(true)` + Charm-stamped. The chain is an inner `ChandelierChain` static body in `hostile_enemy` group with 1 HP — a single shot drops the chandelier (`DROP_FALL_SPEED = 22 m/s`). On landing it deals `DROP_DAMAGE = 80` in a `DROP_RADIUS = 4m` sphere to BOTH `hostile_enemy` and `friendly_enemy` groups (kills the charmed unit too, per design), spawns an orange impact splash, then frees after `IMPACT_LIFETIME = 0.6s`.
- **Planter Box** (Gardening) — `scripts/planter_box.gd`. Standard platform + calls `fight_phase.mark_soil(cell)` on every cell it covers. Soil is queried by Plant cards at spawn time.
- **Kitchen Island** (Kitchen) — `scripts/kitchen_island.gd`. Standard counter platform + `ServeTrigger` Area3D above it. Player body_entered triggers `gather_to_player()` on every member of group `food_consumable` — they full-speed-attract to the player and auto-pickup. Re-triggers on every re-entry, no cooldown.

**Jump pad upgrades** (`jump_pad_<school>.tres`, SCATTER 1-cell, each composes a child `JumpPad` scene):
- **Sprinkler** (Construction) — `scripts/sprinkler.gd`. Pulses water every `PULSE_INTERVAL = 1.5s` in a `PULSE_RADIUS = 6m` sphere: applies `WET` to hostile enemies in range, calls `apply_water()` on every `plant`-group entity in range. Spawns an expanding ring visual per pulse.
- **Paint Can** (Decor) — `scripts/paint_can.gd`. On `JumpPad.player_jumped`, spawns a `PaintSurface` on the floor + applies `PURPLE_PAINT` status to enemies within `PAINT_RELEASE_RADIUS = 4m`. No cooldown — the player can re-paint every bounce.
- **Flower** (Gardening) — `scripts/flower.gd`. 1×1 jump pad with 6-petal halo (3×3 visual footprint). Joins group `plant`. `setup(soil_present)` checks `fight_phase.is_soil(cell)` at spawn — when `_on_soil`, `apply_water()` boosts the inner JumpPad's `launch_velocity` from `BASE_LAUNCH = 14` to `WATERED_LAUNCH = 22` for `WATER_BUFF_DURATION = 8s` and recolors petals cyan. Without Soil the flower still works as a vanilla jump pad — placement isn't blocked, just the waterable feature is dormant.
- **Crock Pot** (Kitchen) — `scripts/crock_pot.gd`. On `player_jumped`, the lid pops every time (visual feedback) but a `Meat` consumable spawns only when `_meat_cooldown_remaining <= 0`. Cooldown is `COOLDOWN_NORMAL = 10s` normally, `COOLDOWN_POWERED = 5s` when in range of a Generator. Joins group `powerable` and exposes `set_powered(value)`.

## Power / Electrify framework

Any modifier that wants to be "Powered" by a Generator (or future electrify source):
1. Joins group `"powerable"` in its `_ready` / `setup`.
2. Implements `set_powered(value: bool)` to flip its powered behavior.
3. Optionally adjust internal stats based on `_powered` flag.

Generator (and any future electrify aura) iterates the `powerable` group every `SCAN_INTERVAL = 0.1s`, distance-checks against `POWER_RADIUS`, and calls `set_powered(true/false)` on changes. Maintains one `ElectricArc` per currently-powered target — a chain of jittered box segments updated each frame.

Cards that are powerable just say "Can be powered" in their description; the keyword tooltip explains what Powered means.

## Soil + plants

`fight_phase` tracks `_soil_cells: Dictionary[Vector2i, bool]`. Public API:
- `mark_soil(cell)` — Planter Box calls this for every cell it covers.
- `is_soil(cell)` — Plant cards check this at spawn time.
- `cell_at_world(world_pos)` — converts world XZ back to grid cell (for entities that spawned at world coords).

Plant entities (currently just Flower) join group `"plant"` and expose `apply_water()`. Sprinkler iterates the group on each pulse. Plant cards CAN be played on non-Soil cells; they just lose their plant-specific behavior (the flower still bounces, just no water buff).

## Food consumables

`scripts/food_consumable.gd` (`class_name FoodConsumable`, `extends Area3D`). Three kinds via `Kind` enum:
- **MEAT** → `player.apply_meat_buff()` — `FOOD_DAMAGE_MULT = 1.5×` outgoing damage for `FOOD_BUFF_DURATION = 8s`.
- **VEGGIES** → `player.apply_veggie_buff()` — `FOOD_SPEED_MULT = 1.5×` move speed for 8s.
- **FRUIT** → `player.apply_fruit_heal()` — instant heal `FRUIT_HEAL_AMOUNT = 25`.

Auto-pickup on player overlap. Walks-toward-player attract within `ATTRACT_RANGE = 8m` (same pattern as `ammo_pickup.gd`). Joins group `"food_consumable"` so Kitchen Island can call `gather_to_player()` on every entity at once (force-attract regardless of distance).

`cook_up(mult)` is a stub for future Cook Up cards — bumps `cooked_mult` which scales the buff potency uniformly. Currently nothing calls it.

Player buff hooks live in `player_controller.gd`: `_damage_buff_mult` (multiplier applied at every damage compute site — rifle / shotgun / melee / grenade / tesla / flame), `_speed_buff_active` (toggle that scales the `speed` export var on activation/expiry). `_tick_food_buffs(delta)` runs each physics frame to decrement remaining and revert.

## Paint surfaces

`scripts/paint_surface.gd` (`class_name PaintSurface`, `extends Area3D`). Persistent floor patch with `LIFETIME = 8s` then a 1s tween fade. Every `TICK_INTERVAL = 0.5s` it iterates overlapping `hostile_enemy` bodies, applies `TICK_DAMAGE = 2`, and refreshes the `PURPLE_PAINT` status on them. The status itself carries the slow (`status_component.speed_mult` honors PURPLE_PAINT alongside Chill — slowest wins), so the slow lingers after the enemy steps out of the puddle until the status drops.

Color is `@export` — currently only Purple is wired. Future paint cards will likely use other colors with different status/effect tables (per the "Paint" keyword: "Effect varies by color").

## Electric arc visual

`scripts/electric_arc.gd` (`class_name ElectricArc`). 6 jittered box segments forming a zigzag chain between two world points, cyan-emissive + alpha-transparent. `update_endpoints(a, b)` recomputes per-frame so the arc visibly crackles. Used by Generator and ready for any future electrify source.

## Card costs

Each card has a `cost` field in dollars (paid from gold on play):

- jump_pad $15, cover $20, platform $20, ammo_crate $20, health_pack $25
- ammo_crate_plus $15, health_pack_plus $20
- All school-placeholder upgrades inherit their base cost.

When designed cards land per school, they'll likely tier by rarity ($30-$95 range) similar to the dropped pool.

## Card upgrades

Each card's `upgraded_paths: Dictionary[int, String]` maps a target School enum int → upgrade `.tres` path. The upgrade UI iterates the dict and renders one button per entry, school-tinted with the school glyph. Clicking opens a **side-by-side preview modal** (current | → | upgraded) where the title and arrow color match the chosen school. `GameState.upgrade_card(base, target_school)` looks up the path and swaps the first matching instance in hand/draw/discard.

- Basic cards (jump_pad/cover/platform): `upgraded_paths` has 4 entries (one per non-Basic school). The upgrade UI shows 4 buttons.
- Utility cards (ammo_crate/health_pack): `upgraded_paths` has 1 entry (`BASIC: <…>_plus.tres`) — legacy single-upgrade behavior preserved. The UI shows 1 button.
- `is_upgraded = true` cards (the +variants and all 12 school placeholders): `upgraded_paths` empty. UI shows a disabled "Already Upgraded" label.

`is_upgraded` is propagated through `queued_modifiers` so spawn handlers can still branch on it (legacy code path; placeholder upgrades currently use the same effect as their base, so the branches are no-ops for the new upgrades — re-introduce per-school numeric tweaks when designing them).

## Card keywords + tooltip system

Cards carry a `keywords: Array[String]` field listing every canonical keyword that appears in their description. The CardView does two things with this list:

1. **Auto-bolds** each keyword inline in the description by wrapping it in `[b][color=ACCENT]…[/color][/b]` (`_format_description`). The description label is now a `RichTextLabel` with `bbcode_enabled = true`. Longest-first replacement order avoids partial matches (e.g. "Cook" inside "Cook Up").
2. **Shows a hover tooltip** via `KeywordTooltip.show_for(card_view)` listing every known keyword on the card with its description. The tooltip is a singleton `CanvasLayer` that floats next to the hovered card; it auto-positions to the right (or left if it would overflow). Wired to `mouse_entered`/`mouse_exited` on every CardView, so it works in card phase hand, deck viewer, reward phase, shop preview, dev panel — anywhere a card is rendered.

`scripts/keyword_registry.gd` (`class_name KeywordRegistry`) is the single source of truth for the 16 keywords + their descriptions. Cards reference keywords by string; unknown strings are silently skipped by the tooltip (typo guard).

The 16 keywords:
- **School identity**: Electrify, Powered, Water Source, Paint, Charm, Soil, Plants, Produce, Fruit, Cook Up, Meat, Veggies. ("Charm X" / "Produce X" cards list the keyword as just "Charm" / "Produce"; the X is per-card numeric.)
- **Status effects** (also rendered as floating icons over enemies): Wet, Shocked, Chill, Frozen.

## Status effects

`scripts/status_effects.gd` (`class_name StatusEffects`) is the registry. Enum: `WET, SHOCKED, CHILL, FROZEN, CHARM, PURPLE_PAINT`. Constants: `DEFAULT_DURATION = 4.0` (4 seconds, refreshed on re-application), `CHILL_SPEED_MULT = 0.5`, `PURPLE_PAINT_SPEED_MULT = 0.6`, `SHOCK_APPLY_DAMAGE = 10`. Per-status `GLYPH`, `COLOR`, `DISPLAY_NAME` dictionaries. `WET_GATED = [SHOCKED, FROZEN]` — those two require the target to already be `Wet` to apply (per design choice A; calling `apply` on a dry enemy silently no-ops). `PERMANENT = [CHARM]` — only Charm doesn't tick down (faction flip is forever). Future paint colors get their own enum entries.

`scripts/status_component.gd` (`class_name StatusComponent`, `extends Node3D`) is the per-enemy component that owns both the active-status state dict and the floating glyph icons above the enemy head. Each enemy adds one as a child in `_ready` at a per-enemy `STATUS_ICON_Y` offset (turret 1.8m, bat 1.0m, crawler 1.3m, boss 4.0m). Public API: `apply(kind)`, `remove(kind)`, `clear_all()`, `has(kind)`, `speed_mult()`, `can_attack()`. The component ticks itself in `_process` and self-removes expired entries.

Each enemy script (turret, bat, crawler, boss_drone) exposes `apply_status(kind)` and `has_status(kind)` as thin pass-throughs, and gates its behaviors:
- **Movement velocity multiplied by `_status.speed_mult()`** (Frozen = 0, Chill = 0.5; turret has no movement so this scales aim_speed via its `dt`).
- **Attacks gated by `_status.can_attack()`** — Shocked/Frozen suppress fire/bite/missile-spawn/slam-damage. State machines still tick so the moment a status drops the enemy resumes without queue lag.
- Wet on its own is inert — it only matters as the gate for Shock/Freeze application.

Status effects from the legacy systems (tesla_coil, time_slow_bubble, banner) still go through their own per-enemy plumbing (`apply_slow`, `apply_banner_buff`); they will migrate to `apply_status` when the school cards are designed. The new framework runs alongside the old.

**Dev hotkeys** (in `fight_phase._unhandled_input`): keys 1/2/3/4 apply Wet/Shock/Chill/Frozen respectively to the nearest hostile to the player. Lets us validate the system before designed cards land. Boss fights fall back to targeting the boss body when no parts are in `hostile_enemy`.

## Card placement model

- **Stacking allowed.** `_is_cell_playable(cell)` only rejects out-of-bounds/void; same cell can have multiple queued mods. Card grid stacks up to 3 glyphs per cell, then "+".
- 3D world spawn stacks vertically. `fight_phase._spawn_modifiers_for_wave(idx)` tracks per-cell stack height in a *persistent* `_stack_offsets` dict so a wave-2 cover stacks on top of a wave-1 platform. PLATFORM (+3.2m) and COVER (+8.0m) push the next mod onto their top. Volume mods (jump pad, time bubble, decoy, anchor, barrel, ammo crate, health pack) ride current stack height but don't push.
- LINE cards average floor height across cells so the box sits flat across slopes; subsequent stacks use the line top as floor.
- **AoE preview overlay** during drag: `card_phase._refresh_aoe_preview()` lights cells within `card.aoe_radius() / 2m` of hover with `card.aoe_color()` (time slow 5m blue, decoy 12m blue, barrel 6m orange, tesla coil 12m cyan, black hole 6m purple, banner 8m yellow, flame turret 5m orange). Per-cell `ColorRect` underlay in `grid_cell.gd`.
- **Wave tabs**: `card_phase._build_wave_tabs()` injects toggle buttons above the grid (one per wave); active tab → `GameState.select_wave(idx)` → `current_*_spawns` swap to that wave's enemies + queue overlay shows mods through the selected wave (cumulative). Hidden when `current_waves.size() <= 1` (boss fights).
- **Cards stay in hand on play.** `play_card_at` deducts gold + queues the modifier (tagged with `selected_wave_index`) and leaves the card in `hand`. Same card can be played repeatedly as long as the player can afford it. The hand discards as a whole only at the start of the *next* card phase. `undo_last_card` just refunds gold + pops the queued modifier.

## Elite enemies (stub)

`is_elite_fight` flag set when entering an ELITE node. `_apply_elite(enemy)` runs after spawn: HP ×1.5 (×2 boss), speed ×1.25, calls `enemy.set_elite(true)` for orange tint. Unique abilities are TODO. Gold reward includes per-elite kill bonus + per-fight multiplier.

## Boss (act 1)

`scripts/boss_drone.gd` (`BossDrone`, CharacterBody3D in FLOATING mode). Two phases:

- **Phase 1**: hovers at y=8 over the centre of the boss arena, slowly rotates + bobs. Body collision intercepts bullets (no `take_damage`, so all body shots absorb against the armor). 8 corner thrusters are `BossPart` Area3Ds (~0.85m boxes at body half + 0.4m offset, 18 HP each) — shoot them off one by one. **Missile swarm**: every 4.5s a swarm of 7-10 `BossMissile` Area3Ds spawns on a sphere around the body, each homing at 2.6 rad/s toward the player at 16 m/s for 4.5s. Player must dash or break LOS to dodge.
- **Phase 2** (after all 8 thrusters destroyed): boss falls 1.2s to y=1.7 (body half + 0.2m floor clearance — keeps `move_and_slide` from treating the floor as a wall hit). 6 weakspot Area3D spheres on face centres (offset 1.65, radius 0.55, 30 HP each) — they're hidden during phase 1 with collision disabled. Boss slides at 25 m/s along ±X / ±Z toward the player until a wall hits; on slam, fires a screen shake (`player.shake_camera(0.30, 0.45)`) + spawns a big orange impact at the wall. Pause 0.65s, gradually rotate (6.5 rad/s) to face the next direction (picked at slam time so the wind-up reads), then charge again. Every 3 slides it floats up 4.5m for 1.5s so the player can hit the bottom-face weakspot; falls back and resumes.
- **Slam damage**: distance check (≤2.6m) with 0.7s cooldown applies 25 dmg + knockback. Hits both the player and any DECOY_PLAYER caught in the radius (single cooldown tick covers all hits in one slam).
- **Death**: only when all 6 weakspots destroyed. `BossPart` has a `_destroyed_emitted` latch so multi-shot frames can't double-decrement the part counter (queue_free is deferred — without the latch a hot weapon could destroy a weakspot and emit `destroyed` again before the node leaves the tree).
- **Player exception**: boss `add_collision_exception_with(_player)` so slam motion passes through cleanly instead of snagging.
- **Reward forced rare+**: `roll_reward_options` filters the pool to `rarity >= RARE` when `is_boss_fight`.

### Boss <-> card interactions

The boss body is **not** in `hostile_enemy` (intentionally — it has no `take_damage` and would otherwise eat every group iterator's call as a no-op). Instead, the **`BossPart` instances themselves join `hostile_enemy` + `enemy` via `set_active(true)`**: phase-1 thrusters from the moment they're built, phase-2 weakspots when `_begin_transition` reveals them. Parts implement `is_dead()`, `aim_height()`, `apply_slow()`, and `take_damage()` so every existing damage path (tesla coil, flame turret, flamethrower cone, grenade AoE, explosive barrel, scarab bats, friendly turret/bat/crawler from ENEMY_CONVERTER) just works — they pick the nearest exposed part and damage it. The boss body absorbs direct player bullets exactly as before; it just doesn't show up as a "hostile" for AoE iterators.

Other card hooks:
- **TIME_SLOW_BUBBLE**: `BossDrone.apply_slow()` scales `dt` for missile timer / contact cooldown / bob / rotate, and scales the phase-2 slide velocity directly (move_and_slide ignores delta). `BossMissile.apply_slow()` slows turn rate, step, and lifetime. The bubble's body_entered hits the boss body; area_entered hits parts + missiles individually.
- **DECOY_PLAYER**: `BossDrone._resolve_target()` picks the closest decoy in its `aggro_radius`, falling back to the player. Used for slide direction (`_pick_new_slide_dir`) and missile aim (`_spawn_missile_swarm`). Missiles re-resolve their target every 0.2s so a fresh decoy can pull a wave of in-flight missiles. Slam radius damages decoys too — they break under enough wall slams.
- **BLACK_HOLE**: pulls boss missiles via `get_overlapping_areas()` filtered by the `boss_missile` group. Reaching `<= 1m` from the core consumes the missile (queue_free). Pull factor is 1.5× the body pull so the hole catches fast missiles. The boss body itself is **not** pulled (would be game-breaking).
- **ENEMY_CONVERTER**: in boss fights `_spawn_wave(0)` short-circuits to `_spawn_boss()`, which now also spawns a friendly turret at every queued converter cell. Gives the card real boss-fight value as a "summon ally" rather than a no-op.

Boss room: `resources/rooms/boss_arena_act1.tres` — a flat 17×17 with rounded corners. `_pick_random_room` short-circuits to this room when `is_boss_fight && current_act == 1`.

## Per-fight weapon overrides

Three cards swap the player's primary fire for the duration of one fight. All three flags cleared in BOTH win path (`_advance_wave` final-wave branch) AND loss path (`_on_player_died`):

- **Grenade Launcher** (`GameState.grenade_launcher_active`): `_fire_rifle()` routes to `_fire_grenade()` — costs `GRENADE_AMMO_COST = 4` rifle ammo, launches a `RigidBody3D` at `GRENADE_LAUNCH_SPEED = 16 m/s` and `GRENADE_PITCH_DEG = 18°`. Detonates on contact or `fuse_time = 1.6s`. **Self-detonation guard is two-part**: `ARM_DELAY = 0.05s` blocks contacts during launch + `grenade.add_collision_exception_with(player)`. Removing either causes instant detonation at the muzzle.
- **Tesla Rifle** (`tesla_rifle_active`): `_fire_rifle()` routes to `_fire_tesla_beam()` — fires every `TESLA_BEAM_COOLDOWN = 0.06s` while held, hitscan damage per tick × `electric_damage_mult`, ammo only consumed every Nth tick (5 base / 7 upgraded).
- **Flamethrower** (`flamethrower_active`): `_fire_shotgun()` routes to `_fire_flamethrower()` — 16 ticks/sec, 8m range / 25° cone (11m / 25° upgraded), 5 dmg/tick × `fire_damage_mult` × `_banner_damage_mult`. 1 shotgun ammo every 8 ticks (12 upgraded). Cone test via group iteration over `hostile_enemy` + `dot >= cos(half_angle)` filter (cheap, no `acos`). Spawns one `FlameBurst` torus per tick (`scripts/flame_burst.gd`) that travels along the cone axis while expanding from a small muzzle ring to the cone's far-edge radius, then fades.

## Player visuals + feel

- **Dummy gun** (`player_controller._build_gun()`): small grey body box + thin barrel cylinder + a `Marker`-style muzzle, parented to the camera at `(+0.35, -0.25, -0.6)`. All hitscan/projectile spawns originate from `_muzzle_world_pos()`; the *aim ray* still starts at the camera (convergent fire — bullets visually start at the gun but always land where the crosshair points).
- **Recoil**: `_kick_gun(z, pitch)` adds a back-push + muzzle tilt that decays linearly back to rest at 22/sec. Per-weapon impulses: rifle `(0.04, 0.05)`, shotgun `(0.10, 0.10)`, grenade `(0.13, 0.14)`, tesla `(0.012, 0.015)`. `_update_recoil` early-returns when both channels are < 0.0005 so the rest-state path skips the position/rotation writes.
- **Camera shake**: `shake_camera(strength, duration)` (called by boss slams, etc.) sets a per-frame random offset around `(0, 1.6, 0)` that decays linearly back to rest.
- **Damage tint**: a `CanvasLayer` + `ColorRect` overlay on the player. Alpha = `clamp((0.5 - hp/max_hp) * 2, 0, 1) * 0.45` so the screen is clear above 50% HP and ramps to ~45% red at 0. Refreshed via `hp_changed` signal — covers `take_damage`, `heal`, and `apply_to_player`'s late re-emit.
- **Tracer fade**: player tracer lifetimes 0.04-0.05s (rifle 0.04, shotgun 0.05, tesla 0.04). Turret/tesla-coil tracers untouched.
- **Victory rapture** (`scripts/victory_sequence.gd`): every fight win runs the same 1s celebration. `Engine.time_scale = 0.3` for 0.4 real seconds (timer with `ignore_time_scale = true`), then `player.set_celebrating(true)` disables input + gravity, a yellow light pillar spawns + 35 sparkle spheres rise, the BATTLE WON label scale-pops with `BACK/EASE_OUT`, the camera pitches down, the player rises at 6 m/s while spinning at 1.4 rad/s.

## Turret combat

- Turrets fire `TurretProjectile` (Area3D, **65 m/s**) instead of hitscan. Uses **per-frame raycast sweep** between old + new positions to prevent tunneling at high speed. Reused `PhysicsRayQueryParameters3D` instance (no per-frame alloc).
- **Slight homing**: projectile bends toward target at `HOMING_TURN_RATE_RAD = 1.3` while consuming the slow-bubble factor. Tuned so a strafing/walking player gets hit reliably; a dash can still escape; LOS break is the clean counter.
- **Yaw-only body**: the turret CharacterBody only rotates `rotation.y`. Pitch is stored in a virtual `_aim_pitch` scalar; `_aim_dir()` rotates the body's horizontal forward around its right axis by that pitch. Cached once per `_physics_process` tick (was called 3-4× per frame for fire/warning-beam/raycast/LOS — now reuses `_cached_aim_dir`).
- **Aim head offset**: each enemy/player exposes `aim_height()` so projectiles + turret aim target the actual chest/centre instead of always +1.5m above origin (player 1.5, turret 0.9, crawler 0.45, bat 0.0, boss drone 0.0).
- **Sticky aggro**: hostile enemies' `take_damage(amount, attacker)` set `_aggro_target` if attacker is in `friendly_enemy` group (mobile allies only — friendly turret/bat/crawler from ENEMY_CONVERTER). `_select_target` priority: nearest decoy in range > sticky aggro target > player. Aggro stays until the ally dies. Hostile crawlers can now bite `friendly_enemy` units (extends `_bite_target_eligible`).
- **LOS-cancel windup**: every 0.1s during charge, raycasts from muzzle to target's chest. Anything blocking → cancels the charge, returns to cooldown. Reuses a single `PhysicsRayQueryParameters3D` instance with `_self_exclude` rid array.
- **High-ground spawn priority**: `_pick_highground_turret_cells` greedy picks by `room.cell_height()` desc, avoiding Chebyshev-1 clustering with already-picked cells; falls back to clustered picks only when every remaining cell would cluster.
- **Stagger**: `_state_timer = randf_range(0, fire_interval + charge_time)` in `_ready` so a roomful of turrets doesn't fire in unison.
- `aim_speed = 2.5 rad/s` (was 0.5 → 1.2 → 2.5). `sight_range = 60m` (covers any room). Body stays level visually; pitch only affects fire direction.

## Enemy tuning + aggro plumbing

- Bat `speed = 8`, `attack_cooldown_duration = 0.4s`. Has aggro state.
- Crawler `speed = 7`, `bite_cooldown = 1.4s`. `STUCK_HOP_VELOCITY = 9.5` clears single rim; `STUCK_TIME_THRESHOLD = 1.0s`. Has aggro state. `_bite_target_eligible` accepts `friendly_enemy` for hostile crawlers.
- All three enemy types (turret, bat, crawler) implement `take_damage(amount, attacker = null)` with a `friendly_enemy` aggro flip. `decoy_player.gd` and `explosive_barrel.gd` accept the same optional `_attacker` arg so turret_projectile's per-target call doesn't error when hitting them.

## Ammo pickups

`scripts/ammo_pickup.gd` (Area3D). Drop chance per kind: turret/crawler 30%, bat 10%, boss 100% (in `fight_phase._maybe_drop_ammo_pickup`). 70/30 rifle/shotgun split per drop. Within `ATTRACT_RANGE = 10m` of player it lerps from 6 m/s at edge to 22 m/s at point-blank, then auto-collects via `body_entered` → `player.add_ammo`. Floor sense (raycast) **throttled to 5 Hz** + skipped while idle if cached — see `FLOOR_PROBE_INTERVAL = 0.2`. `FLOOR_CLEARANCE = 0.6` keeps it above ground.

## Files (scripts)

| File | Role |
|---|---|
| `game_state.gd` | Autoload. Full run state. `start_intro_phase / begin_run / start_map_phase / enter_map_node(pos) / advance_act / start_{upgrade,passive,rest,shop,game_over}_phase / complete_side_phase / complete_reward_phase`. Helpers: `add_gold / spend_gold / gold_for_enemy(kind, elite) / acquire_passive(p) / roll_passive_options(count) / upgrade_card(base) / select_wave(idx) / modifiers_for_wave(idx) / modifiers_through_wave(idx) / undo_last_card`. `_roll_spawns(room)` builds 2-3 waves via 7-subset bitmask roll over {turrets, bats, crawlers}. Boss fights short-circuit to a single empty wave. `play_card_at(idx, anchor, direction)` deducts gold, queues the modifier tagged with `selected_wave_index`, and leaves the card in hand. `apply_to_player(player)` writes saved stats + applies per-fight passive overlays. |
| `run_map.gd` | RunMap Resource. `generate(act)` walks paths upward with column ±1 shifts + per-floor type rules + middle-floor weights. `neighbors(pos) / nodes_on_floor(f) / type_at(pos)`. |
| `passive_data.gd` | PassiveData Resource. |
| `main.gd` | Phase swapper. |
| `intro_phase.gd` | Title screen ("Archideck" + "Begin Run"). |
| `map_phase.gd` | Map view. Renders node graph as circles; edges drawn via `_draw()` on a child Control. Top bar: PlayerStatsHUD, owned-passives label, View Deck button, **Dev: Free Travel toggle** (sets `dev_free_travel`), Act N/3 label. Hovering a node shows its type name. Calls `call_deferred("_place_node_buttons")` because the canvas needs a layout pass first. |
| `upgrade_phase.gd` | Upgrade screen. Deck-wide grid → click Upgrade → side-by-side preview modal → Confirm/Cancel. Button label is `Upgrade` / `Already Upgraded` / `No Upgrade` based on card state + `upgraded_path`. |
| `passive_phase.gd` | Pick 1 of 4 rarity-tinted passives, take/skip. |
| `rest_phase.gd` | "Restore Health" or "Restore Ammo". |
| `shop_phase.gd` | **Walkable 3D warehouse "Archideck Depot" with item-pickup shopping** (script-only `Node3D`, ~1500 lines). Single big-box building. **Basic section** (front-right, low 1.2m walls) holds the 7 offerings — items are separate pickable `Node3D`s above each pedestal (cards as Sprite3D + SubViewport CardView, passives as glowing orbs, heal/remove as colored voucher boxes). **Checkout zone** (front-left): long counter, total-display screen, glowing CHECKOUT button. **4 locked themed aisles** extend back from the front zone — Construction / Decor / Gardening / Kitchen — with caution tape + COMING SOON + themed prop previews. **Shopping cart** (wireframe, 4 wheels, red handle) spawns near player; E to grab → cart smoothly follows player; E or Esc to release. Pickup state machine: each item has meta `state` (pedestal / hands / cart / counter / bought) and `source_pedestal`. E on item picks up (1 in hand max); E on cart while holding drops in; E on counter places; E on source pedestal while holding restocks; auto-stage transfers cart→counter at 0.5s intervals when player approaches counter with cart. **Card preview overlay** anchored top-right shows the focused card + its upgraded form via two CardView instances. **Exit modal** (3 buttons: Leave no purchase / Check out — $X / Go back) pops on the exit pad if there are uncheckedout items. Remove voucher pickup opens the deck-grid overlay first to pre-select the card; the chosen card is paid for + removed at checkout. |
| `game_over_phase.gd` | "RUN COMPLETE" / "RUN FAILED". Returns to INTRO. |
| `reward_phase.gd` | Post-fight discount shop. 3 cards at independent random discounts (25/33/50/75% off shop price), original price strikethrough grey + new price green via `RichTextLabel` BBCode. Multiple buys allowed in one visit (`current_reward_sold` parallel array). Remove-a-card at $50 (`REWARD_REMOVE_PRICE`). Buttons: **Go to Shop** (`enter_shop_from_reward` → routes back through `complete_reward_phase` on shop exit) and **Continue to Map** (`complete_reward_phase`). Forces rare+ pool when `is_boss_fight`. |
| `card_phase.gd` | Card-phase Control — wave tabs, grid rebuild on room/wave change, line/AoE preview, dev panel (includes `_plus` variants for testing) + deck viewer + PlayerStatsHUD + **Undo button** (refunds gold, pops queued modifier; disabled when `play_history.is_empty()`) + Money status display. |
| `card.gd` | CardView (drag source). Displays cost as `$X`. |
| `grid_cell.gd` | GridCell (drop target Panel + AoE underlay). Slope/stair styles use the idle grey palette so they don't fight the rest of the room visually. |
| `play_zone.gd` | Background panel only. |
| `player_stats_hud.gd` | Reusable HUD: HP / Rifle / Shotgun / Gold. |
| `fight_phase.gd` | Fight controller. NavigationRegion3D arena, shared box shapes/meshes per height + wall orientation, signal-driven UI, wave loop. Per-wave modifier spawn via `_spawn_modifiers_for_wave(idx)` + persistent `_stack_offsets`. `_on_hostile_died(kind, who)` awards per-kill gold + drops ammo pickup + applies to elite set. `_advance_wave` awards per-fight gold + runs `VictorySequence` on win. `_spawn_boss()` instantiates `BossDrone` for `is_boss_fight && current_act == 1`. |
| `player_controller.gd` | Movement + combat + grab + grenade/tesla/flamethrower weapon overrides + banner buff + **dummy gun visual + recoil + camera shake + damage tint**. `set_celebrating(bool)` disables input/gravity for the victory rapture. `aim_height()` returns 1.5. |
| `enemy_turret.gd` | Yaw-only body + virtual `_aim_pitch`. `_cached_aim_dir` per tick. Reusable LOS query. Aggro target. Sticky aggro flips via `take_damage(amount, attacker)`. `aim_height() = 0.9`. |
| `enemy_bat.gd` | Floating CharacterBody3D. Aggro state, `take_damage` accepts attacker. `aim_height() = 0.0`. |
| `enemy_crawler.gd` | Navmesh ground melee, grab. Aggro state + `_bite_target_eligible` accepts `friendly_enemy`. Per-frame slow factor scales velocity (was only scaling state timers). `aim_height() = 0.45`. |
| `turret_projectile.gd` | Slowable Area3D, **65 m/s** with raycast sweep + 1.3 rad/s homing + reused `PhysicsRayQueryParameters3D`. Targets `aim_height()` of the homing target. Damage path passes `_ignore` (source turret) as attacker for sticky aggro. |
| `tesla_coil.gd` | Static node, periodic zap to nearest hostile. `chains = is_upgraded` hits a 2nd within 6m. Damage × `electric_damage_mult`. |
| `heal_turret.gd` + `heal_orb.gd` | Periodic homing heal orb to player. Player ref cached. |
| `black_hole.gd` | Persistent Area3D pulls hostiles toward center. Pull math throttled to 30 Hz with delta accumulation. |
| `grenade_projectile.gd` | RigidBody3D grenade, fuse + impact AoE. Self-detonation guard. |
| `banner.gd` | Static node + child Area3D aura. `apply_banner_buff / clear_banner_buff` on player + friendly_enemy. Player buff also tracks `_banner_damage_mult` so grenade + tesla rifle damage scale (they read GameState fields, not `rifle_damage`, so they need the explicit multiplier). |
| `flame_turret.gd` | Static cone-AoE turret. 5m range / 30° cone (7m / upgraded), 12 dmg per 0.2s tick (18 upgraded). Damage × `fire_damage_mult`. Spawns one `FlameBurst` per tick along the cone axis. |
| `flame_burst.gd` | Travelling expanding torus visual — `Node3D` with a `TorusMesh` whose inner/outer radii tween from a small muzzle ring to the cone's far-edge radius while `global_position` translates forward. Fades out + queue_frees. Used by both flame_turret + player flamethrower. |
| `boss_drone.gd` | Act-1 boss. CharacterBody3D + inner `BossPart` Area3D class with `_destroyed_emitted` latch. Phase-1 missile swarms, phase-2 wall-only slides + wind-up rotation + periodic float-up. |
| `boss_missile.gd` | Boss-launched homing missile. 16 m/s + 2.6 rad/s homing. Each frame `look_at`s its velocity so the trail mesh sits opposite the direction of travel. |
| `victory_sequence.gd` | Post-fight celebration Node. `run(player, root, label, true)` runs the slow-mo + light pillar + sparkle + camera-pitch + spinning ascent over `RAPTURE_DURATION = 1.0s`. |
| `ammo_pickup.gd` | Homing pickup; floor-sense raycast throttled. |
| `ammo_crate.gd`, `explosive_barrel.gd`, `time_slow_bubble.gd`, `grappling_hook_anchor.gd`, `decoy_player.gd` | Self-building Area3D / StaticBody3D arena modifiers. `time_slow_bubble.gd` listens for both bodies + areas (so it slows projectiles + tesla zaps too). `decoy_player.gd` + `explosive_barrel.gd` accept the optional `_attacker` arg in `take_damage`. |
| `jump_pad.gd` | Player-only (group check; otherwise grounded enemies bounce forever). |
| `health_pack.gd` | Heal Area3D. |
| `tracer.gd`, `melee_slash.gd`, `impact_effect.gd`, `damage_number.gd` | Tween-based combat visuals. |
| `status_effects.gd` | `class_name StatusEffects`. Enum + per-status glyph/color/duration tables + `WET_GATED` + `PERMANENT` arrays. Pure data — no nodes. |
| `status_component.gd` | `class_name StatusComponent`, `extends Node3D`. Per-enemy component holding the active-status dict + floating glyph icons above the head. `apply / has / speed_mult / can_attack`. |
| `keyword_registry.gd` | `class_name KeywordRegistry`. 16 canonical keywords + descriptions. |
| `keyword_tooltip.gd` | `class_name KeywordTooltip`. Singleton helper (static API) that lazily creates a high-layer `CanvasLayer` and floats a keyword tooltip next to the hovered CardView. |
| `electric_arc.gd` | `class_name ElectricArc`. 6-segment jittered zigzag mesh between two points. `update_endpoints(a, b)` per frame. |
| `food_consumable.gd` | `class_name FoodConsumable`, `extends Area3D`. Meat/Veggies/Fruit auto-pickup. `gather_to_player()` for Kitchen Island. `cook_up(mult)` stub. |
| `paint_surface.gd` | `class_name PaintSurface`, `extends Area3D`. 8s floor patch — damage tick + applies PURPLE_PAINT status to overlapping enemies. |
| `generator.gd` | `class_name Generator`. Construction platform — Electrify aura + arc visuals to nearby `powerable` group members. |
| `chandelier.gd` | `class_name Chandelier`. Decor platform — Charm 1 nearby + shootable chain (1 HP) drops the body for 80 dmg AoE. |
| `planter_box.gd` | `class_name PlanterBox`. Gardening platform — marks its cells as Soil via fight_phase.mark_soil. |
| `kitchen_island.gd` | `class_name KitchenIsland`. Kitchen platform — player land triggers gather of all `food_consumable` entities. |
| `sprinkler.gd` | `class_name Sprinkler`. Construction jump pad — pulses Wet on enemies + Water on plants every 1.5s. |
| `paint_can.gd` | `class_name PaintCan`. Decor jump pad — on player jump, spawns a PaintSurface + applies PURPLE_PAINT to nearby enemies. |
| `flower.gd` | `class_name Flower`. Gardening jump pad — `plant` group, waterable for higher launch when on Soil. |
| `crock_pot.gd` | `class_name CrockPot`. Kitchen jump pad — produces Meat on player jump (10s cooldown, 5s when Powered). `powerable` group. |

## Files (scenes & resources)

- `scenes/main.tscn` — root with `PhaseRoot` for swapping. Project main scene.
- `scenes/card_phase.tscn`, `card.tscn`, `fight_phase.tscn` — phase scenes.
- `scenes/jump_pad.tscn`, `health_pack.tscn`, `enemy_turret.tscn`, `player.tscn` — preloaded by fight_phase.
- `resources/cards/*.tres` — 19 cards total: 5 starters (jump_pad, cover, platform, ammo_crate, health_pack) + 12 placeholder school upgrades (3 basics × 4 schools) + 2 utility +variants (ammo_crate_plus, health_pack_plus). Starter deck (`STARTING_DECK_PATHS`, 7): jump_pad, cover, platform, 2× ammo_crate, 2× health_pack. Reward pool (`REWARD_CARD_PATHS`) = 5 starters + 12 placeholder upgrades.
- `resources/passives/*.tres` — 9 passives.
- `resources/rooms/*.tres` — 14 rooms (15×15: square, wide_hall, l_shape, plus_shape, notched, h_room, i_room, rounded, pit_arena, coliseum; 17×17: boss_arena_act1; 20×20: arena_20; 30×12: corridors; 30×30: stadium).

## Project settings

- Window: maximized windowed (`display/window/size/mode = 2`). Viewport 1920×1080. Stretch `canvas_items` / aspect `expand`.
- Autoload: `GameState="*res://scripts/game_state.gd"`.
- Inputs: `move_forward` (W), `move_back` (S), `move_left` (A), `move_right` (D), `jump` (Space), `shoot` (LMB), `shotgun` (RMB), `melee` (V), `dash` (Shift), `grapple` (Q).

## World scale

Fight arenas are **scaled 1.5× horizontally** (originally 3×, then halved). A "1 cell" (the unit RoomShape works in) is **3m × 3m** in world space — `fight_phase.CELL_SIZE = 3.0`. Vertical (`STEP_HEIGHT = 1.2`) was *not* scaled — keeping per-cell height-step diffs at 1.2m means crawler navmesh + step-up still works (`agent_max_climb = 1.25` clears it). Cover walls (8m tall) and platform stack height (3m) likewise stay at their original vertical scale.

What scales 1.5× alongside CELL_SIZE:
- **All modifier visuals + collision** (jump pad, platform/cover line widths, ammo crate, explosive barrel, time bubble, decoy, tesla coil, heal turret, black hole, banner, flame turret, paint surface, generator, chandelier, planter box, kitchen island, sprinkler, paint can, flower, crock pot, grappling hook anchor, health pack, ammo pickup, food consumable, heal orb).
- **All AoE radii** (banner, tesla coil, time bubble, decoy aggro, explosive blast, black hole pull, paint release, sprinkler pulse, generator power, chandelier charm/drop, flame cone, grenade blast). The `CardData.aoe_radius()` table mirrors these so the in-card preview matches the in-world effect.
- **Pickup attract ranges** (ammo + food).
- **Player movement**: `speed`, `jump_velocity`, `dash_speed`, `melee_range`, `grapple_speed/range/arrive/above_offset`, `knockback_speed`, `walljump_push_speed`, `wallrun_climb/min/check`, `SHOT_RANGE` — all ×1.5.
- **Enemy sight + projectile speed**: turret/crawler `sight_range` ×1.5 (turret 60→90, crawler 30→45, friendly turret 50→75), `turret_projectile.speed` 65→97.5, `boss_missile.speed` 16→24.

What stays at 1×:
- **Enemy size, base HP, base damage, attack range, move speed, altitude** — the only enemy stats that scale are sight range + projectile speed (so combat still happens across the bigger arena).
- **Player size + base damage + gravity + tracer visual thickness**.
- **Vertical step between cell heights** (`STEP_HEIGHT = 1.2`) — keeps room height steps walkable.
- **Run map, shop interior** — non-fight scenes are unchanged.

If you add a new fight modifier, **multiply its visual + AoE dimensions by 1.5 from the start** so it matches the rest. New enemies should follow the 1× rule for size/base stats but scale sight + projectile speed if they have them.

## Gotchas & invariants

### Combat / behavior
- **Bats phase through walls.** Floating-mode CharacterBody3D, no arena collision. Spawns high, dives in.
- **Spawn cells aren't excluded from `_is_cell_playable`.** Modifiers can drop on enemy spawns. Intentional.
- **Turret body only yaws.** Pitch is virtual (`_aim_pitch`) and applied via `_aim_dir()`. Don't reintroduce pitch on the body — visuals were ugly when the whole turret tilted.
- **`_aim_dir()` is cached once per physics tick** in `_cached_aim_dir`. Refresh it at the top of `_physics_process` before any consumer reads. Adding new readers later in the function is safe; new readers earlier need to refresh themselves.
- **Crawler navmesh** `agent_max_climb = 1.25` (snapped to cell_height voxel grid) doesn't link 2.4m drops (h=2 → h=0). `_try_drop_step` and `_try_step_up` cover both directions.
- **Jump pad is player-only.** Otherwise grounded enemies bounce forever.
- **Cover walls are 8m tall** (was 2m). `_make_cover` size + `_spawn_one`/`_spawn_line` Y offsets all use 8 / +4. `_surface_top_increment(COVER) = 8.0` so stacking still works.

### Card phase / hand / waves
- **Draw/discard cycle is StS-style with cards-stay-in-hand on play.** Hand resets between card phases: `start_card_phase` discards the previous hand and draws `HAND_SIZE + hand_size_bonus` from `draw_pile`. `draw_cards` reshuffles `discard_pile` → `draw_pile` when empty. `_load_starting_deck` populates `draw_pile` (not `hand`). `add_card` (rewards/shop) appends to `draw_pile` so new cards are eligible for the next draw.
- **Cards do NOT leave hand on play.** `play_card_at` deducts gold + queues a modifier; the card sits in `hand` so the player can replay it (paying again) as many times as they can afford. The discard pile only fills at the *start* of the next card phase via `_discard_hand()`. `undo_last_card` doesn't touch hand or discard — just refunds gold + pops the queued modifier.
- **Card costs are dollars** — paid from `gold`. Range $15-$100 per `cost`. Energy is vestigial (the `energy` / `max_energy` vars + signal still exist so the surge-style passives don't crash, but no card reads them anymore). The `ENERGY_BOOST` enum + match branch in `play_card_at` are dead code (no current `.tres` uses them).
- **Modifiers are tagged with `wave_index`.** `play_card_at` uses `selected_wave_index` for the tag. `fight_phase._spawn_modifiers_for_wave(idx)` filters via `modifiers_for_wave(idx)`. `_stack_offsets` is a fight_phase member that persists across waves.
- **`current_*_spawns` follow the selected wave** in card phase (so the grid markers match). `start_fight_phase` re-points them to wave 0 so any fight-time code reading them sees the actual first-wave layout.
- **`Array.assign(...)`, not `... = (... as Array[X]).duplicate()`** when copying typed arrays out of dictionaries — Godot strips the static type when the value is stored in a Dictionary, so duplicate returns an untyped array that fails strict assignment. The boss-fight branch in `_roll_spawns` pushes untyped `[]`s into `current_waves`.

### Run / map
- **`enter_map_node(pos)` validates reachability.** Floor 0 if no current node, else neighbor — UNLESS `dev_free_travel` is on (Dev toggle on the map screen).
- **Shop is reward-only.** SHOP is no longer a map node. The reward screen has a "Go to Shop" button that calls `GameState.enter_shop_from_reward()` which arms `pending_reward_completion`. On shop exit, `complete_side_phase` checks the flag and routes to `complete_reward_phase` instead of `start_map_phase` — that preserves the boss → `advance_act` path. Don't add direct `start_shop_phase` calls from elsewhere unless the act-advance gate doesn't matter.
- **Reward discounts are rolled per-card per-reward in `start_reward_phase`** and stored in `current_reward_discounts` parallel to `current_reward_options`. Don't recompute discounts in the UI — read via `reward_card_price(idx)` / `reward_card_base_price(idx)` / `reward_card_discount(idx)`. `current_reward_sold` is the per-offer sold flag (cleared on `complete_reward_phase` + `begin_run`).
- **`save_player_stats` no longer auto-heals on death.** `_on_player_died` routes to `start_game_over_phase(false)`. Don't reintroduce auto-heal.
- **Boss reward → `advance_act()`.** Reads `is_boss_fight`, generates next act or wins. Clear `is_boss_fight` before re-entering map.
- **`current_phase` defaults to INTRO** so autoload boots title, not an in-progress run.
- **Per-act scaling stacks with elite multipliers.** `_apply_act_scaling` runs BEFORE `_apply_elite`. Reordering makes act-N elites disproportionately strong.
- **Per-fight weapon flags** (`grenade_launcher_active`, `tesla_rifle_active`, `flamethrower_active`) cleared in BOTH win path (`_advance_wave` final-wave branch) AND loss path (`_on_player_died`). New end-of-fight code paths must clear them.
- **Grenade self-detonation guard is two-part** (`ARM_DELAY` + `add_collision_exception_with(player)`). Removing either causes instant boom at muzzle.

### Boss
- **Boss death requires all 6 weakspots destroyed.** `BossPart._destroyed_emitted` latch prevents double-decrement on multi-shot frames (queue_free is deferred). Don't remove that latch.
- **Boss collision exception with player** (`add_collision_exception_with(_player)` in `_ready`) so phase-2 slams pass through the player rather than snagging.
- **Boss body has no `take_damage`** — bullets that hit the cube body absorb (no damage). Only the thruster/weakspot Area3Ds carry HP.
- **Boss is in `enemy` but NOT `hostile_enemy`.** Parts are in `hostile_enemy`. Don't put the body back in the group — every AoE iterator (tesla, flame, grenade, scarab, friendly turret/bat/crawler) calls `take_damage` on group members; the body has no such method, so it would silently eat the calls and nullify those cards in the boss fight.
- **Weakspots aren't in any group during phase 1** — `set_active(false)` keeps them out of `hostile_enemy` while hidden + collision-disabled, so iterators don't pick a buried target. Re-enabled in `_begin_transition`.
- **Boss arena room is forced** for `is_boss_fight && current_act == 1` via `_pick_random_room` short-circuit. Other acts fall back to the regular pool until they get their own arenas.

### Code patterns
- **`mouse_filter = STOP` on root + recursive `IGNORE` on descendants** is load-bearing for card-area drag. New Control children must follow.
- **Yaw-from-direction**: default Node3D forward is `(0, 0, -1)`. Face delta `(dx, _, dz)` via `atan2(-dx, -dz)` — *not* `atan2(dx, -dz)` (sign error on x flips L/R).
- **Player default forward is -Z**, turret is at +Z. `_spawn_player()` sets `rotation.y = PI`.
- **`hp_changed`/`ammo_changed` from player `_ready`** fire before `fight_phase` connects. `apply_to_player()` re-emits both — don't change without checking call order.
- **Reward + intro/map/upgrade/passive/rest/game_over are script-only Controls, no .tscn.** `main.gd` instantiates a fresh Control + sets the script. **Shop is a script-only `Node3D`** (only non-fight 3D phase) — `main.gd` has a dedicated branch that builds a `Node3D` base for it.
- **Shop mouse-mode handoff:** shop captures the mouse in `_ready`. Opening the remove-card overlay sets visible + flips `_interactions_blocked = true` (freezes player input + movement). Closing the overlay re-captures + unfreezes. Leaving the shop sets visible *before* `complete_side_phase()` so the next phase's UI starts interactive.
- **Label3D text faces +basis.z, NOT -basis.z** (counterintuitive — opposite of Camera3D's default). To make a label face direction `d`, set `rotation.y = atan2(d.x, d.z)`. Verified empirically: a default-rotation Label3D has basis.z = (0,0,1) and reads correctly when the camera is on the +Z side.
- **Front-zone fixed-direction signage uses Label3D yaw=0 to face +Z** (player at +Z, signage at lower z). EXIT sign uses yaw=π because it sits at the +Z front wall and the player approaches it from -Z. Don't blindly copy yaw values between signs — always pick yaw to make `+basis.z` point at the player's expected vantage.
- **Shop items are pickable Node3Ds**, not pedestal metadata. Each item carries `state` (pedestal/hands/cart/counter/bought) + `source_pedestal` + `price` + a small interaction StaticBody3D (`item_ref` meta) so the focus raycast resolves to the item itself when looking at it. The pedestal is just a plinth + label; emptying it = clearing its `item` meta.
- **Held item floats via `_update_held_item_position()`** — reparented to the shop root, position recomputed each physics tick from camera basis + `HELD_OFFSET`. Don't make it a child of the camera/player; that bypasses `move_and_slide` collision and the held item phases through walls.
- **Cart auto-stage drains the queue at `CART_STAGE_INTERVAL`** (0.5s). The queue is repopulated when the player approaches the counter with a grabbed cart full of items. `_play_shuffle_sfx()` is currently a stub — drop a real `AudioStream` into `res://audio/shuffle.ogg` and play it there when audio assets are added.
- **Remove voucher pickup pre-selects** the card to remove via the deck-grid overlay (rather than selecting at checkout). The selected card lives on the voucher item as `remove_target` meta; checkout reads it. Cancelling the overlay aborts the pickup (voucher stays on the pedestal). Returning the voucher to its pedestal clears the pending selection.
- **`Script.new()` for script-only nodes.** Their `extends X` line drives the resulting type.
- **Avoid Node3D property names as locals**: `basis`, `transform`, `position`, `rotation`, `scale`, `name` — use `cam_basis` etc. Also avoid `visible` (Control property).
- **`queue_free` is deferred.** Don't read child counts as ground truth same-frame. The `BossPart` latch is the canonical workaround for "don't fire `destroyed` twice on the same node."
- **Map view defers button placement** — `call_deferred("_place_node_buttons")` because `_map_canvas.size` is 0 until layout.
- **Dot product cone tests** instead of `Vector3.angle_to` — `acos` is expensive on the per-enemy hot path. Pre-compute `cos_half = cos(deg_to_rad(half_angle))` once and compare with `forward.dot(diff_normalized) >= cos_half`.

### Performance
- **Ammo pickup floor-sense throttled** (5 Hz, skipped while idle if cached). Was 60 Hz × N pickups.
- **Black hole pull math at 30 Hz** with delta accumulation. Identical motion, fewer ticks.
- **Heal turret caches player ref** — avoids per-fire `get_first_node_in_group("player")`.
- **EnemyTurret `_aim_dir()` cached per tick.** Was 3-4 calls per frame.
- **EnemyTurret + TurretProjectile reuse `PhysicsRayQueryParameters3D`** instead of allocating a fresh one each frame.
- **Player `_update_recoil` early-exit** when both channels are at rest (most frames).
- **Cone tests use `dot >= cos_half`** instead of `angle_to` (saves an `acos` per enemy per fire-tick on the player flamethrower's 16 Hz hot path).

## Pending

- Acts 2 + 3 bosses (act 1 has `BossDrone` + `boss_arena_act1.tres`; later acts fall back to regular fights with the boss flag).
- Elite unique abilities (currently stat-bumped + tinted).
- Card art slots populated.
- More enemy variety beyond turret/bat/crawler.
- Tutorial / first-run UX.
- More cards welcome.
- `ENERGY_BOOST` enum + dead branch in `play_card_at` could be cleaned up; `MAX_ENERGY_BONUS` passive type could be removed if we accept the renumber risk.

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
│   ├── flame_turret.gd / flame_burst.gd
│   ├── boss_drone.gd / boss_missile.gd / victory_sequence.gd
│   ├── tracer.gd / melee_slash.gd / impact_effect.gd / damage_number.gd
│   ├── status_effects.gd / status_component.gd
│   ├── keyword_registry.gd / keyword_tooltip.gd
│   ├── electric_arc.gd / food_consumable.gd / paint_surface.gd
│   ├── generator.gd / chandelier.gd / planter_box.gd / kitchen_island.gd
│   ├── sprinkler.gd / paint_can.gd / flower.gd / crock_pot.gd
└── resources/
    ├── cards/    (19 .tres: 5 starters + 12 school placeholders + 2 utility _plus)
    ├── passives/ (9 .tres)
    └── rooms/    (14 .tres, including boss_arena_act1)
```
