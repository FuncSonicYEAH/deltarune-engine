extends SceneTree
## Headless acceptance checks for the Deltarune chapter-select room and UI.
##
## Run: godot --headless --path . --script res://tools/verify_chapter_select.gd
##
## Covers the Obscura Chapters layout constants, imported chapter/star/heart assets, locale keys,
## intro fade + Out-Quad scroll, locked-chapter skipping and row wrapping, Play / Do Not inline
## confirmation, save stars, Options -> SettingsMenu with input pause/guard, Obscura's chapter
## shrink/fade transition, and Quit's fade-to-exit action.

const ROOM_CHAPTER_SELECT : String = "res://src/game/rooms/room_chapter_select.tscn"
const ROOM_MENU : String = "res://src/game/rooms/room_menu.tscn"
const ROOM_FIXTURE : String = "res://tools/fixtures/m4_room_a.tscn"
const CHAPTER_ICON_CH1 : Texture2D = preload("res://assets/dr/sprites/chapters/ch1.png")
const CHAPTER_ICON_CH2 : Texture2D = preload("res://assets/dr/sprites/chapters/ch2.png")
const TEST_SAVE_DIR : String = "chapter_select_verify_saves"
const CHAPTER_ENTER_SOUND : String = "res://assets/dr/audio/alert.wav"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _quit_requests : int = 0
var _quit_calls : int = 0
var _options_requests : int = 0
var _chapter_selections : Array[String] = []
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.save == null:
		printerr("[verify_chapter_select] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	_clear_inputs()

	_check_static_contract()
	await _check_room_intro_and_navigation()
	await _check_options_settings_overlay()
	await _check_chapter_play_transition()
	await _check_quit_transition()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_chapter_select] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_chapter_select] FAIL: " + failure)
	print("[verify_chapter_select] %d of %d checks failed" % [_failures.size(), _checks])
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


func _on_quit_requested() -> void:
	_quit_requests += 1


func _on_options_requested() -> void:
	_options_requests += 1


func _on_chapter_selected(scene_path : String) -> void:
	_chapter_selections.append(scene_path)


func _panel() -> DrChapterSelect:
	return _boot.world.ui_layer.get_node_or_null("DrChapterSelect") as DrChapterSelect


func _wire_panel(panel : DrChapterSelect) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	if not panel.quit_requested.is_connected(_on_quit_requested):
		panel.quit_requested.connect(_on_quit_requested)
	if not panel.options_requested.is_connected(_on_options_requested):
		panel.options_requested.connect(_on_options_requested)
	if not panel.chapter_selected.is_connected(_on_chapter_selected):
		panel.chapter_selected.connect(_on_chapter_selected)


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in range(180):
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			return scene as MapRoom
	return null


