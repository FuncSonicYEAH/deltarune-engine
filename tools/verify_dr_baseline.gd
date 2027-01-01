extends SceneTree
## Headless verification of the Deltarune overworld baseline (M0).
##
## Run: godot --headless --path . --script res://tools/verify_dr_baseline.gd
## Exits 0 when the rules and imported actor resources match the expected Deltarune values.

const DIRECTIONS : Array[String] = ["walk_down", "walk_up", "walk_left", "walk_right"]
const FRAMES_PER_ANIMATION : int = 4

var _failures : Array[String] = []
var _checks : int = 0


func _init() -> void:
	_check_rules()
	_check_actors()
	_check_assets()

	if _failures.is_empty():
		print("[verify_dr_baseline] OK (%d checks)" % _checks)
		quit(0)
		return

	for failure : String in _failures:
		printerr("[verify_dr_baseline] FAIL: " + failure)
	print("[verify_dr_baseline] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float) -> bool:
	return absf(actual - expected) < 0.0001


func _check_rules() -> void:
	_check(OverworldRules.DefaultWorldMode == OverworldRules.WorldMode.DARK, "default world mode should be DARK")
	_check(_approx(OverworldRules.ReferenceHz, 30.0), "reference logic rate should be 30 Hz")
	# Overworld rooms are source-pixel worlds shown through a 2x camera, so Kristal's 2x-scaled
	# movement numbers are halved here (same on-screen speed relative to the same 2x characters).
	_check(_approx(OverworldRules.OverworldZoom, 2.0), "overworld zoom should be 2x")
	_check(_approx(OverworldRules.KristalToWorldSpeed, 0.5), "Kristal speeds should be halved in source-pixel world units")
	_check(_approx(OverworldRules.base_walk_speed(OverworldRules.WorldMode.LIGHT), 3.0), "light base world speed should be 3")
	_check(_approx(OverworldRules.base_walk_speed(OverworldRules.WorldMode.DARK), 2.0), "dark base world speed should be 2")

	# Dark world: 2 base, +1 / +2 / +2.5 => 3 / 4 / 4.5 world px per reference tick
	# (4 / 6 / 8 / 9 once rendered at 2x zoom, matching Kristal).
	var dark : int = OverworldRules.WorldMode.DARK
	_check(_approx(OverworldRules.move_speed(dark, false, 5.0), 2.0), "dark walk should ignore run time")
	_check(_approx(OverworldRules.move_speed(dark, true, 0.0), 3.0), "dark run tier 1 should be 3")
	_check(_approx(OverworldRules.move_speed(dark, true, 0.30), 3.0), "dark run before 1/3 s should stay tier 1")
	_check(_approx(OverworldRules.move_speed(dark, true, 0.40), 4.0), "dark run after 1/3 s should be 4")
	_check(_approx(OverworldRules.move_speed(dark, true, 1.99), 4.0), "dark run before 2 s should stay tier 2")
	_check(_approx(OverworldRules.move_speed(dark, true, 2.01), 4.5), "dark run after 2 s should be 4.5")
	_check(_approx(OverworldRules.pixels_per_second(dark, false), 60.0), "dark walk should be 60 world px/s (120 on screen)")
	_check(_approx(OverworldRules.pixels_per_second(dark, true, 2.01), 135.0), "dark top run should be 135 world px/s (270 on screen)")
	_check(_approx(OverworldRules.animation_speed(2.0), 4.0), "dark walk animation should run at 4 fps")
	_check(_approx(OverworldRules.animation_speed(4.5), 9.0), "dark top run animation should run at 9 fps")

	# Light world: 3 base, +1 / +2 / +3 => 4 / 5 / 6 world px per reference tick
	# (6 / 8 / 10 / 12 at 2x zoom, matching Kristal).
	var light : int = OverworldRules.WorldMode.LIGHT
	_check(_approx(OverworldRules.move_speed(light, false, 5.0), 3.0), "light walk should ignore run time")
	_check(_approx(OverworldRules.move_speed(light, true, 0.0), 4.0), "light run tier 1 should be 4")
	_check(_approx(OverworldRules.move_speed(light, true, 0.40), 5.0), "light run tier 2 should be 5")
	_check(_approx(OverworldRules.move_speed(light, true, 2.01), 6.0), "light run tier 3 should be 6")
	_check(_approx(OverworldRules.pixels_per_second(light, true, 2.01), 180.0), "light top run should be 180 world px/s (360 on screen)")
	_check(_approx(OverworldRules.animation_speed(6.0), 12.0), "light top run animation should run at 12 fps")
	_check(_approx(OverworldRules.FollowerSpacing, 30.0), "follower spacing should stay 30 world px")
	_check(_approx(OverworldRules.FollowerCatchUpBonus, 1.25), "follower catch-up bonus should be 1.25 world px per tick")

	# Run timer: only accumulates while actually running unblocked; a blocked/stopped run keeps
	# its time for one reference tick (1/30 s) and then resets.
	var step : Vector2 = OverworldRules.advance_run_timer(0.0, 0.0, true, true, false, 1.0 / 60.0)
	_check(_approx(step.x, 1.0 / 60.0) and _approx(step.y, 0.0), "running should accumulate run time")
	step = OverworldRules.advance_run_timer(0.5, 0.0, true, true, true, 1.0 / 60.0)
	_check(_approx(step.x, 0.5) and _approx(step.y, 1.0 / 60.0), "blocked run should start grace without accumulating")
	step = OverworldRules.advance_run_timer(0.5, 1.0 / 60.0, false, false, false, 1.0 / 60.0)
	_check(_approx(step.x, 0.0) and _approx(step.y, 0.0), "run time should reset after one grace step")
	step = OverworldRules.advance_run_timer(0.0, 0.0, false, false, false, 1.0 / 60.0)
	_check(_approx(step.x, 0.0) and _approx(step.y, 0.0), "idle with no run time should stay at zero")

	# Input resolution: negative (left/up) wins over positive on the same axis, diagonals are not
	# normalised, walk_direction priority is Up > Down > Left > Right.
	_check(_approx(OverworldRules.axis_direction(false, true), 1.0), "positive axis key should give +1")
	_check(_approx(OverworldRules.axis_direction(true, false), -1.0), "negative axis key should give -1")
	_check(_approx(OverworldRules.axis_direction(true, true), -1.0), "left/up should win when both opposites are held")
	_check(_approx(OverworldRules.axis_direction(false, false), 0.0), "no axis key should give 0")
	_check(OverworldRules.walk_axis(true, false, false, true) == Vector2(1.0, -1.0), "up+right should be an unnormalised diagonal")
	_check(OverworldRules.walk_axis(false, true, true, true) == Vector2(-1.0, 1.0), "left+right should resolve left, down unchanged")
	_check(OverworldRules.walk_axis(true, true, false, false) == Vector2(0.0, -1.0), "up+down should resolve up")
	_check(OverworldRules.walk_direction(true, true, true, true) == Dir.Up, "walk_direction priority should start with Up")
	_check(OverworldRules.walk_direction(false, true, true, true) == Dir.Down, "Down should beat Left/Right")
	_check(OverworldRules.walk_direction(false, false, true, true) == Dir.Left, "Left should beat Right")
	_check(OverworldRules.walk_direction(false, false, false, false) == OverworldRules.NoDirection, "no input should have no walk direction")

	# Facing: starts from walk_direction only when the previous tick had no direction held; while
	# moving, a diagonal keeps the current facing until that axis is released.
	_check(OverworldRules.facing_from_input(Dir.Down, Dir.Up, false, true, false, false, true) == Dir.Up,
		"idle + up/right should face Up (walk_direction priority)")
	_check(OverworldRules.facing_from_input(Dir.Right, Dir.Up, true, true, false, false, true) == Dir.Right,
		"holding right+up while already facing Right should keep Right")
	_check(OverworldRules.facing_from_input(Dir.Up, Dir.Right, true, false, false, false, true) == Dir.Right,
		"releasing Up while holding Right should turn Right")
	_check(OverworldRules.facing_from_input(Dir.Up, Dir.Down, true, false, true, false, false) == Dir.Down,
		"holding Down while facing Up should turn Down immediately")
	_check(OverworldRules.facing_from_input(Dir.Down, Dir.Up, true, true, false, false, false) == Dir.Up,
		"holding Up while facing Down should turn Up immediately")
	_check(OverworldRules.facing_from_input(Dir.Right, Dir.Left, true, false, false, true, true) == Dir.Left,
		"Left should win when both horizontal keys are held")
	_check(OverworldRules.facing_from_input(Dir.Left, Dir.Right, true, false, false, false, true) == Dir.Right,
		"holding Right while facing Left should turn Right")
	_check(OverworldRules.facing_from_input(Dir.Up, OverworldRules.NoDirection, true, false, false, false, false) == Dir.Up,
		"no input should keep the current facing")

	# Interaction colliders for Kris's 19x14 hitbox placed at (-9.5, -12) relative to the feet.
	var body : Rect2 = Rect2(-9.5, -12.0, 19.0, 14.0)
	_check(OverworldRules.interaction_rect(body, Dir.Right) == Rect2(0.0, -12.0, 22.5, 14.0), "right interaction rect mismatch")
	_check(OverworldRules.interaction_rect(body, Dir.Left) == Rect2(-22.5, -12.0, 22.5, 14.0), "left interaction rect mismatch")
	_check(OverworldRules.interaction_rect(body, Dir.Up) == Rect2(-9.5, -31.0, 19.0, 26.0), "up interaction rect mismatch")
	_check(OverworldRules.interaction_rect(body, Dir.Down) == Rect2(-9.5, -5.0, 19.0, 21.0), "down interaction rect mismatch")


func _check_actors() -> void:
	var expected : Dictionary[StringName, Dictionary] = {
		&"kris_dark": {"name": "Kris", "body": Vector2(19.0, 37.0), "offset": Vector2(0.0, 25.0), "hitbox": Vector2(19.0, 14.0)},
		&"susie_dark": {"name": "Susie", "body": Vector2(25.0, 43.0), "offset": Vector2(3.0, 31.0), "hitbox": Vector2(19.0, 14.0)},
		&"ralsei_dark": {"name": "Ralsei", "body": Vector2(21.0, 40.0), "offset": Vector2(1.0, 28.0), "hitbox": Vector2(19.0, 14.0)},
		&"ralsei_dark_ch1": {"name": "Ralsei", "body": Vector2(23.0, 43.0), "offset": Vector2(2.0, 31.0), "hitbox": Vector2(19.0, 14.0)},
	}

	_check(OverworldActors.default_party_dark() == [&"kris_dark", &"susie_dark", &"ralsei_dark"],
		"default party should be Kris, Susie and non-chapter-1 Ralsei")
	_check(OverworldActors.party_ch1_dark() == [&"kris_dark", &"susie_dark", &"ralsei_dark_ch1"],
		"explicit chapter 1 party should remain available")

	for actor_id : StringName in expected.keys():
		var values : Dictionary = expected[actor_id]
		var actor_def : OverworldActorDef = OverworldActors.get_def(actor_id)
		_check(actor_def != null, "%s: actor definition missing" % actor_id)
		if actor_def == null:
			continue

		_check(actor_def.id == actor_id, "%s: id mismatch" % actor_id)
		_check(actor_def.display_name == values["name"], "%s: display name mismatch" % actor_id)
		_check(actor_def.body_size == values["body"], "%s: body size mismatch" % actor_id)
		_check(actor_def.hitbox_offset == values["offset"], "%s: hitbox offset mismatch" % actor_id)
		_check(actor_def.hitbox_size == values["hitbox"], "%s: hitbox size mismatch" % actor_id)

		var frames : SpriteFrames = actor_def.walk_frames
		_check(frames != null, "%s: walk_frames missing" % actor_id)
		if frames == null:
			continue
		var names : PackedStringArray = frames.get_animation_names()
		_check(names.size() == DIRECTIONS.size(), "%s: expected %d animations, got %d" % [actor_id, DIRECTIONS.size(), names.size()])
		for animation : String in DIRECTIONS:
			_check(frames.has_animation(animation), "%s: missing animation %s" % [actor_id, animation])
			if not frames.has_animation(animation):
				continue
			_check(frames.get_frame_count(animation) == FRAMES_PER_ANIMATION, "%s/%s: expected %d frames" % [actor_id, animation, FRAMES_PER_ANIMATION])
			_check(frames.get_frame_texture(animation, 0) != null, "%s/%s: frame 0 texture missing" % [actor_id, animation])

	_check(OverworldActors.get_def(&"unknown") == null, "unknown actor id should return null")


func _check_assets() -> void:
	# A few spot checks that the copied files are really on disk (the import manifest covers all).
	var required : Array[String] = [
		"res://assets/dr/sprites/party/kris/dark/walk/down_1.png",
		"res://assets/dr/sprites/party/susie/dark/walk/down_1.png",
		"res://assets/dr/sprites/party/ralsei/dark/walk/down_1.png",
		"res://assets/dr/sprites/party/ralsei/dark/walk_frames.tres",
		"res://assets/dr/sprites/party/ralsei/dark_ch1/walk/down_1.png",
		"res://assets/dr/sprites/world/events/savepoint_1.png",
		"res://assets/dr/sprites/world/events/treasure_chest_1.png",
		"res://assets/dr/audio/save.wav",
		"res://assets/dr/fonts/main.ttf",
		"res://assets/dr/import_manifest.json",
	]
	for path : String in required:
		_check(FileAccess.file_exists(path), "missing asset " + path)
