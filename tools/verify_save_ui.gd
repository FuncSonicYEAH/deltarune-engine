extends SceneTree
## Headless check for the multi-file save/load UI and pretty-printed save files.
##
## Run: godot --headless --path . --script res://tools/verify_save_ui.gd
##
## Uses a throwaway save root and drives the real UiSave file list from a save point, the main
## menu Continue option and direct load mode: three file slots, per-slot previews, saving to
## different files, overwrite confirmation, empty-slot handling, loading another file, Return /
## Cancel, pretty-printed static.json/info.json and slot helper functions.

const ROOM_A : String = "res://tools/fixtures/m4_room_a.tscn"
const ROOM_B : String = "res://tools/fixtures/m2_room_b.tscn"
const ROOM_MENU : String = "res://src/game/rooms/room_menu.tscn"
const TEST_SAVE_DIR : String = "save_ui_verify_saves"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""

var _saved_count : int = 0
var _loaded_slots : Array[String] = []
var _new_game_slots : Array[String] = []
var _settings_requests : int = 0

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null or _boot.save == null:
		printerr("[verify_save_ui] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	clear_inputs()

	_check_service_slots()
	await _check_empty_load_list()
	await _check_multi_save_flow()
	await _check_load_modes()
	await _check_file_select_copy_erase()
	await _check_main_menu_load_flow()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_save_ui] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_save_ui] FAIL: " + failure)
	print("[verify_save_ui] %d of %d checks failed" % [_failures.size(), _checks])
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


## One-shot press consumed by an idle `_process` reader (UiSave / Menu). Call at the start of an
## idle frame; holds the override for one idle frame and releases it before the next.
func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _on_saved() -> void:
	_saved_count += 1


func _on_loaded(slot : String) -> void:
	_loaded_slots.append(slot)


func _on_new_game_requested(slot : String) -> void:
	_new_game_slots.append(slot)


func _on_settings_requested() -> void:
	_settings_requests += 1


func _file_select() -> MainMenuFileSelect:
	var panel : MainMenuFileSelect = _boot.world.ui_layer.get_node_or_null(
		"MainMenuFileSelect") as MainMenuFileSelect
	_wire_file_select(panel)
	return panel


func _wire_file_select(panel : MainMenuFileSelect) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	if not panel.loaded.is_connected(_on_loaded):
		panel.loaded.connect(_on_loaded)
	if not panel.new_game_requested.is_connected(_on_new_game_requested):
		panel.new_game_requested.connect(_on_new_game_requested)
	if not panel.settings_requested.is_connected(_on_settings_requested):
		panel.settings_requested.connect(_on_settings_requested)


func _wait_for_file_select_gone() -> bool:
	for _i : int in range(80):
		await _ticks(1)
		if _file_select() == null:
			return true
	return false


func _panel() -> UiSave:
	var panel : UiSave = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
	_wire_panel(panel)
	return panel


func _wire_panel(panel : UiSave) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	if not panel.saved.is_connected(_on_saved):
		panel.saved.connect(_on_saved)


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


## Deterministically closes the active dialog by freeing its current typer; UiDialog then drains
## its queue and closes on the next idle frames.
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
			await _ticks(3)
			return scene as MapRoom
	return null


func _place_player(player : CharPlayer, room : OverworldRoom, position : Vector2, facing : int) -> void:
	player.global_position = position
	player.set_facing(facing)
	player.reset_movement_state()
	_boot.world.camera.snap_to_target()
	for follower : PartyFollower in room.get_party_followers():
		follower.following = true
		follower.returning = false
		follower.snap_to_trail_target()


func _move_selection(panel : UiSave, target_row : int) -> void:
	for _i : int in 6:
		if panel == null or not is_instance_valid(panel):
			return
		var current : int = panel.selected_row()
		if current == target_row:
			return
		await _ui_tap(UtInput.Down if current < target_row else UtInput.Up)