func _check_static_contract() -> void:
	_check(ResourceLoader.exists(ROOM_CHAPTER_SELECT),
		"room_chapter_select scene should exist")
	_check(not ResourceLoader.exists("res://src/game/rooms/room_logo.tscn"),
		"room_logo scene should be deleted")
	_check(Boot.FirstRoom == ROOM_CHAPTER_SELECT
		and GameBootstrap.FirstScenePath == ROOM_CHAPTER_SELECT
		and MainMenuRoom.ChapterSelectScene == ROOM_CHAPTER_SELECT,
		"boot, F2 restart and file-select Back should use the chapter-select room")
	_check(ResourceLoader.exists("res://assets/dr/audio/ui_spooky_action.wav"),
		"chapter transition default sound ui_spooky_action.wav should be imported")
	_check(ResourceLoader.exists(ChapterSelectRoom.BackgroundMusicPath)
		and ChapterSelectRoom.BackgroundMusicPath == "res://assets/dr/audio/AUDIO_DRONE.ogg",
		"chapter select BGM AUDIO_DRONE.ogg should be imported and configured")
	_check(DrChapterSelect.DEFAULT_ENTER_SOUND == "ui_spooky_action"
		and DrChapterSelect.resolved_chapter_enter_sound({}) == "ui_spooky_action"
		and DrChapterSelect.chapter_enter_sound({"enter_sound": "none"}) == "none"
		and DrChapterSelect.chapter_enter_sound({"sound": "snd_menu_confirm"}) == "snd_menu_confirm",
		"chapter enter sound helper should default to ui_spooky_action, support aliases and allow none")
	_check(_approx(DrChapterTransition.CLOCK_SPEED, 0.7)
		and _approx(DrChapterTransition.SCREEN_WIDTH, 640.0)
		and _approx(DrChapterTransition.SCREEN_HEIGHT, 480.0)
		and _approx(DrChapterTransition.MAX_STEP_SECONDS, 1.0 / 30.0),
		"chapter transition should use Obscura's clock speed 0.7 over a 640x480 frame")
	for asset_name : String in ["blank", "ch1", "ch2", "ch3", "ch4", "ch5", "ch6", "ch7",
			"star_1", "star_2", "heart", "crystal", "dot"]:
		var path : String = "res://assets/dr/sprites/chapters/" + asset_name + ".png"
		_check(ResourceLoader.exists(path), "missing chapter-select asset " + path)
	_check(DrBattleAssets.font(&"main") != null and DrBattleAssets.font(&"small") != null,
		"chapter select should load main.ttf and small.ttf")
	_check(LangService.translate("ui.chapter_select.chapter") == "Chapter"
		and LangService.translate("ui.chapter_select.quit") == "Quit"
		and LangService.translate("ui.chapter_select.options") == "Options"
		and LangService.translate("ui.chapter_select.play") == "Play"
		and LangService.translate("ui.chapter_select.do_not") == "Do Not",
		"chapter-select locale keys should resolve through LangService")

	# Obscura ChapterSelect constants (translated local coordinates to 640x480 screen space).
	_check(_approx(DrChapterSelect.ROW_X, 49.0) and _approx(DrChapterSelect.ROW_Y, 15.0)
		and _approx(DrChapterSelect.ROW_STEP, 60.0)
		and _approx(DrChapterSelect.ROW_SEPARATOR_Y, 49.0),
		"chapter rows should use Obscura's (49,15), 60 px spacing and separator at y=49")
	_check(_approx(DrChapterSelect.BOTTOM_BAR_Y, 428.0)
		and _approx(DrChapterSelect.BOTTOM_BAR_HEIGHT, 52.0)
		and DrChapterSelect.QUIT_TEXT_POSITION == Vector2(210.0, 434.0)
		and DrChapterSelect.OPTIONS_TEXT_POSITION == Vector2(352.0, 434.0)
		and DrChapterSelect.QUIT_HEART_POSITION == Vector2(180.0, 442.0)
		and DrChapterSelect.OPTIONS_HEART_POSITION == Vector2(322.0, 442.0),
		"bottom bar should be 640x52 at y=428 with Quit/Options and hearts at reference positions")
	_check(DrChapterSelect.NAME_CENTER_LOCAL_X == 311.0
		and DrChapterSelect.ICON_LOCAL_POSITION == Vector2(504.0, -5.0)
		and DrChapterSelect.PLAY_TEXT_LOCAL == Vector2(201.0, 1.0)
		and DrChapterSelect.DO_NOT_TEXT_LOCAL == Vector2(381.0, 1.0)
		and DrChapterSelect.PLAY_HEART_LOCAL_X == 171.0
		and DrChapterSelect.DO_NOT_HEART_LOCAL_X == 351.0
		and DrChapterSelect.NORMAL_HEART_LOCAL == Vector2(-29.0, 9.0)
		and DrChapterSelect.STAR_LOCAL_POSITION == Vector2(131.0, 1.0)
		and DrChapterSelect.STAR_STEP_Y == 12.0,
		"chapter row name/icon/play/do-not/heart/star offsets should match Obscura")
	_check(DrChapterSelect.FONT_SIZE == 32
		and DrChapterSelect.ROW_SEPARATOR_COLOR.is_equal_approx(
			Color(43.0 / 255.0, 43.0 / 255.0, 43.0 / 255.0, 1.0)),
		"main font size and separator color should match Obscura")
	var default_chapters : Dictionary = DrChapterSelect.DEFAULT_CHAPTERS
	var chapter_one : Dictionary = default_chapters.get("1", {}) as Dictionary
	var default_image : Variant = chapter_one.get("image", null)
	_check(default_chapters.size() == 1
		and String(chapter_one.get("name", "")) == "Test Chapter"
		and default_image is Texture2D
		and (default_image as Texture2D).resource_path == "res://assets/dr/sprites/chapters/ch1.png"
		and String(chapter_one.get("scene", "")) == ROOM_MENU
		and bool(chapter_one.get("saves", false))
		and String(chapter_one.get("enter_sound", "")) == DrChapterSelect.DEFAULT_ENTER_SOUND
		and DrChapterSelect.CHAPTER_ROW_COUNT == 7
		and DrChapterSelect.DefaultChapterScene == ROOM_MENU,
		"default chapter dictionary should combine Test Chapter, Texture2D ch1 icon and room_menu scene")


