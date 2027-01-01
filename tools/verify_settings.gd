extends SceneTree
## Headless acceptance checks for the global settings layer and the menu Settings UI.
##
## Run: godot --headless --path . --script res://tools/verify_settings.gd
##
## Uses a throwaway save root and verifies:
## - SettingsService defaults (Kristal: masterVolume 0.6, simplifyVFX/fullscreen/autoRun OFF);
## - Master Volume applies to the Master bus and persists/round-trips through settings.json;
## - Simplify VFX toggles UiView/UtCamera behaviour; Fullscreen persists; Auto-Run applies to
##   existing and newly spawned CharPlayers;
## - keyboard keybinds rebind with conflict swap, reset to defaults and persist;
## - main-menu Settings opens the SettingsMenu overlay (no scene change), supports volume,
##   VFX/fullscreen/Auto-Run toggles, rebind/finish and Exit;
## - DarkMenu CONFIG Return to Title resets back to room_menu with settings re-applied.

const ROOM_MENU : String = "res://src/game/rooms/room_menu.tscn"
const TEST_SAVE_DIR : String = "settings_verify"
const TEST_KEY : int = KEY_Q

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _player : CharPlayer = null
var _room : OverworldRoom = null
var _menu : DarkMenu = null

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.settings == null:
		printerr("[verify_settings] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.input.reset()
	_boot.settings.reset()
	_boot.party.reset()
	clear_inputs()

	_check_defaults()
	_check_service_apply_and_persistence()
	await _check_auto_run_player_sync()
	_check_keybind_service()
	await _check_main_menu_settings_overlay()
	await _check_dark_menu_return_to_title()
	await _cleanup()

	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_settings] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_settings] FAIL: " + failure)
	print("[verify_settings] %d of %d checks failed" % [_failures.size(), _checks])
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


func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _physics_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.remove_state_override(input_id)


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(4)
			return scene as MapRoom
	return null


func _wait_for_scene_named(room_name : String) -> MapRoom:
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and (scene as MapRoom).room_name == room_name:
			await _ticks(4)
			return scene as MapRoom
	return null


func _settings_path() -> String:
	return _boot.save.make_get_file_path(false, SaveService.SettingsFileName)


func _read_settings_file() -> Dictionary:
	var path : String = _settings_path()
	if not FileAccess.file_exists(path):
		return {}
	var text : String = FileAccess.get_file_as_string(path)
	var parsed : Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


func _settings_general_from_file() -> Dictionary:
	var root : Dictionary = _read_settings_file()
	var general : Variant = root.get(SaveService.UnitGeneral, {})
	return general if general is Dictionary else {}


# ---------------------------------------------------------------------------------------
# Service defaults / application / persistence
# ---------------------------------------------------------------------------------------

