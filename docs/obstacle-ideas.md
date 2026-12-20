# Obstacle Ideas

This is a 3-lane Subway-Surfers-style runner (`scripts/level.gd`). Obstacles work when
they map to one of three clear player actions: **jump**, **slide**, or **switch lanes**.
The current set is trash can, fire hydrant, jersey barrier, 4 car variants, and
billboards (slide-under).

## Current mechanics reference

| Value | Setting |
|---|---|
| Lanes | 3 at x = -2.0, 0.0, 2.0 |
| Lane spacing | 2.0 m |
| Hit box | ±0.9 m in X and Z (`HIT_X`, `HIT_Z`) |
| Jump height | ~1.84 m (`JUMP_FORCE` 9.0, `GRAVITY` 22.0) |
| Jump clear threshold | player Y ≥ 0.72 m (`JUMP_CLEAR_Y`) |
| Slide | animation-length, ~0.75 s default |
| Obstacle spawn | 1–2 random lanes every 1.6–2.8 s |

## Jump-over obstacles (ground clutter, one lane)

Cheapest to add, instant readability.

| Obstacle | Height | Why it fits |
|---|---|---|
| Traffic cone cluster (3–4 cones) | 0.5–0.7 m | Classic runner language; cheap low-poly; reads at speed |
| Construction A-frame barricade (yellow/black) | ~1.0 m | Pairs with cones for a "roadwork zone" theme |
| Striped oil drum / construction barrel | ~0.9 m | Very readable silhouette in orange/white |
| Concrete planter box with shrub | 0.7–0.9 m | Fits the city sidewalks, adds color variety |
| Newspaper box / mailbox | ~1.0 m | Street-detail obstacle |
| Shopping cart or tipped scooter | ~1.0 m | Fits an urban street |

## Slide-under obstacles (overhead)

The billboard already establishes the rule, so perpendicular props fit.

| Obstacle | Notes |
|---|---|
| Roadwork scaffolding with low crossbar | Yellow/black bar over a lane or all 3 lanes; the most readable "slide" cue |
| Store awning / low hanging shop sign | Fits the dense city theme |
| Hanging banner between two posts | Reuse the existing materials/sign code |
| Overhead pipe / AC duct | Industrial-street variant |
| Delivery truck with open rear ramp | Slide under the raised ramp; needs custom geometry |

A **full-width scaffolding gate** is especially worth adding — it gives a slide
counterpart to the existing 3-lane jump barrier in `segment_map.gd` ("barriers
block all 3 lanes at once — jump to clear").

## Lane-change-only obstacles (tall blockers)

- Bus, garbage truck, box truck, delivery van, food truck
- Construction excavator/backhoe or porta-potty (roadwork set)
- Dumpster / vending machine if they are not scaled down

These need a small code change first — see [Constraints](#constraints-to-respect).

## Later, for variety

These need a new mover type, so leave them for after the static set is built:

- Oncoming car in one lane
- Swinging crane hook
- Rolling barrel that moves toward the player

## Constraints to respect

1. **Keep one-lane props ≤ ~1.4 m wide.** Hit detection is ±0.9 m around the lane
   (`HIT_X`, `HIT_Z` in `level.gd:1108`), and lanes are 2 m apart. Wider props cause
   "unfair" hits from the next lane.
2. **Everything non-`slide_clear` is jump-cleared regardless of height**
   (`level.gd:1172-1179` only checks `pp.y >= JUMP_CLEAR_Y`). A bus would be jumpable
   and the player would clip through it. Add a `tall` meta flag and one check:

   ```gdscript
   if r.has_meta("tall"):
       # always lethal unless invulnerable/shield
   ```

   Otherwise, only add visually jumpable props (~1.6 m or less) to the default pool.
3. **Scaling is automatic.** Packed-scene templates get rescaled to ~0.82–1.05 m tall
   via `_obstacle_scale_for_template` unless they have `target_height` metadata
   (cars use 1.28, billboards 2.2). Authoring at real-world size won't survive — set
   `target_height` on the scene root.
4. **Random yaw** (`mover.rotation.y = randf() * TAU`) is applied to all
   non-car/non-overhead props, which looks wrong for barriers, benches, planters, and
   awning signs. Add a `fixed_yaw` or `faces_player` meta and skip the random
   rotation for those.
5. **Hand-authored overhead scenes** need `metadata/slide_clear = true` on the root.
   The auto-flag only fires for paths containing "billboard" in `_collect_glb`
   (`level.gd:953`), so a new `scaffold.tscn` would otherwise act as a ground obstacle.
6. **Secure-spawn generator warning:** `_spawn_barrier` fills all 3 lanes with
   *randomly chosen* templates and expects a jump. If overhead templates join the
   pool, a mixed row (some ground, some overhead) can become impossible — jump hits
   the overhead, slide hits the ground. Tag templates as barrier-safe or restrict
   barrier rows to low ground props before enabling `SECURE_SPAWNS`.

## How to add an obstacle

1. Add a low-poly scene. The fastest path matching the art style is to add primitives
   to `create_city_assets.py` (it already generates `trash_can.tscn`,
   `jersey_barrier.tscn`, etc.), or drop a `.glb` into `assets/`.
2. Register it in `scenes/level_city.tscn`:
   - Packed scenes go in `map_obstacles`.
   - GLB files go in `map_glb_obstacles` (or `map_glb_trees` for scenery).
3. Set metadata on the scene root as needed:
   - `target_height` — intended final height in meters.
   - `slide_clear` — player must slide under it.
   - `tall` — cannot be jumped over (requires the code change above).
   - `fixed_yaw` / `faces_player` — skip random rotation (requires the code change above).
4. No colliders are needed — the game uses the manual sweep in `level.gd`.

## Suggested first batch

**Traffic cone cluster, construction barricade, striped drum, planter box,
scaffold gate (overhead), and one bus/box-truck with the `tall` flag.**

That gives each action at least two distinct props and establishes a visual grammar:

- **Stripes / low clutter** → jump
- **Hanging bars / panels** → slide
- **Large vehicles** → switch lanes