func _all_placeholder_rows(rows : Array[Dictionary]) -> bool:
	if rows.size() < DrChapterSelect.CHAPTER_ROW_COUNT:
		return false
	for index : int in range(1, rows.size()):
		var chapter : Dictionary = rows[index]
		if not bool(chapter.get("placeholder", false)) \
				or bool(chapter.get("unlocked", true)) \
				or chapter.get("image", null) != null \
				or not String(chapter.get("name", "")).is_empty() \
				or not String(chapter.get("scene", "")).is_empty() \
				or bool(chapter.get("saves", false)):
			return false
	return true


func _check_room_intro_and_navigation() -> void:
	_clear_inputs()
	_quit_requests = 0
	_options_requests = 0
	_chapter_selections.clear()
	# Seed one existing save so the chapter-row star flags can be verified.
	var slot_zero_dir : String = _test_save_root.path_join("file0")
	DirAccess.make_dir_recursive_absolute(slot_zero_dir)
	var info_file : FileAccess = FileAccess.open(slot_zero_dir.path_join("info.json"), FileAccess.WRITE)
	if info_file != null:
		info_file.store_string("{\"general\": {}}\n")
		info_file.close()

	var loaded : MapRoom = await _change_room(ROOM_CHAPTER_SELECT)
	var room : ChapterSelectRoom = loaded as ChapterSelectRoom
	_check(room != null and room.room_name == "room_chapter_select",
		"room_chapter_select should load ChapterSelectRoom")
	if room == null:
		return
	_check(room.is_bgm_playing() and _boot.audio.get_bgm(0) == ChapterSelectRoom.BackgroundMusicPath
		and _boot.audio.is_bgm_playing(0),
		"chapter-select room should start the looping AUDIO_DRONE ambience")
	await _ticks(1)
	var panel : DrChapterSelect = room.chapter_select
	_wire_panel(panel)
	_check(panel != null and panel.is_open and panel.get_parent() == _boot.world.ui_layer,
		"ChapterSelectRoom should open DrChapterSelect on the persistent UI layer")
	if panel == null:
		return
	_check(panel.state == DrChapterSelect.State.SELECT and panel.selected_x == 1
		and panel.selected_y == 1 and panel.input_enabled and panel.interactable_while_fading,
		"chapter select should start in SELECT on Chapter 1 with input enabled")
	var initial_rows : Array[Dictionary] = panel.chapter_rows()
	var room_chapter_image : Variant = (room.chapters.get("1", {}) as Dictionary).get("image", null)
	_check(room.chapters.size() == 1
		and String((room.chapters.get("1", {}) as Dictionary).get("name", "")) == "Test Chapter"
		and room_chapter_image is Texture2D
		and (room_chapter_image as Texture2D) == CHAPTER_ICON_CH1
		and String((room.chapters.get("1", {}) as Dictionary).get("scene", "")) == ROOM_MENU
		and panel.chapters.size() == 1
		and initial_rows.size() == 7
		and String(initial_rows[0].get("name", "")) == "Test Chapter"
		and initial_rows[0].get("image", null) is Texture2D
		and initial_rows[0].get("image", null) == CHAPTER_ICON_CH1
		and String(initial_rows[0].get("scene", "")) == ROOM_MENU
		and bool(initial_rows[0].get("unlocked", false))
		and not bool(initial_rows[0].get("placeholder", true))
		and _all_placeholder_rows(initial_rows),
		"ChapterSelectRoom should expose the chapter dictionary and append six empty placeholders")
	_check(panel._heart != null and panel._textures.get("blank") != null
		and panel._textures.get("star") != null and panel._textures.get("empty_star") != null,
		"chapter select should load its heart, placeholder and star frames")
	_check(panel._font_main != null,
		"chapter select should load the main font")
	_check(panel.slot_save_flags() == [true, false, false],
		"chapter-row save stars should read existing SaveService slots")
	_check(panel.alpha < 1.0 and panel.scroll < 0.0 and panel.scroll > -40.0
		and panel._scroll_active,
		"intro should start alpha 0 with the Out-Quad scroll from -40 toward 0")
	_check(not panel._is_valid_selection(2) and not panel._is_valid_selection(7)
		and panel._is_valid_selection(1) and panel._is_valid_selection(8),
		"placeholder rows 2-7 should be invalid selections while Chapter 1 and the bottom row are valid")

	# Obscura's interactable_while_fading default allows moving during the intro.
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 8 and panel.alpha < 1.0,
		"Down during the intro should skip empty placeholders to the bottom row")
	await _ui_tap(UtInput.Up)
	_check(panel.selected_y == 1, "Up should return to Chapter 1")

	# Let the 1 s intro fade and scroll finish.
	for _i : int in range(100):
		await _ticks(1)
		if panel.alpha >= 1.0 and not panel._scroll_active:
			break
	_check(_approx(panel.alpha, 1.0) and _approx(panel.scroll, 0.0)
		and _approx(panel._last_scroll_target, 0.0) and not panel._scroll_active,
		"intro should finish at full alpha with scroll and last target at 0")
	_check(_approx(panel._scroll_target(), 0.0),
		"all seven chapters should keep scroll target at 0 (Obscura 60 * (7 - 7))")

	# Vertical navigation skips the six empty placeholder rows and wraps through the bottom row.
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 8 and panel.selected_x == 1,
		"Down from Chapter 1 should skip placeholders and land on the bottom Quit row")
	await _ui_tap(UtInput.Up)
	_check(panel.selected_y == 1 and panel.selected_x == 1,
		"Up from the bottom row should skip placeholders back to Chapter 1")
	await _ui_tap(UtInput.Up)
	_check(panel.selected_y == 8 and panel.selected_x == 1,
		"Up from Chapter 1 should wrap to the bottom Quit row")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_y == 8 and panel.selected_x == 2,
		"Right on the bottom row should select Options")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x == 2, "Right should clamp on the bottom row at Options")
	await _ui_tap(UtInput.Left)
	_check(panel.selected_y == 8 and panel.selected_x == 1,
		"Left on the bottom row should select Quit")
	await _ui_tap(UtInput.Left)
	_check(panel.selected_y == 8 and panel.selected_x == 1,
		"Left should clamp on the bottom row at Quit")
	await _ui_tap(UtInput.Down)
	_check(panel.selected_y == 1 and panel.selected_x == 1,
		"Down from the bottom row should wrap to Chapter 1")
	await _ui_tap(UtInput.Right)
	_check(panel.selected_y == 1 and panel.selected_x == 1,
		"Right on Chapter 1 should not change the selection")
	await _ui_tap(UtInput.Up)
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Up)
	_check(panel.selected_y == 1 and panel.selected_x == 1,
		"Up from Options on the bottom row should skip placeholders to Chapter 1")

	# Confirm on Chapter 1 opens inline Play / Do Not; Cancel or Do Not returns to SELECT.
	await _ui_tap(UtInput.Confirm)
	_check(panel.state == DrChapterSelect.State.CHAPTER and panel.selected_y == 1
		and panel.selected_x == 1,
		"Confirm on Test Chapter should open inline Play / Do Not on Play")
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Right)
	_check(panel.selected_x == 2, "Right should clamp on Do Not")
	await _ui_tap(UtInput.Left)
	_check(panel.selected_x == 1, "Left should return to Play")
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Confirm)
	_check(panel.state == DrChapterSelect.State.SELECT and panel.selected_x == 1
		and _chapter_selections.is_empty(),
		"Confirm on Do Not should return to SELECT without selecting a chapter")
	await _ui_tap(UtInput.Confirm)
	_check(panel.state == DrChapterSelect.State.CHAPTER, "setup: reopen Play / Do Not")
	await _ui_tap(UtInput.Cancel)
	_check(panel.state == DrChapterSelect.State.SELECT and panel.selected_x == 1,
		"Cancel in Play / Do Not should return to SELECT")

	# Placeholder rows can never be confirmed even if addressed directly.
	for placeholder_y : int in range(2, 8):
		panel.selected_y = placeholder_y
		panel.state = DrChapterSelect.State.SELECT
		await _ui_tap(UtInput.Confirm)
		if panel.state != DrChapterSelect.State.SELECT or not _chapter_selections.is_empty():
			break
	_check(panel.state == DrChapterSelect.State.SELECT and _chapter_selections.is_empty(),
		"Confirm on an empty placeholder row should do nothing")