func _check_defaults() -> void:
	var settings : SettingsService = _boot.settings
	_check(settings != null, "GameBootstrap should own the SettingsService")
	if settings == null:
		return
	_check(_approx(settings.master_volume, SaveService.DefaultMasterVolume, 0.0001),
		"default master volume should be Kristal's 0.6 (got %.3f)" % settings.master_volume)
	_check(settings.get_master_volume_percent() == 60, "default volume display should be 60%")
	_check(not settings.simplify_vfx, "Simplify VFX should default OFF")
	_check(not settings.fullscreen, "Fullscreen should default OFF")
	_check(not settings.auto_run, "Auto-Run should default OFF")
	_check(settings.max_fps == SaveService.DefaultMaxFps
		and settings.get_max_fps() == SaveService.DefaultMaxFps
		and Engine.max_fps == SaveService.DefaultMaxFps,
		"hidden max_fps should default to SaveService.DefaultMaxFps and apply to Engine.max_fps")

	var master_index : int = AudioServer.get_bus_index("Master")
	_check(master_index >= 0 and not AudioServer.is_bus_mute(master_index)
		and _approx(AudioServer.get_bus_volume_db(master_index), linear_to_db(0.6), 0.05),
		"Master bus should start at the 0.6 default gain")
	_check(_boot.audio.get_master_volume() == settings.master_volume,
		"AudioService master volume should mirror the setting")

	_check(_boot.input.get_control_keys(UtInput.Confirm) == [KEY_Z, KEY_ENTER],
		"Confirm default keys should be Z + Enter")
	_check(_boot.input.get_control_keys(UtInput.Cancel) == [KEY_X, KEY_SHIFT],
		"Cancel default keys should be X + Shift")
	_check(_boot.input.get_control_keys(UtInput.Menu) == [KEY_C, KEY_CTRL],
		"Menu default keys should be C + Ctrl")
	_check(settings.get_control_key_label(UtInput.Confirm) == "Z"
		and settings.get_control_key_label(UtInput.Cancel) == "X"
		and settings.get_control_key_label(UtInput.Menu) == "C"
		and settings.get_control_key_label(UtInput.Down) == "Down",
		"control labels should use the primary binding names")

	var options : Array[Dictionary] = DarkMenuModel.build_config_options(_boot)
	_check(options.size() == 7 and String(options[0].value) == "60%"
		and String(options[2].value) == "OFF" and String(options[3].value) == "OFF"
		and String(options[4].value) == "OFF",
		"CONFIG model should display the live SettingsService defaults")
	var option_ids : Array[String] = []
	for option : Dictionary in options:
		option_ids.append(String(option.get("id", "")))
	_check(not option_ids.has("max_fps") and not option_ids.has("fps"),
		"hidden max_fps must not be listed in the CONFIG options")
	_check(String(options[6].name) == "Back", "dark CONFIG last row should be Back")
	var main_options : Array[Dictionary] = DarkMenuModel.build_config_options(_boot, true)
	_check(String(main_options[6].name) == "Exit", "main-menu SETTINGS last row should be Exit")
	_check(not UiView._simplify_vfx_enabled(), "Simplify VFX should start disabled in UiView")


