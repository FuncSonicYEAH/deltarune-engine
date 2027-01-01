extends SceneTree
## Headless acceptance checks for the dark-world save Storage menu and light-world save UI.
##
## Run: godot --headless --path . --script res://tools/verify_dark_storage.gd
##
## Covers:
## - DesktopStorageMenu layout/state accessors, page navigation, description and soul cursor;
## - UiSave dark MAIN (Save/Return/Storage/Recruits) opening DarkStorageMenu and swapping items
##   between POCKET and the 24-slot STORAGE, with cancellation closing back to the game;
## - light-world UiSave (Kristal LightSaveMenu): only Save/Return/Return to Title, no Storage or
##   Recruits text, quit confirmation Yes/No and Return to Title callback;
## - storage item persistence through DarkInventoryService save data.

const ROOM_A : String = "res://tools/fixtures/m4_room_a.tscn"
const TEST_SAVE_DIR : String = "dark_storage_verify_saves"
const PREV_BGM : String = "res://assets/dr/audio/AUDIO_DEFEAT.ogg"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _return_to_title_calls : int = 0
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.dark_inventory == null:
		printerr("[verify_dark_storage] GameBootstrap not initialised")
		quit(1)
		return
	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	_clear_inputs()

	await _check_dark_storage_flow()
	await _check_light_save_flow()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_dark_storage] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_dark_storage] FAIL: " + failure)
	print("[verify_dark_storage] %d of %d checks failed" % [_failures.size(), _checks])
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


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in range(180):
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(2)
			return scene as MapRoom
	return null


func _save_panel() -> UiSave:
	return _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave


func _storage_panel() -> DarkStorageMenu:
	return _boot.world.ui_layer.get_node_or_null("DarkStorageMenu") as DarkStorageMenu


func _wait_for_save_main() -> UiSave:
	for _i : int in range(60):
		await _ticks(1)
		var panel : UiSave = _save_panel()
		if panel != null and panel.state() == UiSave.StateMain:
			return panel
	return null


func _wait_for_storage() -> DarkStorageMenu:
	for _i : int in range(60):
		await _ticks(1)
		var panel : DarkStorageMenu = _storage_panel()
		if panel != null and panel.is_open:
			return panel
	return null


func _wait_for_node_gone(node_name : String) -> bool:
	for _i : int in range(60):
		await _ticks(1)
		if _boot.world.ui_layer.get_node_or_null(node_name) == null:
			return true
	return false


