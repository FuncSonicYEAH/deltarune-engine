class_name MainMenuFileSelect
extends UiScreen
## Deltarune main-menu file select screen, ported from Kristal MainMenuFileSelect and FileButton
## (src/engine/menu/mainmenufileselect.lua, objects/filebutton.lua).
##
## Opened by the main menu's Continue entry. Shows the original three DR file cards with name,
## playtime and area, the Copy / Erase / Back row, inline Continue/Start and overwrite/erase
## confirmations, and the heart cursor. It is separate from the dark-world SaveMenu (UiSave).

enum ScreenState { SELECT, COPY, ERASE }

const FileCount : int = 3
const CardX : float = 110.0
const CardY0 : float = 110.0
const CardStepY : float = 90.0
const CardWidth : float = 422.0
const CardHeight : float = 78.0

const TitlePosition : Vector2 = Vector2(80.0, 60.0)
const CopyPosition : Vector2 = Vector2(108.0, 380.0)
const ErasePosition : Vector2 = Vector2(280.0, 380.0)
const BackPosition : Vector2 = Vector2(468.0, 380.0)
const SettingsCenterX : float = 320.0
const SettingsRowY : float = 420.0
const CancelPosition : Vector2 = Vector2(110.0, 380.0)
const BottomHeartX : Array[float] = [89.0, 259.0, 449.0]
const BottomHeartY : float = 399.0
const SettingsHeartY : float = 439.0
const ChoiceHeartY : float = 61.0
const ChoiceHeartLocalX : Array[float] = [49.0, 229.0]

const TextWhite : Color = Color(1.0, 1.0, 1.0, 1.0)
const TextDim : Color = Color(0.6, 0.6, 0.7, 1.0)
const TextShadow : Color = Color(0.0, 0.0, 0.0, 1.0)
const CopiedColor : Color = Color(1.0, 1.0, 0.5, 1.0)
const EraseConfirmColor : Color = Color(1.0, 0.0, 0.0, 1.0)
const SoulColor : Color = Color(1.0, 0.0, 0.0, 1.0)
const CardFill : Color = Color(0.0, 0.0, 0.0, 0.5)

const HeartPath : String = "res://assets/dr/sprites/player/heart_menu.png"
## Save/load file-select screen BGM (shared menu loop).
const BackgroundMusicPath : String = "res://assets/dr/audio/mod_menu.ogg"
## Saved room/area line size. The user-facing DR file card needs it at least as large as the
## main name/time text (the reference subfont was 16 px and read too small in this template).
const FileMetaFontSize : int = 32

signal loaded(slot: String)
signal new_game_requested(slot: String)
## Emitted instead of loading immediately when defer_external_actions is true; the owning room
## fades out first and then calls perform_load(index).
signal load_requested(index: int)
## Emitted instead of close() when root Back/Cancel is pressed and close_on_cancel is false
## (the standalone main-menu room then returns to the chapter-select room).
signal back_requested
## Emitted by the Settings bottom-row entry; MainMenuRoom opens the dedicated SettingsMenu and
## pauses file-select input until that screen closes.
signal settings_requested

## Current top-level operation (SELECT / COPY / ERASE) - exposed for tests.
var screen_state : int = ScreenState.SELECT
## Bottom-row x selection (1..3) and file/row y selection (1..5; 4=actions, 5=Settings).
var selected_x : int = 1
var selected_y : int = 1
## True for direct/test opens (Back closes the panel); the main-menu room sets this false and
## handles back_requested itself.
var close_on_cancel : bool = true
## Standalone MainMenuRoom sets this true so Start/Load can fade out before changing screen.
var defer_external_actions : bool = false
## False during MainMenuRoom fade transitions so input is ignored while the overlay animates.
var input_enabled : bool = true
## Frames to ignore after returning from an overlay (prevents the closing Confirm being reused).
var skip_input_frames : int = 0
## Alpha of the file-select foreground only (cards/title/heart); the background child is untouched.
var content_alpha : float = 1.0
## Inline confirmation currently open on a file card (-1 = none).
var focused_file : int = -1
var focused_prompt : String = ""
var focused_choices : Array[String] = []
## 0-based choice inside focused_choices.
var selected_choice : int = 0
## Source file index for COPY, or -1.
var copied_file : int = -1
## ERASE confirmation stage (1 = first confirmation, 2 = "Really erase it?").
var erase_stage : int = 1
## Temporary title message shown for three seconds (copy/erase results).
var result_text : String = ""