func _check_service_apply_and_persistence() -> void:
	var settings : SettingsService = _boot.settings
	# Master volume live apply + clamp + mute + rounded persistence.
	settings.set_master_volume(0.25, false)
	var master_index : int = AudioServer.get_bus_index("Master")
	_check(_approx(settings.master_volume, 0.25, 0.0001)
		and _approx(AudioServer.get_bus_volume_db(master_index), linear_to_db(0.25), 0.05)
		and not AudioServer.is_bus_mute(master_index),
		"set_master_volume should apply the live gain without committing yet")
	_check(not FileAccess.file_exists(_settings_path()) or not _settings_general_from_file().has("master_volume"),
		"a non-persisted volume preview must not write settings.json")

	settings.set_master_volume(1.5, false)
	_check(_approx(settings.master_volume, 1.0, 0.0001), "master volume should clamp to 1.0")
	settings.set_master_volume(-0.5, false)
	_check(_approx(settings.master_volume, 0.0, 0.0001)
		and AudioServer.is_bus_mute(master_index),
		"master volume 0 should mute the Master bus")
	settings.set_master_volume(0.234, false)
	settings.commit_master_volume()
	_check(_approx(settings.master_volume, 0.23, 0.0001),
		"commit_master_volume should round to whole percent (got %.3f)" % settings.master_volume)
	var file_general : Dictionary = _settings_general_from_file()
	_check(_approx(float(file_general.get("master_volume", -1.0)), 0.23, 0.0001),
		"settings.json should persist the rounded master_volume (%s)" % str(file_general.get("master_volume")))
	var settings_text : String = FileAccess.get_file_as_string(_settings_path())
	_check(settings_text.contains("\n  \"general\"") and settings_text.ends_with("\n"),
		"settings.json should keep pretty two-space JSON with trailing newline")
	settings.set_master_volume(0.6)
	_check(not AudioServer.is_bus_mute(master_index)
		and _approx(AudioServer.get_bus_volume_db(master_index), linear_to_db(0.6), 0.05),
		"master volume should unmute and restore the gain")

	# Hidden global max FPS: live Engine cap + settings.json persistence (never in CONFIG UI).
	settings.set_max_fps(75, false)
	_check(settings.max_fps == 75 and Engine.max_fps == 75,
		"set_max_fps preview should apply the live Engine.max_fps cap")
	_check(int(_settings_general_from_file().get(SaveService.SettingsKeyMaxFps, -1))
		== SaveService.DefaultMaxFps,
		"a non-persisted max_fps preview must not write settings.json")
	settings.set_max_fps(90)
	_check(settings.max_fps == 90 and Engine.max_fps == 90
		and int(_settings_general_from_file().get(SaveService.SettingsKeyMaxFps, -1)) == 90,
		"set_max_fps should persist max_fps to settings.json")
	settings.set_max_fps(-5)
	_check(settings.max_fps == 0 and Engine.max_fps == 0,
		"negative max_fps should clamp to 0 (uncapped)")
	settings.set_max_fps(SaveService.DefaultMaxFps)
	_check(Engine.max_fps == SaveService.DefaultMaxFps,
		"restoring max_fps should restore Engine.max_fps")

	# Simplify VFX toggles global accessor and camera shake suppression.
	_check(settings.toggle_simplify_vfx() and settings.simplify_vfx
		and UiView._simplify_vfx_enabled(),
		"toggle_simplify_vfx should turn Simplify VFX on")
	var camera : UtCamera = _boot.world.camera
	camera.reset()
	camera.set_centre(Vector2(320.0, 240.0))
	camera.shake(8.0, 6.0)
	camera._step_shake(0.02)
	camera._update_attached_view()
	_check(camera.global_position.is_equal_approx(Vector2(320.0, 240.0)),
		"Simplify VFX should suppress camera shake (got %s)" % str(camera.global_position))
	settings.toggle_simplify_vfx()
	_check(not settings.simplify_vfx, "toggle_simplify_vfx should turn Simplify VFX off")
	camera.reset()
	camera.set_centre(Vector2(320.0, 240.0))
	camera.shake(8.0, 6.0)
	camera._step_shake(0.02)
	camera._update_attached_view()
	_check(not camera.global_position.is_equal_approx(Vector2(320.0, 240.0)),
		"camera shake should return when Simplify VFX is off")
	_check(FileAccess.file_exists(_settings_path())
		and _settings_general_from_file().has("simplify_vfx"),
		"Simplify VFX should persist to settings.json")

	# Default setting is windowed, so the 640x480 canvas uses integer scaling in the window.
	var root_window : Window = root
	_check(root_window.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_INTEGER
		and root_window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP,
		"windowed mode should keep integer scaling and 4:3 aspect")

	# Fullscreen setting (headless has no real window; the persisted flag and content scaling
	# mode still update: fractional scale fills the screen's limiting axis without distortion).
	_check(settings.toggle_fullscreen() and settings.fullscreen,
		"toggle_fullscreen should turn Fullscreen ON")
	_check(root_window.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_FRACTIONAL
		and root_window.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP,
		"fullscreen should use fractional scaling so the 4:3 image fills the screen instead of shrinking")
	_check(bool(_settings_general_from_file().get("fullscreen", false)),
		"Fullscreen should persist to settings.json")
	_check(not settings.toggle_fullscreen() and not settings.fullscreen,
		"toggle_fullscreen should turn Fullscreen OFF")
	_check(root_window.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_INTEGER,
		"leaving fullscreen should restore integer window scaling")


