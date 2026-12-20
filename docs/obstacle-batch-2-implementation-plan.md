# Obstacle Expansion Plan — Batch 2

Status: implemented (batch 2)  
Builds on: [Batch 1 plan](obstacle-forma-implementation-plan.md) and [obstacle ideas](obstacle-ideas.md)  
Goal: add six static obstacles (five lane-scale props plus one full-width slide gate) that deepen the existing jump / slide / lane-change vocabulary, using the Forma + wrapper-scene pipeline without changing jump, slide, or lane-switch timings.

Batch 2 is intentionally **not** about moving hazards. Oncoming cars, rolling barrels, and swinging hooks need their own motion and collision system; they are listed as deferred work in §2.3.

---

## 1. Baseline

### 1.1 What is in the game now

| Action | Player response | Registered templates today |
|---|---|---|
| Jump | Swipe up; clear when `player.y >= JUMP_CLEAR_Y` (0.72 m) | 4 Forma props (`TrafficConeCluster`, `ConstructionBarricade`, `StripedDrum`, `PlanterBox`) + legacy GLB cars |
| Slide | Swipe down; clear only while `is_sliding` | 1 Forma prop (`RoadworkGate`) |
| Lane change | Move out of the blocked lane | 1 Forma prop (`BoxTruck`) |

`map_obstacles` in `scenes/level_city.tscn` contains the six batch-1 wrappers. `map_glb_obstacles` still contributes the legacy car GLB through `_collect_glb()`. Billboards exist in `assets/` but are not registered in the city scene.

### 1.2 Mechanics that constrain the design

| Fact | Source | Consequence for batch 2 |
|---|---|---|
| Lanes are at x = −2, 0, +2; collision is a point-vs-centre test with default `HIT_X = HIT_Z = 0.9`. | `scripts/level.gd`, `scripts/secure/sim_constants.gd` | Lane-scale props must keep collision inside one lane. Wide events need `hit_x` overrides. |
| Jump apex is ~1.84 m, air time ~0.82 s, and time above 0.72 m is ~0.64 s. | `JUMP_FORCE = 9`, `GRAVITY = 22` | Any non-tall, non-overhead prop is jump-cleared regardless of visual height. Jump props must look low; tall props must carry `tall`. |
| Slide lasts the slide animation length (0.75 s fallback). | `scripts/player_script.gd` | Overhead props need a clear low bar/panel and a `hit_z` window near 0.7 m so the slide cue is readable at speed. |
| Scroll speed starts at 15 m/s and rises by 2 m/s every 10 s (27 m/s at 60 s, 39 m/s at 120 s). | `SimConstants.scroll_speed_at_sec` | Gate placement must leave enough room between rows; full-width events need a cooldown. |
| The live obstacle timer spawns a new row every 1.6–2.8 s and chooses one action kind per row. | `scripts/level.gd` | A full-width event can replace a normal row; it must not also spawn a second lane row in that cycle. |
| `_pick_obstacle_template()` avoids only the single last template of any kind, and only in the live spawner. | `scripts/level.gd` | With slide=1 and tall=1 today, props repeat constantly; per-kind anti-repeat is needed for batch 2 to feel varied. |
| Scale is `target_height / measured_height` with ±10% jitter. | `_obstacle_scale_for_template()` | A 6.4 m gate must opt out of jitter, or its posts stop lining up with the lanes. |
| `full_width` metadata is described in the batch-1 plan but is not read anywhere yet. | code search | Full-width pool separation and dedicated spawn paths must be implemented before the gate ships. |
| `SECURE_SPAWNS` is `false`, but `SegmentMapGen` is the deterministic replay path. | `SimConstants`, `scripts/secure/segment_map.gd` | Live and secure spawners must agree on action rules. Changing deterministic output requires a `SIM_VERSION` bump. |

---

## 2. Obstacle slate

### 2.1 Visual grammar

Keep the existing three-signal language:

- **Low clutter / street objects** → jump
- **Hanging bar, panel, or beam** → slide
- **Large vehicle** → change lane
- **Anything spanning every lane** → a single dedicated event, never a normal row template

### 2.2 Batch 2 assets