func _interact_save_point(room : OverworldRoom, player : CharPlayer, save_point : SavePointEvent) -> UiSave:
	_place_player(player, room, Vector2(390.0, 408.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(save_point.uses > 0, "save point should register the Confirm interaction")
	await _close_active_dialog()
	return await _wait_for_panel(0)


func _slot_dir(index : int) -> String:
	return _test_save_root.path_join("file%d" % index)


func _read_json(path : String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed : Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _slot_info(index : int) -> Dictionary:
	var data : Dictionary = _read_json(_slot_dir(index).path_join("info.json"))
	var info : Variant = data.get("general")
	return info if info is Dictionary else {}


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
# SaveService slot helpers
# ---------------------------------------------------------------------------------------

func _check_service_slots() -> void:
	_check(SaveService.SlotCount == 3, "there should be three player-visible save files")
	_check(SaveService.slot_key(0) == "0" and SaveService.slot_key(1) == "1" and SaveService.slot_key(2) == "2",
		"slot keys should be \"0\", \"1\", \"2\"")
	_check(SaveService.slot_index("0") == 0 and SaveService.slot_index("2") == 2,
		"slot_index should map canonical keys")
	_check(SaveService.slot_index("3") == -1 and SaveService.slot_index("-1") == -1
		and SaveService.slot_index("00") == -1 and SaveService.slot_index("x") == -1,
		"non-canonical or out-of-range slot keys should be rejected")
	_check(SaveService.is_valid_slot("1") and not SaveService.is_valid_slot("3"),
		"is_valid_slot should accept only the three canonical keys")
	_check(SaveService.get_slot_keys() == ["0", "1", "2"], "get_slot_keys should return the three keys in order")
	_check(not _boot.save.has_any_save(), "fresh save root should have no save")
	_check(_boot.save.first_empty_slot() == "0", "first empty slot should be \"0\" on a fresh root")
	_check(_boot.save.get_latest_save_slot() == "", "latest slot should be empty on a fresh root")
	_check(_boot.save.read_slot_info("0").data.is_empty(), "reading a missing slot should return an empty zone")


# ---------------------------------------------------------------------------------------
# Empty load list: rows and Return
# ---------------------------------------------------------------------------------------

func _check_empty_load_list() -> void:
	clear_inputs()
	_loaded_slots.clear()
	_new_game_slots.clear()
	_settings_requests = 0
	var panel : MainMenuFileSelect = MainMenuFileSelect.open(_boot)
	_check(panel != null, "MainMenuFileSelect.open should create the original DR file select")
	if panel == null:
		return
	_wire_file_select(panel)
	await _ticks(1)
	_check(panel.is_open and panel.screen_state == MainMenuFileSelect.ScreenState.SELECT,
		"file select should open in SELECT state")
	_check(panel.selected_x == 1 and panel.selected_y == 1 and panel.focused_file < 0,
		"file select should start on the first file with no inline confirmation")
	_check(panel.file_count() == 3 and not panel.file_has_save(0) and not panel.file_has_save(1)
		and not panel.file_has_save(2),
		"fresh file select should show three empty DR file cards")
	_check(panel.file_data(0).get("name") == "[EMPTY]"
		and panel.file_data(0).get("area") == "------------"
		and panel.file_data(0).get("time_text") == "--:--",
		"empty file card should use the original [EMPTY] / ------------ / --:-- placeholders")
	_check(panel._font != null and panel._heart != null,
		"file select should load the main font and heart cursor")
	_check(panel.get_parent() == _boot.world.ui_layer,
		"file select should live on the persistent UI layer")
	_check(MainMenuFileSelect.CardX == 110.0 and MainMenuFileSelect.CardY0 == 110.0
		and MainMenuFileSelect.CardStepY == 90.0 and MainMenuFileSelect.CardWidth == 422.0
		and MainMenuFileSelect.CardHeight == 78.0,
		"file cards should use Kristal's 110 / 110+90n / 422x78 layout")
	_check(MainMenuFileSelect.CopyPosition == Vector2(108.0, 380.0)
		and MainMenuFileSelect.ErasePosition == Vector2(280.0, 380.0)
		and MainMenuFileSelect.BackPosition == Vector2(468.0, 380.0)
		and MainMenuFileSelect.SettingsCenterX == 320.0
		and MainMenuFileSelect.SettingsRowY == 420.0,
		"Copy / Erase / Back should keep the original row and Settings should sit below it")
	_check(MainMenuFileSelect.FileMetaFontSize >= 32,
		"saved overworld/area name text should be at least the large 32 px file font")

	# Ported Kristal main-menu background (wave shader + 5 anim frames) sits behind the view.
	var bg : DrMainMenuBackground = panel.background
	_check(bg != null and bg.get_parent() == panel._view and bg.show_behind_parent
		and bg.size == Vector2(640.0, 480.0),
		"file select should create the ported Kristal background behind its view")
	if bg != null:
		_check(bg._wave_texture != null and bg._wave_texture.get_size() == Vector2(320.0, 190.0)
			and bg._anim_frames.size() == 5 and bg._material != null and bg._shader != null,
			"background should load title_bg_wave, five anim frames and the wave shader")
		var alpha_before : float = bg.background_alpha
		bg.step(0.2)
		_check(bg.background_alpha > alpha_before and bg.background_alpha <= 0.5
			and _approx(bg.background_offset, 10.0 - bg.background_alpha * 20.0, 0.001)
			and bg.animation_sine > 0.0,
			"background timer should advance alpha/sine/offset like Kristal MainMenu")
		var mat : ShaderMaterial = bg._material
		_check(mat != null and mat.get_shader_parameter("wave_texture") == bg._wave_texture
			and _approx(float(mat.get_shader_parameter("bg_alpha")), bg.background_alpha, 0.001)
			and _approx(float(mat.get_shader_parameter("bg_sine")), bg.animation_sine, 0.001),
			"background should feed the current texture/timer values into the shader")
		_check(ResourceLoader.exists("res://src/engine/ui/dr_main_menu_background.gdshader"),
			"ported main-menu background shader should exist")

	# Heart cursor eases toward the newly selected file instead of snapping.
	_check(panel.heart_position().distance_to(panel.heart_target()) < 0.01,
		"heart cursor should start exactly on the initial target")
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 2, "Down should target file 2 before cursor check")
	var target_after_down : Vector2 = panel.heart_target()
	_check(panel.heart_position().distance_to(target_after_down) > 1.0
		and panel.heart_position().y > 153.0,
		"heart cursor should start easing toward the new target instead of snapping")
	for _i : int in range(30):
		await _ticks(1)
	_check(panel.heart_position().distance_to(target_after_down) < 0.1,
		"heart cursor ease should settle on the new target")
	await _ui_tap(UtInput.Up)
	for _i : int in range(30):
		await _ticks(1)
	_check(panel.selected_y == 1
		and panel.heart_position().distance_to(panel.heart_target()) < 0.1,
		"moving back to file 1 should ease the heart back and settle")

	# Confirm on an empty file opens Start / Back; Cancel only closes that inline choice.
	await _ui_tap(UtInput.Confirm)
	_check(panel.focused_file == 0 and panel.selected_choice == 0
		and panel.focused_choices == ["Start", "Back"],
		"Confirm on an empty file should offer Start / Back")
	_check(not _boot.save.has_any_save() and _new_game_slots.is_empty(),
		"opening Start / Back must not create a save or start a game yet")
	await _ui_tap(UtInput.Cancel)
	_check(panel.is_open and panel.focused_file < 0,
		"Cancel from the inline choice should close it without closing the file select")
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Right)
	_check(panel.selected_choice == 1, "Right should select Back in the inline choice")
	await _ui_tap(UtInput.Confirm)
	_check(panel.is_open and panel.focused_file < 0 and _loaded_slots.is_empty(),
		"Confirm on Back should close the inline choice without loading")

	# Move to the bottom row: Copy / Erase / Settings / Back.
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 4 and panel.selected_x == 1,
		"Down three times should move from file 1 to the bottom row at Copy")
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 5 and panel.selected_x == 1,
		"Down from the action row should select the Settings row below it")
	await _ui_tap(UtInput.Confirm)
	_check(_settings_requests == 1 and panel.is_open and panel.selected_y == 5,
		"Confirm on Settings should emit settings_requested without closing file select")
	await _ui_tap(UtInput.Up)
	_check(panel.selected_y == 4 and panel.selected_x == 1,
		"Up from Settings should return to the Copy / Erase / Back row")
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x == 3, "Right twice should select Back")
	await _ui_tap(UtInput.Confirm)
	_check(await _wait_for_file_select_gone(), "Confirm on Back should close the file select")
	_check(_loaded_slots.is_empty() and _new_game_slots.is_empty() and not _boot.save.has_any_save(),
		"closing the empty file select must not load or start anything")

	# Start on an empty file emits new_game_requested with that slot.
	panel = MainMenuFileSelect.open(_boot)
	_wire_file_select(panel)
	if panel == null:
		return
	await _ticks(1)
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Confirm)
	_check(await _wait_for_file_select_gone(), "Confirm on Start should close the file select")
	_check(_new_game_slots == ["0"],
		"empty-file Start should request a new game on that exact slot")
	_check(not _boot.save.has_any_save(), "empty-file Start must not write a save before the new-game flow")


