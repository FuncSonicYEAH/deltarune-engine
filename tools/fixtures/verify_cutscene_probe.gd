class_name CutsceneVerifyProbe
extends OverworldCutscene
## Test fixture used by tools/verify_overworld_cutscene.gd. The kind is chosen through args.

static var events : Array[String] = []
static var spawned_actor : CutsceneActor = null
static var last_result : Variant = null


static func reset() -> void:
	events.clear()
	spawned_actor = null
	last_result = null


func _run() -> void:
	var kind : String = String(cutscene_args.get("kind", ""))
	match kind:
		"simple":
			events.append("start")
			await wait(float(cutscene_args.get("seconds", 0.05)))
			events.append("after_wait")
		"say":
			events.append("say_start")
			var options : Dictionary = cutscene_args.get("options", {})
			await say(String(cutscene_args.get("text", "* Hello.")), options)
			events.append("say_done")
		"walk":
			events.append("walk_start")
			var walked : bool = await walk_to(String(cutscene_args.get("target", "player")),
				cutscene_args.get("destination", Vector2.ZERO),
				float(cutscene_args.get("duration", 0.2)),
				cutscene_args.get("options", {}))
			last_result = walked
			events.append("walk_done")
		"slide":
			await slide_to(String(cutscene_args.get("target", "player")),
				cutscene_args.get("destination", Vector2.ZERO),
				float(cutscene_args.get("duration", 0.15)),
				cutscene_args.get("options", {}))
			events.append("slide_done")
		"camera":
			await pan_camera_to(cutscene_args.get("destination", "stage"), 0.15)
			events.append("camera_panned")
			await wait(0.1)
			await attach_camera(0.0)
			events.append("camera_attached")
		"fade":
			await fade_out(0.05, Color.BLACK)
			events.append("faded_out")
			await wait(0.12)
			await fade_in(0.05)
			events.append("faded_in")
		"followers":
			detach_followers()
			await teleport("player", cutscene_args.get("destination", Vector2.ZERO))
			events.append("player_moved")
			await attach_followers(cutscene_args.get("immediate", false))
			events.append("followers_attached")
		"spawn":
			spawned_actor = spawn_actor(String(cutscene_args.get("actor", "ralsei_dark_ch1")),
				cutscene_args.get("destination", Vector2.ZERO),
				cutscene_args.get("options", {}))
			events.append("spawned")
			await wait(0.15)
		"face":
			await face(String(cutscene_args.get("target", "player")),
				int(cutscene_args.get("facing", Dir.Right)))
			events.append("faced")
		"flag":
			set_flag(String(cutscene_args.get("key", "cutscene_flag")), cutscene_args.get("value", true))
			events.append("flag_set")
		"ask":
			events.append("ask_start")
			var picked : int = await ask(String(cutscene_args.get("prompt", "* Choose.")),
				cutscene_args.get("choices", ["Yes", "No"]),
				cutscene_args.get("options", {}))
			last_result = picked
			events.append("ask_done")
		"change_room":
			events.append("change_start")
			var changed : bool = await change_room(
				String(cutscene_args.get("scene", "res://tools/fixtures/m2_room_b.tscn")),
				String(cutscene_args.get("marker", "entry")),
				cutscene_args.get("options", {}))
			last_result = changed
			await wait(0.15)
			events.append("change_done")
		"music":
			var played_music : bool = play_music("snd_logo", 1.0)
			last_result = played_music
			events.append("music_played")
			await fade_music_out(0.1)
			events.append("music_out")
			await wait(0.08)
			await fade_music_in(1.0, 0.1)
			events.append("music_in")
		"jump":
			await jump_to(String(cutscene_args.get("target", "player")),
				cutscene_args.get("destination", Vector2.ZERO),
				float(cutscene_args.get("duration", 0.15)),
				float(cutscene_args.get("height", 24.0)),
				cutscene_args.get("options", {}))
			events.append("jumped")
		"hit":
			await hit_actor(String(cutscene_args.get("target", "player")), 0.08)
			events.append("hit")
		"swap_actor":
			last_result = set_actor_id(String(cutscene_args.get("target", "TestNpc")),
				String(cutscene_args.get("actor", "susie_dark")))
			events.append("swapped")
		"animate_actor":
			await play_actor_animation(String(cutscene_args.get("target", "TestNpc")),
				StringName(String(cutscene_args.get("animation", "walk_left"))),
				cutscene_args.get("options", {}))
			events.append("animated")
		"camera_zoom":
			await set_camera_zoom(float(cutscene_args.get("scale_x", 1.5)),
				float(cutscene_args.get("scale_y", -1.0)),
				float(cutscene_args.get("duration", 0.08)),
				cutscene_args.get("options", {}))
			events.append("zoomed")
			await wait(0.1)
			await rotate_camera(float(cutscene_args.get("angle", 12.0)),
				float(cutscene_args.get("duration", 0.08)),
				cutscene_args.get("options", {}))
			events.append("rotated")
			await wait(0.1)
			await reset_camera_view(0.0)
			events.append("camera_reset")
		"camera_follow":
			await camera_follow(String(cutscene_args.get("target", "TestNpc")),
				float(cutscene_args.get("duration", 0.08)))
			events.append("followed")
			await wait(0.1)
			await attach_camera(0.0)
			events.append("player_camera")
		"walk_path":
			events.append("walk_path_start")
			var walk_path_value : Variant = _build_test_path(cutscene_args)
			last_result = await walk_path(String(cutscene_args.get("target", "TestNpc")),
				walk_path_value, cutscene_args.get("options", {}))
			events.append("walk_path_done")
		"slide_path":
			events.append("slide_path_start")
			var slide_path_value : Variant = _build_test_path(cutscene_args)
			last_result = await slide_path(String(cutscene_args.get("target", "TestNpc")),
				slide_path_value, cutscene_args.get("options", {}))
			events.append("slide_path_done")
		"cancel":
			events.append("cancel_start")
			await wait(1.0)
			events.append("cancel_finished")
		"immediate":
			events.append("immediate")
			return
		_:
			events.append("ran")
			await wait(0.03)


func _build_test_path(args : Dictionary) -> Variant:
	var raw_points : Array = args.get("path_points", [])
	var points : Array[Vector2] = []
	for value : Variant in raw_points:
		if value is Vector2:
			points.append(value as Vector2)
	if String(args.get("path_kind", "array")) == "path2d":
		var path : Path2D = Path2D.new()
		var curve : Curve2D = Curve2D.new()
		for point : Vector2 in points:
			curve.add_point(point)
		path.curve = curve
		path.position = args.get("path_offset", Vector2.ZERO)
		path.name = "TempProbePath"
		var room : Node = _room()
		if room != null:
			room.add_child(path)
		return path
	return points
