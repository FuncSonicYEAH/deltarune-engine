extends SceneTree
## Acceptance checks for the DR original FileNamer name-entry screen and MainMenuRoom fades.
## Covers the GONER title, 3-row GonerKeyboard grid, name limit, BACK/END, confirm NO/YES,
## heart cursor easing, name preview zoom, cancellation, and fade-in/out transitions between
## file select, name entry, and the chapter-select room (room_logo has been removed).
##
## Run: godot --headless --path . --script res://tools/verify_name_entry.gd

const ROOM_MENU : String = "res://src/game/rooms/room_menu.tscn"
const ROOM_DARK_DEMO : String = "res://src/game/rooms/room_dark_demo.tscn"
const ROOM_CHAPTER_SELECT : String = "res://src/game/rooms/room_chapter_select.tscn"
const REMOVED_ROOM_LOGO : String = "res://src/game/rooms/room_logo.tscn"
const ROOM_FIXTURE : String = "res://tools/fixtures/m4_room_a.tscn"
const TEST_SAVE_DIR : String = "name_entry_verify_saves"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _confirmed : Array[String] = []
var _cancelled_count : int = 0
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.save == null:
		printerr("[verify_name_entry] GameBootstrap not initialised")
		quit(1)
		return
	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.save.clear_overworld_save_request()
	_boot.party.reset()
	_clear_inputs()

	await _check_direct_name_entry()
	await _check_limit_and_empty_cancel()
	await _check_initial_alpha_before_first_process()
	await _check_room_fades_and_name_flow()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_name_entry] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_name_entry] FAIL: " + failure)
	print("[verify_name_entry] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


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


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _on_confirmed(name_value : String) -> void:
	_confirmed.append(name_value)


func _on_cancelled() -> void:
	_cancelled_count += 1


func _wire_entry(entry : MainMenuNameEntry) -> void:
	if entry == null or not is_instance_valid(entry):
		return
	if not entry.name_confirmed.is_connected(_on_confirmed):
		entry.name_confirmed.connect(_on_confirmed)
	if not entry.cancelled.is_connected(_on_cancelled):
		entry.cancelled.connect(_on_cancelled)


func _wait_entry_ready(entry : MainMenuNameEntry) -> void:
	for _i : int in range(90):
		if entry == null or not is_instance_valid(entry) or not entry.is_open:
			return
		if entry.operator_alpha >= 1.0:
			return
		await _ticks(1)


func _check_direct_name_entry() -> void:
	_clear_inputs()
	_confirmed.clear()
	_cancelled_count = 0
	var entry : MainMenuNameEntry = MainMenuNameEntry.open(_boot, 12.0, 0.3)
	_check(entry != null, "MainMenuNameEntry.open should create the DR name screen")
	if entry == null:
		return
	_wire_entry(entry)
	await _ticks(1)
	_check(entry.is_open and entry.entry_state == MainMenuNameEntry.EntryState.KEYBOARD
		and entry.name_text.is_empty() and entry.input_enabled,
		"name screen should open in KEYBOARD with an empty name")
	_check(entry.get_parent() == _boot.world.ui_layer,
		"name screen should live on the persistent UI layer")
	_check(entry.background != null and entry.background._wave_texture != null
		and entry.background._shader != null and entry.background.size == Vector2(640.0, 480.0),
		"name screen should reuse the ported Kristal animated background")
	_check(entry.background != null and entry.background.background_alpha >= 0.3,
		"name screen background should accept the carried alpha state")
	_check(MainMenuNameEntry.TitleKeyboard == "ENTER YOUR OWN NAME."
		and MainMenuNameEntry.TitleConfirm == "THIS IS YOUR NAME."
		and _approx(MainMenuNameEntry.KeyOrigin.x, 136.0)
		and _approx(MainMenuNameEntry.KeyOrigin.y, 140.0)
		and _approx(MainMenuNameEntry.KeyStep, 40.0)
		and _approx(MainMenuNameEntry.NameCenterY, 80.0),
		"name screen should use Kristal FileNamer / GonerKeyboard constants")
	_check(entry._keyboard_cells.size() == 3
		and (entry._keyboard_cells[0] as Array).size() == 10
		and String(((entry._keyboard_cells[2] as Array)[6] as Dictionary).key) == "BACK"
		and bool(((entry._keyboard_cells[2] as Array)[7] as Dictionary).hidden)
		and String(((entry._keyboard_cells[2] as Array)[8] as Dictionary).key) == "END"
		and MainMenuNameEntry.Limit == 12,
		"keyboard should match DR's 3x10 A-Z / BACK / END layout and 12-char limit")
	_check(entry.heart_position.distance_to(entry.heart_target()) <= 0.01,
		"name-screen heart should start at its target")
	_check(_approx(entry.heart_target().y, 140.0 + entry._font_main.get_height(32) * 0.5, 0.01),
		"keyboard heart target should be vertically centered on the selected letter")
	await _wait_entry_ready(entry)
	await _ui_tap(UtInput.Confirm)
	_check(entry.name_text == "A", "Confirm on A should type A")
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Confirm)
	_check(entry.name_text == "AB" and entry.selected_x == 2 and entry.selected_y == 1,
		"Right + Confirm should type B")
	await _ui_tap(UtInput.Cancel)
	_check(entry.name_text == "A" and entry.is_open,
		"Cancel with text should erase one character instead of leaving")
	await _ui_tap(UtInput.Cancel)
	_check(entry.name_text.is_empty() and entry.is_open and _cancelled_count == 0,
		"Cancel with the last character should leave the name empty and screen open")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_gone(entry) and _cancelled_count == 1,
		"Cancel on an empty name should emit cancelled and close")

	# Confirm screen: start between NO/YES, Left -> NO returns to keyboard keeping the name,
	# Right -> YES emits the confirmed name.
	entry = MainMenuNameEntry.open(_boot, 0.0, 0.5)
	_wire_entry(entry)
	if entry == null:
		return
	await _ticks(1)
	await _wait_entry_ready(entry)
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Confirm)
	_check(entry.name_text == "AB", "setup: should type AB before confirming")
	entry.selected_x = 9
	entry.selected_y = 3
	await _ui_tap(UtInput.Confirm)
	_check(entry.entry_state == MainMenuNameEntry.EntryState.CONFIRM
		and entry.confirm_x == 2 and entry.name_zoom == 0.0,
		"END should open CONFIRM with the hidden middle heart position")
	await _wait_entry_ready(entry)
	var expected_confirm_y : float = 360.0 + entry._line_center_offset()
	_check(absf(entry.heart_position.x - 300.0) <= 3.0
		and absf(entry.heart_position.y - expected_confirm_y) <= 3.0,
		"confirm heart should start between NO and YES and align with the text middle")
	for _i : int in range(10):
		await _ticks(1)
	_check(entry.name_zoom > 0.0 and entry.name_zoom <= 100.0,
		"confirm name preview should zoom toward 2x over time")
	await _ui_tap(UtInput.Left)
	_check(entry.confirm_x == 1, "Left from the middle confirm cursor should select NO")
	await _ui_tap(UtInput.Confirm)
	_check(entry.entry_state == MainMenuNameEntry.EntryState.KEYBOARD
		and entry.name_text == "AB" and entry.selected_x == 1 and entry.selected_y == 1,
		"Confirm on NO should return to KEYBOARD and keep the typed name")
	await _wait_entry_ready(entry)
	entry.selected_x = 9
	entry.selected_y = 3
	await _ui_tap(UtInput.Confirm)
	await _wait_entry_ready(entry)
	await _ui_tap(UtInput.Right)
	_check(entry.confirm_x == 4, "Right from the middle confirm cursor should select YES")
	await _ui_tap(UtInput.Confirm)
	_check(await _wait_gone(entry) and _confirmed == ["AB"],
		"Confirm on YES should emit name_confirmed with the typed name and close")
	_check(_cancelled_count == 1, "confirm YES must not emit cancelled")