Sizes are gameplay-world dimensions in metres as **W × D × H**; the wrapper test stores them as `Vector3(W, H, D)`. Follow the existing Forma convention: front faces −Y in Forma (−Z in Godot), centred on X/Y, base at Z = 0, authored at final size.

| # | Asset / wrapper root | Action | W × D × H | `target_height` | Root metadata | Tri budget |
|---|---|---|---|---|---|---|
| 1 | `newspaper_boxes` / `NewspaperBoxes` | Jump | 1.15 × 0.58 × 1.04 | 1.04 | `obstacle_type="jump"`, `barrier_safe=true`, `fixed_yaw=0.0` | ≤ 450 |
| 2 | `overturned_cart` / `OverturnedCart` | Jump | 0.95 × 1.08 × 0.92 | 0.92 | `obstacle_type="jump"`, `barrier_safe=true`, `fixed_yaw=0.0` | ≤ 650 |
| 3 | `hanging_banner` / `HangingBanner` | Slide | 1.52 × 0.30 × 2.45 | 2.45 | `obstacle_type="slide"`, `slide_clear=true`, `fixed_yaw=0.0`, `hit_z=0.7` | ≤ 450 |
| 4 | `overhead_pipe_gantry` / `OverheadPipeGantry` | Slide | 1.55 × 0.46 × 2.35 | 2.35 | `obstacle_type="slide"`, `slide_clear=true`, `fixed_yaw=0.0`, `hit_z=0.7` | ≤ 550 |
| 5 | `delivery_van` / `DeliveryVan` | Tall | 1.50 × 4.15 × 2.25 | 2.25 | `obstacle_type="tall"`, `tall=true`, `fixed_yaw=0.0`, `hit_x=0.78`, `hit_z=2.08` | ≤ 900 |
| 6 | `full_width_scaffold_gate` / `FullWidthScaffoldGate` | Slide (full width) | 6.40 × 0.36 × 2.60 | 2.60 | `obstacle_type="slide"`, `slide_clear=true`, `full_width=true`, `fixed_scale=true`, `fixed_yaw=0.0`, `hit_x=3.2`, `hit_z=0.7` | ≤ 900 |

Total model budget: **≤ 3,900 triangles**, target **≤ 110 KB** combined GLB payload.

#### Asset notes

1. **Newspaper boxes (jump)** — two vending boxes side by side on short legs, in red and blue enamel with pale paper windows and a steel base. This adds an urban street silhouette that is not another orange-and-white roadwork prop. Both boxes stay inside 1.15 m so the prop remains a single-lane jump.
2. **Overturned cart (jump)** — a tipped shopping cart with a visible tubular frame, four wheels, and lift handle. Big diagonal silhouette and bright accent colour separate it from the planter and barricade. Build the basket from a handful of frame bars rather than a dense wire grid to stay under budget.
3. **Hanging banner (slide)** — two slim posts at x = ±0.71 carry a fabric banner whose bottom edge sits at 1.05 m and top beam at 2.45 m. Different silhouette from the existing rectangular scaffold bar: broad coloured panel, white stripe/chevron geometry, no text. No centre support.
4. **Overhead pipe gantry (slide)** — a round, hazard-banded utility pipe (diameter ~0.20 m, bottom edge at 0.98 m) on two braced posts, with flanges and a valve wheel. The circular crossbar and industrial materials distinguish it from both the existing gate and the banner.
5. **Delivery van (tall)** — sloped hood, large windshield, tall cargo body with a contrasting side panel, four wheels. It must read as a vehicle that is too tall to jump and is clearly longer than the box truck's cab alone. The 0.78 m half-width keeps it inside one lane; 2.08 m half-depth matches the 4.15 m body. Front faces the player with `fixed_yaw=0.0`.
6. **Full-width scaffold gate (slide)** — the all-lane "wall" counterpart to the secure path's jump barrier. Side posts sit at x = ±3.10, just outside the outer lane edges, with a clear opening of ~6.1 m and **no centre posts**. A continuous hazard-striped crossbar has its underside at 1.05 m, with three downward chevron panels above the lane centres (−2, 0, +2) to signal the slide action. The top beam reaches 2.60 m. `hit_x=3.2` covers every legal player x plus lane-switch positions; `hit_z=0.7` gives a readable, non-tunnelling slide window. It must keep exact scale because ±10% shrink would visibly pull the posts in toward the lanes and break alignment.

