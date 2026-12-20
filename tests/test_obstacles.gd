extends SceneTree

## Validates the Forma obstacle wrappers, their metadata, and registration.

const WRAPPERS: Array[String] = [
	"res://models/obstacles/traffic_cone_cluster.tscn",
	"res://models/obstacles/construction_barricade.tscn",
	"res://models/obstacles/striped_drum.tscn",
	"res://models/obstacles/planter_box.tscn",
	"res://models/obstacles/roadwork_gate.tscn",
	"res://models/obstacles/box_truck.tscn",
	"res://models/obstacles/newspaper_boxes.tscn",
	"res://models/obstacles/overturned_cart.tscn",
	"res://models/obstacles/hanging_banner.tscn",
	"res://models/obstacles/overhead_pipe_gantry.tscn",
	"res://models/obstacles/delivery_van.tscn",
	"res://models/obstacles/full_width_scaffold_gate.tscn",
]

const EXPECTED_SIZES := {
	"traffic_cone_cluster": Vector3(1.00, 0.62, 0.84),
	"construction_barricade": Vector3(1.30, 1.02, 0.64),
	"striped_drum": Vector3(0.62, 0.92, 0.62),
	"planter_box": Vector3(1.22, 0.98, 0.97),
	"roadwork_gate": Vector3(1.61, 2.30, 0.30),
	"box_truck": Vector3(1.45, 2.70, 4.28),
	"newspaper_boxes": Vector3(1.15, 1.04, 0.58),
	"overturned_cart": Vector3(0.95, 0.91, 1.08),
	"hanging_banner": Vector3(1.52, 2.45, 0.30),
	"overhead_pipe_gantry": Vector3(1.55, 2.35, 0.46),
	"delivery_van": Vector3(1.50, 2.25, 4.15),
	"full_width_scaffold_gate": Vector3(6.40, 2.60, 0.36),
}

var _failures: int = 0

func _initialize() -> void:
	await process_frame
	_test_registration()
	await _test_collected_templates()
	_test_segment_map()
	for path in WRAPPERS:
		_test_wrapper(path)
	if _failures > 0:
		print("\nOBSTACLE TESTS FAILED: ", _failures, " failure(s)")
		quit(1)
		return
	print("\nALL OBSTACLE TESTS PASSED")
	quit(0)

func _fail(message: String) -> void:
	_failures += 1
	printerr("FAIL: ", message)

func _test_registration() -> void:
	var packed: PackedScene = load("res://scenes/level_city.tscn")
	if packed == null:
		_fail("level_city.tscn did not load")
		return
	var level: Node = packed.instantiate()
	var registered: Array = level.map_obstacles
	if registered.size() < WRAPPERS.size():
		_fail("level_city.tscn should register at least %d obstacles, got %d" % [WRAPPERS.size(), registered.size()])
	for path in WRAPPERS:
		var found: bool = false
		for scene in registered:
			if scene is PackedScene and scene.resource_path == path:
				found = true
				break
		if not found:
			_fail("%s is not registered in map_obstacles" % path)
	level.free()

func _test_collected_templates() -> void:
	var packed: PackedScene = load("res://scenes/level_city.tscn")
	if packed == null:
		_fail("level_city.tscn did not load for template collection")
		return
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
		return

	var expected_names: Array[String] = [
		"TrafficConeCluster",
		"ConstructionBarricade",
		"StripedDrum",
		"PlanterBox",
		"RoadworkGate",
		"BoxTruck",
		"NewspaperBoxes",
		"OverturnedCart",
		"HangingBanner",
		"OverheadPipeGantry",
		"DeliveryVan",
		"FullWidthScaffoldGate",
	]
	var by_name := {}
	for tpl in level.obstacle_templates:
		by_name[String(tpl.name)] = tpl
	for expected in expected_names:
		if not by_name.has(expected):
			_fail("collected templates are missing %s" % expected)
			continue
		var tpl: Node3D = by_name[expected]
		var height: float = float(tpl.get_meta("height", 0.0))
		var target: float = float(tpl.get_meta("target_height", 0.0))
		if height <= 0.0:
			_fail("%s collected with invalid height" % expected)
		if target <= 0.0:
			_fail("%s collected without target_height" % expected)
		elif absf(height / target - 1.0) > 0.15:
			_fail("%s collected height %.2f does not match target %.2f" % [expected, height, target])
		var kind: String = String(tpl.get_meta("obstacle_type", ""))
		if kind == "":
			_fail("%s collected without obstacle_type" % expected)
		elif kind == "jump" and not bool(tpl.get_meta("barrier_safe", false)):
			_fail("%s collected jump template without barrier_safe" % expected)
		elif kind != "jump" and bool(tpl.get_meta("barrier_safe", false)):
			_fail("%s collected non-jump template marked barrier_safe" % expected)
	print("PASS collected_templates templates=%d" % level.obstacle_templates.size())
	level.queue_free()
	await process_frame


