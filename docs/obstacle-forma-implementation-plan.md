# Obstacle Expansion Plan — Forma Pipeline

Status: implemented (batch 1)  
Source ideas: [docs/obstacle-ideas.md](obstacle-ideas.md)  
Goal: add a first batch of six readable obstacles covering all three actions (jump, slide, lane-change), generated as low-poly GLBs with Forma, then wire them into the existing spawner without changing the core runner feel. The existing billboards already give slide a second silhouette; batch 2 adds a second tall vehicle and the wide gate.

---

## 1. Current-state findings that shape the plan

| Finding | Consequence |
|---|---|
| `map_obstacles` PackedScenes go through `_collect_packed()` in `scripts/level.gd`. It keeps the whole scene (all meshes) as one template and copies root metadata onto the mover. | **Use wrapper `.tscn` scenes** around each Forma GLB. This preserves multi-part models and metadata with no importer changes. |
| `_collect_glb()` splits a GLB into multiple templates when the root has several children, and special-cases billboards by path name. | Do **not** put a multi-part Forma GLB directly in `map_glb_obstacles`; a cone cluster would become three unrelated cones. |
| `_obstacle_scale_for_template()` rescales anything without `target_height` to 0.82–1.05 m tall. | Every new wrapper root must set `target_height`. |
| `_physics_process()` only distinguishes `slide_clear` from "jumpable", with no height/tall check. | A bus/box truck would be jump-clearable. Add the `tall` branch before using tall props. |
| Both spawn paths apply a random Y rotation unless the template is `slide_clear` or `is_car`. | Barricades, planters, signs, and gates need a `fixed_yaw` / `y_rot` meta path. |
| Collision is a single point test with constants `HIT_X`/`HIT_Z` (0.9 m). | A 4 m truck or a 6 m gate needs per-template `hit_x` / `hit_z` overrides. |
| `SECURE_SPAWNS` is currently `false`, but `segment_map.gd` is still the deterministic path. | Keep both spawners consistent; barrier rows must never receive slide/tall props. |

---

## 2. Scope and asset inventory

### Batch 1 — the six props to ship first

Dimensions are **Forma axes** (X = width, Y = depth, Z = height), in metres. All models are centered on X/Y and rest at Z = 0.

| # | Asset | Action | Footprint W × D | Height | `target_height` | Wrapper metadata | Budget |
|---|---|---|---|---|---|---|---|
| 1 | Traffic cone cluster (3 cones) | Jump | 1.0 × 0.8 | 0.62 | 0.65 | `obstacle_type="jump"`, `barrier_safe=true` | ≤ 700 tris |
| 2 | Construction A-frame barricade | Jump | 1.3 × 0.55 | 1.05 | 1.05 | `obstacle_type="jump"`, `barrier_safe=true`, `fixed_yaw=0.0` | ≤ 300 tris |
| 3 | Striped oil drum | Jump | 0.65 × 0.65 | 0.92 | 0.92 | `obstacle_type="jump"`, `barrier_safe=true` | ≤ 300 tris |
| 4 | Concrete planter box + shrub | Jump | 1.15 × 0.9 | 0.85 | 0.85 | `obstacle_type="jump"`, `barrier_safe=true`, `fixed_yaw=0.0` | ≤ 700 tris |
| 5 | Roadwork scaffold gate (one lane) | Slide | 1.61 × 0.30 | 2.30 | 2.30 | `obstacle_type="slide"`, `slide_clear=true`, `fixed_yaw=0.0`, `hit_z=0.7` | ≤ 500 tris |
| 6 | Box truck | Tall | 1.45 × 4.2 | 2.70 | 2.70 | `obstacle_type="tall"`, `tall=true`, `fixed_yaw=0.0`, `hit_x=0.75`, `hit_z=2.1` | ≤ 900 tris |

Suggested materials: 3–5 solid-colour PBR materials per asset (plastic, painted metal, concrete, glass, rubber). No textures, alpha, or transmission in batch 1 — this keeps the web build small and the silhouettes readable at 15 m/s.

### Batch 2 — after batch 1 is playtested

- Newspaper box / mailbox (jump)
- Shopping cart or tipped scooter (jump)
- Low store awning / hanging shop sign (slide)
- Hanging banner between posts (slide)
- Overhead pipe / AC duct (slide)
- Full-width scaffold gate (slide, all 3 lanes) — see §6.6
- Food truck or delivery van (tall)

