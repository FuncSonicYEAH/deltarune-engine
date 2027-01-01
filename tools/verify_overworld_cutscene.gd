extends SceneTree
## Headless acceptance checks for the overworld cutscene system.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_cutscene.gd
##
## Covers the persistent OverworldCutsceneService, awaitable OverworldCutscene actions
## (wait / say / walk_to / slide_to / camera / fade / followers / flags / spawn), player lock
## and restore, cancellation cleanup, and trigger wiring (NpcEvent.cutscene_scene and
## CutsceneTrigger).

const PROBE_SCRIPT_PATH : String = "res://tools/fixtures/verify_cutscene_probe.gd"
const ROOM_SIZE : Vector2 = Vector2(640.0, 360.0)
const TEST_FLAG : String = "verify_cutscene_flag"
const TEST_FLAG2 : String = "verify_cutscene_flag2"

var _boot : GameBootstrap = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _npc : NpcEvent = null
var _camera : UtCamera = null
var _block : Block = null
var _probe_script : Script = null
var _scene : PackedScene = null
var _original_save_root : String = ""

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.world == null \
			or _boot.world.cutscenes == null:
		printerr("[verify_overworld_cutscene] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_boot.save.save_root_path = OS.get_user_data_dir().path_join("cutscene_verify")
	_boot.save.reset()
	_boot.party.reset()
	_boot.dialog.reset()
	OverworldBridge.flag_erase(TEST_FLAG)
	OverworldBridge.flag_erase(TEST_FLAG2)

	_probe_script = load(PROBE_SCRIPT_PATH) as Script
	_scene = _make_scene(_probe_script)
	if _scene == null:
		printerr("[verify_overworld_cutscene] could not build fixture PackedScene")
		quit(1)
		return

	await _build_room()

	await _check_guards_and_lock()
	await _check_wait_and_finished()
	await _check_dialogue()
	await _check_walk_and_slide()
	await _check_camera()
	await _check_fade()
	await _check_followers()
	await _check_spawn_and_flags()
	await _check_cancel()
	await _check_npc_cutscene_trigger()
	await _check_cutscene_trigger_node()
	await _check_ask_choice()
	await _check_music_fade()
	await _check_jump_and_hit()
	await _check_actor_swap_and_animation()
	await _check_path_movement()
	await _check_camera_fx()
	await _check_debug_overlay()
	await _check_change_room()
	await _check_room_enter_cutscene()

	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_overworld_cutscene] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_cutscene] FAIL: " + failure)
	print("[verify_overworld_cutscene] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _make_scene(script_ : Script) -> PackedScene:
	if script_ == null:
		return null
	var node : Node = Node.new()
	node.set_script(script_)
	var packed : PackedScene = PackedScene.new()
	var err : int = packed.pack(node)
	node.free()
	return packed if err == OK else null


func _play(kind : String, extra : Dictionary = {}) -> OverworldCutscene:
	var service : OverworldCutsceneService = _boot.world.cutscenes
	var args : Dictionary = {"kind": kind}
	for key : Variant in extra:
		args[key] = extra[key]
	return service.play(_scene, _room, args)


func _wait_cutscene_done(max_ticks : int = 240) -> bool:
	var service : OverworldCutsceneService = _boot.world.cutscenes
	for _i : int in max_ticks:
		if not service.is_playing():
			return true
		await _ticks(1)
	return not service.is_playing()


func _wait_for_dialog_typer(max_ticks : int = 60) -> UiDialog:
	for _i : int in max_ticks:
		var dialog : UiDialog = UiDialog.active
		if dialog != null and is_instance_valid(dialog) and dialog.is_open and dialog.has_typer():
			return dialog
		await _ticks(1)
	return null


func _tap_input(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _wait_for_choice_ready(typer : TextTyper, max_ticks : int = 60) -> bool:
	for _i : int in max_ticks:
		if typer != null and is_instance_valid(typer) and typer.choice >= 0:
			return true
		await _ticks(1)
	return false


func _close_active_dialog() -> void:
	var dialog : UiDialog = await _wait_for_dialog_typer()
	if dialog != null:
		var typer : TextTyper = dialog._typer
		if typer != null and is_instance_valid(typer):
			typer.queue_free()
	for _i : int in 120:
		await _ticks(1)
		var active : UiDialog = UiDialog.active
		if active == null or not is_instance_valid(active) or not active.is_open:
			break
	await _ticks(2)


func _build_room() -> void:
	_room = OverworldRoom.new()
	_room.name = "CutsceneTestRoom"
	_room.room_name = "cutscene_test_room"
	_room.room_size = ROOM_SIZE
	_room.player_path = ^"char_player"

	var marker : RoomMarker = (load("res://src/engine/overworld/scenes/room_marker.tscn") as PackedScene).instantiate() as RoomMarker
	marker.name = "StageMarker"
	marker.marker_id = "stage"
	marker.position = Vector2(420.0, 240.0)
	_room.add_child(marker)

	_npc = (load("res://src/engine/overworld/scenes/npc_event.tscn") as PackedScene).instantiate() as NpcEvent
	_npc.name = "TestNpc"
	_npc.actor_id = "ralsei_dark_ch1"
	_npc.text = "* Hello."
	_npc.repeat_text = ""
	_npc.start_facing = Dir.Down
	_npc.position = Vector2(260.0, 240.0)
	_room.add_child(_npc)

	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(120.0, 260.0)
	_room.add_child(_player)

	root.add_child(_room)
	current_scene = _room
	await _ticks(5)
	_camera = _boot.world.camera
	_probe_reset()


func _probe_reset() -> void:
	CutsceneVerifyProbe.reset()


func _events() -> Array:
	return CutsceneVerifyProbe.events


# ---------------------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------------------

func _check_guards_and_lock() -> void:
	_probe_reset()
	var service : OverworldCutsceneService = _boot.world.cutscenes
	_check(_player.moveable_cutscene and _player.can_move(), "player should start unlocked")

	var finished_log : Array = []
	var callback : Callable = func(_cutscene : OverworldCutscene, completed : bool) -> void:
		finished_log.append(completed)
	service.cutscene_finished.connect(callback)

	var cutscene : OverworldCutscene = _play("simple", {"seconds": 0.15})
	_check(cutscene != null, "service should start a valid cutscene")
	_check(service.is_playing(), "service should report playing")
	_check(not _player.moveable_cutscene and not _player.can_move(),
		"cutscene should lock player movement")
	_check(_play("simple") == null, "a second cutscene should be rejected while one is playing")

	_check(await _wait_cutscene_done(), "simple cutscene should finish")
	_check(_player.moveable_cutscene and _player.can_move(),
		"player lock should be restored after the cutscene finishes")
	_check(finished_log == [true], "cutscene_finished should report normal completion (got %s)" % str(finished_log))
	_check(_events().has("start") and _events().has("after_wait"),
		"simple cutscene should await wait() before continuing")
	if service.cutscene_finished.is_connected(callback):
		service.cutscene_finished.disconnect(callback)


func _check_wait_and_finished() -> void:
	_probe_reset()
	var cutscene : OverworldCutscene = _play("immediate")
	_check(cutscene != null, "immediate cutscene should start")
	await _ticks(2)
	_check(not _boot.world.cutscenes.is_playing(), "synchronous cutscene should finish immediately")
	_check(_events().has("immediate"), "synchronous cutscene should run its body")
	_check(_player.can_move(), "player should be unlocked after synchronous cutscene")


func _check_dialogue() -> void:
	_probe_reset()
	_boot.dialog.reset()
	var cutscene : OverworldCutscene = _play("say", {
		"text": "* Cutscene hello.",
		"options": {"speaker": "TestNpc", "face": "smile", "top": true},
	})
	_check(cutscene != null, "say cutscene should start")
	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null, "say() should open the dialog box")
	if dialog != null:
		_check(dialog.face_visible(), "say speaker metadata should show the NPC portrait")
		_check(dialog.face_expression() == "smile"
			and dialog.face_texture() != null
			and dialog.face_texture().resource_path == "res://assets/dr/sprites/face/ralsei_hat/smile.png",
			"say face option should select face/ralsei_hat/smile.png")
		_check(dialog.is_top, "say top option should force the top dialog box")
		_check(dialog.current_text().contains("* Cutscene hello."),
			"say() should type the requested text")
		_check(_player.moveable_cutscene == false and _player.can_move() == false,
			"player should stay locked while say() awaits the dialog")
		_check(not _events().has("say_done"), "say() should not complete before the dialog closes")
	await _close_active_dialog()
	_check(await _wait_cutscene_done(), "say cutscene should finish after the dialog closes")
	_check(_events().has("say_done"), "say() should resume after the dialog box closed")
	_check(_player.moveable_cutscene and _player.can_move(), "player should unlock after say cutscene")


func _check_walk_and_slide() -> void:
	_probe_reset()
	_npc.set_cutscene_facing(Dir.Down)
	_npc.global_position = Vector2(260.0, 240.0)
	await _ticks(1)
	var cutscene : OverworldCutscene = _play("walk", {
		"target": "TestNpc",
		"destination": "stage",
		"duration": 0.25,
		"options": {"face": Dir.Left},
	})
	_check(cutscene != null, "walk cutscene should start")
	_check(await _wait_cutscene_done(), "walk cutscene should finish")
	_check(_events().has("walk_start") and _events().has("walk_done"), "walk_to should run its coroutine")
	_check(_npc.global_position.distance_to(Vector2(420.0, 240.0)) <= 1.0,
		"walk_to should reach the marker (got %s)" % str(_npc.global_position))
	_check(int(_npc.get_facing()) == Dir.Left, "walk_to face option should apply at the end")

	# Collision: place a block across the path and verify walk_to stops instead of crossing it.
	_block = Block.new()
	_block.name = "WalkBlock"
	_block.collision_size = Vector2(20.0, 20.0)
	var actor_def : OverworldActorDef = _npc.get_actor_def()
	var body_rect : Rect2 = actor_def.body_rect_from_feet()
	_block.position = Vector2(340.0, 240.0 + body_rect.position.y + body_rect.size.y * 0.5 - 10.0)
	_room.add_child(_block)
	await _ticks(2)

	_npc.global_position = Vector2(260.0, 240.0)
	await _ticks(1)
	_probe_reset()
	cutscene = _play("walk", {
		"target": "TestNpc",
		"destination": "stage",
		"duration": 0.35,
	})
	_check(cutscene != null, "blocked walk cutscene should start")
	_check(await _wait_cutscene_done(), "blocked walk cutscene should finish")
	_check(_npc.global_position.x < 340.0,
		"walk_to should respect solid collision (stopped at x=%.2f)" % _npc.global_position.x)
	_check(CutsceneVerifyProbe.last_result is bool and CutsceneVerifyProbe.last_result == false,
		"walk_to should report blocked as false")

	# slide_to ignores collision and arrives exactly at the destination.
	_probe_reset()
	cutscene = _play("slide", {
		"target": "TestNpc",
		"destination": "stage",
		"duration": 0.12,
	})
	_check(cutscene != null, "slide cutscene should start")
	_check(await _wait_cutscene_done(), "slide cutscene should finish")
	_check(_npc.global_position.distance_to(Vector2(420.0, 240.0)) <= 1.0,
		"slide_to should tween through the block to the marker (got %s)" % str(_npc.global_position))

	if _block != null and is_instance_valid(_block):
		_block.queue_free()
		_block = null
	await _ticks(2)


func _check_camera() -> void:
	_probe_reset()
	var start_target : Node2D = _camera.target
	_check(start_target == _player, "camera should start following the player")
	var cutscene : OverworldCutscene = _play("camera", {"destination": "stage"})
	_check(cutscene != null, "camera cutscene should start")
	var saw_panned : bool = false
	var saw_detached : bool = false
	for _i : int in 240:
		if _events().has("camera_panned") and not _events().has("camera_attached"):
			saw_panned = true
			saw_detached = _camera.target == null
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(saw_panned, "camera should reach the panned position while detached")
	_check(saw_detached, "pan_camera_to should detach the follow target")
	_check(_events().has("camera_panned") and _events().has("camera_attached"),
		"camera cutscene should pan and reattach")
	_check(_camera.target == _player, "attach_camera should resume following the player")
	_check(_camera.global_position.distance_to(_camera.clamp_centre(_player.global_position)) <= 1.0,
		"camera should snap back to the player after attach (got %s)" % str(_camera.global_position))


func _check_fade() -> void:
	_probe_reset()
	_check(_boot.world.fader.alpha == 0.0, "fader should start transparent")
	var cutscene : OverworldCutscene = _play("fade")
	_check(cutscene != null, "fade cutscene should start")
	var saw_opaque : bool = false
	for _i : int in 240:
		if _events().has("faded_out") and not _events().has("faded_in"):
			if _boot.world.fader.alpha >= 0.99:
				saw_opaque = true
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(saw_opaque, "fade_out should reach alpha 1 while held")
	_check(_events().has("faded_in"), "fade_in should run after fade_out")
	_check(_boot.world.fader.alpha <= 0.01, "fader should return transparent after fade_in (got %.3f)" % _boot.world.fader.alpha)


func _check_followers() -> void:
	_probe_reset()
	var followers : Array[PartyFollower] = _room.get_party_followers()
	_check(followers.size() == 2, "demo test room should spawn two party followers")
	var cutscene : OverworldCutscene = _play("followers", {
		"destination": Vector2(420.0, 120.0),
		"immediate": true,
	})
	_check(cutscene != null, "follower cutscene should start")
	_check(_events().has("player_moved"), "detach_followers/teleport should run in the cutscene")
	_check(_player.global_position.distance_to(Vector2(420.0, 120.0)) <= 0.5,
		"teleport should place the player at the destination (got %s)" % str(_player.global_position))
	await _ticks(2)
	var all_following : bool = true
	for follower : PartyFollower in followers:
		if not follower.following or follower.returning:
			all_following = false
	_check(all_following, "attach_followers(immediate) should restore following formation")
	_check(await _wait_cutscene_done(), "follower cutscene should finish")
	_check(_events().has("followers_attached"), "attach_followers immediate should finish synchronously")

	# Restore the player to the starting area for later checks.
	_player.global_position = Vector2(120.0, 260.0)
	_player.set_cutscene_facing(Dir.Down)
	_player.reset_movement_state()
	_player.reset_follower_trail()
	for follower : PartyFollower in followers:
		follower.following = true
		follower.returning = false
		follower.snap_to_trail_target()
	_camera.snap_to_target()
	await _ticks(2)


func _check_spawn_and_flags() -> void:
	_probe_reset()
	OverworldBridge.flag_erase(TEST_FLAG)
	var cutscene : OverworldCutscene = _play("spawn", {
		"actor": "susie_dark",
		"destination": Vector2(500.0, 260.0),
		"options": {"facing": Dir.Left, "name": "TempCutsceneActor"},
	})
	_check(cutscene != null, "spawn cutscene should start")
	await _ticks(2)
	var spawned : Node = _room.get_node_or_null("TempCutsceneActor")
	_check(spawned != null and spawned is NpcEvent, "spawn_actor should add a temporary NPC to the room")
	if spawned is NpcEvent:
		_check((spawned as NpcEvent).actor_id == "susie_dark", "spawned actor should use the requested actor id")
		_check((spawned as NpcEvent).get_facing() == Dir.Left, "spawned actor should apply the facing option")
	_check(await _wait_cutscene_done(), "spawn cutscene should finish")
	await _ticks(2)
	_check(_room.get_node_or_null("TempCutsceneActor") == null,
		"temporary spawned actor should be freed when the cutscene ends")

	_probe_reset()
	cutscene = _play("flag", {"key": TEST_FLAG, "value": true})
	_check(cutscene != null, "flag cutscene should start")
	_check(await _wait_cutscene_done(), "flag cutscene should finish")
	_check(bool(OverworldBridge.flag_get(TEST_FLAG, false)) == true,
		"set_flag should write the persistent overworld flag")
	OverworldBridge.flag_erase(TEST_FLAG)


func _check_cancel() -> void:
	_probe_reset()
	var cutscene : OverworldCutscene = _play("cancel")
	_check(cutscene != null, "cancel test cutscene should start")
	_check(_boot.world.cutscenes.is_playing(), "cancel test cutscene should be active")
	_boot.world.cutscenes.cancel()
	_check(not _boot.world.cutscenes.is_playing(), "cancel should clear the active cutscene")
	_check(_player.moveable_cutscene and _player.can_move(), "cancel should restore the player lock")
	_check(_events().has("cancel_start") and not _events().has("cancel_finished"),
		"cancel should stop the cutscene before its awaited wait resumes")
	await _ticks(8)
	_check(not _events().has("cancel_finished"), "cancelled cutscene coroutine should not continue")


func _check_npc_cutscene_trigger() -> void:
	_probe_reset()
	_boot.dialog.reset()
	_npc.cutscene_scene = _scene
	_npc.text = "* Default NPC text."
	await _ticks(1)
	_npc.interact(_player, Dir.Left)
	await _ticks(2)
	_check(_events().has("ran") or _events().has("immediate"),
		"NpcEvent.cutscene_scene should launch the cutscene (events=%s)" % str(_events()))
	_check(UiDialog.active == null, "NPC cutscene interaction should not open the default text dialog")
	_check(await _wait_cutscene_done(), "NPC cutscene should finish")
	_check(_player.moveable_cutscene, "player should be unlocked after the NPC cutscene")
	_npc.cutscene_scene = null
	await _ticks(2)


func _check_cutscene_trigger_node() -> void:
	_probe_reset()
	OverworldBridge.flag_erase(TEST_FLAG2)
	var trigger : CutsceneTrigger = CutsceneTrigger.new()
	trigger.name = "CutsceneWalkTrigger"
	trigger.cutscene_scene = _scene
	trigger.once_flag = TEST_FLAG2
	trigger.size_override = Vector2(40.0, 40.0)
	trigger.position = _player.global_position
	_room.add_child(trigger)
	await _ticks(10)
	_check(_events().has("ran") or _events().has("immediate"),
		"CutsceneTrigger should fire when the player overlaps its mask")
	_check(bool(OverworldBridge.flag_get(TEST_FLAG2, false)) == true,
		"CutsceneTrigger once_flag should be written after completion")
	OverworldBridge.flag_erase(TEST_FLAG2)


func _check_ask_choice() -> void:
	_probe_reset()
	_boot.dialog.reset()
	var cutscene : OverworldCutscene = _play("ask", {
		"prompt": "* Pick one.",
		"choices": ["Yes", "No"],
		"options": {"top": true},
	})
	_check(cutscene != null, "ask cutscene should start")
	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null, "ask() should open the dialog box")
	if dialog != null:
		_check(dialog.is_top, "ask top option should force the top dialog box")
		_check(dialog.current_text().contains("* Pick one.")
			and dialog.current_text().contains("Yes") and dialog.current_text().contains("No"),
			"ask() markup should contain the prompt and both choices")
		var typer : TextTyper = dialog._typer
		_check(await _wait_for_choice_ready(typer), "ask() should present an active choice cursor")
		_check(typer != null and typer.choice == 0, "ask() should start on choice 0")
	await _tap_input(UtInput.Confirm)
	_check(await _wait_cutscene_done(), "ask cutscene should finish after Confirm")
	_check(CutsceneVerifyProbe.last_result is int and CutsceneVerifyProbe.last_result == 0,
		"ask() should return 0 for the left/default choice (got %s)" % str(CutsceneVerifyProbe.last_result))
	_check(_events().has("ask_done"), "ask() should resume after the choice is confirmed")

	_probe_reset()
	_boot.dialog.reset()
	cutscene = _play("ask", {
		"prompt": "* Pick two.",
		"choices": ["First", "Second"],
		"options": {"top": false},
	})
	_check(cutscene != null, "second ask cutscene should start")
	dialog = await _wait_for_dialog_typer()
	_check(dialog != null, "second ask() should open the dialog box")
	if dialog != null:
		_check(not dialog.is_top, "ask top=false should force the bottom dialog box")
		var typer : TextTyper = dialog._typer
		await _wait_for_choice_ready(typer)
		await _tap_input(UtInput.Right)
		await _ticks(1)
		_check(typer != null and typer.choice == 1, "Right should move the choice cursor to 1")
	await _tap_input(UtInput.Confirm)
	_check(await _wait_cutscene_done(), "second ask cutscene should finish")
	_check(CutsceneVerifyProbe.last_result is int and CutsceneVerifyProbe.last_result == 1,
		"ask() should return 1 after selecting the right choice (got %s)" % str(CutsceneVerifyProbe.last_result))
	_boot.dialog.reset()