## Ported Kristal main-menu animated background (created as a behind-parent child of the view).
var background : DrMainMenuBackground = null

var _result_timer : float = 0.0
var _closed : bool = false
var _bgm_started : bool = false
var _bgm_previous : String = ""
var _files : Array[Dictionary] = []
var _heart_position : Vector2 = Vector2.ZERO
var _heart_initialized : bool = false
var _initial_selected_y : int = 1
var _initial_bg_sine : float = 0.0
var _initial_bg_alpha : float = 0.0

static var _fontCache : Font = null
static var _heartCache : Texture2D = null

var _font : Font = null
var _heart : Texture2D = null


## True while the screen is alive.
var is_open : bool:
	get:
		return not _closed and is_inside_tree()


## Opens the main-menu file select above the menu. Returns the existing panel when already open.
static func open(boot_ : GameBootstrap = null, initial_y : int = 1,
		initial_content_alpha : float = 1.0, bg_sine : float = 0.0,
		bg_alpha : float = 0.0) -> MainMenuFileSelect:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null:
		return null
	var existing : MainMenuFileSelect = boot_.world.ui_layer.get_node_or_null(
		"MainMenuFileSelect") as MainMenuFileSelect
	if existing != null and is_instance_valid(existing):
		if existing.is_open:
			return existing
		existing.name = "MainMenuFileSelectClosing"
	var panel : MainMenuFileSelect = MainMenuFileSelect.new()
	panel.name = "MainMenuFileSelect"
	panel._initial_selected_y = clampi(initial_y, 1, 4)
	panel._initial_bg_sine = bg_sine
	panel._initial_bg_alpha = bg_alpha
	# Set before add_child so the first rendered frame already has the intended alpha and
	# background state (prevents a one-frame full-opacity/black flash on re-entry).
	panel.content_alpha = clampf(initial_content_alpha, 0.0, 1.0)
	boot_.world.ui_layer.add_child(panel)
	return panel


func _on_init() -> void:
	_ensure_assets()
	_refresh_files()
	selected_y = clampi(_initial_selected_y, 1, 4)
	if _view != null and is_instance_valid(_view):
		# Apply the initial foreground alpha before the first draw, not only in _process.
		_view.self_modulate = Color(1.0, 1.0, 1.0, content_alpha)
	if _view != null and is_instance_valid(_view) and background == null:
		background = DrMainMenuBackground.new()
		background.name = "Background"
		background.show_behind_parent = true
		background.z_index = -1
		_view.add_child(background)
		if _initial_bg_sine > 0.0 or _initial_bg_alpha > 0.0:
			background.set_time_state(_initial_bg_sine, _initial_bg_alpha)
	heart_target()
	_start_bgm()


func _on_update(delta : float) -> void:
	if _closed:
		return
	if _view != null and is_instance_valid(_view):
		_view.self_modulate = Color(1.0, 1.0, 1.0, content_alpha)
	if _result_timer > 0.0:
		_result_timer = maxf(0.0, _result_timer - delta)
		if _result_timer <= 0.0:
			result_text = ""
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.input == null:
		return
	if skip_input_frames > 0:
		skip_input_frames -= 1
	elif input_enabled:
		var input : InputService = boot_.input
		if focused_file >= 0:
			_update_focused(input)
		else:
			match screen_state:
				ScreenState.SELECT:
					_update_select(input)
				ScreenState.COPY:
					_update_copy(input)
				ScreenState.ERASE:
					_update_erase(input)
	_update_heart_cursor(delta)


# ---------------------------------------------------------------------------------------
# Public state / accessors (used by tests and tooling)
# ---------------------------------------------------------------------------------------

func file_count() -> int:
	return _files.size()


func file_has_save(index : int) -> bool:
	return index >= 0 and index < _files.size() and bool(_files[index].get("has_save", false))


func file_data(index : int) -> Dictionary:
	if index < 0 or index >= _files.size():
		return {}
	return (_files[index] as Dictionary).duplicate(true)


func selected_slot_key() -> String:
	if selected_y >= 1 and selected_y <= FileCount:
		return SaveService.slot_key(selected_y - 1)
	return ""


## Current (eased) heart cursor centre.
func heart_position() -> Vector2:
	return _heart_position


