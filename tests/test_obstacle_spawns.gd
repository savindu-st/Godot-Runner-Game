extends SceneTree

## Validates batch-2 pool filtering, per-kind anti-repeat selection, collision
## predicates, live full-width gate rules, secure gate chunks, and deterministic
## template dispatch.

const JUMP_NAMES: Array[String] = [
	"TrafficConeCluster",
	"ConstructionBarricade",
	"StripedDrum",
	"PlanterBox",
	"NewspaperBoxes",
	"OverturnedCart",
]

const SLIDE_LANE_NAMES: Array[String] = [
	"RoadworkGate",
	"HangingBanner",
	"OverheadPipeGantry",
]

const TALL_NAMES: Array[String] = [
	"BoxTruck",
	"DeliveryVan",
]

var _failures: int = 0
var _run_manager: Node = null
var _sim: Node = null


func _initialize() -> void:
	await process_frame
	_run_manager = root.get_node_or_null("RunManager")
	_sim = root.get_node_or_null("SimConstants")
	if _run_manager == null or _sim == null:
		_fail("autoload singletons RunManager/SimConstants are missing")
		quit(1)
		return
	_test_segment_map_gates()
	var level: Node = await _make_ready_level()
	if level != null:
		_test_pools_and_scale(level)
		_test_anti_repeat(level)
		_test_collision_predicate(level)
		_test_live_gate_rules(level)
		_test_secure_dispatch(level)
		level.queue_free()
		await process_frame
	if _failures > 0:
		print("\nOBSTACLE SPAWN TESTS FAILED: ", _failures, " failure(s)")
		quit(1)
		return
	print("\nALL OBSTACLE SPAWN TESTS PASSED")
	quit(0)


func _fail(message: String) -> void:
	_failures += 1
	printerr("FAIL: ", message)


func _make_ready_level() -> Node:
	var packed: PackedScene = load("res://scenes/level_city.tscn")
	if packed == null:
		_fail("level_city.tscn did not load")
		return null
	var level: Node = packed.instantiate()
	root.add_child(level)
	for i in 300:
		if not level.obstacle_templates.is_empty():
			break
		await process_frame
	if level.obstacle_templates.is_empty():
		_fail("level_city collected no obstacle templates")
		level.queue_free()
		await process_frame
		return null
	return level


func _template_by_name(level: Node, wanted: String) -> Node3D:
	for tpl in level.obstacle_templates:
		if String(tpl.name) == wanted:
			return tpl
	_fail("collected templates are missing %s" % wanted)
	return null


func _remove_obstacle_nodes() -> void:
	for n in get_nodes_in_group("obstacles"):
		if not is_instance_valid(n):
			continue
		var parent: Node = n.get_parent()
		if parent != null:
			parent.remove_child(n)
		n.free()