func _check_dark_storage_flow() -> void:
	_clear_inputs()
	_boot.party.reset()
	_boot.dark_inventory.reset()
	var scene : MapRoom = await _change_room(ROOM_A)
	_check(scene != null, "setup: fixture room should load for the storage flow")
	if scene == null:
		return
	var player : CharPlayer = CharFindHelper.find_player()
	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	_boot.audio.stop_all_bgm()
	_boot.audio.play_bgm(0, PREV_BGM, true)
	var panel : UiSave = UiSave.open(_boot)
	panel = await _wait_for_save_main()
	_check(panel != null, "setup: dark save panel should reach MAIN")
	if panel == null:
		return
	_check(not panel.is_bgm_playing()
		and _boot.audio.get_bgm(0) == PREV_BGM and _boot.audio.is_bgm_playing(0),
		"dark-world UiSave should keep the world BGM instead of playing the save-screen BGM")
	_check(not panel.is_light_world(), "dark world should use SaveMenu mode")
	_check(panel.can_open_storage(), "dark save panel should enable Storage with the 24-slot storage")
	_check(panel.main_button_labels() == ["Save", "Return", "Storage", "Recruits"],
		"dark MAIN should show Save / Return / Storage / Recruits labels")
	_check(_boot.dark_inventory.get_storage("storage").get_capacity() == 24
		and _boot.dark_inventory.is_storage_enabled(),
		"dark inventory should expose the enabled 24-slot storage")

	# MAIN x1,y1 -> Down selects Storage -> Confirm opens DarkStorageMenu and closes UiSave.
	await _ui_tap(UtInput.Down)
	panel = _save_panel()
	_check(panel != null and panel.selected_x() == 1 and panel.selected_y() == 2,
		"Down on dark MAIN should select Storage")
	await _ui_tap(UtInput.Confirm)
	var storage : DarkStorageMenu = await _wait_for_storage()
	_check(storage != null and storage.is_open, "Confirm on Storage should open DarkStorageMenu")
	_check(await _wait_for_node_gone("UiSave"), "opening Storage should close the save panel")
	_check(_boot.audio.get_bgm(0) == PREV_BGM and _boot.audio.is_bgm_playing(0),
		"closing dark UiSave should leave the previous overworld BGM playing")
	if storage == null:
		return
	_check(storage.state() == DarkStorageMenu.State.SELECT and storage.active_list() == 1,
		"storage menu should start in SELECT on the POCKET list")
	_check(storage.storage_ids() == ["items", "storage"],
		"storage menu should pair the items POCKET with the storage overflow")
	_check(storage.max_pages(1) == 1 and storage.max_pages(2) == 2,
		"POCKET should have 1 page and STORAGE should have 2 pages")
	_check(storage.selected_x(1) == 1 and storage.selected_y(1) == 1
		and storage.selected_page(1) == 1 and storage.selected_index_1based(1) == 1,
		"default selection should be top-left POCKET slot 1")
	_check(storage.description_text() == _boot.dark_inventory.get_item("glowshard").get_description(),
		"initial description should come from the selected Glowshard")
	_check(storage.heart_position().is_equal_approx(Vector2(143.5, 152.5)),
		"initial soul cursor should sit at the first POCKET slot")
	_check(player != null and not player.moveable_menu,
		"opening the storage menu should lock overworld movement via moveable_menu")
	_check(storage._arrow_left != null and storage._arrow_right != null
		and storage._heart_texture != null and storage._font != null,
		"storage menu should load its arrows, heart and font assets")
	_check(DarkStorageMenu.DescriptionFontSize == 32,
		"storage UI description text should use font size 32")

	# Move around POCKET: right selects Darkburger (item index 2), down wraps row layout.
	await _ui_tap(UtInput.Right)
	_check(storage.selected_x(1) == 2 and storage.selected_y(1) == 1
		and storage.selected_index_1based(1) == 2,
		"Right should move to POCKET column 2 (slot 2)")
	_check(storage.description_text() == _boot.dark_inventory.get_item("darkburger").get_description(),
		"moving right should update the description to Darkburger")
	await _ui_tap(UtInput.Down)
	_check(storage.selected_y(1) == 2 and storage.selected_index_1based(1) == 4,
		"Down should move to row 2 slot 4")
	await _ui_tap(UtInput.Up)
	_check(storage.selected_y(1) == 1, "Up should return to row 1")
	await _ui_tap(UtInput.Left)
	_check(storage.selected_x(1) == 1, "Left should return to POCKET column 1")

	# Confirm on POCKET enters SWAP mode on the STORAGE list.
	await _ui_tap(UtInput.Confirm)
	_check(storage.state() == DarkStorageMenu.State.SWAP and storage.active_list() == 2,
		"Confirm on a POCKET slot should enter SWAP on STORAGE")
	_check(storage.description_text() == "---",
		"empty STORAGE slot should show the --- placeholder description")

	# STORAGE page navigation: x 1 -> 2, then page 1 -> 2, then back.
	await _ui_tap(UtInput.Right)
	_check(storage.selected_x(2) == 2 and storage.selected_page(2) == 1
		and storage.selected_index_1based(2) == 2,
		"Right in STORAGE should move to column 2 (slot 2)")
	await _ui_tap(UtInput.Right)
	_check(storage.selected_x(2) == 1 and storage.selected_page(2) == 2
		and storage.selected_index_1based(2) == 13,
		"Right past column 2 should turn to STORAGE page 2 slot 13")
	await _ui_tap(UtInput.Left)
	_check(storage.selected_x(2) == 2 and storage.selected_page(2) == 1
		and storage.selected_index_1based(2) == 2,
		"Left from page 2 column 1 should return to page 1 column 2")
	await _ui_tap(UtInput.Up)
	_check(storage.selected_y(2) == 6, "Up on row 1 should wrap to row 6")
	await _ui_tap(UtInput.Down)
	_check(storage.selected_y(2) == 1, "Down from row 6 should wrap to row 1")

	# Swap POCKET slot 1 (Glowshard) with STORAGE slot 2 (empty).
	await _ui_tap(UtInput.Confirm)
	_check(storage.state() == DarkStorageMenu.State.SELECT and storage.active_list() == 1,
		"Confirm in SWAP should swap and return to SELECT on POCKET")
	_check(_boot.dark_inventory.get_storage_ids("items") == ["darkburger", "darkburger", "darkburger"]
		and _boot.dark_inventory.get_storage("storage").get_at(1) == "glowshard"
		and _boot.dark_inventory.get_storage_count("storage") == 1,
		"Glowshard should move into STORAGE slot 2 and compact POCKET")
	_check(storage.description_text() == _boot.dark_inventory.get_item("darkburger").get_description(),
		"description should update after the swap")

	# Swap back: POCKET tail/new item with the STORAGE slot currently holding Glowshard.
	await _ui_tap(UtInput.Confirm)
	_check(storage.state() == DarkStorageMenu.State.SWAP and storage.active_list() == 2,
		"Confirm on POCKET should enter SWAP again")
	_check(storage.selected_index_1based(2) == 2,
		"STORAGE selection should be preserved between swaps")
	await _ui_tap(UtInput.Confirm)
	_check(storage.state() == DarkStorageMenu.State.SELECT and storage.active_list() == 1,
		"swapping back should return to SELECT")
	_check(_boot.dark_inventory.get_storage_ids("items") == ["glowshard", "darkburger", "darkburger"]
		and _boot.dark_inventory.get_storage("storage").get_at(1) == "darkburger"
		and _boot.dark_inventory.get_storage_count("storage") == 1,
		"swapping back should restore Glowshard into POCKET and exchange the Darkburger into STORAGE slot 2")

	# SWAP cancel returns to SELECT, SELECT cancel closes the storage menu to the game.
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Cancel)
	_check(storage.state() == DarkStorageMenu.State.SELECT and storage.active_list() == 1
		and storage.is_open,
		"Cancel in SWAP should return to SELECT without closing")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_node_gone("DarkStorageMenu"),
		"Cancel in SELECT should close DarkStorageMenu")
	_check(_save_panel() == null, "closing Storage should not reopen the save panel")
	_check(player != null and player.moveable_menu,
		"closing the storage menu should restore overworld movement")
	_clear_inputs()