func _check_auto_run_player_sync() -> void:
	var settings : SettingsService = _boot.settings
	# Existing player syncs via the settings setter.
	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "SettingsTestPlayer"
	_player.position = Vector2(160.0, 160.0)
	root.add_child(_player)
	await _ticks(2)
	_check(not _player.auto_run, "new CharPlayer should start with Auto-Run OFF")
	settings.set_auto_run(true)
	_check(settings.auto_run and _player.auto_run,
		"set_auto_run(true) should update the existing player")
	_check(bool(_settings_general_from_file().get("auto_run", false)),
		"Auto-Run should persist to settings.json")
	var player_b : CharPlayer = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	player_b.name = "SettingsTestPlayerB"
	player_b.position = Vector2(200.0, 160.0)
	root.add_child(player_b)
	await _ticks(2)
	_check(player_b.auto_run, "a newly spawned player should read the persisted Auto-Run setting")
	settings.set_auto_run(false)
	_check(not _player.auto_run and not player_b.auto_run,
		"set_auto_run(false) should update all live players")
	player_b.queue_free()
	await _ticks(2)


func _check_keybind_service() -> void:
	var settings : SettingsService = _boot.settings
	_check(settings.rebind_key(UtInput.Confirm, TEST_KEY),
		"SettingsService.rebind_key should accept Q for Confirm")
	_check(settings.get_control_key_label(UtInput.Confirm) == "Q"
		and _boot.input.get_control_keys(UtInput.Confirm) == [TEST_KEY, KEY_ENTER],
		"Confirm should become Q + Enter")
	var input_has_q : bool = false
	for event : InputEvent in InputMap.action_get_events("confirm"):
		if event is InputEventKey and (event as InputEventKey).keycode == TEST_KEY:
			input_has_q = true
	_check(input_has_q, "InputMap confirm action should include Q")
	var saved_binds : Variant = _settings_general_from_file().get(SaveService.SettingsKeyKeybinds, {})
	_check(saved_binds is Dictionary
		and (_parse_int_array((saved_binds as Dictionary).get("confirm", [])) == [TEST_KEY, KEY_ENTER]),
		"settings.json should persist the rebound keybinds")

	# Conflict swap mirrors Kristal Input.setBind.
	_check(settings.rebind_key(UtInput.Confirm, KEY_X), "rebinding Confirm to X should swap keys")
	_check(_boot.input.get_control_keys(UtInput.Confirm) == [KEY_X, KEY_ENTER]
		and _boot.input.get_control_keys(UtInput.Cancel) == [KEY_Q, KEY_SHIFT],
		"conflict swap should move old confirm key Q into Cancel's primary slot")
	var cancel_has_q : bool = false
	for event : InputEvent in InputMap.action_get_events("cancel"):
		if event is InputEventKey and (event as InputEventKey).keycode == TEST_KEY:
			cancel_has_q = true
	_check(cancel_has_q, "InputMap cancel action should receive the swapped Q key")

	settings.reset_keybinds()
	_check(_boot.input.get_control_keys(UtInput.Confirm) == [KEY_Z, KEY_ENTER]
		and _boot.input.get_control_keys(UtInput.Cancel) == [KEY_X, KEY_SHIFT]
		and _boot.input.get_control_keys(UtInput.Menu) == [KEY_C, KEY_CTRL],
		"reset_keybinds should restore the defaults")
	_check(_parse_int_array(((_settings_general_from_file().get(SaveService.SettingsKeyKeybinds, {}) as Dictionary).get("confirm", [])))
		== [KEY_Z, KEY_ENTER],
		"settings.json should persist reset keybinds")


func _parse_int_array(raw : Variant) -> Array[int]:
	var result : Array[int] = []
	if raw is Array:
		for value : Variant in raw:
			result.append(int(value))
	return result


# ---------------------------------------------------------------------------------------
# Main menu Settings overlay
# ---------------------------------------------------------------------------------------

func _get_settings_menu() -> SettingsMenu:
	return _boot.world.ui_layer.get_node_or_null("SettingsMenu") as SettingsMenu