func _test_pools_and_scale(level: Node) -> void:
	var jump_pool: Array = level._templates_for_kind("jump")
	var slide_pool: Array = level._templates_for_kind("slide")
	var tall_pool: Array = level._templates_for_kind("tall")
	var full_pool: Array = level._templates_full_width()
	var lane_pool: Array = level._lane_templates()

	if jump_pool.size() < 6:
		_fail("jump pool should contain at least the 6 wrapper props, got %d" % jump_pool.size())
	if slide_pool.size() != 3:
		_fail("lane slide pool should contain 3 templates, got %d" % slide_pool.size())
	if tall_pool.size() != 2:
		_fail("tall pool should contain 2 templates, got %d" % tall_pool.size())
	if full_pool.size() != 1:
		_fail("full-width pool should contain exactly 1 template, got %d" % full_pool.size())
	elif String(full_pool[0].name) != "FullWidthScaffoldGate":
		_fail("full-width pool has unexpected template %s" % String(full_pool[0].name))
	if lane_pool.size() != level.obstacle_templates.size() - full_pool.size():
		_fail("lane pool size %d does not equal all templates minus full-width (%d)" % [lane_pool.size(), level.obstacle_templates.size() - full_pool.size()])

	for kind in ["jump", "slide", "tall"]:
		for tpl in level._templates_for_kind(kind):
			if level._is_full_width(tpl):
				_fail("full-width template %s leaked into the '%s' pool" % [String(tpl.name), kind])

	for expected in JUMP_NAMES:
		if not jump_pool.has(_template_by_name(level, expected)):
			_fail("%s is missing from the jump pool" % expected)
	for expected in SLIDE_LANE_NAMES:
		if not slide_pool.has(_template_by_name(level, expected)):
			_fail("%s is missing from the lane slide pool" % expected)
	for expected in TALL_NAMES:
		if not tall_pool.has(_template_by_name(level, expected)):
			_fail("%s is missing from the tall pool" % expected)

	for tpl in jump_pool:
		if not level._is_barrier_safe(tpl):
			_fail("jump template %s is not barrier_safe" % String(tpl.name))
		if tpl.has_meta("slide_clear") or tpl.has_meta("tall") or level._is_full_width(tpl):
			_fail("jump template %s has slide/tall/full_width metadata" % String(tpl.name))
	for tpl in slide_pool:
		if not tpl.has_meta("slide_clear"):
			_fail("lane slide template %s has no slide_clear" % String(tpl.name))
		if float(tpl.get_meta("hit_z", 0.9)) > 0.75:
			_fail("lane slide template %s hit_z is too deep" % String(tpl.name))
	for tpl in tall_pool:
		if not tpl.has_meta("tall"):
			_fail("tall template %s has no tall metadata" % String(tpl.name))
		if level._is_barrier_safe(tpl):
			_fail("tall template %s must not be barrier_safe" % String(tpl.name))

	if full_pool.size() == 1:
		var gate: Node3D = full_pool[0]
		if not bool(gate.get_meta("fixed_scale", false)):
			_fail("full-width gate has no fixed_scale metadata")
		if float(gate.get_meta("hit_x", 0.0)) < 2.9:
			_fail("full-width gate hit_x does not cover all lanes")
		if not gate.has_meta("slide_clear"):
			_fail("full-width gate has no slide_clear metadata")

		var gate_expected: float = float(gate.get_meta("target_height")) / float(gate.get_meta("height"))
		for i in 12:
			var gate_scale: Vector3 = level._obstacle_scale_for_template(gate, SeededRng.new(i + 1))
			if absf(gate_scale.x - gate_expected) > 0.0001 or absf(gate_scale.y - gate_expected) > 0.0001 or absf(gate_scale.z - gate_expected) > 0.0001:
				_fail("fixed-scale gate jittered on seed %d: %s (expected %.5f)" % [i + 1, gate_scale, gate_expected])
				break

	var ordinary: Node3D = _template_by_name(level, "NewspaperBoxes")
	if ordinary != null:
		var ordinary_expected: float = float(ordinary.get_meta("target_height")) / float(ordinary.get_meta("height"))
		var min_ratio: float = INF
		var max_ratio: float = -INF
		for i in 40:
			var ordinary_scale: Vector3 = level._obstacle_scale_for_template(ordinary, SeededRng.new(100 + i))
			var ratio: float = ordinary_scale.x / ordinary_expected
			min_ratio = minf(min_ratio, ratio)
			max_ratio = maxf(max_ratio, ratio)
			if ratio < 0.8999 or ratio > 1.1001:
				_fail("ordinary prop scale ratio %.4f outside 0.9-1.1" % ratio)
				break
			if absf(ordinary_scale.x - ordinary_scale.y) > 0.00001 or absf(ordinary_scale.x - ordinary_scale.z) > 0.00001:
				_fail("ordinary prop scale is not uniform: %s" % ordinary_scale)
				break
		if max_ratio - min_ratio < 0.02:
			_fail("ordinary props should still receive scale jitter (spread %.4f)" % (max_ratio - min_ratio))

	print("PASS pools jump=%d slide=%d tall=%d full_width=%d" % [jump_pool.size(), slide_pool.size(), tall_pool.size(), full_pool.size()])


