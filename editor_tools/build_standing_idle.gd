extends SceneTree

## Generates the in-place standing idle used by the Character Selection preview.
##
## Option A: samples the upright standing pose from the final frame of standup.res,
## then layers subtle breathing, torso sway, arm/hand/finger and head motion on top
## of that baseline. The result is a seamless 3.6s loop saved as idle.res and
## registered in leonard_anims.tres (Remy retargets this library at runtime).

const STANDUP_PATH := "res://models/Leonard/standup.res"
const IDLE_PATH := "res://models/Leonard/idle.res"
const ANIMS_PATH := "res://models/Leonard/leonard_anims.tres"
const CHARACTER_SCENE_PATH := "res://models/Leonard/character.tscn"
const IDLE_ANIM_NAME := "idle"

const DURATION := 3.6
const FPS := 30.0
const HIPS_BREATH_AMPLITUDE := 0.008

const FINGER_BONES := [
	["Thumb1", 1.0, 0.0],
	["Thumb2", 1.5, 0.35],
	["Index1", 1.2, 0.15],
	["Index2", 1.8, 0.45],
	["Middle1", 1.1, 0.30],
	["Middle2", 1.7, 0.60],
	["Ring1", 1.3, 0.45],
	["Ring2", 1.9, 0.75],
	["Pinky1", 1.5, 0.60],
	["Pinky2", 2.1, 0.90],
]

var _skel: Skeleton3D
var _base_pos: Dictionary = {}
var _base_rot: Dictionary = {}
var _global_rot: Dictionary = {}
var _track_types: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var err := _build_idle()
	if err != OK:
		push_error("Failed to build standing idle (error %d)" % err)
		quit(1)
		return
	print("Standing idle generated successfully: ", IDLE_PATH)
	quit(0)