func _check_music_fade() -> void:
	_probe_reset()
	_boot.audio.stop_bgm(0)
	var cutscene : OverworldCutscene = _play("music")
	_check(cutscene != null, "music cutscene should start")
	var saw_zero : bool = false
	for _i : int in 240:
		if _events().has("music_out") and not _events().has("music_in"):
			if _boot.audio.get_bgm_volume(0) <= 0.01:
				saw_zero = true
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(CutsceneVerifyProbe.last_result is bool and CutsceneVerifyProbe.last_result == true,
		"play_music should start the BGM stream")
	_check(_events().has("music_played") and _events().has("music_out") and _events().has("music_in"),
		"fade_music_out/fade_music_in should await their fades")
	_check(saw_zero, "fade_music_out should bring slot 0 volume to 0")
	_check(_boot.audio.get_bgm_volume(0) >= 0.99,
		"fade_music_in should restore slot 0 volume to 1 (got %.3f)" % _boot.audio.get_bgm_volume(0))
	_boot.audio.stop_bgm(0)
	_boot.audio.reset()


func _check_jump_and_hit() -> void:
	_probe_reset()
	_player.global_position = Vector2(160.0, 180.0)
	_player.reset_movement_state()
	await _ticks(1)
	var cutscene : OverworldCutscene = _play("jump", {
		"target": "player",
		"destination": Vector2(220.0, 180.0),
		"duration": 0.15,
		"height": 20.0,
		"options": {"face": Dir.Right},
	})
	_check(cutscene != null, "jump cutscene should start")
	_check(await _wait_cutscene_done(), "jump cutscene should finish")
	_check(_player.global_position.distance_to(Vector2(220.0, 180.0)) <= 0.6,
		"jump_to should land at the destination (got %s)" % str(_player.global_position))
	_check(_player.dir == Dir.Right,
		"jump_to face option should set the final facing (got %s)" % str(_player.dir))
	_check(_events().has("jumped"), "jump_to should resume after landing")

	_probe_reset()
	cutscene = _play("hit", {"target": "TestNpc"})
	_check(cutscene != null, "hit cutscene should start")
	_check(await _wait_cutscene_done(), "hit cutscene should finish")
	_check(_events().has("hit"), "hit_actor should resume after the flash/shake")
	var npc_sprite : AnimatedSprite2D = _npc.sprite()
	_check(npc_sprite != null and npc_sprite.modulate == Color.WHITE,
		"hit_actor should restore the sprite modulate after the flash")