# ---------------------------------------------------------------------------------------
# Save point -> three files, overwrite confirmation, pretty JSON
# ---------------------------------------------------------------------------------------

func _check_multi_save_flow() -> void:
	clear_inputs()
	_boot.party.reset()
	_boot.save.clear_overworld_save_request()
	var scene : MapRoom = await _change_room(ROOM_A)
	var room : OverworldRoom = scene as OverworldRoom
	_check(room != null, "M4 fixture room should load for the save UI flow")
	if room == null:
		return
	var player : CharPlayer = room.find_follow_target() as CharPlayer
	var save_point : SavePointEvent = room.get_node_or_null("save_point") as SavePointEvent
	_check(player != null and save_point != null, "fixture room should have player and save point")
	if player == null or save_point == null:
		return

	# --- File 1 (slot "0"): New File saves directly with the default selected row ---------
	_boot.player.player_name = "FILE0"
	_boot.player.lv = 5
	_boot.player.gold = 100
	_boot.player.hp = _boot.player.hp_max
	var panel : UiSave = await _interact_save_point(room, player, save_point)
	_check(panel != null, "save point should open the multi-file save list")
	if panel == null:
		return
	_wire_panel(panel)
	_check(panel.state() == UiSave.StateMain,
		"save flow should start on Kristal's SAVE/MAIN screen after the dialog closes")
	_check(panel.selected_x() == 1 and panel.selected_y() == 1,
		"MAIN should start on Save (x=1,y=1)")
	_check(not _boot.save.has_any_save(), "opening the save menu must not write a file yet")

	# MAIN -> SAVE list: Confirm on Save, cursor on active save id (slot 0 -> file 1).
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1
		and panel.selected_slot_key() == "0",
		"Confirm on MAIN Save should enter the SAVE list with file 1 selected")
	_check(not panel.slot_has_save(0) and not _boot.save.has_save("0"),
		"the file list must not write before the file row is confirmed")

	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSaved and panel._saved_file == 1,
		"Confirm on New File should save and enter the File Saved state")
	_check(_boot.save.has_save("0") and not _boot.save.has_save("1") and not _boot.save.has_save("2"),
		"only slot 0 should exist after the first save")
	_check(_boot.save.get_save_slot() == "0", "saving should make slot 0 the active slot")
	_check(_saved_count == 1, "save should emit the saved signal once")
	_check(_slot_info(0).get("name") == "FILE0" and int(_slot_info(0).get("lv", 0)) == 5,
		"slot 0 info should show FILE0 / LV 5")
	_check(panel.slot_has_save(0) and panel.slot_info(0).get_string(Flags.InfoName, "") == "FILE0",
		"the saved panel should reload slot 0's preview")

	# Pretty-printed JSON: two-space indentation, one key per line, trailing newline.
	_check_pretty_json(0)
	_check(_boot.save.read_slot_info("0").get_string(Flags.InfoName, "") == "FILE0",
		"read_slot_info should parse the pretty info file")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_panel_gone(), "any input should close the File Saved state")

	# --- File 2 (slot "1"): move down to an empty slot and save ----------------------------
	_boot.player.player_name = "FILE1"
	_boot.player.lv = 9
	_boot.player.gold = 200
	player = room.find_follow_target() as CharPlayer
	save_point = room.get_node("save_point") as SavePointEvent
	panel = await _interact_save_point(room, player, save_point)
	_check(panel != null and panel.state() == UiSave.StateMain,
		"reopening the save point should show MAIN again")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1,
		"active slot 0 should still be selected when entering the save list")
	await _move_selection(panel, 1)
	panel = _panel()
	_check(panel.selected_row() == 1 and panel.selected_slot_key() == "1"
		and not panel.slot_has_save(1), "Down should select the empty second file")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSaved,
		"Confirm on the empty second file should save it directly")
	_check(_boot.save.has_save("1") and _boot.save.get_save_slot() == "1",
		"slot 1 should now exist and be active")
	_check(_slot_info(0).get("name") == "FILE0" and _slot_info(1).get("name") == "FILE1",
		"saving slot 1 should not change slot 0")
	_check(_boot.save.first_empty_slot() == "2", "first empty slot should now be \"2\"")
	_check(_saved_count == 2, "second save should emit saved again")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_panel_gone(), "File Saved state should close after the second save")

	# --- Overwriting a different occupied file requires confirmation ----------------------
	_boot.player.player_name = "FILE0B"
	_boot.player.lv = 6
	_boot.player.gold = 300
	player = room.find_follow_target() as CharPlayer
	save_point = room.get_node("save_point") as SavePointEvent
	panel = await _interact_save_point(room, player, save_point)
	_check(panel != null and panel.state() == UiSave.StateMain,
		"reopening the save point should show MAIN before the list")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 2,
		"active slot 1 should be selected when entering the save list")
	await _move_selection(panel, 0)
	panel = _panel()
	_check(panel.selected_y() == 1 and panel.selected_slot_key() == "0" and panel.slot_has_save(0),
		"the occupied first file should be selectable")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateOverwrite,
		"Confirm on a different occupied file should open Overwrite confirmation")
	_check(panel.confirm_slot_key() == "0" and panel.selected_x() == 1 and panel.choice() == 0,
		"overwrite confirmation should target slot 0 with Save selected")
	_check(_slot_info(0).get("name") == "FILE0", "entering overwrite confirmation must not write yet")

	# Return from overwrite -> back to SAVE list, no write.
	await _ui_tap(UtInput.Right)
	panel = _panel()
	_check(panel.selected_x() == 2 and panel.choice() == 1,
		"Right should select Return in overwrite confirmation")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1
		and panel.selected_x() == 1,
		"overwrite Return should go back to the SAVE list with slot 0 selected")
	_check(_slot_info(0).get("name") == "FILE0" and _saved_count == 2,
		"cancelling overwrite must not touch the file")

	# Confirm again, Save overwrites slot 0 only.
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel.state() == UiSave.StateOverwrite and panel.selected_x() == 1,
		"second overwrite attempt should start on Save")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSaved,
		"Confirm on Save in overwrite confirmation should write the file")
	_check(_slot_info(0).get("name") == "FILE0B" and int(_slot_info(0).get("lv", 0)) == 6,
		"slot 0 should be overwritten with FILE0B / LV 6")
	_check(_slot_info(1).get("name") == "FILE1", "overwriting slot 0 must leave slot 1 untouched")
	_check(_boot.save.get_save_slot() == "0", "overwriting slot 0 should make it active again")
	_check(_saved_count == 3, "overwriting should emit saved once")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_panel_gone(), "File Saved state should close after overwriting")

	# --- Third file fills the remaining slot ----------------------------------------------
	_boot.player.player_name = "FILE2"
	_boot.player.lv = 2
	_boot.player.gold = 50
	player = room.find_follow_target() as CharPlayer
	save_point = room.get_node("save_point") as SavePointEvent
	panel = await _interact_save_point(room, player, save_point)
	_check(panel != null and panel.state() == UiSave.StateMain, "third save should start on MAIN")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1,
		"third save list should start on active slot 0")
	await _move_selection(panel, 2)
	panel = _panel()
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSaved and panel.slot_has_save(2),
		"third file should save into slot 2")
	_check(_boot.save.has_save("0") and _boot.save.has_save("1") and _boot.save.has_save("2"),
		"all three save files should now exist")
	_check(_boot.save.first_empty_slot() == "0", "with all files full first_empty_slot should fall back to \"0\"")
	_check(_boot.save.get_save_slot() == "2", "third save should make slot 2 active")
	var latest : String = _boot.save.get_latest_save_slot()
	_check(SaveService.is_valid_slot(latest) and _boot.save.has_save(latest),
		"latest slot should be one of the existing save files (got \"%s\")" % latest)
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_panel_gone(), "third File Saved state should close")


