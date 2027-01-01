extends SceneTree
## Headless integration check for the Deltarune overworld M4: savepoint snapshot, save file
## contents, party/world-mode restore and marker-based reload.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_m4.gd
##
## Uses a throwaway save root under the user data directory. The flow is the real game flow:
## load tools/fixtures/m4_room_a.tscn, interact with its SavePointEvent, close the dialog, confirm
## Save in UiSave, leave the room, mutate party/world mode/player state, call load_game, follow
## UiPersistence.room_scene_path like the menu does, and verify the leader/followers respawn at
## the save point's RoomMarker (not saved player coordinates) with the saved world mode, party,
## facing and persistent flags.

const ROOM_A : String = "res://tools/fixtures/m4_room_a.tscn"
const ROOM_B : String = "res://tools/fixtures/m2_room_b.tscn"
const SAVED_FLAG : String = "m4_saved_flag"
const TEST_SAVE_DIR : String = "m4_verify_saves"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _room_a : OverworldRoom = null
var _room_b : OverworldRoom = null
var _player : CharPlayer = null

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null or _boot.save == null:
		printerr("[verify_overworld_m4] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	OverworldBridge.flag_erase(SAVED_FLAG)
	clear_inputs()

	_check_unit_serialization()
	await _check_save_and_load()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_overworld_m4] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_m4] FAIL: " + failure)
	print("[verify_overworld_m4] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _press_confirm() -> void:
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.remove_state_override(UtInput.Confirm)


## One-shot press consumed by an idle `_process` reader (UiSave panel). Call at the start of an
## idle frame; waits one idle frame with the override held and releases it before the next.
func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _place_player(player : CharPlayer, room : OverworldRoom, position : Vector2, facing : int) -> void:
	player.global_position = position
	player.set_facing(facing)
	player.reset_movement_state()
	_boot.world.camera.snap_to_target()
	if room != null and is_instance_valid(room):
		for follower : PartyFollower in room.get_party_followers():
			follower.following = true
			follower.returning = false
			follower.snap_to_trail_target()


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	return await _wait_for_scene(scene_path)


func _wait_for_scene(scene_path : String) -> MapRoom:
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(3)
			return scene as MapRoom
	return null


func _wait_for_room_name(room_name : String) -> OverworldRoom:
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is OverworldRoom and (scene as OverworldRoom).room_name == room_name:
			await _ticks(3)
			return scene as OverworldRoom
	return null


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

	# The dialog is only a prerequisite here; free its current typer directly (no input-edge
	# timing race) so UiDialog drains the queue and closes on the next idle frames. UiSave,
	# which was waiting on the dialog state, can then build its slot panel.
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


func _wait_for_save_panel_state(target_state : int) -> UiSave:
	for _i : int in 80:
		await _ticks(1)
		var panel : UiSave = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
		if panel == null or not is_instance_valid(panel):
			continue
		if panel.state() == target_state:
			return panel
	return null


func _wait_for_save_panel_gone() -> bool:
	for _i : int in 80:
		await _ticks(1)
		if _boot.world.ui_layer.get_node_or_null("UiSave") == null:
			return true
	return false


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
# SaveOverworldUnit parsing/serialization
# ---------------------------------------------------------------------------------------

func _check_unit_serialization() -> void:
	var unit : SaveOverworldUnit = SaveOverworldUnit.new()
	_check(not unit.has_state(), "new overworld save unit should be empty")
	var empty_write : Variant = unit.on_write()
	_check(empty_write is Dictionary and (empty_write as Dictionary).is_empty(),
		"empty overworld save unit should serialize as {}")
	_check(not unit.set_state(OverworldRules.WorldMode.DARK, "", "room", "marker", Dir.Right, [OverworldActors.KRIS_DARK]),
		"set_state should reject an empty room scene")
	_check(not unit.set_state(OverworldRules.WorldMode.DARK, ROOM_A, "room", "", Dir.Right, [OverworldActors.KRIS_DARK]),
		"set_state should reject an empty marker")
	_check(not unit.set_state(OverworldRules.WorldMode.DARK, ROOM_A, "room", "marker", Dir.Right, []),
		"set_state should reject an empty party")
	_check(not unit.set_state(99, ROOM_A, "room", "marker", Dir.Right, [OverworldActors.KRIS_DARK]),
		"set_state should reject an invalid world mode")
	_check(not unit.has_state(), "failed set_state calls should leave the unit empty")

	var roster : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK, OverworldActors.RALSEI_DARK]
	_check(unit.set_state(OverworldRules.WorldMode.LIGHT, ROOM_A, "m4_room_a", "save_point", Dir.Left, roster),
		"set_state should accept a complete snapshot")
	_check(unit.has_state(), "complete snapshot should report has_state")
	var serialized : Variant = unit.on_write()
	_check(serialized is Dictionary, "snapshot should serialize to a dictionary")
	var reader : SaveOverworldUnit = SaveOverworldUnit.new()
	if serialized is Dictionary:
		var data : Dictionary = serialized
		_check(data.get(SaveOverworldUnit.KeyWorldMode) == OverworldRules.WorldMode.LIGHT, "world mode should serialize")
		_check(data.get(SaveOverworldUnit.KeyRoomScene) == ROOM_A, "room scene should serialize")
		_check(data.get(SaveOverworldUnit.KeyRoomName) == "m4_room_a", "room name should serialize")
		_check(data.get(SaveOverworldUnit.KeyMarkerId) == "save_point", "marker id should serialize")
		_check(data.get(SaveOverworldUnit.KeyFacing) == Dir.Left, "facing should serialize")
		_check(data.get(SaveOverworldUnit.KeyPartyIds) == ["kris_dark", "susie_dark", "ralsei_dark"],
			"party ids should serialize as strings")

		reader.on_read(data)
		_check(reader.has_state(), "reading a complete snapshot should restore state")
		_check(reader.world_mode == OverworldRules.WorldMode.LIGHT, "read world mode mismatch")
		_check(reader.room_scene == ROOM_A and reader.room_name == "m4_room_a", "read room fields mismatch")
		_check(reader.marker_id == "save_point" and reader.facing == Dir.Left, "read marker/facing mismatch")
		_check(reader.party_ids == roster, "read party ids mismatch")

		# JSON round-trip: numbers come back as floats and the list as an untyped array.
		var json : String = JSON.stringify(data)
		var parsed : Variant = JSON.parse_string(json)
		var json_reader : SaveOverworldUnit = SaveOverworldUnit.new()
		json_reader.on_read(parsed)
		_check(json_reader.has_state() and json_reader.world_mode == OverworldRules.WorldMode.LIGHT
			and json_reader.facing == Dir.Left and json_reader.party_ids == roster,
			"JSON-round-tripped snapshot should restore identically")

		# Invalid facing/mode normalize, incomplete party rejects the snapshot.
		var odd : Dictionary = data.duplicate(true)
		odd[SaveOverworldUnit.KeyWorldMode] = 42
		odd[SaveOverworldUnit.KeyFacing] = 123
		var odd_reader : SaveOverworldUnit = SaveOverworldUnit.new()
		odd_reader.on_read(odd)
		_check(odd_reader.has_state(), "snapshot with invalid mode/facing should still load")
		_check(odd_reader.world_mode == OverworldRules.DefaultWorldMode, "invalid saved world mode should fall back to default")
		_check(odd_reader.facing == -1, "invalid saved facing should fall back to -1 (marker facing)")

		var no_party : Dictionary = data.duplicate(true)
		no_party[SaveOverworldUnit.KeyPartyIds] = []
		var no_party_reader : SaveOverworldUnit = SaveOverworldUnit.new()
		no_party_reader.on_read(no_party)
		_check(not no_party_reader.has_state(), "snapshot without a party should be ignored")

	reader.on_clear()
	_check(not reader.has_state() and reader.room_scene.is_empty() and reader.marker_id.is_empty()
		and reader.facing == -1 and reader.party_ids.is_empty(), "on_clear should reset every field")


