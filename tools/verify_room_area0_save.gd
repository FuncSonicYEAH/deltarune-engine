extends SceneTree
## Headless check that saving in room_area_0 (legacy CharSave) records the party roster in
## static.json's "overworld" unit as a party-only snapshot, and that loading restores it.
##
## Run: godot --headless --path . --script res://tools/verify_room_area0_save.gd

const ROOM_AREA0 : String = "res://src/game/rooms/room_area_0.tscn"
const ROOM_B : String = "res://tools/fixtures/m2_room_b.tscn"
const TEST_SAVE_DIR : String = "room_area0_save_verify"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_room_area0_save] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	clear_inputs()

	_check_unit_party_snapshot()
	await _check_room_area0_save_and_load()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_room_area0_save] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_room_area0_save] FAIL: " + failure)
	print("[verify_room_area0_save] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _panel() -> UiSave:
	return _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave


func _wait_for_panel(state : int = -2) -> UiSave:
	for _i : int in 80:
		await _ticks(1)
		var panel : UiSave = _panel()
		if panel == null or not is_instance_valid(panel):
			continue
		if state == -2 or panel.state() == state:
			return panel
	return null


func _wait_for_panel_gone() -> bool:
	for _i : int in 80:
		await _ticks(1)
		if _panel() == null:
			return true
	return false


func _wait_for_dialog_typer() -> UiDialog:
	for _i : int in 30:
		var dialog : UiDialog = UiDialog.active
		if dialog != null and is_instance_valid(dialog) and dialog.is_open and dialog.has_typer():
			return dialog
		await _ticks(1)
	return null


func _close_active_dialog() -> void:
	var dialog : UiDialog = UiDialog.active
	if dialog == null or not is_instance_valid(dialog) or not dialog.is_open:
		return
	dialog = await _wait_for_dialog_typer()
	if dialog != null:
		var typer : TextTyper = dialog._typer
		if typer != null and is_instance_valid(typer):
			typer.queue_free()
	for _i : int in 60:
		await _ticks(1)
		var active : UiDialog = UiDialog.active
		if active == null or not is_instance_valid(active) or not active.is_open:
			break
	await _ticks(3)


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(4)
			return scene as MapRoom
	return null


func _remove_dir_recursive(path : String) -> void:
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry : String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child : String = path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


# ---------------------------------------------------------------------------------------

func _check_unit_party_snapshot() -> void:
	var unit : SaveOverworldUnit = SaveOverworldUnit.new()
	var roster : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.RALSEI_DARK]
	_check(unit.set_party_snapshot(OverworldRules.WorldMode.LIGHT, ROOM_AREA0, "room_area_0", Dir.Down, roster),
		"set_party_snapshot should accept a valid party")
	_check(unit.has_party() and not unit.has_state(),
		"party-only snapshot should report has_party without a DR marker arrival state")
	var serialized : Variant = unit.on_write()
	_check(serialized is Dictionary and (serialized as Dictionary).has(SaveOverworldUnit.KeyPartyIds),
		"party-only snapshot should serialize party_ids")
	var reader : SaveOverworldUnit = SaveOverworldUnit.new()
	reader.on_read(serialized)
	_check(reader.has_party() and not reader.has_state() and reader.party_ids == roster,
		"party-only snapshot should read back the roster")
	_check(reader.room_scene == ROOM_AREA0 and reader.room_name == "room_area_0"
		and reader.marker_id == "" and reader.facing == Dir.Down,
		"party-only snapshot should keep room/facing metadata and an empty marker")
	_check(not unit.set_party_snapshot(99, ROOM_AREA0, "room_area_0", Dir.Down, roster),
		"party snapshot should reject invalid world modes")
	_check(not unit.has_party(), "failed party snapshot should leave the unit empty")