No new collision shapes are authored; the game continues to use the manual sweep in `level.gd`.

### 2.3 Evaluated and deferred

| Idea | Decision | Reason |
|---|---|---|
| Store awning / hanging shop sign | Defer | Semantically belongs to the sidewalk edge, not the middle of a traffic lane. Revisit only if obstacles can extend from the roadside. |
| City bus / garbage truck | Defer | Too wide/long for 2 m lanes without distorting the proportions or blocking a lane for too long. The van is the second tall silhouette. |
| Overhead AC duct | Reject | Same gameplay and near-identical silhouette as the overhead pipe gantry. |
| Oncoming car, rolling barrel, swinging crane hook | Separate phase | Each needs per-obstacle velocity/motion, swept or dynamic collision, deterministic map fields, and some form of warning. Do not bundle this into a static-prop batch. |
| Lane-wide jump event beyond the existing secure barrier | Out of scope | The existing secure barrier chunk already supplies this event. |

---

## 3. Metadata contract

Batch 2 adds two optional root metadata keys. Both are copied automatically from wrapper → template → mover by the existing pipeline.

| Key | Type | Meaning |
|---|---|---|
| `full_width` | bool | Template occupies all lanes as one centred event. Excluded from every normal lane pool. Requires `slide_clear`, `fixed_scale`, and an explicit `hit_x` covering x ∈ [−2, +2]. |
| `fixed_scale` | bool | Scale to `target_height / measured_height` with **no** random ±10% jitter. Used by the full-width gate so geometry stays aligned with lanes. |

Existing keys keep their meaning: `obstacle_type`, `barrier_safe`, `slide_clear`, `tall`, `fixed_yaw`, `hit_x`, `hit_z`, `target_height`.

Example wrapper, `models/obstacles/full_width_scaffold_gate.tscn`:

```text
[gd_scene load_steps=2 format=3]

[ext_resource type="PackedScene" path="res://assets/obstacles/full_width_scaffold_gate.glb" id="1"]

[node name="FullWidthScaffoldGate" type="Node3D"]
metadata/target_height = 2.6
metadata/obstacle_type = "slide"
metadata/slide_clear = true
metadata/full_width = true
metadata/fixed_scale = true
metadata/fixed_yaw = 0.0
metadata/hit_x = 3.2
metadata/hit_z = 0.7

[node name="Model" parent="." instance=ExtResource("1")]
```

Invariants enforced by tests:

- `barrier_safe=true` only on `obstacle_type="jump"`; the secure jump barrier may select only those templates.
- `slide_clear` only on `obstacle_type="slide"`. Lane slide props have `hit_z <= 0.75`; the full-width gate additionally has `full_width=true`, `fixed_scale=true`, and `hit_x >= 2.9`.
- `tall=true` only on `obstacle_type="tall"` and never with `barrier_safe`.
- Every wrapper sets `target_height` and `fixed_yaw`.
- Exactly one full-width template is registered in batch 2.

---

## 4. Code changes

### 4.1 `scripts/level.gd` — template helpers and spawn point

1. **Full-width helpers**
   - `_is_full_width(tpl) -> bool` reads `full_width`.
   - `_templates_for_kind(kind)` **excludes** full-width templates.
   - `_templates_full_width()` returns templates where `_template_type(tpl) == "slide"` and `_is_full_width(tpl)`.
2. **Fixed scale**
   - In `_obstacle_scale_for_template()`, when `fixed_scale` is present, use `target_h = tpl.get_meta("target_height")` and skip the random 0.9–1.1 multiplier. Existing props keep current behaviour.
3. **One instantiation helper**
   - Extract the duplicated mover creation from `_spawn_obstacle()` and `_spawn_seeded_obstacle()` into a single `_instantiate_obstacle(tpl, x, rng, meta := {})` helper.
   - It creates the mover, adds it to `obstacles`, positions it at `(x, 0, startz)`, applies yaw, applies scale, and copies replay metadata (`object_id`, `spawn_lane`, `map_distance`) when present.
   - Gate spawning and lane spawning then share the same transform, yaw, and scale path.