func _check_options_settings_overlay() -> void:
	var room : ChapterSelectRoom = current_scene as ChapterSelectRoom
	var panel : DrChapterSelect = _panel()
	if room == null or panel == null:
		_check(false, "setup: chapter-select room should still be active")
		return
	_wire_panel(panel)
	panel.state = DrChapterSelect.State.SELECT
	panel.selected_y = 8
	panel.selected_x = 2
	_options_requests = 0
	await _ui_tap(UtInput.Confirm)
	_check(_options_requests == 1 and room.settings_menu != null
		and room.settings_menu.is_open,
		"Confirm on Options should emit options_requested and open SettingsMenu")
	_check(not panel.input_enabled,
		"chapter-select input should be disabled while Options settings are open")
	if room.settings_menu != null:
		await _ticks(3)
		_check(room.settings_menu.selected_option_id() == "volume"
			and room.settings_menu.options().size() == 7,
			"Options should reuse the dedicated SettingsMenu with its seven rows")
		await _ui_tap(UtInput.Cancel)
		# A single Confirm immediately after close should be swallowed by the 2-frame guard and
		# must not reopen Settings on the Options row underneath.
		await _ui_tap(UtInput.Confirm)
		await _ticks(3)
		_check(room.settings_menu == null and _options_requests == 1
			and panel.is_open and panel.input_enabled,
			"closing Options should restore chapter-select input with a guard against the closing Confirm")