func _check_pretty_json(index : int) -> void:
	var static_path : String = _slot_dir(index).path_join("static.json")
	var info_path : String = _slot_dir(index).path_join("info.json")
	_check(FileAccess.file_exists(static_path) and FileAccess.file_exists(info_path),
		"save slot %d should write static.json and info.json" % index)
	for path : String in [static_path, info_path]:
		if not FileAccess.file_exists(path):
			continue
		var text : String = FileAccess.get_file_as_string(path)
		var lines : PackedStringArray = text.split("\n")
		_check(text.begins_with("{\n  \""), "%s should start with an indented object line" % path.get_file())
		_check(text.contains("\n    \""), "%s should indent nested keys by four spaces" % path.get_file())
		_check(text.contains("\n  }\n") and text.ends_with("}\n"),
			"%s should close top-level and nested objects on their own lines" % path.get_file())
		_check(lines.size() > 8, "%s should be multi-line pretty JSON (got %d lines)" % [path.get_file(), lines.size()])
		var parsed : Variant = JSON.parse_string(text)
		_check(parsed is Dictionary, "%s should still parse as a JSON object" % path.get_file())
		# Compact JSON (no newlines) would fail the checks above; ensure it isn't accidentally huge whitespace.
		var non_empty_lines : int = 0
		for line : String in lines:
			if not line.strip_edges().is_empty():
				non_empty_lines += 1
		_check(non_empty_lines == lines.size() - 1,
			"%s should have no blank lines besides the trailing newline" % path.get_file())