4. **Per-kind anti-repeat selection**
   - Replace `_last_obstacle_template` with `_last_template_by_kind: Dictionary`.
   - `_pick_obstacle_template(pool, kind, rng = null)` chooses uniformly from the pool **excluding the last template picked for that kind** when the pool has more than one entry. Pass a `SeededRng` in the secure path so selection stays deterministic.
   - This matters immediately: batch 2 brings tall to 2 templates and lane-scale slide to 3; without this fix, repeats are frequent and depend on a global last pick from another kind.

### 4.2 `scripts/level.gd` — collision predicate

The collision rules themselves already support all six new props once metadata is correct. Extract the decision from `_physics_process()` so it can be unit tested without simulating a full run:

```gdscript
func _obstacle_hits_player(r: Node3D, pp: Vector3, sliding: bool) -> bool:
    var rp: Vector3 = r.global_transform.origin
    var hx: float = float(r.get_meta("hit_x", HIT_X))
    var hz: float = float(r.get_meta("hit_z", HIT_Z))
    if absf(rp.z - pp.z) >= hz or absf(rp.x - pp.x) >= hx:
        return false
    if r.has_meta("slide_clear"):
        return not sliding
    if r.has_meta("tall"):
        return true
    return pp.y < JUMP_CLEAR_Y
```

`_physics_process()` keeps the existing invulnerability/shield handling after this predicate returns true. No changes to jump, slide, lane-switch, or power-up timing.

### 4.3 `scripts/level.gd` — live full-width gate event

Add three constants near the other obstacle constants:

```gdscript
const FULL_WIDTH_MIN_SEC: float = 60.0
const FULL_WIDTH_CHANCE: float = 0.08
const FULL_WIDTH_COOLDOWN_CYCLES: int = 3
```

Flow in `_on_spawn_obstacle_timer_timeout()`:

1. Reset `spawn_obstacle_timer.wait_time` as today.
2. If `_gate_cooldown > 0`, decrement it and spawn a normal row.
3. Otherwise, if a pure helper `_full_width_roll_passes(elapsed_sec, cooldown, roll)` says yes and `_templates_full_width()` is non-empty:
   - pick a full-width template for kind `"full_width"`;
   - call `_instantiate_obstacle(tpl, 0.0, null)` once;
   - set `_gate_cooldown = FULL_WIDTH_COOLDOWN_CYCLES`;
   - return **without** spawning a normal lane row in this cycle.
4. Every normal row keeps the current 1–2 blocked lanes from `_templates_for_kind(kind)`; that pool can no longer contain the gate.

Notes:

- The 60 s threshold uses `RunManager.run_scroll_elapsed_sec()`, matching the current difficulty ramp.
- At 8% per eligible cycle plus a three-cycle cooldown, the gate is an occasional set-piece, not a regular third row type. Existing 1.6–2.8 s row spacing already gives at least 24 m between rows at base speed, enough separation from nearby jumps/slides; the cooldown protects that gap if timer values change later.
- Because the gate is spawned alone at x = 0, no normal row can share its distance.

### 4.4 Secure path — `segment_map.gd` and `sim_constants.gd`

`SECURE_SPAWNS` stays `false`, but the deterministic map generator must model the gate correctly now so it can be enabled without another rules pass.

1. **Constants** in `SimConstants`:
   - `GATE_CHUNK_CHANCE = 0.08`
   - `GATE_MIN_DIFFICULTY = 0.08` (skip early chunks so the gate is introduced after the opening ramp)
2. **Generation** in `SegmentMapGen.generate()`:
   - For each chunk, roll for a gate chunk before the barrier roll.
   - If the chunk is a gate chunk: skip the barrier and all normal rock placement for that chunk; reset `lane_last_rock` for all three lanes to the gate distance; spawn one `"gate"` entry and its approach coin trail along the centre lane.
   - Otherwise keep the existing barrier chunk and rock logic unchanged.
   - A `"gate"` entry has the shape:

     ```gdscript
     {
         "kind": "gate",
         "lane": 1,                 # centre lane; the visual spans all three
         "distance": base_dist,     # rounded like rock distances
         "object_id": object_id,
         "template_kind": "slide",
         "full_width": true,
     }
     ```

   - Making the gate chunk free of other rocks guarantees an unobstructed approach and exit in every lane, independent of `MIN_ROCK_GAP`, and keeps barrier, gate, and rock cases mutually exclusive.