func _check_actor_swap_and_animation() -> void:
	_probe_reset()
	var npc_sprite : AnimatedSprite2D = _npc.sprite()
	var original_frames : SpriteFrames = npc_sprite.sprite_frames
	var cutscene : OverworldCutscene = _play("swap_actor", {
		"target": "TestNpc",
		"actor": "susie_dark",
	})
	_check(cutscene != null, "swap actor cutscene should start")
	_check(await _wait_cutscene_done(), "swap actor cutscene should finish")
	_check(CutsceneVerifyProbe.last_result is bool and CutsceneVerifyProbe.last_result == true,
		"set_actor_id should report success")
	_check(_npc.actor_id == "susie_dark"
		and _npc.get_actor_def() != null and _npc.get_actor_def().id == OverworldActors.SUSIE_DARK,
		"set_actor_id should swap the NPC actor definition (got %s)" % _npc.actor_id)
	_check(npc_sprite.sprite_frames == OverworldActors.get_def(OverworldActors.SUSIE_DARK).walk_frames,
		"set_actor_id should apply the new actor SpriteFrames")

	_probe_reset()
	cutscene = _play("swap_actor", {"target": "TestNpc", "actor": "ralsei_dark_ch1"})
	_check(cutscene != null, "swap-back cutscene should start")
	_check(await _wait_cutscene_done(), "swap-back cutscene should finish")
	_check(_npc.actor_id == "ralsei_dark_ch1" and npc_sprite.sprite_frames == original_frames,
		"set_actor_id should restore the original actor")

	_probe_reset()
	_npc.set_cutscene_facing(Dir.Down)
	await _ticks(1)
	cutscene = _play("animate_actor", {
		"target": "TestNpc",
		"animation": "walk_left",
		"options": {"loop": true, "duration": 0.15, "fps": 8.0},
	})
	_check(cutscene != null, "animate actor cutscene should start")
	var saw_custom_animation : bool = false
	var saw_frame_change : bool = false
	for _i : int in 240:
		if _npc.sprite() != null and _npc.sprite().animation == &"walk_left":
			saw_custom_animation = true
			if _npc.sprite().frame != 0:
				saw_frame_change = true
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(saw_custom_animation, "play_actor_animation should switch to the requested animation")
	_check(saw_frame_change, "play_actor_animation should advance animation frames")
	_check(_events().has("animated"), "play_actor_animation should resume after its duration")
	_check(_npc.sprite().animation == &"walk_down" and _npc.sprite().sprite_frames == original_frames,
		"play_actor_animation should restore the actor sprite state by default")