func _test_anti_repeat(level: Node) -> void:
	for kind in ["jump", "slide", "tall"]:
		var pool: Array = level._templates_for_kind(kind)
		level._last_template_by_kind.clear()
		var key: String = "test_" + kind
		var seen := {}
		var last: Node3D = null
		var repeated: bool = false
		for i in 200:
			var tpl: Node3D = level._pick_obstacle_template(pool, key)
			if tpl == null:
				_fail("anti-repeat picked null from %s pool" % kind)
				break
			if i > 0 and tpl == last:
				_fail("anti-repeat picked the same %s template twice in a row: %s" % [kind, String(tpl.name)])
				repeated = true
				break
			last = tpl
			seen[tpl] = true
		if repeated:
			continue
		if pool.size() <= 4 and seen.size() != pool.size():
			_fail("anti-repeat did not use every %s template (%d/%d)" % [kind, seen.size(), pool.size()])
		if pool.size() > 4 and seen.size() < 4:
			_fail("anti-repeat used too few %s templates (%d)" % [kind, seen.size()])

	# Another kind's pick must not reset a kind's anti-repeat memory.
	level._last_template_by_kind.clear()
	var tall_pool: Array = level._templates_for_kind("tall")
	var slide_pool: Array = level._templates_for_kind("slide")
	var first_tall: Node3D = level._pick_obstacle_template(tall_pool, "tall")
	level._pick_obstacle_template(slide_pool, "slide")
	var second_tall: Node3D = level._pick_obstacle_template(tall_pool, "tall")
	if first_tall == second_tall:
		_fail("a slide pick reset tall anti-repeat memory")

	# Seeded selection is deterministic and still avoids immediate repeats.
	level._last_template_by_kind.clear()
	var rng_a := SeededRng.new(4242)
	var seq_a: Array = []
	for i in 16:
		seq_a.append(level._pick_obstacle_template(slide_pool, "seeded", rng_a))
	level._last_template_by_kind.clear()
	var rng_b := SeededRng.new(4242)
	var seq_b: Array = []
	for i in 16:
		seq_b.append(level._pick_obstacle_template(slide_pool, "seeded", rng_b))
	for i in seq_a.size():
		if seq_a[i] != seq_b[i]:
			_fail("seeded anti-repeat selection diverged at step %d" % i)
			break
		if i > 0 and seq_a[i] == seq_a[i - 1]:
			_fail("seeded anti-repeat selection repeated at step %d" % i)
			break
	level._last_template_by_kind.clear()
	print("PASS anti_repeat pools=3 seeded_deterministic")


func _expect_hit(level: Node, tpl: Node3D, pp: Vector3, sliding: bool, expected: bool, label: String) -> void:
	if tpl == null:
		return
	var got: bool = level._obstacle_hits_player(tpl, pp, sliding)
	if got != expected:
		_fail("%s: expected hit=%s got=%s" % [label, expected, got])


func _attach_for_hit_test(level: Node, names: Array) -> Array:
	var attached: Array = []
	for expected in names:
		var tpl: Node3D = _template_by_name(level, String(expected))
		if tpl == null:
			continue
		if tpl.get_parent() == null:
			root.add_child(tpl)
			attached.append(tpl)
		tpl.position = Vector3.ZERO
		tpl.rotation = Vector3.ZERO
		tpl.scale = Vector3.ONE
	return attached


func _test_collision_predicate(level: Node) -> void:
	var all_names: Array = []
	all_names.append_array(JUMP_NAMES)
	all_names.append_array(TALL_NAMES)
	all_names.append_array(SLIDE_LANE_NAMES)
	all_names.append("FullWidthScaffoldGate")
	var attached: Array = _attach_for_hit_test(level, all_names)

	for expected in JUMP_NAMES:
		var tpl: Node3D = _template_by_name(level, expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.0, 0.0), false, true, "%s at ground" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.71, 0.0), false, true, "%s below jump threshold" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.72, 0.0), false, false, "%s at jump threshold" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.0, 0.0), true, true, "%s while sliding" % expected)

	for expected in TALL_NAMES:
		var tpl: Node3D = _template_by_name(level, expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.0, 0.0), false, true, "%s at ground" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.72, 0.0), false, true, "%s at jump threshold" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 1.80, 0.0), false, true, "%s at jump apex" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 1.80, 0.0), true, true, "%s while sliding and high" % expected)
		_expect_hit(level, tpl, Vector3(2.0, 1.80, 0.0), false, false, "%s from adjacent lane" % expected)

	for expected in SLIDE_LANE_NAMES:
		var tpl: Node3D = _template_by_name(level, expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.0, 0.0), false, true, "%s when running" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 1.80, 0.0), false, true, "%s when jumping" % expected)
		_expect_hit(level, tpl, Vector3(0.0, 0.0, 0.0), true, false, "%s while sliding" % expected)

	var gate: Node3D = _template_by_name(level, "FullWidthScaffoldGate")
	for lane_x in [-2.0, 0.0, 2.0]:
		_expect_hit(level, gate, Vector3(lane_x, 0.0, 0.0), false, true, "full-width gate running in lane %.0f" % lane_x)
		_expect_hit(level, gate, Vector3(lane_x, 1.80, 0.0), false, true, "full-width gate jumping in lane %.0f" % lane_x)
		_expect_hit(level, gate, Vector3(lane_x, 0.0, 0.0), true, false, "full-width gate sliding in lane %.0f" % lane_x)
	_expect_hit(level, gate, Vector3(3.4, 0.0, 0.0), false, false, "full-width gate outside road width")

	for tpl in attached:
		root.remove_child(tpl)
	print("PASS collision_predicate wrappers=%d" % (JUMP_NAMES.size() + TALL_NAMES.size() + SLIDE_LANE_NAMES.size() + 1))


