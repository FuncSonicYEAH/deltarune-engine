class_name UiSave
extends UiScreen
## Deltarune dark-world multi-file save screen rewritten against Kristal's SaveMenu
## (src/engine/game/world/ui/savemenu.lua).
##
## Opened from save points / legacy CharSave ([method open]); the main-menu Continue load screen is
## the separate original DR MainMenuFileSelect, not this dark-world UI.
## - WAITING (-1): waits for the save-point dialog to close;
## - MAIN (0): compact UIBox(124,130,391,154) with the current save preview and heart cursor.
##   Dark world shows Save / Return / Storage / Recruits (Storage opens DarkStorageMenu when
##   storage is enabled; Recruits stays gray). Light world matches Kristal's LightSaveMenu:
##   Save / Return / Return to Title only (no Storage/Recruits text) plus a quit confirmation;
## - SAVE (1): full-screen 0.8 black overlay, UIBox header (92,44,457,42) with the current game
##   preview and UIBox list (92,156,457,258) with files 1..3 + Return, divider strips and the
##   heart cursor; Confirm on an empty file or the active save writes directly, Confirm on a
##   different occupied file opens OVERWRITE;
## - SAVED (2): header shows the written file in yellow, the saved row reads "File Saved", other
##   rows are dimmed to world_save_other, list height shrinks to 210, any input closes;
## - OVERWRITE (3): the SAVE screen stays behind a second 0.8 overlay + UIBox(42,132,557,217)
##   with "Overwrite Slot N?", the old file preview (white), the current game preview (yellow)
##   and Save / Return with the heart cursor.
const StateWaiting : int = -1
const StateMain : int = 0
const StateSave : int = 1
const StateSaved : int = 2
const StateOverwrite : int = 3
const StateQuit : int = 4
const StateQuitting : int = 5

const SlotCount : int = 3
## 0-based Return row index (selected_y 4); compatibility helper for list navigation/tests.
const ReturnRow : int = 3

## Kristal SaveMenu layout in 640x480 screen coordinates. UIBox arguments are the inner fill;
## draw_dr_box takes the outer rectangle, i.e. inner.grow(32) for the 32 px DR border.
const MainBoxInner : Rect2 = Rect2(124.0, 130.0, 391.0, 154.0)
const SaveHeaderInner : Rect2 = Rect2(92.0, 44.0, 457.0, 42.0)
const SaveListInner : Rect2 = Rect2(92.0, 156.0, 457.0, 258.0)
const SaveListSavedHeight : float = 210.0
const OverwriteBoxInner : Rect2 = Rect2(42.0, 132.0, 557.0, 217.0)
const BoxBorder : float = 32.0

const PanelWidth : float = 493.0
const HeaderX : float = 74.0
const HeaderY : float = 26.0
const RowY : Array[float] = [138.0, 222.0, 306.0]
const DividerY : Array[float] = [208.0, 292.0, 376.0]
const DividerHeight : float = 32.0
const ReturnTextPosition : Vector2 = Vector2(278.0, 394.0)
const ReturnHeartPosition : Vector2 = Vector2(236.0, 402.0)

const MainNamePosition : Vector2 = Vector2(120.0, 120.0)
const MainLvPosition : Vector2 = Vector2(352.0, 120.0)
const MainTimeRightX : float = 522.0
const MainRoomCenterX : float = 319.5
const MainRoomY : float = 170.0
const MainSavePosition : Vector2 = Vector2(170.0, 220.0)
const MainReturnPosition : Vector2 = Vector2(350.0, 220.0)
const MainStoragePosition : Vector2 = Vector2(170.0, 260.0)
const MainRecruitsPosition : Vector2 = Vector2(350.0, 260.0)
const MainReturnTitlePosition : Vector2 = Vector2(170.0, 260.0)
const MainHeartX : Array[float] = [142.0, 322.0]
const MainHeartY : Array[float] = [228.0, 270.0]
const QuitPromptPosition : Vector2 = Vector2(170.0, 130.0)
const QuitYesPosition : Vector2 = Vector2(170.0, 260.0)
const QuitNoPosition : Vector2 = Vector2(350.0, 260.0)

