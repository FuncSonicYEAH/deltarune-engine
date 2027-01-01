class_name OverworldCutscene
extends Node
## Base class for scripted overworld cutscenes.
##
## Authors extend this class and override [method _run] using Godot's `await`:
## [codeblock]
## func _run() -> void:
##     await say("* Hello!", {"speaker": "ralsei_dark", "face": "smile"})
##     await walk_to("ralsei_dark", marker("stage"), 1.0)
##     await pan_camera_to("door_view", 0.6)
##     set_flag("seen_intro", true)
## [/codeblock]
##
## Every action is a coroutine that completes when its animation/effect finishes, replacing
## Kristal's callback-polling helpers. OverworldCutsceneService owns the lifecycle, locks player
## movement and cleans up spawned actors/tweens when the cutscene ends or is cancelled.

signal finished(completed: bool)

## Trigger node/room that launched this cutscene (may be null).
var trigger : Node = null

## Arguments passed by the trigger/room (e.g. {"player": CharPlayer, "facing": Dir.Right}).
var cutscene_args : Dictionary = {}

## Human-readable current action for the debug overlay (e.g. "walk_to TestNpc").
var current_action : String = ""

## Service running this cutscene.
var runner : OverworldCutsceneService = null

var _cancelled : bool = false
var _finished : bool = false
var _tweens : Array[Tween] = []
var _spawned : Array[Node] = []
var _speaker : CutsceneActor = null
var _last_music_fade_time : float = 0.5
var _initial_camera_zoom : Vector2 = Vector2(2.0, 2.0)
var _initial_camera_angle : float = 0.0
var _animation_overrides : Array[Dictionary] = []


## Virtual entry point. Override in cutscene scripts.
func _run() -> void:
	pass


func _set_action(action_name : String) -> void:
	current_action = action_name


# ---------------------------------------------------------------------------------------
# Service lifecycle
# ---------------------------------------------------------------------------------------

func _begin(service : OverworldCutsceneService, p_trigger : Node, args : Dictionary) -> void:
	runner = service
	trigger = p_trigger
	cutscene_args = args.duplicate(true) if args != null else {}
	var cam : UtCamera = camera()
	if cam != null:
		_initial_camera_zoom = Vector2(cam.view_scale_x, cam.view_scale_y)
		_initial_camera_angle = cam.view_angle
	_set_action("run")
	_execute()


func _execute() -> void:
	await _run()
	if not _cancelled:
		_complete(true)


func _complete(completed : bool) -> void:
	if _finished:
		return
	_finished = true
	if _cancelled:
		completed = false
	_cleanup_resources()
	current_action = "cancelled" if not completed else "finished"
	finished.emit(completed)
	if runner != null and is_instance_valid(runner):
		runner._on_cutscene_finished(self, completed)


func _cancel() -> void:
	if _finished:
		return
	_cancelled = true
	_complete(false)


func _cleanup_resources() -> void:
	for tween : Tween in _tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_tweens.clear()
	_restore_all_animation_overrides()
	for node : Node in _spawned:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_spawned.clear()
	_speaker = null


func _new_tween() -> Tween:
	var tween : Tween = create_tween()
	_tweens.append(tween)
	return tween


# ---------------------------------------------------------------------------------------
# Context helpers
# ---------------------------------------------------------------------------------------

func _boot() -> GameBootstrap:
	return GameBootstrap.instance


func _world() -> World:
	var boot : GameBootstrap = _boot()
	return boot.world if boot != null else null


func _room() -> Node:
	var world : World = _world()
	if world != null and world.current_room != null and is_instance_valid(world.current_room):
		return world.current_room
	if trigger != null and is_instance_valid(trigger):
		var parent : Node = trigger.get_parent()
		if parent is MapRoom:
			return parent
	var tree : SceneTree = get_tree()
	if tree != null and tree.current_scene is MapRoom:
		return tree.current_scene
	return null


func player() -> CharPlayer:
	var found : Char = Char.find_player()
	if found is CharPlayer:
		return found as CharPlayer
	var room : Node = _room()
	if room != null and room is OverworldRoom:
		var target : Node2D = (room as OverworldRoom).find_follow_target()
		if target is CharPlayer:
			return target as CharPlayer
	return null


## Resolves a cutscene actor from an actor id, node name, Node2D, CutsceneActor or "player".
func actor(target : Variant) -> CutsceneActor:
	if target is CutsceneActor:
		return target as CutsceneActor
	if target is Node2D:
		return CutsceneActor.new(target as Node2D)

	var key : String = str(target) if target != null else ""
	if key.is_empty():
		return CutsceneActor.new(null)
	if key == "player" or key == "kris" or key == "char_player":
		return CutsceneActor.new(player())

	if trigger is Node2D and is_instance_valid(trigger):
		if String(trigger.name) == key or _node_actor_id(trigger) == key:
			return CutsceneActor.new(trigger as Node2D)

	var root : Node = _room()
	if root == null and get_tree() != null:
		root = get_tree().root
	if root == null:
		return CutsceneActor.new(null)

	for node : Node in root.find_children("*", "", true, false):
		if not (node is Node2D):
			continue
		if not (node is Char or node is NpcEvent):
			continue
		if String(node.name) == key or _node_actor_id(node) == key:
			return CutsceneActor.new(node as Node2D)

	# Short party-name shortcuts ("susie" -> "susie_dark", "ralsei" -> "ralsei_dark").
	for node : Node in root.find_children("*", "", true, false):
		if not (node is Node2D) or not (node is Char or node is NpcEvent):
			continue
		var actor_id : String = _node_actor_id(node)
		if not actor_id.is_empty() and actor_id.begins_with(key):
			return CutsceneActor.new(node as Node2D)

	return CutsceneActor.new(null)


static func _node_actor_id(node : Node) -> String:
	if node == null:
		return ""
	if node is NpcEvent:
		return (node as NpcEvent).actor_id
	if node is Char:
		return (node as Char).actor_id
	return ""


## Finds a RoomMarker position in the current room. Returns Vector2.ZERO with a warning if missing.
func marker(marker_id : String) -> Vector2:
	var room : Node = _room()
	var found : RoomMarker = RoomMarker.find_in_room(room, marker_id)
	if found != null:
		return found.global_position
	# Fallback for tests/rooms whose World.current_room has not been attached yet.
	var tree : SceneTree = get_tree()
	if tree != null:
		for node : Node in tree.get_nodes_in_group(RoomMarker.GroupName):
			if node is RoomMarker and (node as RoomMarker).marker_id == marker_id:
				return (node as RoomMarker).global_position
	push_warning("[OverworldCutscene] marker '%s' not found" % marker_id)
	return Vector2.ZERO