func _test_live_gate_rules(level: Node) -> void:
	if level._full_width_roll_passes(59.9, 0, 0.0):
		_fail("gate roll passed before 60 s")
	if not level._full_width_roll_passes(60.0, 0, 0.0):
		_fail("gate roll failed at exactly 60 s")
	if not level._full_width_roll_passes(75.0, 0, 0.079):
		_fail("gate roll failed below 0.08 threshold")
	if level._full_width_roll_passes(75.0, 0, 0.08):
		_fail("gate roll passed at 0.08 threshold")
	if level._full_width_roll_passes(75.0, 0, 0.5):
		_fail("gate roll passed above 0.08 threshold")
	if level._full_width_roll_passes(75.0, 3, 0.01):
		_fail("gate roll passed while cooldown active")

	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	level._gate_cooldown = 0
	if not level._spawn_full_width_event():
		_fail("_spawn_full_width_event returned false with a registered gate")
	if level._gate_cooldown != 3:
		_fail("gate event should set cooldown to 3, got %d" % level._gate_cooldown)
	var movers: Array = get_nodes_in_group("obstacles")
	if movers.size() != 1:
		_fail("gate event should spawn exactly 1 obstacle, got %d" % movers.size())
	else:
		var gate_mover: Node3D = movers[0]
		if not bool(gate_mover.get_meta("full_width", false)):
			_fail("live gate event spawned a non-full-width mover")
		if not gate_mover.has_meta("slide_clear"):
			_fail("live gate mover has no slide_clear metadata")
		if absf(gate_mover.global_transform.origin.x) > 0.001:
			_fail("live gate event x is %.3f, expected 0" % gate_mover.global_transform.origin.x)
		if absf(gate_mover.global_transform.origin.z - float(level.startz)) > 0.001:
			_fail("live gate event z is %.3f, expected %.3f" % [gate_mover.global_transform.origin.z, float(level.startz)])
		var gate_tpl: Node3D = _template_by_name(level, "FullWidthScaffoldGate")
		if gate_tpl != null:
			var expected_s: float = float(gate_tpl.get_meta("target_height")) / float(gate_tpl.get_meta("height"))
			if absf(gate_mover.scale.x - expected_s) > 0.0001 or absf(gate_mover.scale.y - expected_s) > 0.0001 or absf(gate_mover.scale.z - expected_s) > 0.0001:
				_fail("live gate scale %s != fixed %.5f" % [gate_mover.scale, expected_s])

	# Normal slide rows must never select the gate out of a lane pool.
	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	level._gate_cooldown = 0
	var slide_pool: Array = level._templates_for_kind("slide")
	for i in 60:
		level._spawn_obstacle(i % 3, slide_pool, "slide")
	movers = get_nodes_in_group("obstacles")
	if movers.size() != 60:
		_fail("normal slide spawn test expected 60 obstacles, got %d" % movers.size())
	var seen_slide := {}
	for mover in movers:
		if bool(mover.get_meta("full_width", false)):
			_fail("normal slide spawn selected full-width gate")
		if not mover.has_meta("slide_clear"):
			_fail("normal slide spawn produced a non-slide obstacle")
		seen_slide[String(mover.get_child(0).name)] = true
	if seen_slide.size() != slide_pool.size():
		_fail("normal slide spawns used %d/%d slide templates" % [seen_slide.size(), slide_pool.size()])

	# A cycle after a gate decrements cooldown and spawns a lane row, not another gate.
	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	level._gate_cooldown = 3
	var saved_start_ms: int = _run_manager.run_scroll_start_ms
	var saved_peak_sec: float = _run_manager._run_scroll_peak_sec
	_run_manager.run_scroll_start_ms = -1
	_run_manager._run_scroll_peak_sec = 0.0
	var was_started: bool = bool(level.player.game_started)
	level.player.game_started = true
	level._on_spawn_obstacle_timer_timeout()
	level.player.game_started = was_started
	_run_manager.run_scroll_start_ms = saved_start_ms
	_run_manager._run_scroll_peak_sec = saved_peak_sec
	if level._gate_cooldown != 2:
		_fail("cooldown should decrement from 3 to 2 after a normal cycle, got %d" % level._gate_cooldown)
	movers = get_nodes_in_group("obstacles")
	if movers.size() < 1 or movers.size() > 2:
		_fail("normal timer cycle should spawn 1-2 obstacles, got %d" % movers.size())
	for mover in movers:
		if bool(mover.get_meta("full_width", false)):
			_fail("normal timer cycle spawned a full-width gate")
	_remove_obstacle_nodes()
	level._gate_cooldown = 0
	level._last_template_by_kind.clear()
	print("PASS live_gate_rules min_sec=60 chance=0.08 cooldown=3")