## Target heart cursor centre for the current selection/focus.
func heart_target() -> Vector2:
	var target : Vector2 = _target_heart_center()
	if not _heart_initialized:
		_heart_position = target
		_heart_initialized = true
	return target


func _start_bgm() -> void:
	if _bgm_started:
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null or not ResourceLoader.exists(BackgroundMusicPath):
		return
	_bgm_previous = boot_.audio.get_bgm(0) if boot_.audio.is_bgm_playing(0) else ""
	_bgm_started = true
	if boot_.audio.is_bgm_playing(0) and boot_.audio.get_bgm(0) == BackgroundMusicPath:
		return
	boot_.audio.stop_bgm(0)
	boot_.audio.play_bgm(0, BackgroundMusicPath, true)


func _stop_bgm() -> void:
	if not _bgm_started:
		return
	_bgm_started = false
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null:
		return
	if not (boot_.audio.is_bgm_playing(0) and boot_.audio.get_bgm(0) == BackgroundMusicPath):
		return
	if not _bgm_previous.is_empty() and _bgm_previous != BackgroundMusicPath:
		boot_.audio.play_bgm(0, _bgm_previous, true)
	else:
		boot_.audio.stop_bgm(0)


## True while the file-select BGM is the active slot-0 track.
func is_bgm_playing() -> bool:
	var boot_ : GameBootstrap = boot
	return _bgm_started and boot_ != null and boot_.audio != null \
		and boot_.audio.is_bgm_playing(0) and boot_.audio.get_bgm(0) == BackgroundMusicPath


func _exit_tree() -> void:
	_stop_bgm()
	super._exit_tree()


func close() -> void:
	if _closed:
		return
	_closed = true
	queue_free()


# ---------------------------------------------------------------------------------------
# Input (Kristal MainMenuFileSelect:onKeyPressed)
# ---------------------------------------------------------------------------------------