func _wait_gone(entry : Variant) -> bool:
	for _i : int in range(30):
		await _ticks(1)
		if entry == null or not is_instance_valid(entry):
			return true
		var node : MainMenuNameEntry = entry as MainMenuNameEntry
		if node == null or not node.is_open:
			return true
	return false


func _check_limit_and_empty_cancel() -> void:
	_clear_inputs()
	_confirmed.clear()
	_cancelled_count = 0
	var entry : MainMenuNameEntry = MainMenuNameEntry.open(_boot)
	_wire_entry(entry)
	if entry == null:
		return
	await _ticks(1)
	await _wait_entry_ready(entry)
	for _i : int in range(12):
		await _ui_tap(UtInput.Confirm)
	_check(entry.name_text.length() == 12,
		"typing 12 letters should fill the DR name limit")
	await _ui_tap(UtInput.Confirm)
	_check(entry.name_text.length() == 12,
		"typing beyond the 12-character limit should be ignored")
	# BACK key removes the last character.
	entry.selected_x = 7
	entry.selected_y = 3
	await _ui_tap(UtInput.Confirm)
	_check(entry.name_text.length() == 11, "BACK key should erase one character")
	entry.close()
	await _ticks(2)


func _check_initial_alpha_before_first_process() -> void:
	_clear_inputs()
	_boot.audio.stop_all_bgm()
	var panel : MainMenuFileSelect = MainMenuFileSelect.open(_boot, 2, 0.0, 12.0, 0.3)
	_check(panel != null and _approx(panel.content_alpha, 0.0)
		and panel._view != null and _approx(panel._view.self_modulate.a, 0.0),
		"file select should apply initial foreground alpha inside _on_init before any frame draws")
	_check(panel != null and panel.is_bgm_playing()
		and _boot.audio.get_bgm(0) == MainMenuFileSelect.BackgroundMusicPath
		and _boot.audio.is_bgm_playing(0),
		"file-select save screen should start its menu BGM")
	_check(panel != null and panel.background != null
		and panel.background.background_alpha >= 0.3
		and panel.background.animation_sine >= 12.0,
		"file select should restore the carried background state before the first draw")
	if panel != null:
		panel.close()
	await _ticks(2)
	_check(not _boot.audio.is_bgm_playing(0),
		"closing the file-select screen with no previous BGM should stop its BGM")
	var entry : MainMenuNameEntry = MainMenuNameEntry.open(_boot, 12.0, 0.3, 0.0)
	_check(entry != null and _approx(entry.content_alpha, 0.0)
		and entry._view != null and _approx(entry._view.self_modulate.a, 0.0),
		"name entry should apply initial foreground alpha inside _on_init before any frame draws")
	_check(entry != null and entry.background != null
		and entry.background.background_alpha >= 0.3
		and entry.background.animation_sine >= 12.0,
		"name entry should restore the carried background state before the first draw")
	if entry != null:
		entry.close()
	await _ticks(2)