3. **Dispatch** in `_spawn_map_entry()`:
   - Add `"gate": _spawn_seeded_gate(entry)`.
4. **`_spawn_seeded_gate(entry)`** in `level.gd`:
   - Select from `_templates_full_width()` using the per-entry `SeededRng` as the secure path does today.
   - Spawn exactly one mover at x = 0 via `_instantiate_obstacle(tpl, 0.0, rng, meta)` with `object_id`, `spawn_lane = 1`, and `map_distance` set for crash reporting/replay.
   - If no full-width template exists, return without spawning; tests guarantee registration.
5. **Normal rock filtering**: `_spawn_seeded_obstacle()` skips any template with `full_width`, in addition to the existing kind and `barrier_safe` filters. Barrier chunks continue to request only `template_kind="jump"` and `barrier_safe=true`.
6. **Versioning**: bump `SimConstants.SIM_VERSION` from `11` to `12`, update the default in `scripts/post_export_web.py` to match, regenerate backend golden maps, and deploy backend acceptance for version 12 before/with the client build. Deterministic output changes because of gate chunks and the anti-repeat template selection.

---

## 5. Spawn and difficulty rules

| Situation | Rule |
|---|---|
| Normal live row | One action kind (`jump` / `slide` / `tall`), 1–2 blocked lanes, 1–2s free lanes remain. Weights stay 60/25/15 → 45/30/25 over 90 s. |
| Live full-width gate | Not before 60 s; replaces a normal row; 8% chance per eligible cycle; 3 normal cycles cooldown afterwards; one centred gate instance. |
| Lane templates per kind | Jump: 4 new wrappers + 2 batch-2 jump props + legacy cars. Slide: roadwork gate + banner + pipe gantry. Tall: box truck + delivery van. Full-width is never in a lane pool. |
| Anti-repeat | Within a kind, never choose the same template twice in a row. A jump row between two tall rows does not reset the tall anti-repeat memory. |
| Secure normal rock | Uses the same action kinds; accepts only lane-scale templates matching the entry kind. |
| Secure jump barrier | Unchanged: 3 lanes, `template_kind="jump"`, `barrier_safe=true` only. Never a gate or tall prop. |
| Secure full-width gate | Dedicated `"gate"` entry in a gate-only chunk, never mixed with rocks/barriers; includes centre-lane approach coins. |
| Early game | No full-width gate before `FULL_WIDTH_MIN_SEC` (live) or `GATE_MIN_DIFFICULTY` (secure). Existing jump weight bias covers the opening. |

No per-template weights are introduced in this batch. Variety comes from more silhouettes per action and the anti-repeat rule.

---

## 6. Asset and repository workflow

1. Add one source per asset in `models/forma/obstacles/`:
   - `newspaper_boxes.forma`, `overturned_cart.forma`, `hanging_banner.forma`
   - `overhead_pipe_gantry.forma`, `delivery_van.forma`, `full_width_scaffold_gate.forma`
2. `tools/build_obstacles.sh` already globs `*.forma`, so new sources are picked up automatically. Extend the script with a checked-in per-asset budget table (`name`, max triangles, max GLB bytes) so a build fails on budget overrun instead of only printing the numbers.
3. Run `./tools/build_obstacles.sh`, which writes:
   - `assets/obstacles/<name>.glb`
   - previews and reference JSON under `docs/previews/obstacles/` (gitignored, excluded from export)
4. Add wrappers in `models/obstacles/` with metadata from §2.2.
5. Register all six wrappers in `map_obstacles` in `scenes/level_city.tscn`.
6. Run the Godot import so committed `.glb.import` files exist for each new GLB.
7. No export preset change is expected: `models/forma/*`, `tools/*`, and `docs/*` are already excluded, while `assets/obstacles/*` is included.

---

## 7. Test plan and acceptance