func _update_select(input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_request_back()
		return
	if input.is_pressed(UtInput.Confirm):
		_play("snd_menu_confirm")
		if selected_y <= FileCount:
			_focus_file(selected_y - 1, "", [])
		elif selected_y == 5:
			settings_requested.emit()
		elif selected_x == 1:
			screen_state = ScreenState.COPY
			selected_x = 1
			selected_y = 1
			copied_file = -1
		elif selected_x == 2:
			screen_state = ScreenState.ERASE
			selected_x = 1
			selected_y = 1
			erase_stage = 1
		else:
			_request_back()
		return
	_navigate_grid(input, true)


func _update_copy(input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_play("snd_menu_cancel")
		if copied_file >= 0:
			selected_y = copied_file + 1
			copied_file = -1
		else:
			screen_state = ScreenState.SELECT
			selected_x = 1
			selected_y = 4
		return
	if input.is_pressed(UtInput.Confirm):
		if selected_y <= FileCount:
			if copied_file < 0:
				if file_has_save(selected_y - 1):
					_play("snd_menu_confirm")
					copied_file = selected_y - 1
					selected_y = 1
				else:
					_play("snd_menu_cancel")
					_set_result(_tr("ui.file_select.cant_copy", "It can't be copied."))
				return
			var target_index : int = selected_y - 1
			if target_index == copied_file:
				_play("snd_menu_cancel")
				_set_result(_tr("ui.file_select.copy_same", "You can't copy there."))
				return
			if file_has_save(target_index):
				_play("snd_menu_confirm")
				var overwrite_choices : Array[String] = [
					_tr("ui.file_select.yes", "Yes"), _tr("ui.file_select.no", "No")]
				_focus_file(target_index, _tr("ui.file_select.copy_over", "Copy over this file?"),
					overwrite_choices)
				return
			_play("snd_menu_confirm")
			_copy_file(copied_file, target_index)
			copied_file = -1
			screen_state = ScreenState.SELECT
			selected_x = 1
			selected_y = 4
			return
		_play("snd_menu_confirm")
		copied_file = -1
		screen_state = ScreenState.SELECT
		selected_x = 1
		selected_y = 4
		return
	_navigate_copy_erase(input)


func _update_erase(input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_play("snd_menu_cancel")
		screen_state = ScreenState.SELECT
		selected_x = 2
		selected_y = 4
		return
	if input.is_pressed(UtInput.Confirm):
		if selected_y <= FileCount:
			if file_has_save(selected_y - 1):
				_play("snd_menu_confirm")
				var erase_choices : Array[String] = [
					_tr("ui.file_select.yes", "Yes"), _tr("ui.file_select.no", "No")]
				_focus_file(selected_y - 1, _tr("ui.file_select.erase_this", "Erase this file?"),
					erase_choices)
				erase_stage = 1
			else:
				_play("snd_menu_cancel")
				_set_result(_tr("ui.file_select.nothing_erase", "There's nothing to erase."))
			return
		_play("snd_menu_confirm")
		screen_state = ScreenState.SELECT
		selected_x = 2
		selected_y = 4
		return
	_navigate_copy_erase(input)


func _request_back() -> void:
	_play("snd_menu_cancel")
	if close_on_cancel:
		close()
	else:
		back_requested.emit()


func _navigate_grid(input : InputService, allow_bottom_x : bool) -> void:
	var old_x : int = selected_x
	var old_y : int = selected_y
	if input.is_pressed(UtInput.Up):
		selected_y = maxi(1, selected_y - 1)
	if input.is_pressed(UtInput.Down):
		selected_y = mini(5, selected_y + 1)
	if input.is_pressed(UtInput.Left) and allow_bottom_x and selected_y == 4:
		selected_x = maxi(1, selected_x - 1)
	if input.is_pressed(UtInput.Right) and allow_bottom_x and selected_y == 4:
		selected_x = mini(3, selected_x + 1)
	if selected_y <= FileCount or selected_y == 5:
		selected_x = 1
	elif allow_bottom_x:
		selected_x = clampi(selected_x, 1, 3)
	else:
		selected_x = 1
	if old_x != selected_x or old_y != selected_y:
		_play("snd_menu_switch")


func _navigate_copy_erase(input : InputService) -> void:
	var old_y : int = selected_y
	if input.is_pressed(UtInput.Up):
		selected_y = maxi(1, selected_y - 1)
	if input.is_pressed(UtInput.Down):
		selected_y = mini(4, selected_y + 1)
	selected_x = 1
	if old_y != selected_y:
		_play("snd_menu_switch")


func _update_focused(input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_play("snd_menu_cancel")
		_cancel_focused()
		return
	if input.is_pressed(UtInput.Left) and selected_choice > 0:
		selected_choice -= 1
		_play("snd_menu_switch")
		return
	if input.is_pressed(UtInput.Right) and selected_choice < focused_choices.size() - 1:
		selected_choice += 1
		_play("snd_menu_switch")
		return
	if not input.is_pressed(UtInput.Confirm):
		return
	match screen_state:
		ScreenState.SELECT:
			_play("snd_menu_confirm")
			if selected_choice == 0:
				var index : int = focused_file
				_clear_focus()
				if index >= 0 and file_has_save(index):
					load_file(index)
				elif index >= 0:
					_request_new_game(index)
			else:
				_clear_focus()
		ScreenState.ERASE:
			_handle_erase_confirm()
		ScreenState.COPY:
			_handle_copy_confirm()


func _handle_erase_confirm() -> void:
	if selected_choice == 0 and erase_stage == 1:
		_play("snd_menu_confirm")
		_play("snd_menu_switch")
		erase_stage = 2
		focused_prompt = _tr("ui.file_select.erase_really", "Really erase it?")
		var really_choices : Array[String] = [
			_tr("ui.file_select.yes_exclaim", "Yes!"), _tr("ui.file_select.no", "No")]
		focused_choices = really_choices
		selected_choice = 0
		return
	if selected_choice == 0 and erase_stage == 2:
		_play("snd_menu_confirm")
		var index : int = focused_file
		if index >= 0 and boot != null and boot.save != null:
			boot.save.erase_slot(SaveService.slot_key(index))
		_refresh_files()
		_set_result(_tr("ui.file_select.erase_complete", "Erase complete."))
		_clear_focus()
		screen_state = ScreenState.SELECT
		selected_x = 2
		selected_y = 4
		erase_stage = 1
		return
	_play("snd_menu_confirm")
	_clear_focus()
	screen_state = ScreenState.SELECT
	selected_x = 2
	selected_y = 4
	erase_stage = 1


func _handle_copy_confirm() -> void:
	if selected_choice == 0:
		_play("snd_menu_confirm")
		var target_index : int = focused_file
		if copied_file >= 0 and target_index >= 0:
			_copy_file(copied_file, target_index)
		copied_file = -1
		_clear_focus()
		screen_state = ScreenState.SELECT
		selected_x = 1
		selected_y = 4
		return
	_play("snd_menu_confirm")
	copied_file = -1
	_clear_focus()
	screen_state = ScreenState.SELECT
	selected_x = 1
	selected_y = 4


func _focus_file(index : int, prompt : String, choices : Array[String]) -> void:
	focused_file = index
	focused_prompt = prompt
	var resolved : Array[String] = []
	if not choices.is_empty():
		for choice : String in choices:
			resolved.append(choice)
	else:
		resolved.append(_tr("ui.file_select.continue", "Continue") if file_has_save(index)
			else _tr("ui.file_select.start", "Start"))
		resolved.append(_tr("ui.file_select.back", "Back"))
	focused_choices = resolved
	selected_choice = 0


func _cancel_focused() -> void:
	if screen_state == ScreenState.COPY and copied_file >= 0:
		selected_y = copied_file + 1
		copied_file = -1
	elif screen_state == ScreenState.ERASE:
		erase_stage = 1
	_clear_focus()


func _clear_focus() -> void:
	focused_file = -1
	focused_prompt = ""
	focused_choices.clear()
	selected_choice = 0


func _copy_file(source_index : int, target_index : int) -> void:
	if boot == null or boot.save == null:
		return
	var source_key : String = SaveService.slot_key(source_index)
	var target_key : String = SaveService.slot_key(target_index)
	if boot.save.copy_slot(source_key, target_key):
		_refresh_files()
		_set_result(_tr("ui.file_select.copy_complete", "Copy complete."))
	else:
		_set_result(_tr("ui.file_select.cant_copy", "It can't be copied."))


func _set_result(text : String) -> void:
	result_text = text
	_result_timer = 3.0


# ---------------------------------------------------------------------------------------
# Load / new game
# ---------------------------------------------------------------------------------------

## Loads an occupied file and changes to its saved room. Returns true on success.
func load_file(index : int) -> bool:
	if boot == null or boot.save == null or index < 0 or index >= FileCount:
		return false
	var key : String = SaveService.slot_key(index)
	if not boot.save.has_save(key):
		_play("snd_menu_cancel")
		return false
	if defer_external_actions:
		_play("snd_menu_confirm")
		load_requested.emit(index)
		return true
	return perform_load(index)


## Performs the actual load/room change (the owning room calls this after its fade-out).
func perform_load(index : int) -> bool:
	if boot == null or boot.save == null or index < 0 or index >= FileCount:
		return false
	var key : String = SaveService.slot_key(index)
	if not boot.save.has_save(key):
		_play("snd_menu_cancel")
		return false
	if not UiPersistence.load_game(boot, key):
		push_warning("MainMenuFileSelect: failed to load slot \"%s\"" % key)
		_play("snd_menu_cancel")
		return false
	var scene_path : String = UiPersistence.room_scene_path(boot)
	if scene_path.is_empty():
		var message : String = Menu.unexisting_room_message(
			boot.save.static_general.get_string(Flags.StaticRoom, ""))
		push_error(message)
		if DisplayServer.get_name().to_lower() != "headless":
			OS.alert(message, "ERROR")
		_play("snd_menu_cancel")
		return false
	_play("snd_menu_confirm")
	close()
	loaded.emit(key)
	boot.world.change_room(scene_path)
	return true


func _request_new_game(index : int) -> void:
	var key : String = SaveService.slot_key(index)
	_play("snd_menu_confirm")
	if defer_external_actions:
		new_game_requested.emit(key)
		return
	close()
	new_game_requested.emit(key)


# ---------------------------------------------------------------------------------------
# File data
# ---------------------------------------------------------------------------------------

func _refresh_files() -> void:
	_files.clear()
	for index : int in range(FileCount):
		var key : String = SaveService.slot_key(index)
		var exists : bool = boot != null and boot.save != null and boot.save.has_save(key)
		var data : Dictionary = {
			"id": index + 1,
			"key": key,
			"has_save": exists,
			"name": "[EMPTY]",
			"time": 0,
			"time_text": "--:--",
			"area": "------------",
		}
		if exists:
			var info : SaveZone = boot.save.read_slot_info(key)
			var room : String = info.get_string(Flags.InfoRoom, "")
			data["name"] = info.get_string(Flags.InfoName, "???")
			data["time"] = info.get_int(Flags.InfoTime, 0)
			data["time_text"] = UiPersistence.format_play_time(int(data["time"]))
			data["area"] = "------------" if room.is_empty() \
				else UiPersistence.room_display_name(room)
		_files.append(data)


# ---------------------------------------------------------------------------------------
# Drawing (Kristal MainMenuFileSelect:draw / FileButton:draw)
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	_ensure_assets()
	# Kristal MainMenuFileSelect always draws the screen-space title/bottom row/cards. The main
	# menu background stays visible underneath because Menu keeps drawing spr_bg_area_1.
	var title : String = _title_text()
	_draw_text_shadow(view, _font, TitlePosition, title, TextWhite, 32)
	_draw_bottom_row(view)
	for index : int in range(FileCount):
		_draw_file_card(view, index, CardX, CardY0 + CardStepY * float(index))
	_draw_heart(view, _heart_position)


func _title_text() -> String:
	if not result_text.is_empty():
		return result_text
	match screen_state:
		ScreenState.COPY:
			if copied_file < 0:
				return _tr("ui.file_select.copy_title", "Choose a file to copy.")
			if focused_file < 0:
				return _tr("ui.file_select.copy_target_title", "Choose a file to copy to.")
			return _tr("ui.file_select.copy_overwrite_title", "The file will be overwritten.")
		ScreenState.ERASE:
			return _tr("ui.file_select.erase_title", "Choose a file to erase.")
		_:
			return _tr("ui.file_select.title", "Please select a file.")


func _draw_bottom_row(view : UiView) -> void:
	if screen_state == ScreenState.SELECT:
		var labels : Array[String] = [
			_tr("ui.file_select.copy", "Copy"),
			_tr("ui.file_select.erase", "Erase"),
			_tr("ui.file_select.back", "Back"),
		]
		var positions : Array[Vector2] = [CopyPosition, ErasePosition, BackPosition]
		for i : int in range(3):
			var selected : bool = selected_y == 4 and selected_x == i + 1
			_draw_text_shadow(view, _font, positions[i], labels[i],
				TextWhite if selected else TextDim, 32)
		_draw_text_shadow_centered(view, _font, SettingsCenterX, SettingsRowY,
			_tr("ui.file_select.settings", "Settings"),
			TextWhite if selected_y == 5 else TextDim, 32)
		return
	var cancel_selected : bool = selected_y == 4 and selected_x == 1
	_draw_text_shadow(view, _font, CancelPosition, _tr("ui.file_select.cancel", "Cancel"),
		TextWhite if cancel_selected else TextDim, 32)


func _draw_file_card(view : UiView, index : int, x : float, y : float) -> void:
	var card_rect : Rect2 = Rect2(x, y, CardWidth, CardHeight)
	var is_selected : bool = selected_y == index + 1 or focused_file == index
	var color : Color = TextDim
	if copied_file == index:
		color = CopiedColor if is_selected else Color(0.6, 0.6, 0.35, 1.0)
	elif focused_file == index and screen_state == ScreenState.ERASE and erase_stage == 2:
		color = EraseConfirmColor
	elif is_selected:
		color = TextWhite

	view.draw_rect(card_rect, CardFill, true)
	_draw_menu_rectangle(view, x, y, CardWidth, CardHeight, color)

	var data : Dictionary = _files[index] if index < _files.size() else {}
	var has_save : bool = bool(data.get("has_save", false))
	var file_name : String = str(data.get("name", "[EMPTY]"))
	var time_text : String = str(data.get("time_text", "--:--"))
	var area : String = str(data.get("area", "------------"))

	if focused_file == index and not focused_prompt.is_empty():
		_draw_text_shadow(view, _font, Vector2(x + 50.0, y + 10.0), focused_prompt, color, 32)
	else:
		_draw_text_shadow(view, _font, Vector2(x + 50.0, y + 10.0), file_name, color, 32)
		var time_width : float = _text_width(_font, time_text, 32)
		var time_x : float = x + CardWidth - 64.0 - time_width
		_draw_text_shadow(view, _font, Vector2(time_x, y + 10.0), time_text, color, 32)

	if focused_file == index:
		for i : int in range(mini(2, focused_choices.size())):
			var choice_x : float = x + (70.0 if i == 0 else 250.0)
			var choice_color : Color = TextWhite if selected_choice == i else TextDim
			_draw_text_shadow(view, _font, Vector2(choice_x, y + 44.0), focused_choices[i],
				choice_color, 32)
	else:
		_draw_text_shadow(view, _font, Vector2(x + 50.0, y + 44.0), area, color,
			FileMetaFontSize)


func _draw_menu_rectangle(view : UiView, x : float, y : float, width : float,
		height : float, color : Color) -> void:
	# Draw.drawMenuRectangle: four nested one-pixel outlines recreating DR's menu box border.
	view.draw_rect(Rect2(x, y, width + 1.0, height + 1.0), color, false, 1.0)
	view.draw_rect(Rect2(x - 1.0, y - 1.0, width + 3.0, height + 3.0), color, false, 1.0)
	view.draw_rect(Rect2(x - 2.0, y - 2.0, width + 5.0, height + 5.0), color, false, 1.0)
	view.draw_rect(Rect2(x - 3.0, y - 3.0, width + 7.0, height + 7.0), color, false, 1.0)


func _update_heart_cursor(delta : float) -> void:
	var target : Vector2 = _target_heart_center()
	if not _heart_initialized:
		_heart_position = target
		_heart_initialized = true
		return
	var dt_mult : float = delta * DrMainMenuBackground.REFERENCE_HZ
	var diff_x : float = target.x - _heart_position.x
	var diff_y : float = target.y - _heart_position.y
	if absf(diff_x) <= 2.0:
		_heart_position.x = target.x
	else:
		_heart_position.x += (diff_x * 0.5) * dt_mult
	if absf(diff_y) <= 2.0:
		_heart_position.y = target.y
	else:
		_heart_position.y += (diff_y * 0.5) * dt_mult


func _target_heart_center() -> Vector2:
	if focused_file >= 0:
		var card_y : float = CardY0 + CardStepY * float(focused_file)
		return Vector2(CardX + ChoiceHeartLocalX[clampi(selected_choice, 0, 1)],
			card_y + ChoiceHeartY)
	if selected_y >= 1 and selected_y <= FileCount:
		return Vector2(CardX + 29.0, CardY0 + CardStepY * float(selected_y - 1) + 43.0)
	if selected_y == 5:
		var settings_width : float = _text_width(_font,
			_tr("ui.file_select.settings", "Settings"), 32)
		return Vector2(SettingsCenterX - settings_width * 0.5 - 19.0, SettingsHeartY)
	return Vector2(BottomHeartX[clampi(selected_x - 1, 0, 2)], BottomHeartY)


func _draw_heart(view : UiView, center : Vector2) -> void:
	if _heart == null:
		return
	var size : Vector2 = _heart.get_size() * 2.0
	view.draw_texture_rect(_heart, Rect2(center - size * 0.5, size), false, SoulColor)


func _draw_text_shadow_centered(view : UiView, font : Font, center_x : float, y : float,
		text : String, color : Color, size : int) -> void:
	var width : float = _text_width(font, text, size)
	_draw_text_shadow(view, font, Vector2(center_x - width * 0.5, y), text, color, size)


func _draw_text_shadow(view : UiView, font : Font, position_ : Vector2, text : String,
		color : Color, size : int) -> void:
	if text.is_empty() or font == null:
		return
	_draw_text(view, font, position_ + Vector2(2.0, 2.0), text, TextShadow, size)
	_draw_text(view, font, position_, text, color, size)


func _draw_text(view : UiView, font : Font, position_ : Vector2, text : String,
		color : Color, size : int) -> void:
	var baseline : Vector2 = Vector2(position_.x, position_.y + font.get_ascent(size))
	view.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_width(font : Font, text : String, size : int) -> float:
	if font == null or text.is_empty():
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


func _ensure_assets() -> void:
	if _fontCache == null:
		_fontCache = DrBattleAssets.font(&"main")
	if _heartCache == null and ResourceLoader.exists(HeartPath):
		_heartCache = load(HeartPath) as Texture2D
	_font = _fontCache
	_heart = _heartCache


func _tr(key : String, fallback : String) -> String:
	if boot != null and boot.lang != null:
		return boot.lang.get_string(key, fallback)
	return fallback


func _play(sound_name : String) -> void:
	if boot != null and boot.audio != null:
		boot.audio.play_sound(sound_name)