func _test_secure_dispatch(level: Node) -> void:
	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	level._spawn_map_entry({
		"kind": "gate",
		"lane": 1,
		"distance": 420.0,
		"object_id": 1001,
		"template_kind": "slide",
		"full_width": true,
	})
	var movers: Array = get_nodes_in_group("obstacles")
	if movers.size() != 1:
		_fail("seeded gate entry should spawn exactly 1 obstacle, got %d" % movers.size())
	else:
		var gate_mover: Node3D = movers[0]
		if not bool(gate_mover.get_meta("full_width", false)):
			_fail("seeded gate entry spawned a non-full-width mover")
		if not gate_mover.has_meta("slide_clear"):
			_fail("seeded gate mover has no slide_clear metadata")
		if absf(gate_mover.global_transform.origin.x) > 0.001:
			_fail("seeded gate spawned at x=%.3f, expected 0" % gate_mover.global_transform.origin.x)
		if int(gate_mover.get_meta("spawn_lane", -1)) != 1:
			_fail("seeded gate spawn_lane is not 1")
		if int(gate_mover.get_meta("object_id", -1)) != 1001:
			_fail("seeded gate object_id was not copied")
		if absf(float(gate_mover.get_meta("map_distance", 0.0)) - 420.0) > 0.001:
			_fail("seeded gate map_distance was not copied")
		var gate_tpl: Node3D = _template_by_name(level, "FullWidthScaffoldGate")
		if gate_tpl != null:
			var expected_s: float = float(gate_tpl.get_meta("target_height")) / float(gate_tpl.get_meta("height"))
			if absf(gate_mover.scale.x - expected_s) > 0.0001:
				_fail("seeded gate scale %.5f != fixed %.5f" % [gate_mover.scale.x, expected_s])

	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	var saved_seed: int = _run_manager.current_seed
	_run_manager.current_seed = 777

	# Seeded lane slide entries must never resolve to the full-width gate.
	for i in 40:
		level._spawn_seeded_obstacle({
			"kind": "rock",
			"lane": i % 3,
			"distance": 100.0 + i,
			"object_id": 2000 + i,
			"template_kind": "slide",
		})
	movers = get_nodes_in_group("obstacles")
	if movers.size() != 40:
		_fail("seeded slide rock test expected 40 obstacles, got %d" % movers.size())
	for mover in movers:
		if bool(mover.get_meta("full_width", false)):
			_fail("seeded lane slide rock spawned the full-width gate")
		if not mover.has_meta("slide_clear"):
			_fail("seeded lane slide rock spawned a non-slide template")

	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	# Seeded barrier rows must stay jump-only and barrier-safe.
	for i in 40:
		level._spawn_seeded_obstacle({
			"kind": "rock",
			"lane": i % 3,
			"distance": 300.0 + i,
			"object_id": 3000 + i,
			"template_kind": "jump",
			"barrier_safe": true,
		})
	movers = get_nodes_in_group("obstacles")
	if movers.size() != 40:
		_fail("seeded barrier test expected 40 obstacles, got %d" % movers.size())
	for mover in movers:
		if bool(mover.get_meta("full_width", false)) or mover.has_meta("slide_clear") or mover.has_meta("tall"):
			_fail("seeded barrier row spawned a non-jump template")
		if not level._is_barrier_safe(mover):
			_fail("seeded barrier row spawned a non-barrier-safe template")

	_remove_obstacle_nodes()
	level._last_template_by_kind.clear()
	_run_manager.current_seed = saved_seed
	print("PASS secure_dispatch gate=centered slide_rock=40 barrier_jump=40")