func _check_path_movement() -> void:
	_probe_reset()
	_player.global_position = Vector2(60.0, 60.0)
	_player.set_cutscene_facing(Dir.Down)
	_player.reset_movement_state()
	_npc.global_position = Vector2(120.0, 240.0)
	_npc.set_cutscene_facing(Dir.Right)
	await _ticks(2)
	var cutscene : OverworldCutscene = _play("walk_path", {
		"target": "TestNpc",
		"path_kind": "path2d",
		"path_offset": Vector2(120.0, 240.0),
		"path_points": [Vector2(0.0, 0.0), Vector2(80.0, 0.0), Vector2(80.0, -60.0)],
		"options": {"duration": 0.25, "face": Dir.Left},
	})
	_check(cutscene != null, "walk_path cutscene should start")
	_check(await _wait_cutscene_done(), "walk_path cutscene should finish")
	_check(CutsceneVerifyProbe.last_result is bool and CutsceneVerifyProbe.last_result == true,
		"walk_path should report reaching the end of the Path2D")
	_check(_npc.global_position.distance_to(Vector2(200.0, 180.0)) <= 1.0,
		"walk_path on Path2D should reach the final point (got %s)" % str(_npc.global_position))
	_check(_npc.get_facing() == Dir.Left, "walk_path face option should apply at the end")
	_check(_events().has("walk_path_done"), "walk_path should resume after reaching the path end")

	_probe_reset()
	_npc.global_position = Vector2(120.0, 240.0)
	await _ticks(1)
	cutscene = _play("slide_path", {
		"target": "TestNpc",
		"path_kind": "array",
		"path_points": [Vector2(120.0, 240.0), Vector2(260.0, 240.0), Vector2(260.0, 160.0)],
		"options": {"duration": 0.15, "face": Dir.Down},
	})
	_check(cutscene != null, "slide_path cutscene should start")
	_check(await _wait_cutscene_done(), "slide_path cutscene should finish")
	_check(CutsceneVerifyProbe.last_result is bool and CutsceneVerifyProbe.last_result == true,
		"slide_path should report success")
	_check(_npc.global_position.distance_to(Vector2(260.0, 160.0)) <= 1.0,
		"slide_path on point array should reach the final point (got %s)" % str(_npc.global_position))
	_check(_npc.get_facing() == Dir.Down, "slide_path face option should apply at the end")
	_check(_events().has("slide_path_done"), "slide_path should resume after the tween finishes")