func has_marker(marker_id : String) -> bool:
	var found : RoomMarker = RoomMarker.find_in_room(_room(), marker_id)
	if found != null:
		return true
	var tree : SceneTree = get_tree()
	if tree != null:
		for node : Node in tree.get_nodes_in_group(RoomMarker.GroupName):
			if node is RoomMarker and (node as RoomMarker).marker_id == marker_id:
				return true
	return false


## Resolves a Vector2, Node2D, CutsceneActor, RoomMarker id or actor id to a world position.
func resolve_position(target : Variant) -> Vector2:
	if target is Vector2:
		return target as Vector2
	if target is CutsceneActor:
		return (target as CutsceneActor).get_position()
	if target is Node2D:
		return (target as Node2D).global_position
	if target is String or target is StringName:
		var key : String = String(target)
		var found : RoomMarker = RoomMarker.find_in_room(_room(), key)
		if found != null:
			return found.global_position
		var tree : SceneTree = get_tree()
		if tree != null:
			for node : Node in tree.get_nodes_in_group(RoomMarker.GroupName):
				if node is RoomMarker and (node as RoomMarker).marker_id == key:
					return (node as RoomMarker).global_position
		var resolved_actor : CutsceneActor = actor(key)
		if resolved_actor.is_valid():
			return resolved_actor.get_position()
	return Vector2.ZERO


func set_speaker(target : Variant) -> void:
	_speaker = actor(target) if target != null else null


# ---------------------------------------------------------------------------------------
# Timing and dialogue
# ---------------------------------------------------------------------------------------

## Pauses the cutscene for [param seconds].
func wait(seconds : float) -> void:
	if _cancelled or seconds <= 0.0:
		return
	_set_action("wait %.2f" % seconds)
	var tree : SceneTree = get_tree()
	if tree == null:
		return
	await tree.create_timer(seconds, false).timeout


## Awaits an arbitrary Godot signal (escape hatch for custom node animations/events).
func wait_signal(sig : Signal) -> void:
	if _cancelled:
		return
	await sig


## Plays (optionally) and awaits an AnimationPlayer animation.
func wait_animation(player_node : AnimationPlayer, animation_name : StringName = &"") -> void:
	if _cancelled or player_node == null or not is_instance_valid(player_node):
		return
	if not animation_name.is_empty() and player_node.has_animation(animation_name):
		player_node.play(animation_name)
	await player_node.animation_finished


## Awaits a Godot Tween. The tween is tracked and killed if the cutscene is cancelled.
func wait_tween(tween : Tween) -> void:
	if _cancelled or tween == null or not tween.is_valid():
		return
	if not _tweens.has(tween):
		_tweens.append(tween)
	await tween.finished


## Shows a dialog page and waits until the dialog box closes. Options:
##   speaker: actor id/node/CutsceneActor/Dictionary metadata
##   face: expression override e.g. "smile"
##   top: force the top dialog box placement (bool)
##   talk: play the NPC talk animation (default true)
##   wait: false starts typing without waiting for the box to close (default true)
func say(text : String, options : Dictionary = {}) -> void:
	if _cancelled or text.is_empty():
		return
	_set_action("say")
	var meta : Dictionary = _build_say_meta(options)
	var talk_actor : CutsceneActor = _say_speaker_actor(options)
	var talk : bool = bool(options.get("talk", true)) and talk_actor != null \
		and talk_actor.is_valid() and talk_actor.get_node() is NpcEvent
	if talk:
		talk_actor.start_talking()
	if bool(options.get("wait", true)):
		await TextPresenterHook.say(text, meta)
	else:
		TextPresenterHook.show(text, meta)
	if talk and talk_actor.is_valid():
		talk_actor.stop_talking()


## Shows a choice prompt and awaits the confirmed index (0 / 1) using the existing two-choice
## TextTyper prompt. Options: speaker, face, top, talk (same as say()).
func ask(prompt : String, choices : Array, options : Dictionary = {}) -> int:
	if _cancelled or choices.is_empty():
		return -1
	_set_action("ask")
	if choices.size() > 2:
		push_warning("[OverworldCutscene] ask() supports two choices; extra choices were ignored")
	var labels : Array[String] = []
	for i : int in range(mini(choices.size(), 2)):
		labels.append(str(choices[i]))

	var markup : String = ""
	if not prompt.is_empty():
		markup += prompt + "&"
	markup += "         {instant true}{choice 0}" + labels[0]
	if labels.size() > 1:
		markup += "         {choice 1}" + labels[1]
	markup += "{choice `__cutscene_choice`}{pause}{end}"

	var meta : Dictionary = _build_say_meta(options)
	var talk_actor : CutsceneActor = _say_speaker_actor(options)
	var talk : bool = bool(options.get("talk", true)) and talk_actor != null \
		and talk_actor.is_valid() and talk_actor.get_node() is NpcEvent
	if talk:
		talk_actor.start_talking()
	var picked : int = await TextPresenterHook.ask(markup, meta)
	if talk and talk_actor.is_valid():
		talk_actor.stop_talking()
	if _cancelled:
		return -1
	return picked


func _say_speaker_actor(options : Dictionary) -> CutsceneActor:
	if options.has("speaker"):
		var value : Variant = options["speaker"]
		if value is CutsceneActor:
			return value as CutsceneActor
		if value is Node2D or value is String or value is StringName:
			return actor(value)
		return null
	return _speaker


func _build_say_meta(options : Dictionary) -> Dictionary:
	var meta : Dictionary = {}
	var speaker_value : Variant = options.get("speaker", null)
	if speaker_value is Dictionary:
		meta = (speaker_value as Dictionary).duplicate(true)
	else:
		var speaker_actor : CutsceneActor = _say_speaker_actor(options)
		if speaker_actor != null and speaker_actor.is_valid():
			meta = speaker_actor.get_speaker_meta(String(options.get("face", "")))

	for key : String in ["actor_id", "portrait_path", "portrait_offset", "face", "voice"]:
		if options.has(key):
			meta[key] = options[key]
	if options.has("top"):
		meta["box_top"] = bool(options["top"])
	return meta