func _check_room_area0_save_and_load() -> void:
	clear_inputs()
	_boot.party.reset()
	_boot.save.clear_overworld_save_request()
	_remove_dir_recursive(_test_save_root)

	# Choose a two-person party and LIGHT mode so the saved ids/mode are distinct from defaults.
	var saved_party : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.RALSEI_DARK]
	_check(_boot.party.set_party(saved_party), "setup: two-person party should be accepted")
	_check(_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT), "setup: LIGHT mode should be set")

	var scene : MapRoom = await _change_room(ROOM_AREA0)
	var room : OverworldRoom = scene as OverworldRoom
	_check(room != null and room.room_name == "room_area_0", "room_area_0 scene should load")
	if room == null:
		return
	var player : CharPlayer = room.find_follow_target() as CharPlayer
	var char_save : CharSave = room.get_node_or_null("char_save") as CharSave
	_check(player != null, "room_area_0 should have its CharPlayer")
	_check(char_save != null, "room_area_0 should instantiate legacy CharSave")
	if player == null or char_save == null:
		return
	_check(char_save is CharSave, "room_area_0 save point should use the legacy CharSave flow")
	_check(room.get_party_followers().size() == 1
		and room.get_party_followers()[0].actor_id == String(OverworldActors.RALSEI_DARK),
		"room_area_0 should spawn the selected follower roster")

	_boot.player.player_name = "ROOM0"
	_boot.player.lv = 4
	_boot.player.gold = 77
	_boot.player.hp = _boot.player.hp_max
	await _ticks(2)

	# Drive the real CharSave path: interact -> dialog -> UiSave MAIN -> SAVE list -> save slot 0.
	UiRuntime.ensure(_boot)
	await _ticks(2)
	char_save.interact()
	_check(UiDialog.active != null and is_instance_valid(UiDialog.active), "CharSave should open its dialog")
	_check(_panel() != null, "CharSave should request UiSave")
	_check(not _boot.save.has_overworld_save_request(),
		"legacy CharSave must not create a DR RoomMarker save request")
	await _close_active_dialog()
	var panel : UiSave = await _wait_for_panel(UiSave.StateMain)
	_check(panel != null, "UiSave should reach MAIN after the CharSave dialog closes")
	if panel == null:
		return
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1,
		"Confirm on MAIN Save should open the SAVE list on slot 0")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSaved,
		"Confirm on the empty slot 0 should write the room_area_0 save")
	_check(_boot.save.has_save("0"), "slot 0 should exist after saving room_area_0")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_panel_gone(), "UiSave should close after the saved state")

	# Inspect static.json: the legacy save still has the overworld party snapshot.
	var static_path : String = _test_save_root.path_join("file0").path_join("static.json")
	var info_path : String = _test_save_root.path_join("file0").path_join("info.json")
	_check(FileAccess.file_exists(static_path) and FileAccess.file_exists(info_path),
		"room_area_0 save should write static.json and info.json")
	var static_data : Variant = JSON.parse_string(FileAccess.get_file_as_string(static_path)) \
		if FileAccess.file_exists(static_path) else null
	_check(static_data is Dictionary, "room_area_0 static.json should parse")
	if static_data is Dictionary:
		var units : Dictionary = static_data
		var overworld_value : Variant = units.get("overworld")
		_check(overworld_value is Dictionary and not (overworld_value as Dictionary).is_empty(),
			"room_area_0 static.json should include a non-empty overworld unit")
		if overworld_value is Dictionary:
			var ow : Dictionary = overworld_value
			_check(ow.get(SaveOverworldUnit.KeyPartyIds) == ["kris_dark", "ralsei_dark"],
				"room_area_0 save should record the party ids in order (got %s)"
					% str(ow.get(SaveOverworldUnit.KeyPartyIds)))
			_check(int(ow.get(SaveOverworldUnit.KeyWorldMode, -1)) == OverworldRules.WorldMode.LIGHT,
				"room_area_0 save should record the world mode")
			_check(ow.get(SaveOverworldUnit.KeyRoomScene) == ROOM_AREA0,
				"room_area_0 save should record its room scene")
			_check(ow.get(SaveOverworldUnit.KeyRoomName) == "room_area_0",
				"room_area_0 save should record its room name")
			_check(ow.get(SaveOverworldUnit.KeyMarkerId, "missing") == "",
				"legacy room_area_0 save should keep marker_id empty (no DR marker arrival)")
		var general : Variant = units.get("general")
		_check(general is Dictionary and int((general as Dictionary).get("gold", 0)) == 77,
			"static.json general unit should keep the flushed player record")
	var info_data : Variant = JSON.parse_string(FileAccess.get_file_as_string(info_path)) \
		if FileAccess.file_exists(info_path) else null
	if info_data is Dictionary:
		var info : Variant = (info_data as Dictionary).get("general")
		_check(info is Dictionary and (info as Dictionary).get("room") == "room_area_0"
			and (info as Dictionary).get("name") == "ROOM0"
			and int((info as Dictionary).get("lv", 0)) == 4,
			"info.json should show ROOM0 / LV 4 / room_area_0")

	_check(_boot.save.overworld_save.has_party() and not _boot.save.overworld_save.has_state(),
		"loaded overworld unit should be a party-only snapshot")
	_check(_boot.save.get_saved_room_scene() == "",
		"legacy save should not claim a DR scene path via get_saved_room_scene")
	_check(UiPersistence.room_scene_path(_boot) == ROOM_AREA0,
		"room_scene_path should keep using the legacy room_name mapping for room_area_0")

	# Mutate party/mode/player and leave for another room; load should restore the roster and
	# the legacy Continue path should bring the party back into room_area_0.
	var mutated_party : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK,
		OverworldActors.RALSEI_DARK]
	_check(_boot.party.set_party(mutated_party), "setup: mutate party to three members")
	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	_boot.player.player_name = "MUTATED"
	_boot.player.lv = 1
	_boot.player.gold = 1
	_boot.player.hp = 1
	await _change_room(ROOM_B)

	_check(_boot.save.load_game("0"), "load_game should load the room_area_0 slot")
	_check(_boot.player.player_name == "ROOM0" and _boot.player.lv == 4 and _boot.player.gold == 77,
		"load_game should restore the player record")
	_check(_boot.party.get_party_ids() == saved_party,
		"load_game should restore the saved party ids for room_area_0")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"load_game should restore the saved world mode for room_area_0")
	_check(not _boot.party.has_pending_arrival(),
		"legacy room_area_0 load should not queue a DR RoomMarker arrival")
	_check(UiPersistence.room_scene_path(_boot) == ROOM_AREA0,
		"Continue after loading should resolve room_area_0 through the legacy room mapping")

	var reloaded : MapRoom = await _change_room(UiPersistence.room_scene_path(_boot))
	var reloaded_room : OverworldRoom = reloaded as OverworldRoom
	_check(reloaded_room != null and reloaded_room.room_name == "room_area_0",
		"Continue should reload room_area_0")
	if reloaded_room != null:
		var reloaded_player : CharPlayer = reloaded_room.find_follow_target() as CharPlayer
		_check(reloaded_player != null and reloaded_player.world_mode == OverworldRules.WorldMode.LIGHT,
			"reloaded room_area_0 player should use the restored LIGHT mode")
		var followers : Array[PartyFollower] = reloaded_room.get_party_followers()
		_check(followers.size() == 1 and followers[0].actor_id == String(OverworldActors.RALSEI_DARK),
			"reloaded room_area_0 should spawn the restored Ralsei-only follower roster")


func _cleanup() -> void:
	clear_inputs()
	if _boot != null:
		if _boot.save != null:
			_boot.save.clear_overworld_save_request()
			if _boot.save.overworld_save != null:
				_boot.save.overworld_save.on_clear()
			_boot.save.save_root_path = _original_save_root
		if _boot.world != null and _boot.world.overworld != null:
			_boot.world.overworld.reset()
		if _boot.world != null and _boot.world.ui_layer != null:
			for child : Node in _boot.world.ui_layer.get_children():
				if child is UiDialog or child is UiSave:
					child.queue_free()
		_boot.party.reset()
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(4)
	_remove_dir_recursive(_test_save_root)