func _check_camera_fx() -> void:
	_probe_reset()
	_player.global_position = Vector2(160.0, 180.0)
	_player.reset_movement_state()
	_camera.target = _player
	_camera.view_scale_x = 2.0
	_camera.view_scale_y = 2.0
	_camera.view_angle = 0.0
	_camera.snap_to_target()
	await _ticks(1)
	var cutscene : OverworldCutscene = _play("camera_zoom", {
		"scale_x": 1.5,
		"duration": 0.08,
		"angle": 12.0,
	})
	_check(cutscene != null, "camera zoom cutscene should start")
	var saw_zoom : bool = false
	var saw_rotation : bool = false
	for _i : int in 300:
		if _events().has("zoomed") and not _events().has("rotated"):
			if absf(_camera.view_scale_x - 1.5) <= 0.05 and absf(_camera.view_scale_y - 1.5) <= 0.05:
				saw_zoom = true
		if _events().has("rotated") and not _events().has("camera_reset"):
			if absf(_camera.view_angle - 12.0) <= 0.2:
				saw_rotation = true
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(saw_zoom, "set_camera_zoom should apply the requested zoom")
	_check(saw_rotation, "rotate_camera should apply the requested rotation angle")
	_check(absf(_camera.view_scale_x - 2.0) <= 0.05 and absf(_camera.view_angle) <= 0.05,
		"reset_camera_view should restore zoom 2x and angle 0 (got %.2f / %.2f)"
			% [_camera.view_scale_x, _camera.view_angle])

	_probe_reset()
	_npc.global_position = Vector2(420.0, 240.0)
	await _ticks(1)
	cutscene = _play("camera_follow", {"target": "TestNpc", "duration": 0.08})
	_check(cutscene != null, "camera follow cutscene should start")
	var saw_follow : bool = false
	for _i : int in 300:
		if _events().has("followed") and not _events().has("player_camera"):
			if _camera.target == _npc:
				saw_follow = true
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(saw_follow, "camera_follow should attach the camera to another actor")
	_check(_camera.target == _player, "attach_camera after camera_follow should return to the player")