func _check_chapter_play_transition() -> void:
	var room : ChapterSelectRoom = current_scene as ChapterSelectRoom
	var panel : DrChapterSelect = _panel()
	if room == null or panel == null:
		_check(false, "setup: chapter-select room should be active for Play transition")
		return
	_wire_panel(panel)
	# Customize the chapter dictionary at runtime (the same property is exported in the scene).
	room.set_chapters({})
	_check(room.chapters.size() == 1
		and String((room.chapters.get("1", {}) as Dictionary).get("name", "")) == "Test Chapter"
		and String((room.chapters.get("1", {}) as Dictionary).get("scene", "")) == ROOM_MENU
		and panel.chapters.size() == 1
		and String(panel.chapter_rows()[0].get("name", "")) == "Test Chapter"
		and String(panel.chapter_rows()[0].get("scene", "")) == ROOM_MENU,
		"an empty chapter dictionary should fall back to the default Test Chapter")
	room.set_chapters({"1": {"name": "No Scene", "image": CHAPTER_ICON_CH1, "scene": ""}})
	var no_scene_row : Dictionary = panel.chapter_rows()[0] as Dictionary
	_check(String(no_scene_row.get("name", "")) == "No Scene"
		and panel._resolved_chapter_scene(no_scene_row) == ROOM_MENU,
		"a chapter with an empty scene should fall back to the default room_menu")
	room.set_chapters({
		"1": {"name": "Custom One", "image": CHAPTER_ICON_CH1, "scene": ROOM_FIXTURE, "saves": true},
		"2": {"name": "Custom Two", "image": CHAPTER_ICON_CH2, "scene": ROOM_MENU},
	})
	var custom_rows : Array[Dictionary] = panel.chapter_rows()
	_check(room.chapters.size() == 2 and panel.chapters.size() == 2
		and custom_rows.size() == 7
		and String(custom_rows[0].get("name", "")) == "Custom One"
		and custom_rows[0].get("image", null) == CHAPTER_ICON_CH1
		and String(custom_rows[0].get("scene", "")) == ROOM_FIXTURE
		and String(custom_rows[1].get("name", "")) == "Custom Two"
		and custom_rows[1].get("image", null) == CHAPTER_ICON_CH2
		and String(custom_rows[1].get("scene", "")) == ROOM_MENU
		and bool(custom_rows[1].get("unlocked", false))
		and bool(custom_rows[2].get("placeholder", false))
		and panel._resolved_chapter_scene(custom_rows[0]) == ROOM_FIXTURE
		and panel._resolved_chapter_scene(custom_rows[1]) == ROOM_MENU,
		"chapter dictionary entries should carry name, icon and per-chapter destination room")
	room.set_chapter_definition("2", {"name": "Second Updated", "image": CHAPTER_ICON_CH2,
		"scene": ROOM_FIXTURE})
	var updated_rows : Array[Dictionary] = panel.chapter_rows()
	_check(room.chapters.size() == 2
		and String(updated_rows[1].get("name", "")) == "Second Updated"
		and updated_rows[1].get("image", null) == CHAPTER_ICON_CH2
		and String(updated_rows[1].get("scene", "")) == ROOM_FIXTURE
		and panel._resolved_chapter_scene(updated_rows[1]) == ROOM_FIXTURE,
		"set_chapter_definition should update one chapter definition and target room")
	room.set_chapters({
		"1": {"name": "Test Chapter", "image": CHAPTER_ICON_CH1, "scene": ROOM_FIXTURE,
			"saves": true, "enter_sound": CHAPTER_ENTER_SOUND},
		"2": {"name": "Second Chapter", "image": CHAPTER_ICON_CH2, "scene": ROOM_MENU},
	})
	_check(String(panel.chapter_rows()[0].get("scene", "")) == ROOM_FIXTURE
		and String(panel.chapter_rows()[1].get("scene", "")) == ROOM_MENU
		and String(panel.chapter_rows()[0].get("enter_sound", "")) == CHAPTER_ENTER_SOUND
		and String(panel.chapter_rows()[1].get("enter_sound", "")) == "",
		"setup: Chapter 1 should point at the custom fixture room with its custom enter sound")
	panel.state = DrChapterSelect.State.SELECT
	panel.selected_y = 1
	panel.selected_x = 1
	_chapter_selections.clear()
	_boot.audio.stop_all_sfx()
	await _ui_tap(UtInput.Confirm)
	_check(panel.state == DrChapterSelect.State.CHAPTER,
		"Confirm on Test Chapter should open Play / Do Not")
	_check(panel.selected_chapter_enter_sound() == CHAPTER_ENTER_SOUND,
		"selected_chapter_enter_sound should read the current chapter's enter_sound")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.audio.sfx_count(CHAPTER_ENTER_SOUND) > 0,
		"entering a chapter with custom enter_sound should play it through AudioService")
	_check(_chapter_selections == [ROOM_FIXTURE]
		and (not is_instance_valid(panel) or not panel.input_enabled),
		"Confirm on Play should emit the customized chapter scene and lock input")
	_check(room.is_fading() and room.chapter_transition != null
		and room.chapter_transition is DrChapterTransition,
		"Confirm on Play should start Obscura's ChapterTransitionEffect")
	_check(not room.is_bgm_playing() and not _boot.audio.is_bgm_playing(0),
		"leaving chapter select for a chapter should stop the chapter-select BGM")
	var effect : DrChapterTransition = room.chapter_transition
	_check(effect != null and effect.get_parent() == _boot.world.ui_layer
		and effect.z_index == 3000 and effect.clock >= 0.0 and effect.clock < 0.1,
		"chapter transition should live on the UI layer at depth 3000 and start near clock 0")
	_check(room.chapter_select == null and _panel() == null,
		"chapter select UI should close immediately behind the transition snapshot")
	var backdrop : ColorRect = _boot.world.ui_layer.get_node_or_null(
		"ChapterSelectBackground") as ColorRect
	_check(backdrop != null and backdrop.color.is_equal_approx(Color.BLACK)
		and backdrop.z_index < effect.z_index,
		"black backdrop should sit behind the shrinking snapshot")
	if effect != null:
		var clock_before : float = effect.clock
		var scale_x_before : float = effect.scale_x()
		var scale_y_before : float = effect.scale_y()
		var alpha_before : float = effect.alpha()
		var rect_before : Rect2 = effect.snapshot_rect()
		_check(_approx(scale_x_before, 1.0 - clock_before, 0.0001)
			and _approx(scale_y_before, 1.0 - clock_before / 3.0, 0.0001)
			and _approx(alpha_before, 1.0 - clock_before, 0.0001),
			"transition should use alpha 1-clock, scale x 1-clock and scale y 1-clock/3")
		_check(_approx(rect_before.position.x, 320.0 - 320.0 * scale_x_before, 0.001)
			and _approx(rect_before.position.y, 0.0, 0.001)
			and _approx(rect_before.size.x, 640.0 * scale_x_before, 0.001)
			and _approx(rect_before.size.y, 480.0 * scale_y_before, 0.001),
			"snapshot should shrink around top-centre (320,0) with the top edge fixed")
		await _ticks(8)
		_check(effect != null and is_instance_valid(effect) and effect.clock > clock_before
			and effect.scale_x() < scale_x_before and effect.scale_y() < scale_y_before
			and effect.alpha() < alpha_before and not effect.is_done,
			"transition clock should advance and shrink/fade the snapshot over time")
	for _i : int in range(160):
		await _ticks(1)
		if room.chapter_transition == null and room.fade_target > 0.99:
			break
	_check(room.chapter_transition == null and room.fade_target > 0.99
		and _approx(room._fade_speed, ChapterSelectRoom.ChapterFadeSpeed, 0.0001)
		and room.is_fading(),
		"after the shrink effect the room should start its 1 s black fade")
	for _i : int in range(240):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE:
			break
	_check(current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE,
		"chapter transition should change to the customized target room after the fade")
	await _ticks(3)
	_check(_boot.world.ui_layer.get_node_or_null("DrChapterSelect") == null,
		"old chapter-select UI should be removed after the transition")
	_check(_boot.world.ui_layer.get_node_or_null("ChapterSelectFade") == null
		and _boot.world.ui_layer.get_node_or_null("ChapterSelectBackground") == null,
		"room_chapter_select backdrop and fade overlay should be cleaned up on exit")