func _check_main_menu_settings_overlay() -> void:
	clear_inputs()
	var menu_scene : MapRoom = await _change_room(ROOM_MENU)
	_check(menu_scene != null, "room_menu should load for the Settings flow")
	if menu_scene == null:
		return
	await _ticks(2)
	var room : MainMenuRoom = menu_scene as MainMenuRoom
	_check(room != null, "room_menu should load as MainMenuRoom")
	if room == null:
		return
	for _i : int in range(180):
		if not room.is_fading():
			break
		await _ticks(1)
	var file_select : MainMenuFileSelect = _boot.world.ui_layer.get_node_or_null(
		"MainMenuFileSelect") as MainMenuFileSelect
	_check(file_select != null and file_select.is_open,
		"room_menu should show the standalone file select only")
	_check(menu_scene.get_node_or_null("menu") == null,
		"the old UT-style main menu should no longer be instantiated")
	if file_select == null:
		return
	# Navigate below the Copy / Erase / Back row to the dedicated Settings entry.
	for _i : int in range(4):
		await _ui_tap(UtInput.Down)
	_check(file_select.selected_y == 5 and file_select.selected_x == 1,
		"file select Settings row should sit below the Copy / Erase / Back row")
	await _ui_tap(UtInput.Confirm)
	await _ticks(3)

	var settings_menu : SettingsMenu = _get_settings_menu()
	_check(settings_menu != null and settings_menu.is_open,
		"file-select Settings should open the dedicated SettingsMenu screen")
	_check(current_scene == menu_scene, "opening Settings must not change the room scene")
	_check(file_select.input_enabled == false,
		"file select input should be paused while its Settings screen is open")
	if settings_menu == null:
		return
	await _ticks(2)
	_check(settings_menu.state() == SettingsMenu.State.MAIN and settings_menu.selected_index() == 0,
		"SettingsMenu should start in MAIN on Master Volume")
	var option_ids : Array[String] = []
	for option : Dictionary in settings_menu.options():
		option_ids.append(String(option.id))
	_check(settings_menu.options().size() == 7
		and option_ids == ["volume", "controls", "vfx", "fullscreen", "autorun", "fps", "back"]
		and String(settings_menu.options()[0].name) == "Master Volume"
		and String(settings_menu.options()[5].name) == "Max FPS"
		and String(settings_menu.options()[6].name) == "Exit"
		and settings_menu.selected_option_id() == "volume",
		"file-select SETTINGS should replace Return to Title with Max FPS only here")
	_check(settings_menu._font_main != null and settings_menu._texture("player/heart_menu.png") != null,
		"SETTINGS should load the DR main font and imported heart_menu cursor")

	# Volume sub-state in the main-menu settings screen.
	var volume_before : float = _boot.settings.master_volume
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.state() == SettingsMenu.State.VOLUME,
		"Confirm on Master Volume should enter VOLUME")
	_boot.input.set_state_override(UtInput.Right, UtInputState.Held)
	await _ticks(4)
	_boot.input.remove_state_override(UtInput.Right)
	_check(_boot.settings.master_volume > volume_before,
		"holding Right should raise the live master volume in SETTINGS")
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.state() == SettingsMenu.State.MAIN,
		"Confirm in VOLUME should return to MAIN")
	_boot.settings.set_master_volume(0.6)

	# VFX / Fullscreen / Auto-Run toggles via the overlay.
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	_check(settings_menu.selected_index() == 2 and settings_menu.selected_option_id() == "vfx",
		"two Downs should select Simplify VFX")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.settings.simplify_vfx and String(settings_menu.options()[2].value) == "ON",
		"Confirm on Simplify VFX should turn it ON and refresh its row")
	await _ui_tap(UtInput.Confirm)
	_check(not _boot.settings.simplify_vfx and String(settings_menu.options()[2].value) == "OFF",
		"Confirm again should turn Simplify VFX OFF")

	await _ui_tap(UtInput.Down)
	_check(settings_menu.selected_option_id() == "fullscreen", "Down should select Fullscreen")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.settings.fullscreen and String(settings_menu.options()[3].value) == "ON",
		"Confirm on Fullscreen should turn it ON")
	await _ui_tap(UtInput.Confirm)
	_check(not _boot.settings.fullscreen, "Confirm again should turn Fullscreen OFF")

	await _ui_tap(UtInput.Down)
	_check(settings_menu.selected_option_id() == "autorun", "Down should select Auto-Run")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.settings.auto_run and String(settings_menu.options()[4].value) == "ON",
		"Confirm on Auto-Run should turn it ON")
	await _ui_tap(UtInput.Confirm)
	_check(not _boot.settings.auto_run, "Confirm again should turn Auto-Run OFF")

	# Max FPS is adjustable only in this file-select settings screen.
	var fps_before : int = _boot.settings.get_max_fps()
	await _ui_tap(UtInput.Down)
	_check(settings_menu.selected_option_id() == "fps"
		and String(settings_menu.options()[5].name) == "Max FPS"
		and String(settings_menu.options()[5].value) == str(fps_before),
		"Down should select Max FPS and show the live cap")
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.state() == SettingsMenu.State.FPS,
		"Confirm on Max FPS should enter the FPS adjustment state")
	await _ui_tap(UtInput.Right)
	var expected_fps : int = SettingsMenu.FPS_VALUES[posmod(
		SettingsMenu.FPS_VALUES.find(fps_before), SettingsMenu.FPS_VALUES.size()) + 1]
	_check(_boot.settings.get_max_fps() == expected_fps
		and Engine.max_fps == expected_fps
		and String(settings_menu.options()[5].value) == str(expected_fps),
		"Right in FPS state should apply and persist the next available cap")
	await _ui_tap(UtInput.Left)
	_check(_boot.settings.get_max_fps() == fps_before and Engine.max_fps == fps_before
		and String(settings_menu.options()[5].value) == str(fps_before),
		"Left in FPS state should restore the previous cap")
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.state() == SettingsMenu.State.MAIN
		and settings_menu.selected_option_id() == "fps",
		"Confirm in FPS state should return to MAIN on the Max FPS row")

	# Controls rebind screen in the overlay.
	for _i : int in 4:
		await _ui_tap(UtInput.Up)
	_check(settings_menu.selected_option_id() == "controls", "Up should return to Controls")
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.state() == SettingsMenu.State.REBIND and settings_menu.rebind_index() == 0,
		"Confirm on Controls should open the REBIND list on DOWN")
	for _i : int in 4:
		await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.is_rebinding(), "Confirm on CONFIRM should wait for a key")
	# Capture a raw key through _unhandled_input (Input.parse_input_event routes like a player press).
	var key_event : InputEventKey = InputEventKey.new()
	key_event.keycode = KEY_Q
	key_event.physical_keycode = KEY_Q
	key_event.pressed = true
	Input.parse_input_event(key_event)
	await _ticks(2)
	_check(not settings_menu.is_rebinding(),
		"raw key event should complete the rebind capture")
	_check(_boot.input.get_control_key_label(UtInput.Confirm) == "Q",
		"raw Q key should become the Confirm binding (got %s)" % _boot.input.get_control_key_label(UtInput.Confirm))
	for _i : int in 3:
		await _ui_tap(UtInput.Down)
	_check(settings_menu.rebind_index() == 7, "three Downs from CONFIRM should select Reset to default")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.input.get_control_key_label(UtInput.Confirm) == "Z",
		"Reset to default should restore Confirm Z in SETTINGS")
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(settings_menu.state() == SettingsMenu.State.MAIN and settings_menu.selected_index() == 1,
		"Finish should return to SETTINGS with Controls selected")

	# Exit closes the overlay and restores the main menu.
	for _i : int in 5:
		await _ui_tap(UtInput.Down)
	_check(settings_menu.selected_index() == 6 and settings_menu.selected_option_id() == "back",
		"five Downs from Controls should select Exit")
	await _ui_tap(UtInput.Confirm)
	await _ticks(4)
	_check(_get_settings_menu() == null, "Confirm on Exit should close the SettingsMenu overlay")
	await _ticks(4)
	_check(file_select.is_open and file_select.input_enabled,
		"closing Settings should resume the file select underneath")
	file_select.close()
	await _ticks(2)