The full-width gate is the highest-value follow-up because it mirrors the existing all-lane jump barrier and gives slide a clear "wall" event.

---

## 3. Forma authoring conventions

### 3.1 Coordinates and orientation

Forma is Z-up; the GLB exporter bakes Y-up for Godot:

| Forma | Godot |
|---|---|
| +X | +X |
| +Y | −Z |
| +Z | +Y |

Author the **front of the prop toward −Y**. The player looks toward −Z, and obstacles travel from `z = -50` toward `z = 0`, so the model's front will face the player. Set `fixed_yaw = 0.0` on asymmetrical props. Do not rely on random yaw for signs, gates, planters, or barricades.

### 3.2 Origin and scale

- Centre the model on the X/Y origin.
- Put the lowest point at `z0 = 0` (feet/tyres/base touch the ground).
- Model at final gameplay size; `target_height` then only applies the existing ±10% variation.
- Keep one-lane props within roughly **1.5 m width**. The gate may use 1.6 m because it is overhead-only, but posts must stay inside the lane's ±0.9 m hit window where possible.

### 3.3 Model structure

- Use several named parts (`group("gate/post_left")`) rather than one giant boolean union.
- Overlap parts slightly (2–5 cm) where they join; avoid zero-thickness contact.
- Use `segs=12–24` for cylinders; use `decimate` only if a shrub/tree exceeds budget.
- Keep the source one `.forma` file per obstacle. Shared helpers can be copied or defined per file; there is no script include mechanism in Forma-Pipe.
- Prefix temporary cutters with `_` so they do not export.

### 3.4 Tested reference snippet (traffic cone cluster)

```forma
# Traffic cone cluster — jump-over, front faces -Y, base at Z=0.
def mk_cone() = cone(0.22, 0.035, 0.62, segs=12, z0=0)
  | mat("cone_orange", color=(0.95, 0.32, 0.04), roughness=0.75)
def mk_band() = cyl(0.155, 0.10, segs=12, z0=0.31)
  | mat("cone_white", color=(0.92, 0.92, 0.88), roughness=0.55)
def cone_at(x, y) = mk_cone() | add(mk_band()) | move(x, y, 0)

a = cone_at(-0.28,  0.20) | group("cluster/a")
b = cone_at( 0.28,  0.20) | group("cluster/b")
c = cone_at(  0.00, -0.20) | group("cluster/c")
```

Export with `--scene` so all three cones stay in one GLB:

```bash
forma eval --strict --scene --unit m \
  --out assets/obstacles/traffic_cone_cluster.glb \
  --render docs/previews/obstacles/traffic_cone_cluster.png \
  --draw docs/previews/obstacles/traffic_cone_cluster.svg \
  --json models/forma/obstacles/traffic_cone_cluster.forma \
  > docs/previews/obstacles/traffic_cone_cluster.json
```

### 3.5 Verification gates per model

Every source must report:

- `WT=ok` and `NM=0` from `forma eval --strict`
- `forma lint --json` (or `eval --critique`) reports no unexpected contact/gap warnings
- Expected `bbox` and `size` (within a few cm of the table)
- Triangle count at or below the budget
- A rendered preview that reads from the player camera angle
- No floating/sunken base when instantiated in Godot

---

## 4. Repository layout

```
models/forma/obstacles/          # Forma source (.forma), committed
assets/obstacles/                # generated .glb, committed
models/obstacles/                # wrapper .tscn with game metadata
docs/previews/obstacles/         # generated PNG/SVG/JSON reference (gitignored, excluded from export)
tools/build_obstacles.sh         # regenerate all GLBs
```

`export_presets.cfg` currently uses `export_filter="all_resources"`. Add `models/forma/*` and `tools/*` to `exclude_filter` so sources and build scripts do not ship in the web build. Keep `assets/obstacles/*` included; `docs/*` is already excluded.

---

## 5. Build pipeline

### 5.1 Build script

`tools/build_obstacles.sh`:

1. Iterate `models/forma/obstacles/*.forma`.
2. Run `forma eval --strict --scene` with `--out`, `--render`, `--draw`, and `--json`.
3. Fail the script if Forma exits non-zero or reports `WT != ok` / `NM > 0`.
4. Write previews to `docs/previews/obstacles/`.
5. Print a summary table: asset, height, width, depth, tris, output size.