# ---------------------------------------------------------------------------------------
# Actor actions
# ---------------------------------------------------------------------------------------

func face(target : Variant, direction : int) -> void:
	_set_action("face %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	_restore_animation_overrides_for(target_actor)
	target_actor.set_facing(direction)


## Turns [param from_actor] toward [param toward_target].
func face_towards(from_actor : Variant, toward_target : Variant) -> void:
	var target_actor : CutsceneActor = actor(from_actor)
	if not target_actor.is_valid():
		return
	var point : Vector2 = resolve_position(toward_target)
	target_actor.face_point(point)


## Instantly moves an actor to a position/marker.
func teleport(target : Variant, destination : Variant, facing : int = -1) -> void:
	_set_action("teleport %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	_restore_animation_overrides_for(target_actor)
	if target_actor.get_node() is PartyFollower:
		(target_actor.get_node() as PartyFollower).pause_following()
	target_actor.teleport(resolve_position(destination), facing)


## Walks an actor to a position/marker with overworld collision.
## Options: face (final Dir), keep_facing (bool), animation_speed (float).
## Returns true when the target was reached before being blocked.
func walk_to(target : Variant, destination : Variant, duration : float = 1.0,
		options : Dictionary = {}) -> bool:
	if _cancelled:
		return false
	_set_action("walk_to %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return false
	_restore_animation_overrides_for(target_actor)
	var actor_node : Node2D = target_actor.get_node()
	if actor_node is PartyFollower:
		(actor_node as PartyFollower).pause_following()

	var end_position : Vector2 = resolve_position(destination)
	var start_position : Vector2 = target_actor.get_position()
	var keep_facing : bool = bool(options.get("keep_facing", false))
	var final_face : int = int(options.get("face", -1))
	if keep_facing and OverworldRules.is_facing(final_face):
		target_actor.set_facing(final_face)

	var distance : float = start_position.distance_to(end_position)
	if distance <= 0.01:
		target_actor.stop_walking()
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)
		return true
	if duration <= 0.0:
		target_actor.teleport(end_position, final_face)
		return true

	var speed : float = distance / duration
	var animation_speed : float = float(options.get("animation_speed",
		OverworldRules.animation_speed(speed / OverworldRules.ReferenceHz)))
	animation_speed = maxf(4.0, animation_speed)
	var direction : Vector2 = (end_position - start_position) / distance
	var tolerance : float = 0.35
	var blocked_ticks : int = 0
	var tree : SceneTree = get_tree()

	while not _cancelled:
		if not target_actor.is_valid():
			return false
		var to_target : Vector2 = end_position - target_actor.get_position()
		var remaining : float = to_target.length()
		if remaining <= tolerance:
			break
		var delta : float = actor_node.get_physics_process_delta_time()
		if delta <= 0.0:
			delta = 1.0 / 60.0
		var step_length : float = minf(speed * delta, remaining)
		var step : Vector2 = to_target / remaining * step_length
		if not keep_facing:
			if absf(direction.x) >= absf(direction.y):
				target_actor.set_facing(Dir.Right if direction.x >= 0.0 else Dir.Left)
			else:
				target_actor.set_facing(Dir.Down if direction.y >= 0.0 else Dir.Up)
		var moved : Vector2 = target_actor.move_step(step, delta, animation_speed)
		if moved.length() <= 0.0005:
			blocked_ticks += 1
			if blocked_ticks >= 3:
				break
		else:
			blocked_ticks = 0
		if tree == null:
			break
		await tree.physics_frame

	if target_actor.is_valid():
		target_actor.stop_walking()
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)
	return target_actor.is_valid() and target_actor.get_position().distance_to(end_position) <= 1.0


## Slides an actor to a position/marker without collision, using a Godot Tween.
## Options: face (final Dir), transition/ease string.
func slide_to(target : Variant, destination : Variant, duration : float = 1.0,
		options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("slide_to %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	_restore_animation_overrides_for(target_actor)
	var actor_node : Node2D = target_actor.get_node()
	if actor_node is PartyFollower:
		(actor_node as PartyFollower).pause_following()
	var end_position : Vector2 = resolve_position(destination)
	if duration <= 0.0:
		target_actor.teleport(end_position, int(options.get("face", -1)))
		return
	var tween : Tween = _new_tween()
	tween.set_trans(_transition_from_name(String(options.get("transition", options.get("ease", "linear")))))
	tween.set_ease(_ease_from_name(String(options.get("ease_type", "in_out"))))
	tween.tween_property(actor_node, "global_position", end_position, duration)
	await tween.finished
	if target_actor.is_valid():
		target_actor.stop_walking()
		target_actor._update_depth()
		var final_face : int = int(options.get("face", -1))
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)


## Jumps an actor in a parabolic arc to a position/marker (no collision during the jump).
## Options: face (final Dir), transition/ease_type. [param height] is the arc height in world px.
func jump_to(target : Variant, destination : Variant, duration : float = 0.4,
		height : float = 24.0, options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("jump_to %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	_restore_animation_overrides_for(target_actor)
	var actor_node : Node2D = target_actor.get_node()
	if actor_node is PartyFollower:
		(actor_node as PartyFollower).pause_following()
	var start_position : Vector2 = target_actor.get_position()
	var end_position : Vector2 = resolve_position(destination)
	var final_face : int = int(options.get("face", -1))
	if duration <= 0.0:
		target_actor.teleport(end_position, final_face)
		return
	var tween : Tween = _new_tween()
	tween.set_trans(_transition_from_name(String(options.get("transition", "linear"))))
	tween.set_ease(_ease_from_name(String(options.get("ease_type", "in_out"))))
	var step_method : Callable = func(progress : float) -> void:
		if not target_actor.is_valid():
			return
		var position_value : Vector2 = start_position.lerp(end_position, progress)
		position_value.y -= height * 4.0 * progress * (1.0 - progress)
		actor_node.global_position = position_value
		target_actor._update_depth()
	tween.tween_method(step_method, 0.0, 1.0, duration)
	await tween.finished
	if target_actor.is_valid():
		actor_node.global_position = end_position
		target_actor.stop_walking()
		target_actor._update_depth()
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)


## Brief colour flash on an actor's sprite (default reddish hit flash) and optional shake.
func hit_actor(target : Variant, duration : float = 0.18, color : Color = Color(1.0, 0.35, 0.35)) -> void:
	if _cancelled:
		return
	_set_action("hit_actor %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	var actor_node : Node2D = target_actor.get_node()
	var visual : CanvasItem = null
	var sprite_child : Node = actor_node.get_node_or_null("Sprite")
	if sprite_child is CanvasItem:
		visual = sprite_child as CanvasItem
	elif actor_node is CanvasItem:
		visual = actor_node as CanvasItem
	if visual != null:
		var original : Color = visual.modulate
		var flash : Color = Color(original.r * color.r, original.g * color.g, original.b * color.b, original.a)
		var tween : Tween = _new_tween()
		var half : float = maxf(duration * 0.5, 0.01)
		tween.tween_property(visual, "modulate", flash, half)
		tween.tween_property(visual, "modulate", original, half)
		await tween.finished
		if is_instance_valid(visual):
			visual.modulate = original
	await shake_actor(target, 4.0, maxf(duration, 0.08))


## Short convenience wrapper: flash + shake, keeping the actor in place.
func flash_actor(target : Variant, color : Color = Color(1.0, 0.35, 0.35),
		duration : float = 0.18) -> void:
	if _cancelled:
		return
	_set_action("flash_actor %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	var visual : CanvasItem = null
	var sprite_child : Node = target_actor.get_node().get_node_or_null("Sprite")
	if sprite_child is CanvasItem:
		visual = sprite_child as CanvasItem
	elif target_actor.get_node() is CanvasItem:
		visual = target_actor.get_node() as CanvasItem
	if visual == null:
		return
	var original : Color = visual.modulate
	var flash : Color = Color(original.r * color.r, original.g * color.g, original.b * color.b, original.a)
	var tween : Tween = _new_tween()
	var half : float = maxf(duration * 0.5, 0.01)
	tween.tween_property(visual, "modulate", flash, half)
	tween.tween_property(visual, "modulate", original, half)
	await tween.finished
	if is_instance_valid(visual):
		visual.modulate = original


func shake_actor(target : Variant, intensity : float = 4.0, duration : float = 0.2) -> void:
	if _cancelled:
		return
	_set_action("shake_actor %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	var actor_node : Node2D = target_actor.get_node()
	var origin : Vector2 = actor_node.position
	var tween : Tween = _new_tween()
	var steps : int = maxi(2, int(ceil(duration * 30.0)))
	for i : int in range(steps):
		var offset : Vector2 = Vector2(intensity, 0.0) if i % 2 == 0 else Vector2(-intensity, 0.0)
		tween.tween_property(actor_node, "position", origin + offset, duration / float(steps))
	tween.tween_property(actor_node, "position", origin, 0.01)
	await tween.finished
	if target_actor.is_valid():
		actor_node.position = origin


# ---------------------------------------------------------------------------------------
# Actor definition swaps and custom animations
# ---------------------------------------------------------------------------------------

## Runtime actor definition swap (e.g. "kris_light", "susie_dark", "noelle_light").
func set_actor_id(target : Variant, new_actor_id : String) -> bool:
	if _cancelled:
		return false
	_set_action("set_actor_id %s -> %s" % [str(target), new_actor_id])
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return false
	_restore_animation_overrides_for(target_actor)
	return target_actor.set_actor_id(new_actor_id)


## Plays an animation from an actor's SpriteFrames (or an override SpriteFrames resource) and
## awaits it. Options:
##   frames: SpriteFrames or res:// path (temporary override frames, restored afterwards)
##   fps: frame rate override (defaults to the SpriteFrames animation speed)
##   loop: force loop on/off (defaults to the animation resource setting)
##   duration: total play time in seconds (defaults to one animation cycle)
##   start_frame: first frame index (default 0)
##   restore: restore the previous animation/frames when done (default true; false keeps the
##            last frame until stop_actor_animation() or cutscene cleanup)
func play_actor_animation(target : Variant, animation_name : StringName,
		options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("play_actor_animation %s %s" % [str(target), str(animation_name)])
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	_restore_animation_overrides_for(target_actor)
	var sprite : AnimatedSprite2D = target_actor.get_sprite()
	if sprite == null:
		push_warning("[OverworldCutscene] %s has no AnimatedSprite2D for play_actor_animation" % str(target))
		return

	var override_frames : SpriteFrames = null
	if options.has("frames"):
		var frames_value : Variant = options["frames"]
		if frames_value is SpriteFrames:
			override_frames = frames_value as SpriteFrames
		elif frames_value is String and not String(frames_value).is_empty():
			override_frames = load(String(frames_value)) as SpriteFrames
	var frames : SpriteFrames = override_frames if override_frames != null else sprite.sprite_frames
	if frames == null or not frames.has_animation(animation_name):
		push_warning("[OverworldCutscene] animation '%s' not found for %s" % [str(animation_name), str(target)])
		return
	var frame_count : int = frames.get_frame_count(animation_name)
	if frame_count <= 0:
		return

	var state : Dictionary = {
		"actor": target_actor,
		"node": target_actor.get_node(),
		"sprite": sprite,
		"frames": sprite.sprite_frames,
		"animation": sprite.animation,
		"frame": sprite.frame,
		"speed_scale": sprite.speed_scale,
	}
	_animation_overrides.append(state)

	if override_frames != null:
		sprite.sprite_frames = override_frames
	sprite.animation = animation_name
	var fps : float = float(options.get("fps", frames.get_animation_speed(animation_name)))
	if fps <= 0.0:
		fps = 4.0
	var loop : bool = bool(options.get("loop", frames.get_animation_loop(animation_name)))
	var start_frame : int = int(options.get("start_frame", 0))
	var duration : float = float(options.get("duration", float(frame_count) / fps))
	if duration < 0.0:
		duration = float(frame_count) / fps

	target_actor.begin_animation_override()
	sprite.stop()
	sprite.speed_scale = 1.0
	sprite.frame = posmod(start_frame, frame_count) if loop else clampi(start_frame, 0, frame_count - 1)

	var elapsed : float = 0.0
	var tree : SceneTree = get_tree()
	while not _cancelled and elapsed < duration:
		if tree == null or not is_instance_valid(sprite):
			break
		await tree.process_frame
		elapsed += get_process_delta_time()
		if not is_instance_valid(sprite):
			break
		var raw_frame : int = start_frame + int(floor(elapsed * fps))
		if loop:
			sprite.frame = posmod(raw_frame, frame_count)
		else:
			sprite.frame = mini(raw_frame, frame_count - 1)

	if bool(options.get("restore", true)):
		_restore_animation_state(state)


## Restores the actor's previous animation/frames and ends the cutscene override.
func stop_actor_animation(target : Variant) -> void:
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	_set_action("stop_actor_animation %s" % str(target))
	_restore_animation_overrides_for(target_actor)


func _restore_animation_state(state : Dictionary) -> void:
	if state.is_empty():
		return
	var actor_value : Variant = state.get("actor", null)
	var sprite_value : Variant = state.get("sprite", null)
	var sprite : AnimatedSprite2D = sprite_value as AnimatedSprite2D if sprite_value is AnimatedSprite2D else null
	if sprite != null and is_instance_valid(sprite):
		sprite.stop()
		sprite.sprite_frames = state.get("frames", null) as SpriteFrames
		sprite.animation = state.get("animation", &"") as StringName
		sprite.frame = int(state.get("frame", 0))
		sprite.speed_scale = float(state.get("speed_scale", 1.0))
	if actor_value is CutsceneActor:
		var actor_handle : CutsceneActor = actor_value as CutsceneActor
		if actor_handle.is_valid():
			actor_handle.end_animation_override()
			# Re-sync the facing animation/idle frame after the override ends.
			if actor_handle.get_node() is Char:
				var character : Char = actor_handle.get_node() as Char
				if character.is_dr_actor():
					character.set_dr_facing(character.dir)
	_animation_overrides.erase(state)


func _restore_animation_overrides_for(target_actor : CutsceneActor) -> void:
	if not target_actor.is_valid():
		return
	var node : Node2D = target_actor.get_node()
	for i : int in range(_animation_overrides.size() - 1, -1, -1):
		var state : Dictionary = _animation_overrides[i]
		if state.get("node", null) == node:
			_restore_animation_state(state)


func _restore_all_animation_overrides() -> void:
	for i : int in range(_animation_overrides.size() - 1, -1, -1):
		_restore_animation_state(_animation_overrides[i])
	_animation_overrides.clear()


# ---------------------------------------------------------------------------------------
# Path movement (Path2D, Curve2D or arrays of Vector2 / markers / actors)
# ---------------------------------------------------------------------------------------

## Resolves a Path2D / Curve2D / array of positions to global waypoints.
func _resolve_path_points(path_value : Variant, start_position : Vector2,
		options : Dictionary = {}) -> Array[Vector2]:
	var points : Array[Vector2] = []
	var path_node : Path2D = null
	var curve : Curve2D = null
	var raw_points : Variant = null

	if path_value is Path2D:
		path_node = path_value as Path2D
		curve = path_node.curve
	elif path_value is Curve2D:
		curve = path_value as Curve2D
	elif path_value is String or path_value is StringName:
		var room : Node = _room()
		if room != null:
			var found : Node = room.get_node_or_null(NodePath(String(path_value)))
			if found == null:
				found = room.find_child(String(path_value), true, false)
			if found is Path2D:
				path_node = found as Path2D
				curve = path_node.curve
			elif found is Node2D and found != null:
				points.append((found as Node2D).global_position)
		if curve == null and path_node == null and points.is_empty():
			var resolved : CutsceneActor = actor(path_value)
			if resolved.is_valid():
				points.append(resolved.get_position())
			else:
				points.append(resolve_position(path_value))
	elif path_value is Array or path_value is PackedVector2Array:
		raw_points = path_value

	if curve != null:
		var baked : PackedVector2Array = curve.get_baked_points()
		if baked.is_empty() and curve.point_count > 0:
			baked = curve.get_points()
		var xform : Transform2D = Transform2D.IDENTITY
		if path_node != null:
			xform = path_node.global_transform if path_node.is_inside_tree() else path_node.transform
		for p : Vector2 in baked:
			points.append(xform * p)
	elif raw_points != null:
		for item : Variant in raw_points:
			points.append(resolve_position(item))

	if bool(options.get("relative", false)):
		for i : int in range(points.size()):
			points[i] = start_position + points[i]
	if bool(options.get("reverse", false)):
		points.reverse()
	var skip_count : int = maxi(int(options.get("skip", 0)), 0)
	if skip_count > 0:
		if skip_count >= points.size():
			points.clear()
		else:
			points = points.slice(skip_count)

	# Remove consecutive duplicate waypoints.
	var cleaned : Array[Vector2] = []
	for p : Vector2 in points:
		if cleaned.is_empty() or cleaned[cleaned.size() - 1].distance_to(p) > 0.01:
			cleaned.append(p)
	return cleaned


## Walks an actor along a path with overworld collision. Options:
##   duration / time (seconds total), speed (world px per reference tick, default 2),
##   snap (bool, jump to the first point), relative, reverse, skip, face, keep_facing,
##   animation_speed.
## Returns true when the end of the path was reached.
func walk_path(target : Variant, path_value : Variant, options : Dictionary = {}) -> bool:
	if _cancelled:
		return false
	_set_action("walk_path %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return false
	_restore_animation_overrides_for(target_actor)
	var actor_node : Node2D = target_actor.get_node()
	if actor_node is PartyFollower:
		(actor_node as PartyFollower).pause_following()

	var points : Array[Vector2] = _resolve_path_points(path_value, target_actor.get_position(), options)
	var final_face : int = int(options.get("face", -1))
	var keep_facing : bool = bool(options.get("keep_facing", false))
	if points.is_empty():
		return false
	if bool(options.get("snap", false)):
		target_actor.teleport(points[0], -1)
		if points.size() == 1:
			if OverworldRules.is_facing(final_face):
				target_actor.set_facing(final_face)
			return true

	var route : Array[Vector2] = points.duplicate()
	var total_length : float = 0.0
	var previous_point : Vector2 = target_actor.get_position()
	for p : Vector2 in route:
		total_length += previous_point.distance_to(p)
		previous_point = p
	if total_length <= 0.001:
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)
		return true

	var duration : float = float(options.get("duration", options.get("time", -1.0)))
	var speed : float = 0.0
	if duration > 0.0:
		speed = total_length / duration
	else:
		var per_tick : float = float(options.get("speed", 2.0))
		speed = maxf(per_tick, 0.01) * OverworldRules.ReferenceHz
		duration = total_length / speed
	if duration <= 0.0:
		target_actor.teleport(route[route.size() - 1], final_face)
		return true

	var animation_speed : float = float(options.get("animation_speed",
		OverworldRules.animation_speed(speed / OverworldRules.ReferenceHz)))
	animation_speed = maxf(4.0, animation_speed)
	var tolerance : float = 0.35
	var waypoint_index : int = 0
	var blocked_ticks : int = 0
	var tree : SceneTree = get_tree()
	var segment_direction : Vector2 = Vector2.ZERO

	while not _cancelled and waypoint_index < route.size():
		if not target_actor.is_valid():
			return false
		var waypoint : Vector2 = route[waypoint_index]
		var to_target : Vector2 = waypoint - target_actor.get_position()
		var distance : float = to_target.length()
		if distance <= tolerance:
			waypoint_index += 1
			blocked_ticks = 0
			continue
		segment_direction = to_target / distance
		var delta : float = actor_node.get_physics_process_delta_time()
		if delta <= 0.0:
			delta = 1.0 / 60.0
		var step_length : float = minf(speed * delta, distance)
		var step : Vector2 = segment_direction * step_length
		if not keep_facing:
			if absf(segment_direction.x) >= absf(segment_direction.y):
				target_actor.set_facing(Dir.Right if segment_direction.x >= 0.0 else Dir.Left)
			else:
				target_actor.set_facing(Dir.Down if segment_direction.y >= 0.0 else Dir.Up)
		var moved : Vector2 = target_actor.move_step(step, delta, animation_speed)
		if moved.length() <= 0.0005:
			blocked_ticks += 1
			if blocked_ticks >= 3:
				break
		else:
			blocked_ticks = 0
		if tree == null:
			break
		await tree.physics_frame

	if target_actor.is_valid():
		target_actor.stop_walking()
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)
	return target_actor.is_valid() and waypoint_index >= route.size()


## Slides an actor along a path without collision using a chained Godot Tween.
## Accepts the same path inputs/options as walk_path() (except collision is ignored).
func slide_path(target : Variant, path_value : Variant, options : Dictionary = {}) -> bool:
	if _cancelled:
		return false
	_set_action("slide_path %s" % str(target))
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return false
	_restore_animation_overrides_for(target_actor)
	var actor_node : Node2D = target_actor.get_node()
	if actor_node is PartyFollower:
		(actor_node as PartyFollower).pause_following()

	var points : Array[Vector2] = _resolve_path_points(path_value, target_actor.get_position(), options)
	if points.is_empty():
		return false
	var final_face : int = int(options.get("face", -1))
	if bool(options.get("snap", false)):
		target_actor.teleport(points[0], -1)
		if points.size() == 1:
			if OverworldRules.is_facing(final_face):
				target_actor.set_facing(final_face)
			return true

	var total_length : float = 0.0
	var previous_point : Vector2 = target_actor.get_position()
	for p : Vector2 in points:
		total_length += previous_point.distance_to(p)
		previous_point = p

	var duration : float = float(options.get("duration", options.get("time", -1.0)))
	if duration <= 0.0:
		var per_tick : float = float(options.get("speed", 2.0))
		duration = total_length / maxf(per_tick * OverworldRules.ReferenceHz, 0.01)
	if duration <= 0.0 or total_length <= 0.001:
		target_actor.teleport(points[points.size() - 1], final_face)
		return true

	var tween : Tween = _new_tween()
	tween.set_trans(_transition_from_name(String(options.get("transition", options.get("ease", "linear")))))
	tween.set_ease(_ease_from_name(String(options.get("ease_type", "in_out"))))
	previous_point = target_actor.get_position()
	for p : Vector2 in points:
		var segment_length : float = previous_point.distance_to(p)
		if segment_length <= 0.001:
			continue
		var segment_time : float = duration * (segment_length / total_length)
		tween.tween_property(actor_node, "global_position", p, segment_time)
		previous_point = p
	await tween.finished
	if target_actor.is_valid():
		target_actor.stop_walking()
		target_actor._update_depth()
		if OverworldRules.is_facing(final_face):
			target_actor.set_facing(final_face)
	return true


# ---------------------------------------------------------------------------------------
# Followers
# ---------------------------------------------------------------------------------------

func followers() -> Array[PartyFollower]:
	var result : Array[PartyFollower] = []
	var room : Node = _room()
	if room is OverworldRoom:
		return (room as OverworldRoom).get_party_followers()
	var tree : SceneTree = get_tree()
	if tree != null:
		for node : Node in tree.get_nodes_in_group(PartyFollower.FollowerGroupName):
			if node is PartyFollower and is_instance_valid(node):
				result.append(node as PartyFollower)
	result.sort_custom(func(a : PartyFollower, b : PartyFollower) -> bool: return a.index < b.index)
	return result


## Stops followers from reading the leader trail (call before moving actors independently).
func detach_followers() -> void:
	_set_action("detach_followers")
	for follower : PartyFollower in followers():
		follower.pause_following()


## Aligns the leader's trail/facing and follower slots behind the player.
func align_followers(facing : int = -1, leader_position : Variant = null) -> void:
	var leader : CharPlayer = player()
	if leader == null:
		return
	if leader_position != null:
		leader.global_position = resolve_position(leader_position)
		leader.reset_movement_state()
	if OverworldRules.is_facing(facing):
		leader.set_facing(facing)
	leader.align_follower_trail(followers().size())


## Reattaches followers. Immediate=true snaps them to formation; otherwise they walk back to
## formation and the action awaits until all are settled. Options/arguments: speed in px/tick.
func attach_followers(immediate_or_options : Variant = false, speed : float = -1.0) -> void:
	var immediate : bool = false
	if immediate_or_options is Dictionary:
		immediate = bool((immediate_or_options as Dictionary).get("immediate", false))
		if (immediate_or_options as Dictionary).has("speed"):
			speed = float((immediate_or_options as Dictionary)["speed"])
	elif immediate_or_options is bool:
		immediate = immediate_or_options

	var leader : CharPlayer = player()
	var party_followers : Array[PartyFollower] = followers()
	if immediate:
		if leader != null:
			leader.align_follower_trail(party_followers.size())
		for follower : PartyFollower in party_followers:
			follower.following = true
			follower.returning = false
			follower.snap_to_trail_target()
		return

	if leader != null:
		leader.align_follower_trail(party_followers.size())
	for follower : PartyFollower in party_followers:
		follower.resume_following(speed)
	var tree : SceneTree = get_tree()
	if tree == null:
		return
	var elapsed : float = 0.0
	while not _cancelled and elapsed < 8.0:
		var all_ready : bool = true
		for follower : PartyFollower in party_followers:
			if is_instance_valid(follower) and not follower.is_in_formation():
				all_ready = false
				break
		if all_ready:
			return
		await tree.physics_frame
		elapsed += 1.0 / 60.0


# ---------------------------------------------------------------------------------------
# Room transitions
# ---------------------------------------------------------------------------------------

## Changes the overworld room through OverworldDirector and awaits the full fade-out/load/fade-in.
## [param target] is a res:// scene path (or a RoomArrival). [param marker_or_position] is a
## RoomMarker id, Vector2 world position or null (uses options.marker / default "spawn").
## Options: facing, marker, fade_out_time, fade_in_time, fade_color, exit_sound, exit_delay.
func change_room(target : Variant, marker_or_position : Variant = null,
		options : Dictionary = {}) -> bool:
	if _cancelled:
		return false
	_set_action("change_room")
	var world : World = _world()
	if world == null or world.overworld == null:
		return false
	if world.overworld.is_transitioning():
		return false

	var arrival : RoomArrival = null
	if target is RoomArrival:
		arrival = target as RoomArrival
	elif target is String or target is StringName:
		var scene_path : String = String(target)
		var facing : int = int(options.get("facing", -1))
		if marker_or_position is Vector2:
			arrival = RoomArrival.to_position(scene_path, marker_or_position as Vector2, facing)
		else:
			var marker_id : String = String(marker_or_position) if marker_or_position != null \
				and not (marker_or_position is bool) else String(options.get("marker", "spawn"))
			if marker_id.is_empty():
				marker_id = String(options.get("marker", "spawn"))
			arrival = RoomArrival.to_marker(scene_path, marker_id, facing)
	elif target is MapRoom:
		var scene_path : String = (target as MapRoom).scene_file_path
		var facing : int = int(options.get("facing", -1))
		if marker_or_position is Vector2:
			arrival = RoomArrival.to_position(scene_path, marker_or_position as Vector2, facing)
		else:
			var marker_id : String = String(marker_or_position) if marker_or_position != null else "spawn"
			arrival = RoomArrival.to_marker(scene_path, marker_id, facing)
	if arrival == null:
		push_warning("[OverworldCutscene] change_room() needs a res:// scene path or RoomArrival")
		return false

	if options.has("fade_color"):
		arrival.fade_color = options["fade_color"] as Color
	if options.has("fade_out_time"):
		arrival.fade_out_time = maxf(float(options["fade_out_time"]), 0.0)
	if options.has("fade_in_time"):
		arrival.fade_in_time = maxf(float(options["fade_in_time"]), 0.0)
	if options.has("exit_sound"):
		arrival.exit_sound = String(options["exit_sound"])
	if options.has("exit_delay"):
		arrival.exit_delay = maxf(float(options["exit_delay"]), 0.0)

	if not world.overworld.transition_to(arrival):
		return false
	await world.overworld.transition_finished
	return not _cancelled


# ---------------------------------------------------------------------------------------
# Camera / screen / audio / flags
# ---------------------------------------------------------------------------------------

func camera() -> UtCamera:
	var world : World = _world()
	return world.camera if world != null else null


func detach_camera() -> void:
	var cam : UtCamera = camera()
	if cam != null:
		cam.detach_target()


## Pans the camera to a position/marker/actor. Options: transition/ease, ease_type.
func pan_camera_to(destination : Variant, duration : float = 1.0, options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("pan_camera_to %s" % str(destination))
	var cam : UtCamera = camera()
	if cam == null:
		return
	var point : Vector2 = resolve_position(destination)
	await cam.pan_to(point, duration,
		_transition_from_name(String(options.get("transition", options.get("ease", "linear")))),
		_ease_from_name(String(options.get("ease_type", "in_out"))))


## Speed-based pan: [param speed] is in world pixels per reference tick (30 Hz).
func pan_camera_speed(destination : Variant, speed : float = 4.0) -> void:
	var cam : UtCamera = camera()
	if cam == null:
		return
	var point : Vector2 = resolve_position(destination)
	var distance : float = cam.global_position.distance_to(cam.clamp_centre(point))
	var duration : float = distance / maxf(speed * OverworldRules.ReferenceHz, 0.01)
	await pan_camera_to(point, duration)


## Smoothly returns the camera to the player (or snaps with duration <= 0).
func attach_camera(duration : float = 0.0) -> void:
	_set_action("attach_camera")
	var cam : UtCamera = camera()
	var leader : CharPlayer = player()
	if cam == null or leader == null:
		return
	await cam.attach_to_target(leader, duration)


## Tweens the camera zoom. [param scale_y] < 0 keeps the zoom uniform. Options:
## transition/ease, ease_type.
func set_camera_zoom(scale_x : float, scale_y : float = -1.0, duration : float = 0.0,
		options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("set_camera_zoom %.2f" % scale_x)
	var cam : UtCamera = camera()
	if cam == null:
		return
	await cam.zoom_to(scale_x, scale_y, duration,
		_transition_from_name(String(options.get("transition", options.get("ease", "linear")))),
		_ease_from_name(String(options.get("ease_type", "in_out"))))


## Tweens the camera rotation in degrees. Options: transition/ease, ease_type.
func rotate_camera(angle_degrees : float, duration : float = 0.0,
		options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("rotate_camera %.2f" % angle_degrees)
	var cam : UtCamera = camera()
	if cam == null:
		return
	await cam.rotate_to(angle_degrees, duration,
		_transition_from_name(String(options.get("transition", options.get("ease", "linear")))),
		_ease_from_name(String(options.get("ease_type", "in_out"))))


## Makes the camera follow another actor/marker/position (after an optional pan). Passing an
## actor/string follows that node; a marker/Vector2 pans to the point without following.
func camera_follow(target : Variant, duration : float = 0.0) -> void:
	if _cancelled:
		return
	_set_action("camera_follow %s" % str(target))
	var cam : UtCamera = camera()
	if cam == null:
		return
	var target_actor : CutsceneActor = actor(target)
	if target_actor.is_valid():
		await cam.follow_target(target_actor.get_node(), duration)
		return
	await pan_camera_to(target, duration)


## Restores the zoom/rotation captured when this cutscene started.
func reset_camera_view(duration : float = 0.0, options : Dictionary = {}) -> void:
	if _cancelled:
		return
	_set_action("reset_camera_view")
	var cam : UtCamera = camera()
	if cam == null:
		return
	var transition : int = _transition_from_name(String(options.get("transition", options.get("ease", "linear"))))
	var ease_type : int = _ease_from_name(String(options.get("ease_type", "in_out")))
	await cam.zoom_to(_initial_camera_zoom.x, _initial_camera_zoom.y, duration, transition, ease_type)
	await cam.rotate_to(_initial_camera_angle, duration, transition, ease_type)


func shake_camera(x : float = 4.0, y : float = 4.0, speed : float = 0.0,
		decrease : float = 1.0) -> void:
	var cam : UtCamera = camera()
	if cam == null:
		return
	cam.shake(x, y, speed, speed, false, false, decrease, decrease)
	var tree : SceneTree = get_tree()
	if tree == null:
		return
	var elapsed : float = 0.0
	while not _cancelled and (cam.shake_x > 0.0 or cam.shake_y > 0.0) and elapsed < 5.0:
		await tree.physics_frame
		elapsed += 1.0 / 60.0


## Fades the persistent world fader to [param target_alpha] over [param duration] seconds.
func _fade_to(target_alpha : float, duration : float, color : Variant = null) -> void:
	if _cancelled:
		return
	var world : World = _world()
	if world == null or world.fader == null:
		return
	if color is Color:
		world.fader.color = color as Color
	if duration <= 0.0:
		world.fader.alpha = clampf(target_alpha, 0.0, 1.0)
		return
	var tween : Tween = _new_tween()
	tween.tween_property(world.fader, "alpha", clampf(target_alpha, 0.0, 1.0), duration)
	await tween.finished


func fade_out(duration : float = 0.25, color : Color = Color.BLACK) -> void:
	_set_action("fade_out")
	await _fade_to(1.0, duration, color)


func fade_in(duration : float = 0.25) -> void:
	_set_action("fade_in")
	await _fade_to(0.0, duration)


func play_sfx(name : String) -> void:
	if not name.is_empty():
		OverworldBridge.request_sound(name)


## Starts/replaces the overworld BGM in slot 0 at [param volume] (linear 0..1).
func play_music(name : String, volume : float = 1.0, loop : bool = true) -> bool:
	if name.is_empty():
		return false
	var boot : GameBootstrap = _boot()
	if boot == null or boot.audio == null:
		return false
	var played : bool = boot.audio.play_bgm(0, name, loop)
	if played:
		boot.audio.set_bgm_volume(0, clampf(volume, 0.0, 1.0), 0.0)
	return played


func fade_music_out(duration : float = 0.5) -> void:
	_last_music_fade_time = maxf(duration, 0.0)
	OverworldBridge.request_music_fade(0.0, _last_music_fade_time)
	await wait(_last_music_fade_time)


## Fades the BGM back in to [param volume] (linear 0..1). A negative duration reuses the last
## fade_music_out() duration.
func fade_music_in(volume : float = 1.0, duration : float = -1.0) -> void:
	var fade_time : float = duration if duration >= 0.0 else _last_music_fade_time
	_last_music_fade_time = maxf(fade_time, 0.0)
	OverworldBridge.request_music_fade(clampf(volume, 0.0, 1.0), _last_music_fade_time)
	await wait(_last_music_fade_time)


func stop_music() -> void:
	OverworldBridge.request_music_stop()


func set_flag(key : String, value : Variant = true) -> void:
	if not key.is_empty():
		OverworldBridge.flag_set(key, value)


func get_flag(key : String, fallback : Variant = false) -> Variant:
	return OverworldBridge.flag_get(key, fallback)


# ---------------------------------------------------------------------------------------
# Dynamic actors
# ---------------------------------------------------------------------------------------

## Spawns a temporary NPC for the cutscene. Options: facing (Dir), name, solid,
## interact_enabled, turn_to_player, talk_animation, portrait_face.
## Spawned actors are freed automatically when the cutscene ends.
func spawn_actor(actor_id : String, destination : Variant, options : Dictionary = {}) -> CutsceneActor:
	if _cancelled:
		return CutsceneActor.new(null)
	var room : Node = _room()
	if room == null:
		return CutsceneActor.new(null)
	var scene : PackedScene = load("res://src/engine/overworld/scenes/npc_event.tscn") as PackedScene
	if scene == null:
		return CutsceneActor.new(null)
	var npc : NpcEvent = scene.instantiate() as NpcEvent
	if npc == null:
		return CutsceneActor.new(null)
	npc.name = String(options.get("name", actor_id + "_cutscene"))
	npc.actor_id = actor_id
	npc.start_facing = int(options.get("facing", Dir.Down))
	npc.turn_to_player = bool(options.get("turn_to_player", false))
	npc.interact_enabled = bool(options.get("interact_enabled", false))
	npc.talk_animation = bool(options.get("talk_animation", true))
	npc.portrait_face = String(options.get("portrait_face", ""))
	if options.has("solid"):
		npc.solid = bool(options["solid"])
	npc.position = resolve_position(destination)
	room.add_child(npc)
	_spawned.append(npc)
	return CutsceneActor.new(npc)


func despawn_actor(target : Variant) -> void:
	var target_actor : CutsceneActor = actor(target)
	if not target_actor.is_valid():
		return
	var node : Node = target_actor.get_node()
	if _spawned.has(node):
		_spawned.erase(node)
	node.queue_free()


# ---------------------------------------------------------------------------------------
# Tween helper names
# ---------------------------------------------------------------------------------------

static func _transition_from_name(value : String) -> int:
	match value.to_lower():
		"sine":
			return Tween.TRANS_SINE
		"quad":
			return Tween.TRANS_QUAD
		"cubic":
			return Tween.TRANS_CUBIC
		"quart":
			return Tween.TRANS_QUART
		"quint":
			return Tween.TRANS_QUINT
		"expo":
			return Tween.TRANS_EXPO
		"circ":
			return Tween.TRANS_CIRC
		"back":
			return Tween.TRANS_BACK
		"elastic":
			return Tween.TRANS_ELASTIC
		"bounce":
			return Tween.TRANS_BOUNCE
		_:
			return Tween.TRANS_LINEAR


static func _ease_from_name(value : String) -> int:
	match value.to_lower():
		"in":
			return Tween.EASE_IN
		"out":
			return Tween.EASE_OUT
		"in_out", "inout":
			return Tween.EASE_IN_OUT
		_:
			return Tween.EASE_IN_OUT