func _build_idle() -> int:
	var standup := load(STANDUP_PATH) as Animation
	if standup == null:
		push_error("Could not load %s" % STANDUP_PATH)
		return ERR_FILE_NOT_FOUND

	var character_scene := load(CHARACTER_SCENE_PATH) as PackedScene
	if character_scene == null:
		push_error("Could not load %s" % CHARACTER_SCENE_PATH)
		return ERR_FILE_NOT_FOUND

	var character := character_scene.instantiate()
	_skel = character.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel == null:
		push_error("Skeleton3D not found in %s" % CHARACTER_SCENE_PATH)
		character.free()
		return ERR_DOES_NOT_EXIST

	var hips_name := ""
	var copied_tracks: Array[Dictionary] = []

	for i in standup.get_track_count():
		var path := String(standup.track_get_path(i))
		if not path.begins_with("Skeleton3D:"):
			continue
		var bone_name := path.substr("Skeleton3D:".length())
		var track_type := standup.track_get_type(i)
		var key_count := standup.track_get_key_count(i)
		if key_count == 0:
			continue
		var last_value = standup.track_get_key_value(i, key_count - 1)
		copied_tracks.append({
			"path": path,
			"bone": bone_name,
			"type": track_type,
		})
		if track_type == Animation.TYPE_POSITION_3D:
			_base_pos[bone_name] = last_value
			_track_types[bone_name] = track_type
			if bone_name.ends_with("Hips"):
				hips_name = bone_name
		elif track_type == Animation.TYPE_ROTATION_3D:
			_base_rot[bone_name] = (last_value as Quaternion).normalized()
			_track_types[bone_name] = track_type

	if hips_name == "" or not _base_rot.has("mixamorig9_Hips"):
		push_error("Expected Hips position and rotation tracks in %s" % STANDUP_PATH)
		character.free()
		return ERR_INVALID_DATA

	for bone_name in _base_rot.keys():
		_compute_global_rot(bone_name, {})

	var idle := Animation.new()
	idle.length = DURATION
	idle.step = 1.0 / FPS
	idle.loop_mode = Animation.LOOP_LINEAR

	var intervals := int(round(DURATION * FPS))
	for track_info in copied_tracks:
		var type: int = track_info["type"]
		var bone_name: String = track_info["bone"]
		var track_idx := idle.add_track(type)
		idle.track_set_path(track_idx, NodePath(track_info["path"]))
		idle.track_set_interpolation_type(track_idx, Animation.INTERPOLATION_LINEAR)
		if type == Animation.TYPE_POSITION_3D:
			idle.track_set_interpolation_loop_wrap(track_idx, true)
		for k in intervals + 1:
			# Force the final key to be identical to frame 0 so the loop seam is exact.
			var t := DURATION * float(k % intervals) / float(intervals)
			var phase := TAU * t / DURATION
			if type == Animation.TYPE_POSITION_3D and bone_name == hips_name:
				var base_pos: Vector3 = _base_pos[bone_name]
				var pos := Vector3(0.0, base_pos.y + HIPS_BREATH_AMPLITUDE * sin(phase), 0.0)
				idle.track_insert_key(track_idx, DURATION * float(k) / float(intervals), pos)
			elif type == Animation.TYPE_ROTATION_3D:
				var q := _sample_rotation(bone_name, phase)
				idle.track_insert_key(track_idx, DURATION * float(k) / float(intervals), q)

	character.free()

	var save_err := ResourceSaver.save(idle, IDLE_PATH)
	if save_err != OK:
		push_error("Could not save %s (error %d)" % [IDLE_PATH, save_err])
		return save_err

	var saved_idle := ResourceLoader.load(IDLE_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Animation
	if saved_idle == null:
		push_error("Could not reload %s after saving" % IDLE_PATH)
		return ERR_FILE_CORRUPT

	var anim_lib := load(ANIMS_PATH) as AnimationLibrary
	if anim_lib == null:
		push_error("Could not load %s" % ANIMS_PATH)
		return ERR_FILE_NOT_FOUND
	if anim_lib.has_animation(IDLE_ANIM_NAME):
		anim_lib.remove_animation(IDLE_ANIM_NAME)
	anim_lib.add_animation(IDLE_ANIM_NAME, saved_idle)
	var lib_err := ResourceSaver.save(anim_lib, ANIMS_PATH)
	if lib_err != OK:
		push_error("Could not save %s (error %d)" % [ANIMS_PATH, lib_err])
		return lib_err
	return OK


func _compute_global_rot(bone_name: String, visiting: Dictionary) -> Quaternion:
	if _global_rot.has(bone_name):
		return _global_rot[bone_name]
	if visiting.has(bone_name):
		return Quaternion.IDENTITY
	visiting[bone_name] = true
	var bone_idx := _skel.find_bone(bone_name)
	if bone_idx < 0:
		visiting.erase(bone_name)
		return Quaternion.IDENTITY
	var local_q: Quaternion = _base_rot.get(bone_name, _skel.get_bone_rest(bone_idx).basis.get_rotation_quaternion())
	var parent_idx := _skel.get_bone_parent(bone_idx)
	var result: Quaternion
	if parent_idx < 0:
		result = local_q.normalized()
	else:
		var parent_name := _skel.get_bone_name(parent_idx)
		var parent_global := _compute_global_rot(parent_name, visiting)
		result = (parent_global * local_q).normalized()
	visiting.erase(bone_name)
	_global_rot[bone_name] = result
	return result


func _parent_global_rot(bone_name: String) -> Quaternion:
	var bone_idx := _skel.find_bone(bone_name)
	if bone_idx < 0:
		return Quaternion.IDENTITY
	var parent_idx := _skel.get_bone_parent(bone_idx)
	if parent_idx < 0:
		return Quaternion.IDENTITY
	var parent_name := _skel.get_bone_name(parent_idx)
	if _global_rot.has(parent_name):
		return _global_rot[parent_name]
	return _compute_global_rot(parent_name, {})


## Applies model-space (armature-space) delta rotations to a bone's baseline local rotation.
## +Y is up, +Z is the character's forward, +X is the character's left side in Leonard's rig.
func _model_delta(bone_name: String, deltas: Array[Quaternion]) -> Quaternion:
	if not _base_rot.has(bone_name):
		return Quaternion.IDENTITY
	var delta := Quaternion.IDENTITY
	for d in deltas:
		delta = d * delta
	var parent_global := _parent_global_rot(bone_name)
	var local_delta := parent_global.inverse() * delta * parent_global
	return (local_delta * (_base_rot[bone_name] as Quaternion)).normalized()


## Applies a delta around the bone's own local X axis (used for natural finger curl).
func _local_delta(bone_name: String, delta: Quaternion) -> Quaternion:
	if not _base_rot.has(bone_name):
		return Quaternion.IDENTITY
	return ((_base_rot[bone_name] as Quaternion) * delta).normalized()


func _ax(deg: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, deg_to_rad(deg))


func _ay(deg: float) -> Quaternion:
	return Quaternion(Vector3.UP, deg_to_rad(deg))


func _az(deg: float) -> Quaternion:
	return Quaternion(Vector3.BACK, deg_to_rad(deg))


func _sample_rotation(bone_name: String, phase: float) -> Quaternion:
	if not _base_rot.has(bone_name):
		return Quaternion.IDENTITY
	if not bone_name.begins_with("mixamorig9_"):
		return _base_rot[bone_name]
	var short_name := bone_name.substr("mixamorig9_".length())

	var breathe := sin(phase)
	var sway := sin(phase + 0.4)

	match short_name:
		"Hips":
			return _model_delta(bone_name, [
				_az(0.6 * sway),
				_ay(0.35 * sin(phase - 0.2)),
			])
		"Spine":
			return _model_delta(bone_name, [
				_ax(0.6 * sin(phase)),
				_az(-0.25 * sway),
				_ay(0.2 * sin(phase - 0.2)),
			])
		"Spine1":
			return _model_delta(bone_name, [
				_ax(1.0 * sin(phase - 0.1)),
				_az(-0.2 * sway),
				_ay(0.3 * sin(phase - 0.3)),
			])
		"Spine2":
			return _model_delta(bone_name, [
				_ax(0.8 * sin(phase - 0.2)),
				_az(0.25 * sin(phase + 0.5)),
			])
		"Neck":
			return _model_delta(bone_name, [
				_ay(1.4 * sin(phase - 0.45) + 0.3 * sin(2.0 * phase + 0.1)),
				_ax(0.7 * sin(phase + 0.2)),
				_az(0.4 * sin(phase + 0.5)),
			])
		"Head":
			return _model_delta(bone_name, [
				_ay(1.6 * sin(phase - 0.85) + 0.35 * sin(2.0 * phase - 0.2)),
				_ax(0.9 * sin(phase - 0.25) + 0.2 * sin(2.0 * phase + 0.4)),
				_az(0.8 * sin(phase + 0.6)),
			])
		"LeftShoulder":
			return _model_delta(bone_name, [
				_az(0.8 * sin(phase - 0.15)),
				_ax(0.4 * sin(phase + 0.3)),
			])
		"RightShoulder":
			return _model_delta(bone_name, [
				_az(-0.8 * sin(phase - 0.15)),
				_ax(0.4 * sin(phase + 0.3)),
			])
		"LeftArm":
			return _model_delta(bone_name, [
				_ax(2.0 * sin(phase + 0.55) + 0.4 * sin(2.0 * phase + 0.2)),
				_az(0.8 * sin(phase + 1.1)),
				_ay(0.6 * sin(phase + 0.3)),
			])
		"RightArm":
			return _model_delta(bone_name, [
				_ax(1.7 * sin(phase + 0.95) + 0.35 * sin(2.0 * phase + 0.6)),
				_az(-0.7 * sin(phase + 1.3)),
				_ay(0.5 * sin(phase + 0.7)),
			])
		"LeftForeArm":
			return _model_delta(bone_name, [
				_ax(1.5 * sin(phase + 0.2) + 0.3 * sin(2.0 * phase + 0.5)),
				_az(0.6 * sin(phase + 0.9)),
			])
		"RightForeArm":
			return _model_delta(bone_name, [
				_ax(1.4 * sin(phase + 0.55) + 0.3 * sin(2.0 * phase + 0.8)),
				_az(-0.5 * sin(phase + 1.1)),
			])
		"LeftHand":
			return _model_delta(bone_name, [
				_ax(2.2 * sin(phase + 0.8) + 0.5 * sin(2.0 * phase + 0.1)),
				_az(1.5 * sin(phase + 1.35)),
				_ay(1.0 * sin(phase + 0.1)),
			])
		"RightHand":
			return _model_delta(bone_name, [
				_ax(2.0 * sin(phase + 1.15) + 0.45 * sin(2.0 * phase + 0.5)),
				_az(-1.4 * sin(phase + 1.6)),
				_ay(-0.9 * sin(phase + 0.4)),
			])
		"LeftUpLeg", "RightUpLeg":
			return _model_delta(bone_name, [
				_az(-0.5 * sway),
				_ax(0.15 * sin(phase)),
			])
		"LeftLeg", "RightLeg":
			return _model_delta(bone_name, [
				_ax(-0.4 * sin(phase)),
				_az(0.15 * sway),
			])
		"LeftFoot", "RightFoot":
			return _model_delta(bone_name, [
				_ax(0.25 * sin(phase)),
				_az(0.2 * sway),
			])
		"LeftToeBase", "RightToeBase":
			return _base_rot[bone_name]

	if short_name.begins_with("LeftHand") or short_name.begins_with("RightHand"):
		var side := "Left" if short_name.begins_with("Left") else "Right"
		var finger := short_name.substr(side.length() + "Hand".length())
		for entry in FINGER_BONES:
			if finger == entry[0]:
				var amp: float = entry[1]
				var offset: float = entry[2]
				var side_phase := 0.9 if side == "Left" else 1.3
				var angle := amp * sin(phase + side_phase + offset) + 0.3 * sin(2.0 * phase + offset)
				return _local_delta(bone_name, _ax(angle))

	# Any track without an explicit motion rule stays at the standing baseline pose.
	return _base_rot[bone_name]