The generated GLBs are committed so the game and CI do not require Forma. Forma is only needed when regenerating or adding art. The optional Forma MCP `eval` tool is useful for interactive iteration; the CLI is the reproducible build path.

### 5.2 Godot import

After generating or replacing a GLB:

```bash
godot --headless --path . --import
```

Commit the resulting `assets/obstacles/*.glb.import` files alongside the GLBs, following the existing asset convention.

### 5.3 Wrapper scene template

`models/obstacles/roadwork_gate.tscn`:

```text
[gd_scene load_steps=2 format=3]

[ext_resource type="PackedScene" path="res://assets/obstacles/roadwork_gate.glb" id="1"]

[node name="RoadworkGate" type="Node3D"]
metadata/target_height = 2.3
metadata/obstacle_type = "slide"
metadata/slide_clear = true
metadata/fixed_yaw = 0.0
metadata/hit_z = 0.7

[node name="Model" parent="." instance=ExtResource("1")]
```

The wrapper is the single source of gameplay metadata. Do not add colliders; the game uses the manual sweep in `level.gd`.

---

## 6. Code changes

### 6.1 `scripts/level.gd` — rotation

Extract the duplicated rotation logic from `_spawn_obstacle()` and `_spawn_seeded_obstacle()` into one helper:

```gdscript
func _apply_obstacle_yaw(mover: Node3D, rng: SeededRng = null) -> void:
    if mover.has_meta("fixed_yaw"):
        mover.rotation.y = float(mover.get_meta("fixed_yaw"))
        return
    if mover.has_meta("slide_clear"):
        mover.rotation.y = float(mover.get_meta("y_rot", PI))
        return
    var roll := rng.randf() if rng != null else randf()
    if mover.has_meta("is_car"):
        var base := PI / 2.0 if roll > 0.5 else -PI / 2.0
        var jitter := rng.randf_range(-0.25, 0.25) if rng != null else randf_range(-0.25, 0.25)
        mover.rotation.y = base + jitter
        return
    mover.rotation.y = roll * TAU
```

Call it after positioning in both spawn functions.

### 6.2 `scripts/level.gd` — collision

Replace the central branch in `_physics_process()`:

```gdscript
var hit_x := float(r.get_meta("hit_x", HIT_X))
var hit_z := float(r.get_meta("hit_z", HIT_Z))
if absf(rp.z - pp.z) < hit_z and absf(rp.x - pp.x) < hit_x:
    if r.has_meta("slide_clear"):
        if player.is_sliding:
            continue
    elif not r.has_meta("tall") and pp.y >= JUMP_CLEAR_Y:
        continue
    # tall / not sliding / low jump => continue to damage handling
```

This adds the missing `tall` semantics and supports long/wide props without touching the legacy constants.

### 6.3 `scripts/level.gd` — template typing

Existing assets have no `obstacle_type`. Add a fallback classifier so old and new content coexist:

```gdscript
func _template_type(tpl: Node3D) -> String:
    if tpl.has_meta("obstacle_type"):
        return String(tpl.get_meta("obstacle_type"))
    if tpl.has_meta("slide_clear"):
        return "slide"
    if tpl.has_meta("tall"):
        return "tall"
    return "jump"

func _is_barrier_safe(tpl: Node3D) -> bool:
    return bool(tpl.get_meta("barrier_safe", _template_type(tpl) == "jump"))
```

This classifies existing trash cans/hydrants/barriers/cars as jump props and billboards as slide props automatically.

### 6.4 `scripts/level.gd` — mixed spawn rows

The current timer chooses a template independently for each blocked lane. A slide gate and a tall truck can land at the same distance in adjacent lanes, which muddies the visual cue. Change the cycle to choose **one action type per row**:

1. Pick `jump` / `slide` / `tall` by weight (start with 50 / 25 / 25).
2. Filter `obstacle_templates` by `_template_type()`.
3. Spawn 1–2 lanes from that filtered pool.
4. Keep the existing anti-repeat check on the exact template.
5. If the chosen pool is empty, fall back to all templates.

This is a small refactor of `_on_spawn_obstacle_timer_timeout()` and `_spawn_obstacle()`; it makes every row read as one action.