func _test_segment_map() -> void:
	var entries: Array = SegmentMapGen.generate(12345)
	var rock_count: int = 0
	var safe_count: int = 0
	var kind_counts := {"jump": 0, "slide": 0, "tall": 0}
	for entry in entries:
		if String(entry.get("kind", "")) != "rock":
			continue
		rock_count += 1
		var kind: String = String(entry.get("template_kind", ""))
		if not kind_counts.has(kind):
			_fail("segment_map rock has unknown template_kind '%s'" % kind)
			continue
		kind_counts[kind] += 1
		if bool(entry.get("barrier_safe", false)):
			safe_count += 1
			if kind != "jump":
				_fail("segment_map barrier rock has non-jump kind '%s'" % kind)
	if rock_count == 0:
		_fail("segment_map generated no rocks")
	if safe_count < 3:
		_fail("segment_map generated too few barrier-safe rocks (%d)" % safe_count)
	for kind in kind_counts:
		if int(kind_counts[kind]) == 0:
			_fail("segment_map generated no '%s' rocks" % kind)
	print("PASS segment_map rocks=%d barrier_safe=%d kinds=%s" % [rock_count, safe_count, kind_counts])


func _test_wrapper(path: String) -> void:
	var packed: PackedScene = load(path)
	if packed == null:
		_fail("%s did not load" % path)
		return
	var inst: Node3D = packed.instantiate() as Node3D
	if inst == null:
		_fail("%s did not instantiate as Node3D" % path)
		return
	root.add_child(inst)
	inst.force_update_transform()

	var name := path.get_file().get_basename()
	var kind: String = String(inst.get_meta("obstacle_type", ""))
	var is_full_width: bool = bool(inst.get_meta("full_width", false))
	if kind == "":
		_fail("%s has no obstacle_type metadata" % name)
	if not inst.has_meta("target_height"):
		_fail("%s has no target_height metadata" % name)
	if not inst.has_meta("fixed_yaw"):
		_fail("%s has no fixed_yaw metadata" % name)

	var meshes: Array = []
	_gather_meshes(inst, meshes)
	if meshes.is_empty():
		_fail("%s has no MeshInstance3D children" % name)
		inst.queue_free()
		return

	var combined := AABB()
	var has_bounds: bool = false
	for mesh in meshes:
		var mesh_inst := mesh as MeshInstance3D
		if mesh_inst == null or mesh_inst.mesh == null:
			continue
		var mesh_xf: Transform3D = mesh_inst.global_transform
		for surface_idx in mesh_inst.mesh.get_surface_count():
			var arrays: Array = mesh_inst.mesh.surface_get_arrays(surface_idx)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var point: Vector3 = mesh_xf * vertex
				if not has_bounds:
					combined = AABB(point, Vector3.ZERO)
					has_bounds = true
				else:
					combined = combined.expand(point)
	if not has_bounds:
		_fail("%s produced no bounds" % name)

	var expected: Vector3 = EXPECTED_SIZES.get(name, Vector3.ZERO)
	if expected != Vector3.ZERO:
		var tolerance: float = 0.06
		if absf(combined.size.x - expected.x) > tolerance:
			_fail("%s width %.2f != expected %.2f" % [name, combined.size.x, expected.x])
		if absf(combined.size.y - expected.y) > tolerance:
			_fail("%s height %.2f != expected %.2f" % [name, combined.size.y, expected.y])
		if absf(combined.size.z - expected.z) > tolerance:
			_fail("%s depth %.2f != expected %.2f" % [name, combined.size.z, expected.z])
		if combined.position.y > 0.01 or combined.position.y < -0.01:
			_fail("%s does not rest on the ground (min y %.3f)" % [name, combined.position.y])
		if combined.size.x > 1.65 and not is_full_width:
			_fail("%s is wider than 1.65 m (%.2f)" % [name, combined.size.x])

	match kind:
		"jump":
			if inst.has_meta("slide_clear") or inst.has_meta("tall") or is_full_width:
				_fail("%s is jump type but has slide/tall/full_width metadata" % name)
			if not bool(inst.get_meta("barrier_safe", false)):
				_fail("%s is jump type but not barrier_safe" % name)
		"slide":
			if not bool(inst.get_meta("slide_clear", false)):
				_fail("%s is slide type but has no slide_clear" % name)
			if float(inst.get_meta("hit_z", 0.9)) > 0.75:
				_fail("%s slide hit_z is too deep" % name)
			if is_full_width:
				if not bool(inst.get_meta("fixed_scale", false)):
					_fail("%s full-width slide has no fixed_scale metadata" % name)
				if float(inst.get_meta("hit_x", 0.0)) < 2.9:
					_fail("%s full-width slide hit_x %.2f does not cover all lanes" % [name, float(inst.get_meta("hit_x", 0.0))])
			elif inst.has_meta("fixed_scale"):
				_fail("%s lane slide should not set fixed_scale" % name)
		"tall":
			if not bool(inst.get_meta("tall", false)):
				_fail("%s is tall type but has no tall metadata" % name)
			if bool(inst.get_meta("barrier_safe", false)) or is_full_width:
				_fail("%s tall type must not be barrier_safe or full_width" % name)
		_:
			_fail("%s has unknown obstacle_type '%s'" % [name, kind])

	print("PASS %s type=%s size=%s meshes=%d" % [name, kind, combined.size, meshes.size()])
	inst.queue_free()
	await process_frame

func _gather_meshes(node: Node, into: Array) -> void:
	if node is MeshInstance3D:
		into.append(node)
	for child in node.get_children():
		_gather_meshes(child, into)