# ---------------------------------------------------------------------------------------
# Save point -> file -> room change -> load -> marker respawn
# ---------------------------------------------------------------------------------------

func _check_save_and_load() -> void:
	clear_inputs()
	_boot.party.reset()
	_boot.party.clear_pending_arrival()
	_boot.save.clear_overworld_save_request()

	# Make sure no stale files exist under the test root.
	_remove_dir_recursive(_test_save_root)
	_check(not _boot.save.has_save("0"), "fresh test save root should have no slot 0")

	var scene_a : MapRoom = await _change_room(ROOM_A)
	_room_a = scene_a as OverworldRoom
	_check(_room_a != null, "fixture M4 room A should load as OverworldRoom")
	if _room_a == null:
		return
	_player = _room_a.find_follow_target() as CharPlayer
	var save_point : SavePointEvent = _room_a.get_node_or_null("save_point") as SavePointEvent
	_check(_player != null, "M4 room A should have its player")
	_check(save_point != null, "M4 room A should have its SavePointEvent")
	if _player == null or save_point == null:
		return
	_check(save_point.marker_id == "save_point", "save point should use the 'save_point' RoomMarker")
	_check(RoomMarker.find_in_room(_room_a, "save_point") != null, "M4 room A should contain the save_point marker")
	_check(_room_a.get_party_followers().size() == 2, "M4 room A should spawn both followers in DARK mode")

	# State that must be in the save file (player record + a persistent overworld flag).
	_boot.player.player_name = "M4HERO"
	_boot.player.lv = 7
	_boot.player.gold = 4321
	_boot.player.hp = 1
	OverworldBridge.flag_set(SAVED_FLAG, true)
	var max_hp : int = _boot.player.hp_max

	# Interact with the save point at (390,408) facing Right; the respawn marker is (430,450).
	_place_player(_player, _room_a, Vector2(390.0, 408.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(save_point.uses == 1, "Confirm on the M4 save point should use it once")
	_check(_boot.player.hp == max_hp, "DARK save point should heal before saving")
	_check(_boot.save.has_overworld_save_request(), "save point should prepare a DARK overworld save request")
	var request : Dictionary = _boot.save.get_overworld_save_request()
	_check(request.get("room_scene", "") == ROOM_A, "save request should carry the room scene path")
	_check(request.get("room_name", "") == "m4_room_a", "save request should carry the room name")
	_check(request.get("marker_id", "") == "save_point", "save request should carry the save point marker")
	_check(int(request.get("facing", -999)) == Dir.Right, "save request should carry the player's facing at save time")

	# Dialog text -> close -> SaveMenu MAIN (state 0) -> Confirm Save -> file list
	# (state 1) -> Confirm on empty slot 0 -> SAVED (state 2).
	await _close_active_dialog()
	var panel : UiSave = await _wait_for_save_panel_state(UiSave.StateMain)
	_check(panel != null, "UiSave should reach its Kristal MAIN panel after the save point dialog")
	if panel == null:
		return
	_check(not _boot.save.has_save("0"), "opening the save panel must not write the slot yet")
	await _ui_tap(UtInput.Confirm)
	panel = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1,
		"Confirm on MAIN Save should open the file list on the active slot 0")
	await _ui_tap(UtInput.Confirm)
	panel = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
	_check(panel != null and panel.state() == UiSave.StateSaved,
		"Confirm on the empty slot 0 should write the file and show the SAVED state")
	_check(_boot.save.has_save("0"), "slot 0 should exist after saving")
	_check(not _boot.save.has_overworld_save_request(), "saving should consume the save point request")

	# Inspect the actual JSON files on disk.
	var slot_dir : String = _test_save_root.path_join("file0")
	var static_path : String = slot_dir.path_join("static.json")
	var info_path : String = slot_dir.path_join("info.json")
	_check(FileAccess.file_exists(static_path), "saving should write static.json")
	_check(FileAccess.file_exists(info_path), "saving should write info.json")
	if FileAccess.file_exists(static_path):
		var static_data : Variant = JSON.parse_string(FileAccess.get_file_as_string(static_path))
		_check(static_data is Dictionary, "static.json should parse as an object")
		if static_data is Dictionary:
			var units : Dictionary = static_data
			_check(units.has("overworld"), "static.json should contain the overworld unit")
			var overworld_data : Variant = units.get("overworld")
			_check(overworld_data is Dictionary, "overworld unit should serialize as an object")
			if overworld_data is Dictionary:
				var ow : Dictionary = overworld_data
				_check(int(ow.get(SaveOverworldUnit.KeyWorldMode, -1)) == OverworldRules.WorldMode.DARK,
					"save unit should store DARK world mode")
				_check(ow.get(SaveOverworldUnit.KeyRoomScene) == ROOM_A, "save unit should store the exact room scene")
				_check(ow.get(SaveOverworldUnit.KeyRoomName) == "m4_room_a", "save unit should store the room name")
				_check(ow.get(SaveOverworldUnit.KeyMarkerId) == "save_point", "save unit should store the save point marker")
				_check(int(ow.get(SaveOverworldUnit.KeyFacing, -999)) == Dir.Right, "save unit should store the facing")
				_check(ow.get(SaveOverworldUnit.KeyPartyIds) == ["kris_dark", "susie_dark", "ralsei_dark"],
					"save unit should store the full party roster")
				# Respawn is marker-based: no player x/y/position coordinates in the overworld unit.
				for forbidden : String in ["x", "y", "position", "player_x", "player_y", "player_position"]:
					_check(not ow.has(forbidden), "overworld save unit must not store player coordinate '%s'" % forbidden)
			var general : Variant = units.get("general")
			_check(general is Dictionary and int((general as Dictionary).get("gold", 0)) == 4321,
				"static.json general unit should contain the flushed player record (gold 4321)")
	if FileAccess.file_exists(info_path):
		var info_data : Variant = JSON.parse_string(FileAccess.get_file_as_string(info_path))
		if info_data is Dictionary:
			var info : Dictionary = (info_data as Dictionary).get("general", {})
			_check(info is Dictionary and info.get("room", "") == "m4_room_a",
				"info.json should display the room name")
			_check(int(info.get("lv", 0)) == 7, "info.json should show LV 7")

	_check(UiPersistence.room_scene_path(_boot) == ROOM_A,
		"UiPersistence.room_scene_path should return the saved DR room scene")

	# Close the state-1 panel.
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_save_panel_gone(), "UiSave should close after the saved state is acknowledged")

	# Mutate everything the save should restore, and leave room A for room B.
	_boot.player.player_name = "MUTATED"
	_boot.player.lv = 2
	_boot.player.gold = 1
	_boot.player.hp = 3
	_player.set_facing(Dir.Left)
	var reduced_party : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK]
	_check(_boot.party.set_party(reduced_party), "setup: shrinking the live party to two should succeed")
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	OverworldBridge.flag_set(SAVED_FLAG, false)
	await _ticks(1)

	_boot.party.clear_pending_arrival()
	var scene_b : MapRoom = await _change_room(ROOM_B)
	_room_b = scene_b as OverworldRoom
	_check(_room_b != null and _room_b.room_name == "m2_room_b", "setup: should be in fixture room B before loading")
	_check(_boot.save.current_room_name == "m2_room_b", "current room name should be room B before loading")

	# Load slot 0: player record, flag, world mode and party restore; an arrival is queued.
	_check(_boot.save.load_game("0"), "load_game should load the saved slot")
	_check(_boot.player.player_name == "M4HERO" and _boot.player.lv == 7,
		"load_game should restore the player record (name/LV)")
	_check(_boot.player.gold == 4321 and _boot.player.hp == max_hp,
		"load_game should restore player gold and saved HP (got gold=%d hp=%d)" % [_boot.player.gold, _boot.player.hp])
	_check(bool(OverworldBridge.flag_get(SAVED_FLAG, false)),
		"load_game should restore persistent overworld flags from flag_compat")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK,
		"load_game should restore the saved DARK world mode")
	_check(_boot.party.get_party_ids() == [
		OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK, OverworldActors.RALSEI_DARK],
		"load_game should restore the full saved party roster")
	_check(_boot.party.has_pending_arrival(), "load_game should queue a RoomArrival for the next room")
	var arrival : RoomArrival = _boot.party.peek_pending_arrival()
	_check(arrival != null, "queued load arrival should exist")
	if arrival != null:
		_check(arrival.target_scene == ROOM_A, "load arrival should target the saved room scene")
		_check(arrival.marker_id == "save_point", "load arrival should target the saved marker")
		_check(arrival.facing == Dir.Right, "load arrival should use the saved facing")
		_check(not arrival.has_position, "load arrival should be marker-based, not a stored position")
	_check(UiPersistence.room_scene_path(_boot) == ROOM_A,
		"room_scene_path after load_game should point at the saved DR scene")

	# Menu-style scene switch: destination OverworldRoom consumes the arrival and rebuilds party.
	var loaded_scene : MapRoom = await _change_room(UiPersistence.room_scene_path(_boot))
	var loaded_room : OverworldRoom = loaded_scene as OverworldRoom
	_check(loaded_room != null and loaded_room.room_name == "m4_room_a",
		"loading should enter the saved room scene")
	if loaded_room == null:
		return
	var loaded_player : CharPlayer = loaded_room.find_follow_target() as CharPlayer
	_check(loaded_player != null, "loaded room should have its player")
	if loaded_player == null:
		return
	_check(not _boot.party.has_pending_arrival(), "destination room should consume the load arrival")
	_check(loaded_player.global_position.is_equal_approx(Vector2(430.0, 450.0)),
		"leader should respawn on the save_point RoomMarker at (430,450), got %s" % str(loaded_player.global_position))
	_check(not loaded_player.global_position.is_equal_approx(Vector2(390.0, 408.0)),
		"leader must not respawn at the player's save-time coordinates (390,408)")
	_check(loaded_player.dir == Dir.Right, "leader should face the saved facing (Right), got %d" % loaded_player.dir)
	_check(loaded_player.world_mode == OverworldRules.WorldMode.DARK, "respawned player should use the saved DARK mode")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK, "PartyService should stay DARK after respawn")
	var loaded_followers : Array[PartyFollower] = loaded_room.get_party_followers()
	_check(loaded_followers.size() == 2, "loaded room should recreate Susie and Ralsei from the saved roster")
	if loaded_followers.size() == 2:
		var spacing : float = OverworldRules.FollowerSpacing
		_check(loaded_followers[0].actor_id == String(OverworldActors.SUSIE_DARK)
			and loaded_followers[0].global_position.is_equal_approx(Vector2(430.0 - spacing, 450.0)),
			"Susie should respawn one spacing behind the leader on the marker, got %s" % str(loaded_followers[0].global_position))
		_check(loaded_followers[1].actor_id == String(OverworldActors.RALSEI_DARK)
			and loaded_followers[1].global_position.is_equal_approx(Vector2(430.0 - spacing * 2.0, 450.0)),
			"Ralsei should respawn two spacings behind the leader on the marker, got %s" % str(loaded_followers[1].global_position))
	_check(_boot.world.camera.target == loaded_player, "camera should follow the respawned leader")
	_check(_boot.save.current_room_name == "m4_room_a", "save service should record the respawned room name")
	_check(loaded_room.get_node_or_null("save_point") is SavePointEvent, "loaded room should keep its save point")

	# Cancelling a save panel must drop its pending save point context.
	var loaded_save_point : SavePointEvent = loaded_room.get_node("save_point") as SavePointEvent
	_place_player(loaded_player, loaded_room, Vector2(390.0, 408.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(loaded_save_point.uses == 1, "loaded room save point should be usable again")
	_check(_boot.save.has_overworld_save_request(), "interacting with the save point should queue a fresh request")
	await _close_active_dialog()
	panel = await _wait_for_save_panel_state(0)
	_check(panel != null, "second save panel should reach state 0")
	if panel != null:
		await _ui_tap(UtInput.Cancel)
		_check(await _wait_for_save_panel_gone(), "Cancel should close the state-0 save panel")
	_check(not _boot.save.has_overworld_save_request(), "closing the save panel without saving should clear the request")
	_check(_boot.save.has_save("0") and _boot.save.get_saved_room_scene() == ROOM_A,
		"cancelled save panel should leave the saved slot intact")

	# Legacy fallback: without an overworld snapshot, the old room-name mapping still applies.
	_boot.save.overworld_save.on_clear()
	_boot.save.static_general.set_value(Flags.StaticRoom, "room_area_0")
	_check(UiPersistence.room_scene_path(_boot) == "res://src/game/rooms/room_area_0.tscn",
		"legacy saves without an overworld unit should keep the old room_name -> scene mapping")


# ---------------------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------------------

func _cleanup() -> void:
	clear_inputs()
	if _boot != null:
		OverworldBridge.flag_erase(SAVED_FLAG)
		if _boot.save != null:
			_boot.save.clear_overworld_save_request()
			if _boot.save.overworld_save != null:
				_boot.save.overworld_save.on_clear()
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

	if _boot != null and _boot.save != null:
		_boot.save.save_root_path = _original_save_root
	_remove_dir_recursive(_test_save_root)