### 6.5 `scripts/secure/segment_map.gd`

`_spawn_barrier()` must force jump-safe props:

- Add `"template_kind": "jump"` to each of the three barrier entries.
- In `_spawn_seeded_obstacle()`, filter templates by `entry.get("template_kind", "")`, and when the entry is a barrier, require `_is_barrier_safe()`.
- For normal `"rock"` entries, optionally set `template_kind` from a seeded roll so deterministic replays remain consistent.
- Do not add overhead or tall templates to barrier rows.

This resolves constraint #6 in the ideas document before `SECURE_SPAWNS` is ever enabled.

### 6.6 Full-width gate (Batch 2)

When the wide gate is added:

- Wrapper metadata: `slide_clear=true`, `full_width=true`, `hit_x=3.1`, `hit_z=0.7`, `fixed_yaw=0.0`.
- Spawn it as a dedicated event, not as a random one-lane pick. In the live spawner, if the selected template is `full_width`, set `x = 0`, spawn one copy, and skip the second lane for that cycle.
- In the secure spawner, add a `"gate"` entry kind that reserves all three lanes for the same distance and is spawned through a dedicated `_spawn_seeded_gate()`.
- The `hit_x` override makes the single centered object collide across all three lanes.
- Keep the existing `_spawn_barrier()` jump wall for the jump counterpart; never mix gate and barrier in one row.

---

## 7. Spawn and difficulty design

- **Visual grammar:** low clutter/stripes = jump, hanging bars/panels = slide, large vehicles = change lane.
- **Row rule:** one action type per row, 1–2 blocked lanes. At least one lane is always free for jump/tall rows.
- **Early game (0–60 s):** jump 60%, slide 25%, tall 15%.
- **Later:** move toward 45 / 30 / 25; tall vehicles become more common as speed rises.
- **Wide gate:** after the first 60 s, a low-probability event (roughly 6–10% of cycles) replacing the normal row. Never place it within one `MIN_ROCK_GAP` of another obstacle row.
- **Anti-repeat:** keep `_last_obstacle`; additionally avoid the same action type three rows in a row once the pool has enough variety.
- **Secure mode:** mirror the same type weights with `SeededRng`; barrier chunks always force `jump` + `barrier_safe`.

---

## 8. Testing and acceptance

### Automated

1. `tools/build_obstacles.sh` — all Forma sources pass `--strict`, bbox sizes match the table, tri budgets respected.
2. `godot --headless --path . --import` — all GLBs import without errors.
3. New `tests/test_obstacles.gd`:
   - Instantiate every wrapper in `map_obstacles`.
   - Assert `target_height`, `obstacle_type`, and `height` are present.
   - Assert `tall` is only on `obstacle_type="tall"`, and `slide_clear` only on `slide`/gate.
   - Compute combined AABB; assert one-lane props are ≤ 1.6 m wide and ≤ 4.5 m deep (truck exception documented).
   - Assert slide gates have `hit_z <= 0.75`.
4. Regression: load `scenes/level_city.tscn` headless and confirm `obstacle_templates` is non-empty and contains all expected wrappers.

### Manual playtest

- Jump once per jump prop at base speed and at maximum speed: no clipping through the top.
- Slide under each overhead prop: the character's head clears the bar; no death while sliding.
- Run into the tall truck while jumping: must die; lane change must always be possible.
- No unfair hits from the adjacent lane at ±0.9 m.
- Fixed-yaw props face the player; no random sideways barricades/planters.
- Wide gate: slide works in all three lanes; jumping or running dies.
- Web build: no missing materials; frame time unchanged; asset payload delta < ~200 KB for batch 1.

### Definition of done

- Six wrappers registered in `level_city.tscn` `map_obstacles`.
- Jump has four new silhouettes; slide has the new gate plus the existing billboards; the tall action has a readable new truck (batch 2 adds a second tall vehicle). Barrier rows remain jump-only; billboards/cars still work.
- All assets reproducible from `.forma` sources with one command.
- No new colliders and no changes to jump/slide timings.

---

## 9. Work breakdown

