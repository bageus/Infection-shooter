extends SceneTree
## Thins the baked Mixamo clips of the enemies: per track, keys that linear interpolation between the kept
## neighbours reproduces within a tolerance are dropped (Ramer-Douglas-Peucker). Prints the key counts.
##   godot --headless --path . --script res://tools/optimize_enemy_clips.gd -- [--write] [position_m rotation_deg]
const DIR := "res://models/objects/characters/enemy/game/"

var _pos_tol := 0.001
var _rot_tol := 0.4


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var nums: Array = Array(args).filter(func(a: String) -> bool: return a.is_valid_float())
	_pos_tol = float(nums[0]) if nums.size() > 0 else _pos_tol
	_rot_tol = float(nums[1]) if nums.size() > 1 else _rot_tol
	for enemy: String in ["Hunger", "Revenant", "Brute", "Titan", "Colossus"]:
		var path: String = DIR + enemy + "_mixamo.res"
		var lib := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary
		var before := 0
		var after := 0
		for clip in lib.get_animation_list():
			var a := lib.get_animation(clip)
			for t in a.get_track_count():
				before += a.track_get_key_count(t)
				_thin(a, t)
				after += a.track_get_key_count(t)
		print("%s: keys %d -> %d" % [enemy, before, after])
		if args.has("--write"):
			ResourceSaver.save(lib, path)
	quit()


func _value(a: Animation, t: int, k: int) -> Variant:
	match a.track_get_type(t):
		Animation.TYPE_POSITION_3D:
			return a.position_track_interpolate(t, a.track_get_key_time(t, k))
		Animation.TYPE_ROTATION_3D:
			return a.rotation_track_interpolate(t, a.track_get_key_time(t, k))
		Animation.TYPE_SCALE_3D:
			return a.scale_track_interpolate(t, a.track_get_key_time(t, k))
	return null


func _error(type: int, a: Variant, b: Variant) -> float:
	if type == Animation.TYPE_ROTATION_3D:
		return rad_to_deg((a as Quaternion).angle_to(b)) / _rot_tol
	return (a - b).length() / (_pos_tol if type == Animation.TYPE_POSITION_3D else 0.001)


func _thin(a: Animation, t: int) -> void:
	var type := a.track_get_type(t)
	var count := a.track_get_key_count(t)
	if count < 3 or not type in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
		return
	var values: Array = []
	var times := PackedFloat32Array()
	for k in count:
		values.append(_value(a, t, k))
		times.append(a.track_get_key_time(t, k))
	var keep := PackedByteArray()
	keep.resize(count)
	keep[0] = 1
	keep[count - 1] = 1
	var stack: Array = [[0, count - 1]]
	while not stack.is_empty():
		var range_: Array = stack.pop_back()
		var worst := 0.0
		var at := -1
		for k in range(range_[0] + 1, range_[1]):
			var w := (times[k] - times[range_[0]]) / (times[range_[1]] - times[range_[0]])
			var guess: Variant = (values[range_[0]] as Quaternion).slerp(values[range_[1]], w) if type == Animation.TYPE_ROTATION_3D else (values[range_[0]] as Vector3).lerp(values[range_[1]], w)
			var e := _error(type, guess, values[k])
			if e > worst:
				worst = e
				at = k
		if worst > 1.0:
			keep[at] = 1
			stack.append([range_[0], at])
			stack.append([at, range_[1]])
	for k in range(count - 1, -1, -1):
		if keep[k] == 0:
			a.track_remove_key(t, k)