# ---------------------------------------------------------------------------------------
# Load mode: empty file, load slot 1, cancel, slot 0 after overwrite
# ---------------------------------------------------------------------------------------

func _check_load_modes() -> void:
	clear_inputs()
	_loaded_slots.clear()
	_new_game_slots.clear()

	# Leave room A for room B so loading slot 1 must change scenes.
	var scene_b : MapRoom = await _change_room(ROOM_B)
	_check(scene_b is OverworldRoom and (scene_b as OverworldRoom).room_name == "m2_room_b",
		"setup: should be in room B before loading from the file select")

	var panel : MainMenuFileSelect = MainMenuFileSelect.open(_boot)
	_wire_file_select(panel)
	if panel == null:
		return
	await _ticks(1)
	_check(panel.selected_y == 1 and panel.file_has_save(0) and panel.file_has_save(1)
		and panel.file_has_save(2),
		"file select should show all three occupied DR files")
	_check(panel.file_data(0).get("name") == "FILE0B"
		and panel.file_data(1).get("name") == "FILE1"
		and panel.file_data(2).get("name") == "FILE2",
		"file cards should read each file's own info.json")
	# File 2 (slot "1") needs one Down; Confirm opens Continue / Back, Confirm loads.
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 2 and panel.selected_slot_key() == "1",
		"Down should select file 2 (slot 1)")
	await _ui_tap(UtInput.Confirm)
	_check(panel.focused_file == 1 and panel.focused_choices == ["Continue", "Back"],
		"Confirm on an occupied file should offer Continue / Back")
	await _ui_tap(UtInput.Confirm)
	_check(await _wait_for_scene(ROOM_A), "Continue on file 2 should load its saved room")
	_check(_loaded_slots == ["1"], "loading slot 1 should emit loaded(\"1\")")
	_check(_boot.player.player_name == "FILE1" and _boot.player.lv == 9 and _boot.player.gold == 200,
		"loading slot 1 should restore FILE1 / LV 9 / gold 200")
	_check(_boot.save.get_save_slot() == "1", "loading slot 1 should make it the active slot")
	_check(await _wait_for_file_select_gone(), "file select should close after choosing a file")

	# Open again, cancel with Cancel, then load the overwritten first file.
	scene_b = await _change_room(ROOM_B)
	panel = MainMenuFileSelect.open(_boot)
	_wire_file_select(panel)
	if panel == null:
		return
	await _ticks(1)
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_file_select_gone(), "Cancel should close the file select")
	_check(_loaded_slots.size() == 1, "Cancel in the file select must not load a file")
	_check(current_scene is MapRoom and (current_scene as MapRoom).room_name == "m2_room_b",
		"Cancel should keep the current room")

	panel = MainMenuFileSelect.open(_boot)
	_wire_file_select(panel)
	if panel == null:
		return
	await _ticks(1)
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Confirm)
	_check(await _wait_for_scene(ROOM_A), "Confirm on file 1 should load its saved room")
	_check(_loaded_slots == ["1", "0"], "loading slot 0 should emit loaded(\"0\")")
	_check(_boot.player.player_name == "FILE0B" and _boot.player.lv == 6 and _boot.player.gold == 300,
		"loading slot 0 should restore the overwritten FILE0B / LV 6 / gold 300")
	_check(_boot.save.get_save_slot() == "0", "loading slot 0 should make it active")
	_check(await _wait_for_file_select_gone(), "file select should close after loading slot 0")


