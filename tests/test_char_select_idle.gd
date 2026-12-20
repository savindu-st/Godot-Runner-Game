extends SceneTree

## Verifies the character selection standing idle for both Leonard and Remy:
## - dedicated looping "idle" animation is selected (never standup/run)
## - Hips stay centered in X/Z with a gentle vertical breathing range
## - torso, arms, hands, fingers and head move subtly (bounded, non-zero)
## - loop seam is exact and Remy's retargeted library is used
## - closing the overlay stops/frees the preview

const EXPECTED_DURATION := 3.6
const MAX_SUBTLE_DEGREES := 10.0
const MIN_SUBTLE_DEGREES := 0.25

const CHECKED_BONES := [
	"Spine1",
	"Head",
	"LeftArm",
	"RightArm",
	"LeftForeArm",
	"RightForeArm",
	"LeftHand",
	"RightHand",
	"LeftHandIndex2",
	"RightHandIndex2",
]


func _init() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	print("Running character selection standing idle tests...")

	var game_settings = root.get_node("GameSettings")
	var menu_scene := load("res://scenes/menu.tscn") as PackedScene
	assert(menu_scene != null, "menu.tscn should load")
	var menu = menu_scene.instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame

	# ---- Leonard (index 0) ----
	game_settings.selected_character_index = 0
	menu._show_char_selection()
	await process_frame
	var leo_model: Node3D = menu._char_model_instance
	assert(leo_model != null, "Leonard preview model should be instantiated")
	var leo_ap := _find_anim_player(leo_model)
	assert(leo_ap != null, "Leonard preview needs an AnimationPlayer")
	_verify_preview("Leonard", menu, leo_model, leo_ap, 0.85, "mixamorig9_")

	# ---- Remy (index 1) ----
	menu._cycle_character(1)
	await process_frame
	assert(menu._current_char_index == 1, "Cycle should select Remy")
	var remy_model: Node3D = menu._char_model_instance
	assert(remy_model != null, "Remy preview model should be instantiated")
	var remy_ap := _find_anim_player(remy_model)
	assert(remy_ap != null, "Remy preview needs an AnimationPlayer")
	_verify_preview("Remy", menu, remy_model, remy_ap, 0.4, "mixamorig_")
	# Remy's cloned library must not leak the Leonard bone prefix.
	for i in remy_ap.get_animation(remy_ap.current_animation).get_track_count():
		var path := String(remy_ap.get_animation(remy_ap.current_animation).track_get_path(i))
		assert(not path.contains("mixamorig9_"), "Remy preview track still uses Leonard prefix: " + path)

	# ---- Hide cleans up preview ----
	menu._hide_char_selection()
	assert(menu._char_model_instance != null, "Preview should remain during fade-out")
	await create_timer(0.25).timeout
	assert(menu._char_model_instance == null, "Preview model should be freed after fade-out")
	assert(not menu._char_overlay.visible, "Character overlay should be hidden")
	assert(menu._char_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Hidden preview viewport should stop updating")

	# ---- Re-open + rapid reopen cancellation ----
	menu._show_char_selection()
	await process_frame
	assert(menu._char_model_instance != null, "Preview should rebuild on reopen")
	menu._hide_char_selection()
	menu._show_char_selection()
	await create_timer(0.3).timeout
	assert(menu._char_overlay.visible, "Rapid reopen should not be hidden by the cancelled close tween")
	assert(menu._char_model_instance != null, "Rapid reopen should keep the preview model alive")
	menu._hide_char_selection()
	await create_timer(0.25).timeout

	# ---- Preview animation picker guards ----
	assert(menu._pick_char_preview_anim(PackedStringArray(["leonard_anims/standup", "leonard_anims/run"])) == "leonard_anims/run", "Picker must not choose standup")
	assert(menu._pick_char_preview_anim(PackedStringArray(["leonard_anims/idle", "leonard_anims/standup", "leonard_anims/run"])) == "leonard_anims/idle", "Picker should prioritize idle")

	menu.queue_free()
	await process_frame
	game_settings.selected_character_index = 0
	print("\nALL CHARACTER SELECTION STANDING IDLE TESTS PASSED!")
	quit(0)


func _find_anim_player(model: Node) -> AnimationPlayer:
	var ap := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap == null:
		ap = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	return ap


func _verify_preview(label: String, _menu, model: Node3D, anim_player: AnimationPlayer, expected_scale: float, bone_prefix: String) -> void:
	var current := String(anim_player.current_animation)
	print(label, " preview animation: ", current)
	assert(current.to_lower().contains("idle"), "%s preview should play idle, got: %s" % [label, current])
	assert(not current.to_lower().contains("standup"), "%s preview must not play standup" % label)
	assert(not current.to_lower().contains("run"), "%s preview must not play run" % label)
	assert(anim_player.is_playing(), "%s preview animation should be playing" % label)

	var anim := anim_player.get_animation(current)
	assert(anim != null, "%s idle animation resource missing" % label)
	assert(anim.loop_mode == Animation.LOOP_LINEAR, "%s idle must loop linearly" % label)
	assert(absf(anim.length - EXPECTED_DURATION) < 0.05, "%s idle duration should be ~%.1fs, got %f" % [label, EXPECTED_DURATION, anim.length])

	# Model transform check (existing menu/player normalization).
	assert(absf(model.scale.x - expected_scale) < 0.001, "%s preview scale mismatch: %s" % [label, model.scale])

	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	assert(skel != null, "%s preview needs a Skeleton3D" % label)
	assert(skel.find_bone(bone_prefix + "Hips") >= 0, "%s skeleton missing expected bone prefix %s" % [label, bone_prefix])

	var position_tracks: Array[int] = []
	var rotation_tracks: Array[int] = []
	for i in anim.get_track_count():
		var type := anim.track_get_type(i)
		if type == Animation.TYPE_POSITION_3D:
			position_tracks.append(i)
		elif type == Animation.TYPE_ROTATION_3D:
			rotation_tracks.append(i)
	assert(position_tracks.size() == 1, "%s idle should have exactly one Hips position track" % label)
	assert(rotation_tracks.size() >= 40, "%s idle should key the full standing body" % label)

	# In-place check + gentle vertical breathing.
	var hips_idx := position_tracks[0]
	var hips_path := String(anim.track_get_path(hips_idx))
	assert(hips_path.ends_with("Hips"), "Position track should target Hips, got " + hips_path)
	var max_abs_x := 0.0
	var max_abs_z := 0.0
	var min_y := INF
	var max_y := -INF
	var key_count := anim.track_get_key_count(hips_idx)
	for k in key_count:
		var p: Vector3 = anim.track_get_key_value(hips_idx, k)
		max_abs_x = maxf(max_abs_x, absf(p.x))
		max_abs_z = maxf(max_abs_z, absf(p.z))
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	assert(max_abs_x < 0.001, "%s Hips X must stay centered, got %f" % [label, max_abs_x])
	assert(max_abs_z < 0.001, "%s Hips Z must stay centered, got %f" % [label, max_abs_z])
	var expected_y_range := 0.016 * (0.85 / expected_scale)
	assert(absf((max_y - min_y) - expected_y_range) < 0.004, "%s Hips breathing range mismatch: %f" % [label, max_y - min_y])

	# Exact loop seam across every keyed track.
	for i in anim.get_track_count():
		var type := anim.track_get_type(i)
		var kc := anim.track_get_key_count(i)
		assert(kc >= 2, "Track should have start and end keys")
		var first = anim.track_get_key_value(i, 0)
		var last = anim.track_get_key_value(i, kc - 1)
		if type == Animation.TYPE_ROTATION_3D:
			var q0: Quaternion = first
			var q1: Quaternion = last
			assert(absf(q0.dot(q1)) > 0.999999, "%s loop seam mismatch on %s" % [label, anim.track_get_path(i)])
		elif type == Animation.TYPE_POSITION_3D:
			var p0: Vector3 = first
			var p1: Vector3 = last
			assert(p0.distance_to(p1) < 0.0001, "%s loop seam position mismatch on %s" % [label, anim.track_get_path(i)])

	# Subtle motion check: non-zero, bounded angular change on torso/arms/hands/fingers/head.
	for bone in CHECKED_BONES:
		var track_idx := _find_bone_rotation_track(anim, bone_prefix, bone)
		assert(track_idx >= 0, "%s idle missing rotation track for %s" % [label, bone])
		var first_q: Quaternion = anim.track_get_key_value(track_idx, 0)
		var max_deg := 0.0
		for k in anim.track_get_key_count(track_idx):
			var q: Quaternion = anim.track_get_key_value(track_idx, k)
			var dot := clampf(absf(first_q.dot(q)), 0.0, 1.0)
			var deg := rad_to_deg(2.0 * acos(dot))
			max_deg = maxf(max_deg, deg)
		print("  %s %s max delta: %.2f deg" % [label, bone, max_deg])
		assert(max_deg >= MIN_SUBTLE_DEGREES, "%s %s should move subtly, got %.3f deg" % [label, bone, max_deg])
		assert(max_deg <= MAX_SUBTLE_DEGREES, "%s %s motion too large: %.2f deg" % [label, bone, max_deg])


func _find_bone_rotation_track(anim: Animation, bone_prefix: String, short_bone: String) -> int:
	var suffix := ":" + bone_prefix + short_bone
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		if String(anim.track_get_path(i)).ends_with(suffix):
			return i
	return -1