func _check_debug_overlay() -> void:
	var overlay : CutsceneDebugOverlay = _boot.world.cutscene_debug
	_check(overlay != null, "World should own the persistent CutsceneDebugOverlay")
	if overlay == null:
		return
	var was_enabled : bool = overlay.enabled
	overlay.set_enabled(true)
	_check(overlay.enabled, "CutsceneDebugOverlay should enable when toggled")
	var screen_marker : Vector2 = overlay.world_to_screen(Vector2(420.0, 240.0))
	_check(screen_marker.x >= -1000.0 and screen_marker.y >= -1000.0,
		"CutsceneDebugOverlay.world_to_screen should produce a finite position")
	overlay.set_enabled(false)
	_check(not overlay.enabled, "CutsceneDebugOverlay should disable when toggled")
	_probe_reset()
	var cutscene : OverworldCutscene = _play("simple", {"seconds": 0.12})
	_check(cutscene != null, "overlay action tracking cutscene should start")
	await _ticks(2)
	_check(cutscene != null and cutscene.current_action.begins_with("wait"),
		"OverworldCutscene should expose the current action for the debug overlay (got '%s')"
			% (cutscene.current_action if cutscene != null else "null"))
	_check(await _wait_cutscene_done(), "overlay action tracking cutscene should finish")
	overlay.set_enabled(was_enabled)