func _check_room_fades_and_name_flow() -> void:
	_clear_inputs()
	_confirmed.clear()
	_cancelled_count = 0
	_boot.save.reset()
	await _change_room(ROOM_MENU)
	var room : MainMenuRoom = current_scene as MainMenuRoom
	_check(room != null, "room_menu should load MainMenuRoom")
	if room == null:
		return
	_check(room.is_fading() and room.fade_alpha > 0.0,
		"entering file select should begin with the black fade-in overlay")
	_check(room.file_select != null and not room.file_select.input_enabled,
		"file select input should be disabled during the fade-in")
	await _wait_room_fade(room)
	_check(not room.is_fading() and _approx(room.fade_alpha, 0.0)
		and room.file_select != null and room.file_select.input_enabled,
		"fade-in should finish at alpha 0 and enable file select input")
	_check(room.file_select != null and room.file_select.is_bgm_playing()
		and _boot.audio.get_bgm(0) == MainMenuFileSelect.BackgroundMusicPath,
		"room_menu file select should play its save-screen BGM after fade-in")
	_check(room.file_select.background != null
		and room.file_select.background.background_alpha > 0.0,
		"file select background should animate during the fade-in")

	# Empty file 1 -> Start -> fade out file select, fade in the DR name-entry screen.
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Confirm)
	_check(room.is_fading() and room.is_content_fading() and _approx(room.fade_alpha, 0.0)
		and room.file_select != null and not room.file_select.input_enabled,
		"Start should fade only the file-select foreground while the background overlay stays clear")
	for _i : int in range(3):
		await _ticks(1)
	_check(room.file_select != null and room.file_select.background != null
		and _approx(room.fade_alpha, 0.0) and room.file_select.content_alpha < 1.0,
		"during the file-select fade-out the Kristal background should remain visible")
	var first_name_alpha : float = -1.0
	for _i : int in range(120):
		await _ticks(1)
		if room.name_entry != null:
			if first_name_alpha < 0.0:
				first_name_alpha = room.name_entry.content_alpha
			if not room.is_fading():
				break
	_check(first_name_alpha >= 0.0 and first_name_alpha < 1.0,
		"name-entry foreground should enter faded before its first full-opacity frame")
	_check(room.file_select == null and room.name_entry != null and room.name_entry.is_open,
		"fading out the file-select foreground should replace it with the DR name-entry screen")
	_check(room.name_entry != null and room.name_entry.input_enabled
		and _approx(room.name_entry.content_alpha, 1.0)
		and room.name_entry.background != null
		and room.name_entry.background.background_alpha > 0.0,
		"name screen foreground should fade in over the carried background without blacking it out")
	# Cancel without a name -> fade out name screen, fade back in file select at the same file.
	await _wait_entry_ready(room.name_entry)
	await _ui_tap(UtInput.Cancel)
	_check(room.is_fading() and room.is_content_fading() and _approx(room.fade_alpha, 0.0),
		"cancelling the name screen should fade only its foreground while the background stays")
	for _i : int in range(3):
		await _ticks(1)
	_check(room.name_entry != null and room.name_entry.background != null
		and room.name_entry.content_alpha < 1.0 and _approx(room.fade_alpha, 0.0),
		"cancelling should leave the name-screen background visible while its UI fades out")
	var first_alpha : float = -1.0
	var first_bg_alpha : float = -1.0
	for _i : int in range(120):
		await _ticks(1)
		if room.file_select != null and room.name_entry == null:
			if first_alpha < 0.0:
				first_alpha = room.file_select.content_alpha
				if room.file_select.background != null:
					first_bg_alpha = room.file_select.background.background_alpha
			if not room.is_fading():
				break
	_check(first_alpha >= 0.0 and first_alpha < 1.0 and first_bg_alpha > 0.0,
		"returning file select should start faded with the carried background (no full-opacity flash)")
	_check(room.name_entry == null and room.file_select != null
		and room.file_select.is_open and room.file_select.selected_y == 1
		and room.file_select.input_enabled,
		"cancelling the name screen should fade back to file select on the chosen empty file")
	# Back text row on the root file select fades out and returns to the chapter-select room.
	_check(not ResourceLoader.exists(REMOVED_ROOM_LOGO),
		"room_logo scene should be deleted")
	_check(Boot.FirstRoom == ROOM_CHAPTER_SELECT
		and GameBootstrap.FirstScenePath == ROOM_CHAPTER_SELECT
		and MainMenuRoom.ChapterSelectScene == ROOM_CHAPTER_SELECT,
		"boot, F2 restart and file-select Back should target room_chapter_select")
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Right)
	_check(room.file_select != null and room.file_select.selected_y == 4
		and room.file_select.selected_x == 3,
		"Down x3 + Right x2 should select the Back text on the file-select bottom row")
	await _ui_tap(UtInput.Confirm)
	_check(room.is_fading() and room.fade_target == 1.0,
		"Confirm on Back should begin a fade-out")
	for _i : int in range(240):
		await _ticks(1)
		var scene : Node = current_scene
		if scene != null and scene.scene_file_path == ROOM_CHAPTER_SELECT:
			break
	_check(current_scene != null and current_scene.scene_file_path == ROOM_CHAPTER_SELECT,
		"faded-out file-select Back should enter the chapter-select room")
	_check(current_scene is ChapterSelectRoom and _boot.world.ui_layer.get_node_or_null("DrChapterSelect") != null,
		"chapter-select room should open DrChapterSelect after file-select Back")
	await _ticks(3)

	# Return to the menu, choose Start, finish naming: only brighten to white (no UI fade-out).
	await _change_room(ROOM_MENU)
	room = current_scene as MainMenuRoom
	_check(room != null, "setup: room_menu should reload for the name-confirm check")
	if room == null:
		return
	await _wait_room_fade(room)
	_check(MainMenuRoom.DefaultNewGameScene == Menu.FirstRoomScene
		and room.new_game_scene_path == ROOM_DARK_DEMO,
		"room_menu should configure room_dark_demo as the new-game destination with room_area_0 as fallback")
	room.set_new_game_scene_path("")
	_check(room.new_game_scene_path == Menu.FirstRoomScene,
		"an empty new-game scene path should fall back to room_area_0")
	room.set_new_game_scene_path(ROOM_FIXTURE)
	_check(room.new_game_scene_path == ROOM_FIXTURE,
		"set_new_game_scene_path should customize the room entered by a new save")
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Confirm)
	for _i : int in range(120):
		if room.name_entry != null and not room.is_fading():
			break
		await _ticks(1)
	var entry : MainMenuNameEntry = room.name_entry
	_check(entry != null, "setup: Start should reopen the name-entry screen")
	if entry == null:
		return
	await _wait_entry_ready(entry)
	await _ui_tap(UtInput.Confirm)
	entry.selected_x = 9
	entry.selected_y = 3
	await _ui_tap(UtInput.Confirm)
	await _wait_entry_ready(entry)
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Confirm)
	_check(room.is_fading() and not room.is_content_fading()
		and room.fade_target == 1.0 and room.fade_overlay_color().r > 0.99
		and room.fade_overlay_color().g > 0.99 and room.fade_overlay_color().b > 0.99,
		"confirming the name should start a white brighten overlay, not fade the UI out")
	_check(entry != null and is_instance_valid(entry) and entry.is_open
		and _approx(entry.content_alpha, 1.0),
		"the name screen should remain fully visible while the screen brightens to white")
	for _i : int in range(420):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE:
			break
	_check(current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE,
		"white name-confirm transition should enter the customized new-game room after full brighten")
	_check(_boot.player.player_name == "A" and _boot.save.get_save_slot() == "0",
		"name-confirm new game should carry the typed name into slot 0")


func _wait_room_fade(room : MainMenuRoom) -> void:
	for _i : int in range(180):
		if room == null or not is_instance_valid(room) or not room.is_fading():
			return
		await _ticks(1)


func _change_room(scene_path : String) -> void:
	_boot.world.change_room(scene_path)
	for _i : int in range(180):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == scene_path:
			await _ticks(1)
			return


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


func _cleanup() -> void:
	_clear_inputs()
	if _boot != null and _boot.world != null and _boot.world.ui_layer != null:
		for child : Node in _boot.world.ui_layer.get_children():
			if child is MainMenuFileSelect or child is MainMenuNameEntry or child is ColorRect:
				child.queue_free()
	await _ticks(4)
	if _boot != null and _boot.save != null:
		_boot.save.clear_overworld_save_request()
		_boot.save.save_root_path = _original_save_root
	_remove_dir_recursive(_test_save_root)