### 7.1 Automated checks

Extend `tests/test_obstacles.gd`:

- Add the six wrappers to `WRAPPERS`, `EXPECTED_SIZES`, and expected collected names.
- Relax the blanket `combined.size.x > 1.65` failure only for wrappers with `full_width=true`; for those, assert width ≈ 6.40 m and `hit_x >= 2.9`. Lane-scale wrappers keep the 1.65 m limit.
- Assert metadata invariants from §3, including `fixed_scale` and `full_width`, and that both collection and scene registration include all six new wrappers.
- Pool checks:
  - `_templates_for_kind("slide")` contains the three lane slide templates and **not** the gate.
  - `_templates_full_width()` returns exactly the gate.
  - Every jump template is `barrier_safe`; no slide/tall/full-width template is.
- Scaling check: `_obstacle_scale_for_template()` returns exact uniform scale for the fixed-scale gate across repeated calls; ordinary props still vary within 0.9–1.1× target height.
- Anti-repeat check: repeated `_pick_obstacle_template` calls with pools of size 2 and 3 never repeat the previous pick of the same kind and eventually use every template.
- Collision predicate check: for every wrapper, assert:
  - jump prop: hit at y < 0.72, clear at y ≥ 0.72, sliding does not clear it;
  - tall prop: hit at y = 0 and y = 1.8, sliding does not clear it;
  - lane slide prop: hit when running or jumping, clear only while sliding;
  - full-width gate: clears sliding at x = −2, 0, +2 and hits running/jumping at all three lane centres.

Add `tests/test_obstacle_spawns.gd` (or a second section in the obstacle suite) and wire it into `run_tests.sh`:

- Live gate eligibility helper: false below 60 s, false while cooldown > 0, respects the 0.08 roll threshold.
- Full-width event: force an eligible gate roll with the level instantiated; assert exactly one full-width mover at x = 0 and that the normal lane spawn helper did not run in that cycle.
- Secure map across at least 20 seeds:
  - deterministic: two `generate(seed)` calls are equal;
  - every `"gate"` entry has `lane=1`, `template_kind="slide"`, and `full_width=true`;
  - every gate chunk contains no `"rock"` entries and no barrier-safe entries;
  - at least one gate appears over the sampled seeds, and none appears in chunks below `GATE_MIN_DIFFICULTY`;
  - barrier entries remain jump + `barrier_safe`, and all three action kinds still appear in normal rocks.
- Secure dispatch with the level instantiated:
  - a `"rock"` entry with `template_kind="slide"` never spawns the gate even after many seeds;
  - a `"gate"` entry spawns one gate at x = 0 with slide metadata.

Baseline commands:

```bash
./tools/build_obstacles.sh
godot --headless --path . --import
./run_tests.sh
```

### 7.2 Manual playtest

- At base speed and after 90 s: every new jump prop clears on a normal jump with no visual clipping; low props do not look taller than the jump arc.
- Each slide prop reads as "duck under"; running and jumping into it kills; sliding through clears with visible headroom; collision feels aligned with the lowest bar/panel.
- Delivery van: jumping into it always kills; changing lanes early enough always avoids it; it never collides from the adjacent lane; silhouette is distinct from the box truck in the player camera.
- Full-width gate: appears only after 60 s, never immediately after another gate, never shares a row with another obstacle; sliding clears in every lane; running or jumping kills in every lane; posts sit outside the drivable lanes at base and high speed.
- Confirm no random yaw on any new prop and no visible scale drift on the gate after many spawns.
- Secure mode check on a test build with `SECURE_SPAWNS=true`: gate chunks produce one centred gate plus centre-lane coins; jump barriers remain jump-only; no mixed impossible rows.

### 7.3 Web export

- New GLBs import cleanly, no missing materials, total added GLB payload ≤ 110 KB.
- Frame time is unchanged in the web build.
- `models/forma/*`, `tools/*`, and `docs/*` remain out of the export; all six new GLBs are included.

---

## 8. Work breakdown and PR order