func _check_change_room() -> void:
	_probe_reset()
	_boot.dialog.reset()
	var previous_room : Node = current_scene
	var cutscene : OverworldCutscene = _play("change_room", {
		"scene": "res://tools/fixtures/m2_room_b.tscn",
		"marker": "entry",
		"options": {"facing": Dir.Left, "fade_out_time": 0.05, "fade_in_time": 0.05},
	})
	_check(cutscene != null, "change_room cutscene should start")
	var observed_new_room : bool = false
	var observed_new_player_locked : bool = false
	for _i : int in 480:
		var active_scene : Node = current_scene
		if active_scene != null and active_scene != previous_room \
				and active_scene.scene_file_path.ends_with("m2_room_b.tscn"):
			observed_new_room = true
			if active_scene is OverworldRoom:
				var new_player : Node2D = (active_scene as OverworldRoom).find_follow_target()
				if new_player is CharPlayer and not (new_player as CharPlayer).moveable_cutscene:
					observed_new_player_locked = true
		if not _boot.world.cutscenes.is_playing():
			break
		await _ticks(1)
	_check(observed_new_room, "change_room should load the target scene through OverworldDirector")
	_check(observed_new_player_locked, "the new room's player should stay locked until the cutscene ends")
	_check(CutsceneVerifyProbe.last_result is bool and CutsceneVerifyProbe.last_result == true,
		"change_room should report success")
	_check(_events().has("change_done"), "change_room should resume after the transition fade-in")
	var new_scene : Node = current_scene
	if new_scene is OverworldRoom:
		var new_player2 : Node2D = (new_scene as OverworldRoom).find_follow_target()
		_check(new_player2 is CharPlayer and new_player2.global_position.distance_to(Vector2(400.0, 240.0)) <= 1.0,
			"change_room should place the player on the arrival marker (got %s)"
				% (str(new_player2.global_position) if new_player2 != null else "null"))
		_check(new_player2 is CharPlayer and (new_player2 as CharPlayer).moveable_cutscene
			and (new_player2 as CharPlayer).can_move(),
			"new room player should be unlocked after the cutscene ends")