const OverwriteTitlePosition : Vector2 = Vector2(320.0, 123.0)
const OverwriteLineWidth : float = 478.0
const OverwriteOldPosition : Vector2 = Vector2(80.0, 165.0)
const OverwriteNewPosition : Vector2 = Vector2(80.0, 235.0)
const OverwriteSavePosition : Vector2 = Vector2(170.0, 324.0)
const OverwriteReturnPosition : Vector2 = Vector2(350.0, 324.0)
const OverwriteSaveHeart : Vector2 = Vector2(142.0, 332.0)
const OverwriteReturnHeart : Vector2 = Vector2(322.0, 332.0)

const OverlayColor : Color = Color(0.0, 0.0, 0.0, 0.8)
const TextColor : Color = Color(1.0, 1.0, 1.0, 1.0)
const SelectedColor : Color = Color(1.0, 1.0, 0.0, 1.0)
const GrayColor : Color = Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1.0)
const SaveOtherColor : Color = Color(68.0 / 255.0, 68.0 / 255.0, 68.0 / 255.0, 1.0)
const SoulColor : Color = Color(1.0, 0.0, 0.0, 1.0)

const BackgroundMusicPath : String = "res://assets/dr/audio/mod_menu.ogg"
const FontPath : String = "res://assets/dr/fonts/main.ttf"
const HeartPath : String = "res://assets/dr/sprites/player/heart.png"
const DividerPath : String = "res://assets/dr/sprites/ui/box/dark/top.png"
const FontSize : int = 32

## Selected / target save slot key ("0".."2"), exposed for compatibility/tests.
var slot : String = SaveService.DefaultSlot
## Optional test hook replacing the actual return-to-title call from the light menu.
var return_to_title_action : Callable = Callable()

var _state : int = StateWaiting
var _light_world : bool = false
var _selected_x : int = 1
var _selected_y : int = 1
var _saved_file : int = 0
var _slot_has_save : Array[bool] = []
var _slot_infos : Array[SaveZone] = []
var _closed : bool = false
var _bgm_started : bool = false
var _bgm_previous : String = ""

var _font : Font = null
var _heart_texture : Texture2D = null
var _divider_texture : Texture2D = null
## Shared across SaveMenu openings so reopening the panel does not reload its assets.
static var _font_cache : Font = null
static var _heart_cache : Texture2D = null
static var _divider_cache : Texture2D = null


## Raised after a save file has been written.
signal saved()

# ---------------------------------------------------------------------------------------
# Public state / accessors (used by tests and tooling)
# ---------------------------------------------------------------------------------------

## Current SaveMenu state (State* constants).
func state() -> int:
	return _state


## Overwrite/MAIN horizontal choice (1 = left Save, 2 = right Return).
func selected_x() -> int:
	return _selected_x


## Vertical choice: 1..2 in MAIN/OVERWRITE, 1..4 in the file list (4 = Return).
func selected_y() -> int:
	return _selected_y


## 0-based row for the file list (0..2 files, 3 Return); compatibility accessor.
func selected_row() -> int:
	return _selected_y - 1


## Overwrite confirmation choice expressed as 0 Save / 1 Return (compatibility accessor).
func choice() -> int:
	return _selected_x - 1


## Selected file slot key ("0".."2") while in the file list, else "".
func selected_slot_key() -> String:
	if (_state == StateSave or _state == StateSaved) and _selected_y >= 1 and _selected_y <= SlotCount:
		return SaveService.slot_key(_selected_y - 1)
	return ""


## Slot key awaiting Overwrite confirmation, or "".
func confirm_slot_key() -> String:
	if _state == StateOverwrite and _selected_y >= 1 and _selected_y <= SlotCount:
		return SaveService.slot_key(_selected_y - 1)
	return ""


## True when this panel was opened in the LIGHT world (Kristal LightSaveMenu).
func is_light_world() -> bool:
	return _light_world