| Work package | Deliverable | Estimate |
|---|---|---|
| WP0 | Template helpers: full-width pools, `fixed_scale`, `_instantiate_obstacle`, per-kind anti-repeat, collision predicate | 0.5 day |
| WP1 | Build-script budget check + six Forma sources, GLBs, previews | 1.5–2 days |
| WP2 | Six wrappers, `level_city.tscn` registration, `.import` files, wrapper tests | 0.5 day |
| WP3 | Live full-width event + secure gate chunks/dispatch + `SIM_VERSION`/golden-map update | 0.5–1 day |
| WP4 | Spawn/predicate tests, manual playtest, web export check | 0.5 day |

Total: roughly **3.5–4.5 developer days**.

Suggested PRs, each independently testable:

1. **PR A — spawner mechanics groundwork (WP0):** no visible content change; existing wrappers and tests still pass plus new helper tests.
2. **PR B — five lane-scale props (WP1 partial + WP2 for props 1–5):** jump, slide, and tall variety is playable without the full-width event.
3. **PR C — full-width gate (WP1 full-width + WP3):** asset, wrapper, live event, secure map entry, tests, version bump. Coordinate the version change with backend golden maps.
4. Final verification: playtest notes and web build check (WP4); no separate feature PR required.

---

## 9. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Full-width gate leaks into a normal lane row (spawned at x = ±2, or as part of a 1–2 lane row) | Exclude `full_width` in `_templates_for_kind()` and in `_spawn_seeded_obstacle()`; spawn only through the dedicated live and secure gate paths; add pool and dispatch tests. |
| Gate shrinks/grows and posts no longer line up with lanes | Set `fixed_scale=true` on the wrapper and enforce it in `_obstacle_scale_for_template()`; test exact scale. |
| Gate appearance collides with the next row or repeats too quickly | Gate replaces the whole row; three-cycle cooldown; live rows are already at least 1.6 s apart; secure gate uses a rock-free chunk. |
| Mixed impossible row in secure mode | Barrier rows remain `jump` + `barrier_safe`; gate is a separate entry kind with slide templates only; never place barrier and gate in the same chunk. |
| Existing obstacle test rejects the 6.4 m gate | Scope the 1.65 m width limit to non-full-width wrappers and assert explicit full-width width/hit coverage instead. |
| Tall or slide props still repeat too often | Per-kind anti-repeat selection; tall pool grows to 2 and lane-slide pool to 3. |
| Seeded template choice becomes non-deterministic | Pass the entry's `SeededRng` into selection; keep anti-repeat state per run; bump `SIM_VERSION` and regenerate golden maps. |
| A new door/bar/panel looks different in preview than from the running camera | Render Forma previews at the player-camera angle, then check in-game at 15, 27, and 39 m/s; adjust bar underside or add hazard contrast before sign-off. |
| Wide gate causes an unfair collision at lane-switch x positions | `hit_x=3.2` covers all legal x; posts are visual only and sit at ±3.10 with a 6.1 m opening; logic is independent of visual mesh and verified at x = −2, 0, +2. |
| Web payload grows | Solid-colour PBR materials only, no textures/alpha, strict per-asset tri and GLB byte budgets enforced by the build script, 110 KB total cap. |

---

## 10. Definition of done

- Six new Forma sources build strictly watertight and non-manifold-free within budget; committed GLBs and `.import` files exist.
- Six wrappers with valid metadata are registered in `map_obstacles`; no new colliders are added.
- Lane-scale pool counts are jump 6 props (plus legacy cars), slide 3, tall 2; one full-width slide gate is available only through the dedicated event paths.
- Live gate rules (60 s minimum, 8% chance, 3-cycle cooldown, single centred instance) and secure gate rules (dedicated rock-free gate chunk, centre-lane coins) are covered by automated tests.
- Collision predicate tests cover every new wrapper; all existing tests pass after the `SIM_VERSION` bump and golden-map regeneration.
- Manual playtest passes at base and high speed, and the web build delta stays within the 110 KB payload budget.

---

## 11. Implementation notes (batch 2)

Landed files:

- Forma sources: `models/forma/obstacles/newspaper_boxes.forma`, `overturned_cart.forma`, `hanging_banner.forma`, `overhead_pipe_gantry.forma`, `delivery_van.forma`, `full_width_scaffold_gate.forma`
- Generated GLBs and `.import` files: `assets/obstacles/` (all six new assets)
- Wrapper scenes: `models/obstacles/*.tscn` (all six new wrappers)
- Build budget table: `tools/obstacle_budgets.tsv`, enforced by `tools/build_obstacles.sh`
- Gameplay changes: `scripts/level.gd`, `scripts/secure/segment_map.gd`, `scripts/secure/sim_constants.gd`
- Version references: `scripts/post_export_web.py`, `build_web_local.sh`, `.github/workflows/deploy-pages.yml`
- Registration: `scenes/level_city.tscn` (`map_obstacles` now has 12 wrappers)
- Tests: extended `tests/test_obstacles.gd`, new `tests/test_obstacle_spawns.gd`, wired into `run_tests.sh`

Final asset measurements (W × D × H, budgeted by the build script):

| Asset | Tris | W × D × H (m) | GLB bytes |
|---|---:|---|---:|
| `newspaper_boxes` | 204 | 1.15 × 0.58 × 1.04 | 13,956 |
| `overturned_cart` | 524 | 0.95 × 1.08 × 0.91 | 22,008 |
| `hanging_banner` | 176 | 1.52 × 0.30 × 2.45 | 13,580 |
| `overhead_pipe_gantry` | 464 | 1.55 × 0.46 × 2.35 | 21,276 |
| `delivery_van` | 492 | 1.50 × 4.15 × 2.25 | 23,328 |
| `full_width_scaffold_gate` | 348 | 6.40 × 0.36 × 2.60 | 16,612 |

Total new GLB payload: **110,760 bytes (108.2 KiB)**, with 3,900 total tri budget. All 12 assets pass strict watertight / non-manifold checks through `./tools/build_obstacles.sh`.

Implementation deviations and notes:

- `overturned_cart` measures 0.907 m high; its wrapper keeps `target_height = 0.92` so the runtime normalises it to 0.92 m. The wrapper size test uses a 0.06 m tolerance (expected 0.91 m).
- The wrapper size test now computes tight bounds from transformed mesh vertices instead of transforming `MeshInstance3D.get_aabb()`. Forma's GLB exporter deduplicates identical primitives into shared meshes with node transforms; transforming the source AABB inflated rotated pieces (e.g. the pipe gantry measured 1.71 m wide and the gate 6.48 m wide via padded AABBs, while tight vertex bounds are 1.55 m and 6.40 m). This matches the batch-1 convention of comparing tight bounds.
- `_obstacle_hits_player()` is the shared collision predicate; the power-up/shield handling stays in `_physics_process()` and runs only when the predicate reports a hit.
- Live gate eligibility is isolated in `_full_width_roll_passes(elapsed_sec, cooldown, roll)`; the timeout path decrements cooldown on the next three cycles before the gate can roll again.
- Secure gate chunks are rock-free and barrier-free, place one centred `"gate"` entry with a centre-lane approach coin trail, and mark all three `lane_last_rock` values. Normal rocks never select a `full_width` template.
- `SIM_VERSION` is now `12`; the default in `scripts/post_export_web.py`, `build_web_local.sh`, and `.github/workflows/deploy-pages.yml` were updated together. Backend golden maps live outside this repository and were **not** regenerated here; run `scripts/secure/export_golden_maps.gd` from the backend workspace and deploy backend acceptance for version 12 alongside this client.
- The new test script accesses autoloads through `root.get_node("RunManager")` / `root.get_node("SimConstants")` because SceneTree `-s` scripts are compiled before autoload names resolve as globals.

Verification run:

- `./tools/build_obstacles.sh` — all 12 assets pass strict checks and budgets.
- `godot --headless --path . --import` (Godot 4.7.2) — all 12 obstacle GLBs import with `.import` files.
- `./run_tests.sh` — standup suite, obstacle wrapper suite (12 wrappers), and obstacle spawn/gate suite all pass.
- Web release export with the project encryption key completed and packed all 12 obstacle assets; `models/forma/*`, `tools/*`, and `docs/*` were absent from the pack. The new six GLBs add 110,760 raw bytes.
- Pending environment-dependent checks: interactive base/high-speed playtest and backend golden-map regeneration.