func _free_map_rooms() -> void:
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom and is_instance_valid(child):
			child.queue_free()
	_room = null
	_player = null
	_npc = null
	_camera = null
	_block = null


func _check_room_enter_cutscene() -> void:
	_probe_reset()
	OverworldBridge.flag_erase(TEST_FLAG2)
	# Replace the current room with a fresh one that has an authored enter cutscene.
	_free_map_rooms()
	await _ticks(3)

	_boot.party.reset()
	_boot.dialog.reset()
	_room = OverworldRoom.new()
	_room.name = "CutsceneEnterRoom"
	_room.room_name = "cutscene_enter_room"
	_room.room_size = ROOM_SIZE
	_room.player_path = ^"char_player"
	_room.enter_cutscene_scene = _scene
	_room.enter_cutscene_flag = TEST_FLAG2

	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 180.0)
	_room.add_child(_player)

	root.add_child(_room)
	current_scene = _room
	for _i : int in 120:
		await _ticks(1)
		if _events().has("ran") and not _boot.world.cutscenes.is_playing():
			break
	_check(_events().has("ran"), "OverworldRoom.enter_cutscene_scene should start on room ready")
	_check(bool(OverworldBridge.flag_get(TEST_FLAG2, false)) == true,
		"OverworldRoom.enter_cutscene_flag should be written when the cutscene completes")
	_check(_player.moveable_cutscene and _player.can_move(),
		"player should be unlocked after the room-entry cutscene")
	OverworldBridge.flag_erase(TEST_FLAG2)


func _cleanup() -> void:
	if _boot != null:
		if _boot.world != null and _boot.world.cutscenes != null:
			_boot.world.cutscenes.reset()
		if _boot.world != null and _boot.world.overworld != null:
			_boot.world.overworld.reset()
		_boot.dialog.reset()
		if _boot.world != null and _boot.world.ui_layer != null:
			for child : Node in _boot.world.ui_layer.get_children():
				if child is UiDialog:
					child.queue_free()
		_boot.party.reset()
		_boot.save.save_root_path = _original_save_root
	OverworldBridge.flag_erase(TEST_FLAG)
	OverworldBridge.flag_erase(TEST_FLAG2)
	_free_map_rooms()
	await _ticks(2)