func _check_quit_transition() -> void:
	_clear_inputs()
	_quit_requests = 0
	_quit_calls = 0
	var loaded : MapRoom = await _change_room(ROOM_CHAPTER_SELECT)
	var room : ChapterSelectRoom = loaded as ChapterSelectRoom
	_check(room != null, "setup: chapter-select room should reload for Quit")
	if room == null:
		return
	_check(room.is_bgm_playing(), "reloading chapter select should restart its BGM")
	await _ticks(1)
	var panel : DrChapterSelect = room.chapter_select
	_wire_panel(panel)
	if panel == null:
		_check(false, "setup: chapter-select UI should exist for Quit")
		return
	_check(not room.quit_action.is_valid(),
		"Quit should default to the real SceneTree.quit action when no test hook is set")
	room.quit_action = func() -> void: _quit_calls += 1
	# interactable_while_fading lets us navigate during the intro, but wait briefly for a clean
	# frame state.
	await _ui_tap(UtInput.Up)
	_check(panel.selected_y == 8 and panel.selected_x == 1,
		"Up from Chapter 1 should select Quit")
	await _ui_tap(UtInput.Confirm)
	_check(_quit_requests == 1 and not panel.input_enabled,
		"Confirm on Quit should emit quit_requested and lock chapter-select input")
	_check(room.is_fading() and _approx(room.fade_target, 1.0)
		and _approx(room._fade_speed, ChapterSelectRoom.QuitFadeSpeed, 0.0001),
		"Quit should start its 0.5 s black fade-out")
	for _i : int in range(120):
		await _ticks(1)
		if _quit_calls > 0:
			break
	_check(_quit_calls == 1,
		"Quit should call the game exit action after the fade completes")
	_check(not room.is_bgm_playing() and not _boot.audio.is_bgm_playing(0),
		"Quit should stop the chapter-select BGM before exiting")
	_check(current_scene == room and room.is_inside_tree(),
		"Quit should not return to room_menu or switch scenes before exiting")
	_check(_boot.world.ui_layer.get_node_or_null("DrChapterSelect") == null,
		"Quit should remove the chapter-select UI before exiting")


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
			if child is DrChapterSelect or child is SettingsMenu or child is ColorRect:
				child.queue_free()
	await _ticks(4)
	if _boot != null and _boot.save != null:
		_boot.save.save_root_path = _original_save_root
	_remove_dir_recursive(_test_save_root)