func _check_file_select_copy_erase() -> void:
	clear_inputs()
	_loaded_slots.clear()

	# Erase file 3 (slot "2") through the DR file select confirmations. Make slot "2" the active
	# slot so the cached info_general clear path is exercised too.
	var previous_slot : String = _boot.save.save_slot
	_boot.save.set_save_slot("2")
	_boot.save.info_general.set_value(Flags.InfoName, "STALE")
	var panel : MainMenuFileSelect = MainMenuFileSelect.open(_boot)
	_wire_file_select(panel)
	if panel == null:
		return
	await _ticks(1)
	# SELECT file 1 -> move to bottom row (Copy), right to Erase, enter ERASE.
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Right)
	_check(panel.selected_y == 4 and panel.selected_x == 2,
		"bottom row Right should select Erase")
	await _ui_tap(UtInput.Confirm)
	_check(panel.screen_state == MainMenuFileSelect.ScreenState.ERASE and panel.selected_y == 1,
		"Confirm on Erase should enter ERASE file selection")
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 3 and panel.selected_slot_key() == "2",
		"ERASE navigation should reach file 3")
	await _ui_tap(UtInput.Confirm)
	_check(panel.focused_file == 2 and panel.erase_stage == 1
		and panel.focused_prompt == "Erase this file?"
		and panel.focused_choices == ["Yes", "No"],
		"Confirm on an occupied erase target should ask Erase this file?")
	await _ui_tap(UtInput.Confirm)
	_check(panel.erase_stage == 2 and panel.focused_prompt == "Really erase it?"
		and panel.focused_choices == ["Yes!", "No"],
		"first Yes should enter the Really erase it? second confirmation")
	_check(_boot.save.has_save("2"), "first erase confirmation must not delete the file yet")
	await _ui_tap(UtInput.Confirm)
	_check(not _boot.save.has_save("2"), "second Yes should erase slot 2")
	_check(_boot.save.info_general.count == 0
		and _boot.save.info_general.get_string(Flags.InfoName, "") == "",
		"erasing the active slot should clear the cached info_general zone without error")
	_boot.save.set_save_slot(previous_slot)
	_check(panel.screen_state == MainMenuFileSelect.ScreenState.SELECT
		and panel.selected_x == 2 and panel.selected_y == 4
		and panel.result_text == "Erase complete.",
		"erasing should return to SELECT on the Erase row with Erase complete.")
	_check(panel.file_data(2).get("name") == "[EMPTY]" and not panel.file_has_save(2),
		"erased file card should refresh to EMPTY")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_file_select_gone(), "Cancel should close after erasing")

	# Copy file 1 (slot 0) to the empty file 3 (slot 2), then overwrite it via confirmation.
	panel = MainMenuFileSelect.open(_boot)
	_wire_file_select(panel)
	if panel == null:
		return
	await _ticks(1)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(panel.screen_state == MainMenuFileSelect.ScreenState.COPY and panel.selected_y == 1,
		"Confirm on Copy should enter COPY file selection")
	await _ui_tap(UtInput.Confirm)
	_check(panel.copied_file == 0 and panel.selected_y == 1,
		"Confirm on file 1 should mark it as the copy source")
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 3, "COPY Down should reach file 3")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.save.has_save("2") and panel.result_text == "Copy complete."
		and panel.screen_state == MainMenuFileSelect.ScreenState.SELECT,
		"Confirm on an empty copy target should copy immediately and show Copy complete.")
	_check(_boot.save.read_slot_info("2").get_string(Flags.InfoName, "") == "FILE0B",
		"copied file 3 should contain the source file's data")
	_check(_boot.save.has_save("0") and _boot.save.read_slot_info("0").get_string(Flags.InfoName, "") == "FILE0B",
		"copying must leave the source file untouched")
	# Copy again onto occupied file 3: inline overwrite prompt, Yes completes copy.
	await _ui_tap(UtInput.Confirm)
	_check(panel.screen_state == MainMenuFileSelect.ScreenState.COPY,
		"Confirm on Copy after a copy should re-enter COPY")
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(panel.focused_file == 2 and panel.focused_prompt == "Copy over this file?"
		and panel.focused_choices == ["Yes", "No"],
		"copying onto an occupied file should ask Copy over this file?")
	await _ui_tap(UtInput.Confirm)
	_check(panel.result_text == "Copy complete." and panel.screen_state == MainMenuFileSelect.ScreenState.SELECT
		and _boot.save.has_save("2"),
		"Confirm on Yes should overwrite the target and show Copy complete.")
	_check(_boot.save.read_slot_info("2").get_string(Flags.InfoName, "") == "FILE0B",
		"overwritten target should contain the copied data")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_file_select_gone(), "Cancel should close after copy/erase flow")