## True when the dark-world Storage button can open DarkStorageMenu.
func can_open_storage(boot_ : GameBootstrap = null) -> bool:
	if boot_ == null:
		boot_ = boot
	return not _light_world and boot_ != null and boot_.dark_inventory != null \
		and boot_.dark_inventory.is_storage_enabled()


## Labels visible on the MAIN screen for the current world mode (used by tests/tooling).
func main_button_labels() -> Array[String]:
	var labels : Array[String] = [
		_tr(boot, "ui.save.save", "Save"),
		_tr(boot, "ui.save.return", "Return"),
	]
	if _light_world:
		labels.append(_tr(boot, "ui.save.return_to_title", "Return to Title"))
	else:
		labels.append(_tr(boot, "ui.save.storage", "Storage"))
		labels.append(_tr(boot, "ui.save.recruits", "Recruits"))
	return labels


## True when the given 0-based file row currently has a save on disk.
func slot_has_save(index : int) -> bool:
	return index >= 0 and index < _slot_has_save.size() and _slot_has_save[index]


## Info zone for the given 0-based file row (empty when the slot is empty).
func slot_info(index : int) -> SaveZone:
	if index >= 0 and index < _slot_infos.size():
		return _slot_infos[index]
	return SaveZone.new()


## True while the panel is alive.
var is_open : bool:
	get:
		return not _closed and is_inside_tree()


## Opens the save flow (save point / CharSave); waits for the dialog before building MAIN.
static func open(boot_ : GameBootstrap = null) -> UiSave:
	return _open(boot_)


static func _open(boot_ : GameBootstrap) -> UiSave:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null:
		return null

	var existing : UiSave = boot_.world.ui_layer.get_node_or_null("UiSave") as UiSave
	if existing != null and is_instance_valid(existing):
		if existing.is_open:
			return existing
		# A closed panel may still be waiting for queue_free; rename it so the new panel can
		# take the canonical UiSave node name.
		existing.name = "UiSaveClosing"

	var panel : UiSave = UiSave.new()
	panel.name = "UiSave"
	boot_.world.ui_layer.add_child(panel)
	return panel


func _on_init() -> void:
	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_save = false

	_ensure_draw_assets()
	_refresh_slot_infos(boot)
	var boot_ : GameBootstrap = boot
	_light_world = boot_ != null and boot_.party != null \
		and boot_.party.get_world_mode() == OverworldRules.WorldMode.LIGHT
	_state = StateWaiting


func _on_update(_delta : float) -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or _closed:
		return

	if _state == StateWaiting:
		var dialog : UiDialog = UiDialog.active
		if dialog == null or not is_instance_valid(dialog) or not dialog.is_open:
			_refresh_slot_infos(boot_)
			_selected_x = 1
			_selected_y = 1
			_saved_file = 0
			_state = StateMain
			_sync_slot()
			_start_bgm(boot_)
			_redraw()
		return

	var input : InputService = boot_.input
	match _state:
		StateMain:
			_update_main(boot_, input)
		StateSave:
			_update_save(boot_, input)
		StateSaved:
			if input.is_pressed(UtInput.Confirm) or input.is_pressed(UtInput.Cancel):
				close()
		StateOverwrite:
			_update_overwrite(boot_, input)
		StateQuit:
			_update_quit(boot_, input)
		StateQuitting:
			pass


# ---------------------------------------------------------------------------------------
# Input / state transitions (Kristal SaveMenu:update)
# ---------------------------------------------------------------------------------------