# ---------------------------------------------------------------------------------------
# DarkMenu CONFIG Return to Title
# ---------------------------------------------------------------------------------------

func _check_dark_menu_return_to_title() -> void:
	clear_inputs()
	_boot.party.reset()
	_boot.settings.set_auto_run(false)
	_boot.settings.set_simplify_vfx(false)
	_boot.settings.set_fullscreen(false)
	_boot.settings.set_master_volume(0.6)

	_room = OverworldRoom.new()
	_room.name = "SettingsTitleRoom"
	_room.room_name = "settings_title_room"
	_room.room_size = Vector2(640.0, 480.0)
	_room.player_path = ^"char_player"
	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 160.0)
	_room.add_child(_player)
	root.add_child(_room)
	current_scene = _room
	await _ticks(4)

	await _physics_tap(UtInput.Menu)
	await _ticks(4)
	_menu = _boot.world.ui_layer.get_node_or_null("DarkMenu") as DarkMenu
	_check(_menu != null and _menu.is_open, "Menu key should open DarkMenu in the settings title test")
	if _menu == null:
		return
	# Wait for the slide animation to finish before sending UI inputs.
	for _i : int in 40:
		if _menu.animation_done() and _approx(_menu.top_bar_y(), 0.0) and _approx(_menu.health_bar_y(), 0.0):
			break
		await _ticks(1)
	await _ticks(1)
	# Select CONFIG and open it; then move to Return to Title (row 5).
	for _i : int in 3:
		await _ui_tap(UtInput.Right)
	_check(_menu.selected_button() == 3, "Right x3 should select CONFIG")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.CONFIG, "Confirm should open CONFIG")
	# Toggle Simplify VFX ON so the title reset can prove settings survive.
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(_boot.settings.simplify_vfx, "Simplify VFX should be ON before Return to Title")
	for _i : int in 3:
		await _ui_tap(UtInput.Down)
	_check(_menu.config_index() == 5 and String(_menu._config_options[5].id) == "title",
		"curve: Return to Title row should be selected (got %d / %s)"
			% [_menu.config_index(), str(_menu._config_options[_menu.config_index()].id)])
	await _ui_tap(UtInput.Confirm)
	var title_scene : MapRoom = await _wait_for_scene_named("room_menu")
	_check(title_scene != null, "Return to Title should change the scene to room_menu")
	_check(_boot.settings.simplify_vfx, "settings should survive the title reset")
	_check(_boot.world.ui_layer.get_node_or_null("DarkMenu") == null,
		"DarkMenu should be freed after Return to Title")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK,
		"title reset should restore the default party state")
	_check(FileAccess.file_exists(_settings_path()), "settings.json should remain on disk after title reset")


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
	clear_inputs()
	await _ticks(2)
	if _boot != null:
		if _boot.world != null and _boot.world.ui_layer != null:
			for child : Node in _boot.world.ui_layer.get_children():
				if child is SettingsMenu or child is DarkMenu or child is Menu or child is UiDialog:
					child.queue_free()
		current_scene = null
		for child : Node in root.get_children():
			if child is MapRoom or child is OverworldRoom:
				child.queue_free()
		await _ticks(3)

		_boot.save.save_root_path = _original_save_root
		_boot.save.reset()
		_boot.input.reset()
		_boot.settings.reset()
		_boot.party.reset()
	await _ticks(2)
	_remove_dir_recursive(_test_save_root)