class CharFindHelper:
	static func find_player() -> CharPlayer:
		for node : Node in Engine.get_main_loop().root.find_children("*", "", true, false):
			if node is CharPlayer and is_instance_valid(node):
				return node as CharPlayer
		return null


func _check_light_save_flow() -> void:
	_clear_inputs()
	_boot.party.reset()
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	var scene : MapRoom = await _change_room(ROOM_A)
	_check(scene != null, "setup: fixture room should load for the light save flow")
	if scene == null:
		return
	_boot.audio.stop_all_bgm()
	var panel : UiSave = UiSave.open(_boot)
	panel = await _wait_for_save_main()
	_check(panel != null, "setup: light save panel should reach MAIN")
	if panel == null:
		return
	_check(panel.is_bgm_playing() and _boot.audio.get_bgm(0) == UiSave.BackgroundMusicPath,
		"light-world UiSave should also play the save-screen BGM")
	_check(panel.is_light_world(), "light world should use LightSaveMenu mode")
	_check(not panel.can_open_storage(),
		"light save panel must not open the dark-world Storage menu")
	_check(panel.main_button_labels() == ["Save", "Return", "Return to Title"],
		"light MAIN should show only Save / Return / Return to Title (no Storage/Recruits)")
	_check(panel.selected_x() == 1 and panel.selected_y() == 1,
		"light MAIN should start on Save")

	# Row 1 Left/Right toggles Save <-> Return; row 2 has only Return to Title.
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x() == 2 and panel.selected_y() == 1,
		"Right on light row 1 should select Return")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x() == 1 and panel.selected_y() == 1,
		"Right again on light row 1 should return to Save")
	await _ui_tap(UtInput.Down)
	_check(panel.selected_x() == 1 and panel.selected_y() == 2,
		"Down should select Return to Title at x=1,y=2")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x() == 1 and panel.selected_y() == 2,
		"Left/Right on light row 2 should stay on Return to Title")
	await _ui_tap(UtInput.Up)
	_check(panel.selected_x() == 1 and panel.selected_y() == 1,
		"Up should return to row 1 with Save selected")

	# Save enters the shared SAVE list; Cancel returns to MAIN x=1,y=1.
	await _ui_tap(UtInput.Confirm)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateSave,
		"light Confirm on Save should enter the SAVE list")
	await _ui_tap(UtInput.Cancel)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateMain
		and panel.selected_x() == 1 and panel.selected_y() == 1,
		"light Cancel from SAVE should return to MAIN Save")

	# Return to Title prompt flow.
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateQuit
		and panel.selected_x() == 1 and panel.selected_y() == 2,
		"Confirm on Return to Title should open the quit confirmation on Yes")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x() == 2, "Right should select No in the quit prompt")
	await _ui_tap(UtInput.Confirm)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateMain
		and panel.selected_x() == 1 and panel.selected_y() == 2,
		"Confirm on No should return to MAIN with Return to Title selected")
	await _ui_tap(UtInput.Confirm)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateQuit, "setup: reopen quit confirmation")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x() == 2, "Right from Yes should select No")
	await _ui_tap(UtInput.Left)
	_check(panel.selected_x() == 1, "Left from No should select Yes")
	await _ui_tap(UtInput.Cancel)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateMain
		and panel.selected_x() == 1 and panel.selected_y() == 2,
		"Cancel in quit confirmation should return to MAIN on Return to Title")
	await _ui_tap(UtInput.Confirm)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateQuit, "setup: reopen quit confirmation for Yes")
	_return_to_title_calls = 0
	panel.return_to_title_action = func() -> void: _return_to_title_calls += 1
	await _ui_tap(UtInput.Confirm)
	panel = _save_panel()
	_check(panel != null and panel.state() == UiSave.StateQuitting and _return_to_title_calls == 1,
		"Confirm on Yes should enter QUITTING and invoke Return to Title once")
	_check(not panel.is_bgm_playing() and not _boot.audio.is_bgm_playing(0),
		"Return to Title should stop the save-screen BGM before quitting")
	_check(_storage_panel() == null, "light world must never open DarkStorageMenu")
	if panel != null:
		panel.close()
	await _wait_for_node_gone("UiSave")

	# Light Return closes the save panel.
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	panel = UiSave.open(_boot)
	panel = await _wait_for_save_main()
	_check(panel != null, "setup: light panel should reopen for Return")
	if panel != null:
		await _ui_tap(UtInput.Right)
		await _ui_tap(UtInput.Confirm)
		_check(await _wait_for_node_gone("UiSave"),
			"Confirm on light Return should close the save panel")
	_check(not _boot.audio.is_bgm_playing(0),
		"closing UiSave with no previous BGM should stop the save-screen BGM")
	_clear_inputs()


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
			if child is UiSave or child is DarkStorageMenu:
				child.queue_free()
	await _ticks(3)
	if _boot != null:
		if _boot.audio != null:
			_boot.audio.stop_all_sounds()
		_boot.party.reset()
		_boot.dark_inventory.reset()
		if _boot.save != null:
			_boot.save.clear_overworld_save_request()
			_boot.save.save_root_path = _original_save_root
	_remove_dir_recursive(_test_save_root)
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(4)