func _update_main(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_play(boot_, "snd_menu_cancel")
		close()
		return

	if input.is_pressed(UtInput.Left) or input.is_pressed(UtInput.Right):
		if _light_world:
			if _selected_y == 1:
				_selected_x = 2 if _selected_x == 1 else 1
			else:
				_selected_x = 1
		else:
			_selected_x = 2 if _selected_x == 1 else 1
		_play(boot_, "snd_menu_switch")
		_redraw()
		return
	if input.is_pressed(UtInput.Up) or input.is_pressed(UtInput.Down):
		_selected_y = 2 if _selected_y == 1 else 1
		if _light_world:
			_selected_x = 1
		_play(boot_, "snd_menu_switch")
		_redraw()
		return

	if input.is_pressed(UtInput.Confirm):
		if _selected_x == 1 and _selected_y == 1:
			_enter_save_list(boot_)
		elif _selected_x == 2 and _selected_y == 1:
			_play(boot_, "snd_menu_cancel")
			close()
		elif _light_world:
			if _selected_y == 2:
				_state = StateQuit
				_play(boot_, "snd_menu_confirm")
				_redraw()
		elif _selected_x == 1 and _selected_y == 2:
			if can_open_storage(boot_):
				_open_storage(boot_)
		# Recruits (dark x=2,y=2) is disabled in this template: Confirm is a no-op.


func _enter_save_list(boot_ : GameBootstrap) -> void:
	# MAIN -> SAVE: reset saved_file, put the cursor on the active save.
	_state = StateSave
	_saved_file = 0
	_refresh_slot_infos(boot_)
	_selected_y = _active_slot_row(boot_)
	_sync_slot()
	_play(boot_, "snd_menu_confirm")
	_redraw()


func _open_storage(boot_ : GameBootstrap) -> bool:
	if not can_open_storage(boot_):
		return false
	var storage_menu : DarkStorageMenu = DarkStorageMenu.open(boot_)
	if storage_menu == null:
		return false
	_play(boot_, "snd_menu_confirm")
	close()
	return true


func _update_quit(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Left) or input.is_pressed(UtInput.Right):
		_selected_x = 2 if _selected_x == 1 else 1
		_play(boot_, "snd_menu_switch")
		_redraw()
		return
	if input.is_pressed(UtInput.Cancel):
		_state = StateMain
		_selected_x = 1
		_selected_y = 2
		_play(boot_, "snd_menu_cancel")
		_redraw()
		return
	if input.is_pressed(UtInput.Confirm):
		if _selected_x == 1:
			_state = StateQuitting
			_play(boot_, "snd_menu_confirm")
			_redraw()
			_return_to_title()
		else:
			_state = StateMain
			_selected_x = 1
			_selected_y = 2
			_play(boot_, "snd_menu_cancel")
			_redraw()


func _return_to_title() -> void:
	_stop_bgm()
	if return_to_title_action.is_valid():
		return_to_title_action.call()
		return
	var boot_ : GameBootstrap = boot
	if boot_ != null:
		boot_.return_to_title()

func _update_save(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		# SAVE -> MAIN (Kristal resets selected_x/y to 1).
		_state = StateMain
		_selected_x = 1
		_selected_y = 1
		_play(boot_, "snd_menu_cancel")
		_redraw()
		return

	if input.is_pressed(UtInput.Up) and _selected_y > 1:
		_selected_y -= 1
		_sync_slot()
		_play(boot_, "snd_menu_switch")
		_redraw()
		return
	if input.is_pressed(UtInput.Down) and _selected_y < 4:
		_selected_y += 1
		_sync_slot()
		_play(boot_, "snd_menu_switch")
		_redraw()
		return

	if not input.is_pressed(UtInput.Confirm):
		return

	# Confirm on Return goes back to MAIN.
	if _selected_y == 4:
		_state = StateMain
		_selected_x = 1
		_selected_y = 1
		_play(boot_, "snd_menu_confirm")
		_redraw()
		return

	var target_key : String = SaveService.slot_key(_selected_y - 1)
	var active_index : int = SaveService.slot_index(boot_.save.get_save_slot())
	# Kristal: a different occupied file opens OVERWRITE; the active save id (or an empty file)
	# saves immediately.
	if _selected_y != active_index + 1 and boot_.save.has_save(target_key):
		_state = StateOverwrite
		_selected_x = 1
		_play(boot_, "snd_menu_confirm")
		_redraw()
		return

	_play(boot_, "snd_menu_confirm")
	save_slot(boot_, target_key)


func _update_overwrite(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_state = StateSave
		_selected_x = 1
		_play(boot_, "snd_menu_cancel")
		_redraw()
		return

	if input.is_pressed(UtInput.Left) or input.is_pressed(UtInput.Right):
		_selected_x = 2 if _selected_x == 1 else 1
		_play(boot_, "snd_menu_switch")
		_redraw()
		return

	if input.is_pressed(UtInput.Confirm):
		if _selected_x == 1:
			_play(boot_, "snd_menu_confirm")
			save_slot(boot_, SaveService.slot_key(_selected_y - 1))
		else:
			_state = StateSave
			_selected_x = 1
			_play(boot_, "snd_menu_cancel")
			_redraw()


# ---------------------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------------------

## Writes the current game to [param target_slot] (default: the selected file row), enters
## StateSaved and raises [signal saved]. Overwrite confirmation is handled by the SAVE list.
func save_slot(boot_ : GameBootstrap = null, target_slot : String = "") -> bool:
	if boot_ == null:
		boot_ = boot
	if boot_ == null:
		return false

	if target_slot.is_empty():
		target_slot = slot if SaveService.is_valid_slot(slot) else SaveService.DefaultSlot
	if not SaveService.is_valid_slot(target_slot):
		push_warning("UiSave: invalid save slot \"%s\"" % target_slot)
		return false

	var ok : bool = UiPersistence.save_game(boot_, target_slot)
	if not ok:
		push_warning("UiSave: failed to write slot \"%s\"" % target_slot)

	var index : int = SaveService.slot_index(target_slot)
	slot = target_slot
	_saved_file = index + 1
	_selected_y = _saved_file
	_selected_x = 1
	_state = StateSaved
	_play(boot_, "snd_save")
	_refresh_slot_infos(boot_)
	_redraw()
	saved.emit()
	return ok


# ---------------------------------------------------------------------------------------
# Slot data
# ---------------------------------------------------------------------------------------

func _refresh_slot_infos(boot_ : GameBootstrap) -> void:
	_slot_infos.clear()
	_slot_has_save.clear()
	if boot_ == null or boot_.save == null:
		return
	for index : int in range(SlotCount):
		var key : String = SaveService.slot_key(index)
		var exists : bool = boot_.save.has_save(key)
		_slot_has_save.append(exists)
		_slot_infos.append(boot_.save.read_slot_info(key) if exists else SaveZone.new())


func _active_slot_row(boot_ : GameBootstrap) -> int:
	if boot_ == null or boot_.save == null:
		return 1
	var index : int = SaveService.slot_index(boot_.save.get_save_slot())
	if index < 0 or index >= SlotCount:
		return 1
	return index + 1


func _sync_slot() -> void:
	if _selected_y >= 1 and _selected_y <= SlotCount:
		slot = SaveService.slot_key(_selected_y - 1)


## Preview dictionary for a 0-based file row, or null when the file is empty.
func _slot_data(index : int) -> Variant:
	if index < 0 or index >= _slot_infos.size() or not _slot_has_save[index]:
		return null
	var info : SaveZone = _slot_infos[index]
	var empty_name : String = _tr(boot, "ui.save.name.empty", "EMPTY")
	return {
		"name": info.get_string(Flags.InfoName, empty_name),
		"lv": info.get_int(Flags.InfoLv, 0),
		"time": info.get_int(Flags.InfoTime, 0),
		"room": info.get_string(Flags.InfoRoom, ""),
	}


# ---------------------------------------------------------------------------------------
# Drawing (Kristal SaveMenu:draw / drawSaveFile / drawOverwriteSave)
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	if _state == StateWaiting:
		return
	_ensure_draw_assets()
	match _state:
		StateMain:
			_draw_main(view)
		StateSave:
			_draw_save_screen(view)
		StateSaved:
			_draw_saved_screen(view)
		StateOverwrite:
			# Kristal keeps the SAVE screen visible underneath overwrite_box.
			_draw_save_screen(view)
			_draw_overwrite(view)
		StateQuit, StateQuitting:
			_draw_quit(view)


func _draw_main(view : UiView) -> void:
	view.draw_dr_box(MainBoxInner.grow(BoxBorder))

	var data : Dictionary = UiPersistence.current_preview(boot)
	var save_label : String = _tr(boot, "ui.save.save", "Save")
	var return_label : String = _tr(boot, "ui.save.return", "Return")

	_draw_text(view, MainNamePosition, str(data.get("name", "EMPTY")), TextColor)
	_draw_text(view, MainLvPosition, "LV " + str(int(data.get("lv", 0))), TextColor)
	_draw_text_right(view, MainTimeRightX, MainNamePosition.y,
		UiPersistence.format_play_time(int(data.get("time", 0))), TextColor)
	_draw_text_centered(view, MainRoomCenterX, MainRoomY,
		UiPersistence.room_display_name(str(data.get("room", ""))), TextColor)

	# Kristal prints Save/Return in world_text (selection is shown by the heart only).
	_draw_text(view, MainSavePosition, save_label, TextColor)
	_draw_text(view, MainReturnPosition, return_label, TextColor)
	if _light_world:
		_draw_text(view, MainReturnTitlePosition,
			_tr(boot, "ui.save.return_to_title", "Return to Title"), TextColor)
	else:
		var storage_color : Color = TextColor if can_open_storage(boot) else GrayColor
		_draw_text(view, MainStoragePosition, _tr(boot, "ui.save.storage", "Storage"), storage_color)
		_draw_text(view, MainRecruitsPosition, _tr(boot, "ui.save.recruits", "Recruits"), GrayColor)

	_draw_heart(view, Vector2(MainHeartX[_selected_x - 1], MainHeartY[_selected_y - 1]))


func _draw_quit(view : UiView) -> void:
	# LightSaveMenu QUIT/QUITTING keeps the main box visible behind the prompt.
	view.draw_dr_box(MainBoxInner.grow(BoxBorder))
	_draw_text(view, QuitPromptPosition, _tr(boot, "ui.save.quit_prompt", "Really return to title?"), TextColor)
	_draw_text(view, QuitYesPosition, _tr(boot, "ui.save.yes", "Yes"), TextColor)
	_draw_text(view, QuitNoPosition, _tr(boot, "ui.save.no", "No"), TextColor)
	if _state == StateQuit:
		_draw_heart(view, Vector2(MainHeartX[_selected_x - 1], MainHeartY[1]))

func _draw_save_screen(view : UiView) -> void:
	# save_box: full-screen black overlay at 0.8 alpha.
	view.draw_rect(Rect2(0.0, 0.0, 640.0, 480.0), OverlayColor, true)
	view.draw_dr_box(SaveHeaderInner.grow(BoxBorder))
	view.draw_dr_box(SaveListInner.grow(BoxBorder))

	# Header preview (x=74, y=26, header=true) is the live current game.
	var header_data : Variant = UiPersistence.current_preview(boot)
	_draw_save_file(view, 0, header_data, HeaderX, HeaderY, false, true)

	for index : int in range(1, SlotCount + 1):
		var row_y : float = RowY[index - 1]
		_draw_save_file(view, index, _slot_data(index - 1), HeaderX, row_y, _selected_y == index, false)
		_draw_divider(view, DividerY[index - 1])

	# File 4: Return.
	var return_selected : bool = _selected_y == 4
	_draw_text(view, ReturnTextPosition, _tr(boot, "ui.save.return", "Return"),
		SelectedColor if return_selected else TextColor)
	if return_selected:
		_draw_heart(view, ReturnHeartPosition)


func _draw_saved_screen(view : UiView) -> void:
	# updateSaveBoxSize() sets save_list.height = 210 while SAVED; the overlay/header stay.
	view.draw_rect(Rect2(0.0, 0.0, 640.0, 480.0), OverlayColor, true)
	view.draw_dr_box(SaveHeaderInner.grow(BoxBorder))
	view.draw_dr_box(Rect2(
		SaveListInner.position.x, SaveListInner.position.y,
		SaveListInner.size.x, SaveListSavedHeight).grow(BoxBorder))

	# Header: the saved file (index = saved_file, header = true) in yellow.
	_draw_save_file(view, _saved_file, _slot_data(_saved_file - 1), HeaderX, HeaderY, false, true)

	for index : int in range(1, SlotCount + 1):
		_draw_save_file(view, index, _slot_data(index - 1), HeaderX, RowY[index - 1],
			_selected_y == index, false)
		if index < SlotCount:
			# Kristal's SAVED branch only draws the dividers after files 1 and 2 (no Return row).
			_draw_divider(view, DividerY[index - 1])


## Port of SaveMenu:drawSaveFile(index, data, x, y, selected, header).
func _draw_save_file(view : UiView, index : int, data : Variant, x : float, y : float,
		selected : bool, header : bool) -> void:
	var color : Color = TextColor
	if _saved_file != 0:
		color = SelectedColor if _saved_file == index else SaveOtherColor
	elif selected:
		color = SelectedColor

	if _saved_file == index and not header:
		_draw_text(view, Vector2(x + 180.0, y + 22.0), _tr(boot, "ui.save.saved", "File Saved"), color)
		return

	if data == null:
		_draw_text(view, Vector2(x + 193.0, y + 22.0), _tr(boot, "ui.save.new", "New File"), color)
		if selected and not header:
			_draw_heart(view, Vector2(x + 161.0, y + 30.0))
		return

	var info : Dictionary = data
	var lv_x : float = x + (26.0 if (_saved_file != 0 or header) else 50.0)
	_draw_text(view, Vector2(lv_x, y + 6.0), "LV " + str(int(info.get("lv", 0))), color)
	_draw_text_centered(view, x + PanelWidth * 0.5, y + 6.0, str(info.get("name", "")), color)
	_draw_text_right(view, x + 467.0, y + 6.0,
		UiPersistence.format_play_time(int(info.get("time", 0))), color)
	_draw_text_centered(view, x + PanelWidth * 0.5, y + 38.0,
		UiPersistence.room_display_name(str(info.get("room", ""))), color)
	if selected and not header:
		_draw_heart(view, Vector2(x + 18.0, y + 14.0))


func _draw_overwrite(view : UiView) -> void:
	# overwrite_box: a second full-screen 0.8 black rectangle (layer 1 over the SAVE screen).
	view.draw_rect(Rect2(0.0, 0.0, 640.0, 480.0), OverlayColor, true)
	view.draw_dr_box(OverwriteBoxInner.grow(BoxBorder))

	var title : String = _tr(boot, "ui.save.overwrite", "Overwrite Slot") + " " + str(_selected_y) + "?"
	_draw_text_centered(view, OverwriteTitlePosition.x, OverwriteTitlePosition.y, title, TextColor)

	# Old file data in world_text; current game preview in world_text_selected.
	var old_index : int = _selected_y - 1
	var old_data : Variant = _slot_data(old_index)
	if old_data != null:
		_draw_overwrite_preview(view, old_data, OverwriteOldPosition, TextColor)
	_draw_overwrite_preview(view, UiPersistence.current_preview(boot), OverwriteNewPosition, SelectedColor)

	_draw_text(view, OverwriteSavePosition, _tr(boot, "ui.save.save", "Save"),
		SelectedColor if _selected_x == 1 else TextColor)
	if _selected_x == 1:
		_draw_heart(view, OverwriteSaveHeart)

	_draw_text(view, OverwriteReturnPosition, _tr(boot, "ui.save.return", "Return"),
		SelectedColor if _selected_x == 2 else TextColor)
	if _selected_x == 2:
		_draw_heart(view, OverwriteReturnHeart)


func _draw_overwrite_preview(view : UiView, data : Dictionary, position_ : Vector2, color : Color) -> void:
	var x : float = position_.x
	var y : float = position_.y
	_draw_text(view, Vector2(x, y), "LV " + str(int(data.get("lv", 0))), color)
	_draw_text_centered(view, x + OverwriteLineWidth * 0.5, y, str(data.get("name", "")), color)
	_draw_text_right(view, x + OverwriteLineWidth, y,
		UiPersistence.format_play_time(int(data.get("time", 0))), color)
	_draw_text_centered(view, x + OverwriteLineWidth * 0.5, y + 30.0,
		UiPersistence.room_display_name(str(data.get("room", ""))), color)


func _draw_divider(view : UiView, y : float) -> void:
	if _divider_texture == null:
		return
	# divider_sprite = ui/box/dark/top (1x16), Draw.draw(sprite, 74, y, 0, 493, 2).
	view.draw_texture_rect(_divider_texture, Rect2(HeaderX, y, PanelWidth, DividerHeight), false, Color.WHITE)


func _draw_heart(view : UiView, position_ : Vector2) -> void:
	if _heart_texture == null:
		return
	# Game's heart sprite: player/heart, 16x16, drawn top-left with the soul colour.
	view.draw_texture_rect(_heart_texture, Rect2(position_, _heart_texture.get_size()), false, SoulColor)


func _ensure_draw_assets() -> void:
	if _font_cache == null and ResourceLoader.exists(FontPath):
		_font_cache = load(FontPath) as Font
	if _heart_cache == null and ResourceLoader.exists(HeartPath):
		_heart_cache = load(HeartPath) as Texture2D
	if _divider_cache == null and ResourceLoader.exists(DividerPath):
		_divider_cache = load(DividerPath) as Texture2D
	_font = _font_cache
	_heart_texture = _heart_cache
	_divider_texture = _divider_cache


func _text_width(text : String) -> float:
	if _font == null:
		return 0.0
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FontSize).x


## Draws [param text] with [param top_left] as the visual top-left (baseline offset by the font
## ascent, mirroring LÖVE's print position, like DarkMenu's text helper).
func _draw_text(view : UiView, top_left : Vector2, text : String, color : Color) -> void:
	if _font == null or text.is_empty():
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + _font.get_ascent(FontSize))
	view.draw_string(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FontSize, color)


func _draw_text_centered(view : UiView, center_x : float, y : float, text : String, color : Color) -> void:
	_draw_text(view, Vector2(center_x - _text_width(text) * 0.5, y), text, color)


func _draw_text_right(view : UiView, right_x : float, y : float, text : String, color : Color) -> void:
	_draw_text(view, Vector2(right_x - _text_width(text), y), text, color)


func _tr(boot_ : GameBootstrap, key : String, fallback : String) -> String:
	if boot_ == null or boot_.lang == null:
		return fallback
	return boot_.lang.get_string(key, fallback)


func _play(boot_ : GameBootstrap, sound_name : String) -> void:
	if boot_ != null and boot_.audio != null:
		boot_.audio.play_sound(sound_name)


func _start_bgm(boot_ : GameBootstrap) -> void:
	if _bgm_started or boot_ == null or boot_.audio == null:
		return
	if not ResourceLoader.exists(BackgroundMusicPath):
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


## True while the save-menu BGM is the active slot-0 track.
func is_bgm_playing() -> bool:
	var boot_ : GameBootstrap = boot
	return _bgm_started and boot_ != null and boot_.audio != null \
		and boot_.audio.is_bgm_playing(0) and boot_.audio.get_bgm(0) == BackgroundMusicPath


func close() -> void:
	if _closed:
		return
	_closed = true
	queue_free()


func _exit_tree() -> void:
	_stop_bgm()
	# A cancelled save (or any panel teardown) must not leave a save-point respawn marker
	# queued for a later save_game call.
	if boot != null and boot.save != null:
		boot.save.clear_overworld_save_request()

	if _view != null and is_instance_valid(_view) and not _view.is_queued_for_deletion():
		_view.queue_free()
	_created = false

	var player : CharPlayer = _find_player()
	if player != null:
		# CleanUp_0.gml: char_player._moveable_save = true
		player.moveable_save = true
		player.swallow_confirm_until_release()