| Work package | Deliverable | Estimate |
|---|---|---|
| WP0 | `tall`, `fixed_yaw`, `hit_x`/`hit_z`, type/barrier-safe helpers in `level.gd` | 0.5 day |
| WP1 | Forma source folder, build script, export filters, preview pipeline | 0.5 day |
| WP2 | Batch 1 models: cone cluster, barricade, drum, planter, gate, box truck | 1.5–2 days |
| WP3 | Wrapper scenes and `level_city.tscn` registration | 0.5 day |
| WP4 | Row-type spawn distribution + secure-spawn filtering | 0.5 day |
| WP5 | Import, headless tests, playtest, web export check | 0.5 day |
| WP6 (optional) | Full-width gate + dedicated spawn event | 1 day |

Total for batch 1: roughly **3–4 developer days**, with WP0 and WP1 shippable independently.

Suggested PR order:

1. **PR A — mechanics only:** WP0 + tests; no visual change yet.
2. **PR B — pipeline + two jump props:** WP1 + cone cluster + barricade.
3. **PR C — remaining batch 1:** drum, planter, gate, truck + spawn distribution.
4. **PR D — wide gate:** full-width event and barrier-safe pass.

---

## 10. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Multi-part GLB gets split by `_collect_glb` | Register through wrapper `.tscn` in `map_obstacles`, never directly in `map_glb_obstacles`. |
| Props shrink to ~1 m | Set `target_height` on every wrapper root; validate AABB in the headless test. |
| Gate/billboard-style props rotate randomly | Set `fixed_yaw`; keep `y_rot` only for legacy billboards. |
| Tall truck is jumpable | Add the `tall` branch before the truck ships; test jump-into-truck. |
| Collision feels early/late on long props | Use `hit_x`/`hit_z` per wrapper; keep default 0.9 for legacy props. |
| Mixed barrier row becomes impossible | `template_kind="jump"` + `barrier_safe` filtering in `segment_map.gd`. |
| Web build grows or ships source files | Solid-colour materials, tri budgets, and exclude `models/forma/*` + `tools/*`. |
| `_collect_packed` height is wrong for nested transforms | Author wrappers flat (GLB child at identity) and optionally harden the height calculation to use global transforms. |
| Forma not installed in CI/other machines | Commit generated GLBs and `.import` files; document that Forma is only needed to regenerate. |

---

## 11. Implementation notes (batch 1)

Batch 1 is implemented. The remaining items in §2 (batch 2) and §6.6 (full-width gate) are intentionally not shipped yet.

Landed files:

- Forma sources: `models/forma/obstacles/*.forma`
- Generated GLBs and import files: `assets/obstacles/`
- Wrapper scenes with gameplay metadata: `models/obstacles/*.tscn`
- Build pipeline: `tools/build_obstacles.sh` (also writes `docs/previews/obstacles/`)
- Gameplay changes: `scripts/level.gd`, `scripts/secure/segment_map.gd`, `scripts/run_manager.gd`
- Registration: `scenes/level_city.tscn`
- Tests: `tests/test_obstacles.gd`, wired into `run_tests.sh`

Implementation deviations from the draft:

- The gate uses `hit_z = 0.7` instead of `0.35`. At high scroll speeds a 0.35 m window is close to one physics frame and can tunnel; 0.7 keeps the slide cue readable and reliable without changing the required action.
- The final gate footprint is 1.61 × 0.30 m (posts and base plates), not 1.6 × 0.5 m.
- `_collect_packed()` now measures the combined AABB with global transforms and `force_update_transform()`, so nested GLB parts and future multi-level wrappers produce a correct `height` metadata value.
- `RunManager` now owns `current_seed` (randomized at run start). The secure spawn path already referenced it but the property did not exist, so enabling `SECURE_SPAWNS` would have crashed before the new filtering ran.
- Batch 1 has one tall silhouette (box truck). Batch 2 should add a second tall vehicle and the full-width gate.

Verification run:

- `./tools/build_obstacles.sh` passes strict watertight checks for all six assets.
- `./run_tests.sh` passes the standup suite, obstacle wrapper suite, and deterministic segment-map checks.
- A temporary integration check confirmed: tall trucks kill a jumping player, gates clear a sliding player but kill a running player, and low props clear at jump height.
- Web export packs the six obstacle GLBs and excludes `models/forma/*` and `tools/*`. The repository's preset has `encrypt_pck=true` without a configured key, so a release export fails at the encryption step unless a key is configured; with encryption temporarily disabled the export completed successfully.