func _test_segment_map_gates() -> void:
	var chunk_count: int = int(ceil(_sim.SEGMENT_LENGTH / _sim.CHUNK_LENGTH))
	var min_gate_chunk: int = int(ceil(_sim.GATE_MIN_DIFFICULTY * float(chunk_count - 1)))
	if _sim.SIM_VERSION != 12:
		_fail("SIM_VERSION should be 12 for batch 2, got %d" % _sim.SIM_VERSION)

	var seeds: Array = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 12345, 99999]
	var total_gates: int = 0
	var total_gate_chunks_checked: int = 0

	for seed in seeds:
		var entries: Array = SegmentMapGen.generate(seed)
		if JSON.stringify(entries) != JSON.stringify(SegmentMapGen.generate(seed)):
			_fail("seed %d generated non-deterministic entries" % seed)

		var gate_chunks := {}
		var rock_chunks := {}
		var gate_entries: Array = []
		var rocks: int = 0
		var barriers: int = 0
		var kind_counts := {"jump": 0, "slide": 0, "tall": 0}

		for entry in entries:
			var kind: String = String(entry.get("kind", ""))
			var dist: float = float(entry.get("distance", 0.0))
			var chunk_idx: int = int(floor(dist / _sim.CHUNK_LENGTH))
			if kind == "gate":
				total_gates += 1
				if int(entry.get("lane", -1)) != 1:
					_fail("seed %d gate lane is %d, expected 1" % [seed, int(entry.get("lane", -1))])
				if String(entry.get("template_kind", "")) != "slide":
					_fail("seed %d gate template_kind is not slide" % seed)
				if not bool(entry.get("full_width", false)):
					_fail("seed %d gate entry is missing full_width=true" % seed)
				if chunk_idx < min_gate_chunk:
					_fail("seed %d gate in chunk %d before minimum %d" % [seed, chunk_idx, min_gate_chunk])
				gate_chunks[chunk_idx] = true
				gate_entries.append(entry)
			elif kind == "rock" or kind == "obstacle":
				rocks += 1
				rock_chunks[chunk_idx] = true
				var tk: String = String(entry.get("template_kind", ""))
				if not kind_counts.has(tk):
					_fail("seed %d rock has unknown template_kind '%s'" % [seed, tk])
				else:
					kind_counts[tk] += 1
				if bool(entry.get("full_width", false)):
					_fail("seed %d rock entry is marked full_width" % seed)
				if bool(entry.get("barrier_safe", false)):
					barriers += 1
					if tk != "jump":
						_fail("seed %d barrier rock has non-jump kind '%s'" % [seed, tk])

		for chunk_idx in gate_chunks:
			total_gate_chunks_checked += 1
			if rock_chunks.has(chunk_idx):
				_fail("seed %d gate chunk %d contains rock entries" % [seed, chunk_idx])

		for gate in gate_entries:
			var gdist: float = float(gate.get("distance", 0.0))
			var gchunk: int = int(floor(gdist / _sim.CHUNK_LENGTH))
			var coins_before: int = 0
			for entry in entries:
				if String(entry.get("kind", "")) != "coin":
					continue
				var cdist: float = float(entry.get("distance", 0.0))
				if int(entry.get("lane", -1)) == 1 and cdist < gdist and int(floor(cdist / _sim.CHUNK_LENGTH)) == gchunk:
					coins_before += 1
			if coins_before < _sim.BARRIER_COIN_MIN:
				_fail("seed %d gate at %.1f has only %d approach coins" % [seed, gdist, coins_before])

		if rocks == 0:
			_fail("seed %d generated no rocks" % seed)
		if barriers < 3:
			_fail("seed %d generated too few barrier-safe rocks (%d)" % [seed, barriers])
		if seed == 12345:
			for kind in kind_counts:
				if int(kind_counts[kind]) == 0:
					_fail("seed 12345 generated no '%s' rocks" % kind)

	if total_gates == 0:
		_fail("no gate entries generated across %d seeds" % seeds.size())
	if total_gate_chunks_checked != total_gates:
		_fail("gate chunk accounting mismatch: %d chunks vs %d gates" % [total_gate_chunks_checked, total_gates])

	print("PASS segment_map_gates seeds=%d gates=%d gate_chunks=%d sim_version=%d" % [seeds.size(), total_gates, total_gate_chunks_checked, _sim.SIM_VERSION])