func _wait_for_menu_fade(room : MainMenuRoom) -> bool:
	for _i : int in range(180):
		if room != null and is_instance_valid(room) and not room.is_fading():
			return true
		await _ticks(1)
	return false


func _wait_for_scene(scene_path : String) -> bool:
	for _i : int in range(180):
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(3)
			return true
	return false


# ---------------------------------------------------------------------------------------
# Main menu Continue -> load file list -> cancel / load
# ---------------------------------------------------------------------------------------

func _check_main_menu_load_flow() -> void:
	clear_inputs()
	_loaded_slots.clear()
	_new_game_slots.clear()
	var menu_scene : MapRoom = await _change_room(ROOM_MENU)
	_check(menu_scene != null, "room_menu should load for the standalone file-select flow")
	if menu_scene == null:
		return
	await _ticks(3)
	_check(menu_scene is MainMenuRoom, "room_menu should now be the standalone MainMenuRoom")
	if menu_scene is MainMenuRoom:
		await _wait_for_menu_fade(menu_scene as MainMenuRoom)
	var panel : MainMenuFileSelect = _file_select()
	_check(panel != null and panel.is_open,
		"room_menu should show the original DR file select immediately")
	_check(menu_scene.get_node_or_null("menu") == null,
		"the old UT-style Menu screen should no longer be instantiated")
	_check(_boot.world.ui_layer.get_node_or_null("UiSave") == null,
		"room_menu must not open the dark-world UiSave screen")
	if panel == null:
		return
	_check(panel.close_on_cancel == false,
		"standalone file select should route root Back through the room")
	_check(panel.screen_state == MainMenuFileSelect.ScreenState.SELECT and panel.selected_y == 1
		and panel.file_has_save(0),
		"standalone file select should start in SELECT on file 1")
	_check(panel.background != null and panel.background._wave_texture != null,
		"standalone file select should render inside the ported main-menu background")
	_check(panel.focused_file < 0 and panel.copied_file < 0,
		"standalone file select should start without an inline choice or copy source")

	# Select file 2 (slot 1), Continue, and load it into room A.
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(panel.focused_file == 1 and panel.focused_choices == ["Continue", "Back"],
		"occupied file 2 should offer Continue / Back in the standalone menu")
	await _ui_tap(UtInput.Confirm)
	var menu_room : MainMenuRoom = menu_scene as MainMenuRoom
	_check(menu_room != null and menu_room.is_fading() and menu_room.fade_target == 1.0,
		"leaving file select to load should fade out through MainMenuRoom first")
	_check(await _wait_for_scene(ROOM_A), "file 2 Continue should change to the saved room")
	_check(_loaded_slots == ["1"], "standalone load should emit loaded(\"1\")")
	_check(_boot.player.player_name == "FILE1" and _boot.player.lv == 9 and _boot.player.gold == 200,
		"standalone load should restore FILE1 / LV 9 / gold 200")
	_check(_boot.save.get_save_slot() == "1", "standalone load should make slot 1 active")
	_check(await _wait_for_file_select_gone(), "file select should be gone after loading a file")


# ---------------------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------------------

func _cleanup() -> void:
	clear_inputs()
	if _boot != null:
		if _boot.save != null:
			_boot.save.clear_overworld_save_request()
			if _boot.save.overworld_save != null:
				_boot.save.overworld_save.on_clear()
			_boot.save.save_slot = SaveService.DefaultSlot
		if _boot.world != null and _boot.world.overworld != null:
			_boot.world.overworld.reset()
		if _boot.world != null and _boot.world.ui_layer != null:
			for child : Node in _boot.world.ui_layer.get_children():
				if child is UiDialog or child is UiSave or child is MainMenuFileSelect:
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
