class_name DarkStorageMenu
extends UiScreen
## Dark-world storage swap screen, ported from Kristal's DarkStorageMenu
## (src/engine/game/world/ui/dark/darkstoragemenu.lua).
##
## Layout:
## - black description strip at the top (0,0,640,121);
## - top storage box POCKET (the `items` storage, 2 columns x 6 rows per page, 12 slots);
## - bottom storage box STORAGE (`storage`, unsorted 24-slot overflow, 2 pages);
## - SELECT chooses a POCKET slot (Confirm enters SWAP), SWAP chooses a STORAGE slot and
##   swaps them; Cancel returns to SELECT, then closes the menu;
## - the active list's selected slot/item description is shown, with a smooth soul cursor.

enum State { SELECT, SWAP }

const StorageIds : Array[String] = [DarkInventoryService.StorageItems, DarkInventoryService.StorageOverflow]
const ItemColumns : int = 2
const ItemRows : int = 6
const ItemsPerPage : int = 12
const DescriptionHeight : float = 121.0
const BoxTopRect : Rect2 = Rect2(42.0, 122.0, 557.0, 155.0)
const BoxBottomRect : Rect2 = Rect2(42.0, 277.0, 557.0, 152.0)
const BoxFillTop : Rect2 = Rect2(44.0, 124.0, 553.0, 151.0)
const BoxFillBottom : Rect2 = Rect2(44.0, 279.0, 553.0, 148.0)
const TextX : Array[float] = [154.0, 154.0]
const TextY : Array[float] = [144.0, 294.0]
const ArrowY : Array[float] = [188.0, 340.0]
const DescriptionPosition : Vector2 = Vector2(20.0, 20.0)
const NameOffset : Vector2 = Vector2(-94.0, -6.0)
const PageNameOffsetY : float = 70.0
const PageNumberOffsetY : float = 20.0
const ColumnSpacing : float = 220.0
const RowHeight : float = 20.0
const HeartOffset : Vector2 = Vector2(-10.5, 8.5)
const LeftArrowX : float = 32.0
const RightArrowX : float = 592.0
const ArrowScale : float = 2.0

const FontSize : int = 16
const DescriptionFontSize : int = 32
const DescriptionWidth : float = 620.0

const COL_FILL : Color = Color(0.0, 0.0, 0.0, 1.0)
const COL_BORDER : Color = Color(1.0, 1.0, 1.0, 1.0)
const COL_TEXT : Color = Color(1.0, 1.0, 1.0, 1.0)
const COL_SELECTED : Color = Color(1.0, 1.0, 0.0, 1.0)
const COL_LIGHT_GRAY : Color = Color(0.75, 0.75, 0.75, 1.0)
const COL_DARK_GRAY : Color = Color(0.25, 0.25, 0.25, 1.0)
const COL_GRAY : Color = Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1.0)
const SOUL_COLOR : Color = Color(1.0, 0.0, 0.0, 1.0)

const ArrowLeftPath : String = "res://assets/dr/sprites/ui/flat_arrow_left.png"
const ArrowRightPath : String = "res://assets/dr/sprites/ui/flat_arrow_right.png"
const HeartPath : String = "res://assets/dr/sprites/player/heart_menu.png"

var _storage_ids : Array[String] = StorageIds.duplicate()

var _state : int = State.SELECT
var _active_list : int = 1
var _selected_x : Array[int] = [1, 1]
var _selected_y : Array[int] = [1, 1]
var _selected_page : Array[int] = [1, 1]
var _time : float = 0.0
var _heart_position : Vector2 = Vector2(143.5, 152.5)
var _description_text : String = "---"
var _closed : bool = false
var _skip_input_frame : bool = true

var _font : Font = null
var _arrow_left : Texture2D = null
var _arrow_right : Texture2D = null
var _heart_texture : Texture2D = null


static var _font_cache : Font = null
static var _arrow_left_cache : Texture2D = null
static var _arrow_right_cache : Texture2D = null
static var _heart_cache : Texture2D = null


var is_open : bool:
	get:
		return not _closed and is_inside_tree()


## Opens the storage swap overlay on the UI layer.
static func open(boot_ : GameBootstrap = null, top_storage : String = DarkInventoryService.StorageItems,
		bottom_storage : String = DarkInventoryService.StorageOverflow) -> DarkStorageMenu:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null or boot_.world == null or boot_.world.ui_layer == null:
		return null
	var existing : DarkStorageMenu = boot_.world.ui_layer.get_node_or_null(
		"DarkStorageMenu") as DarkStorageMenu
	if existing != null and is_instance_valid(existing) and existing.is_open:
		return existing
	var panel : DarkStorageMenu = DarkStorageMenu.new()
	panel.name = "DarkStorageMenu"
	panel._storage_ids = [top_storage, bottom_storage]
	boot_.world.ui_layer.add_child(panel)
	return panel


func _on_init() -> void:
	_ensure_assets()
	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_menu = false
	_state = State.SELECT
	_active_list = 1
	_selected_x = [1, 1]
	_selected_y = [1, 1]
	_selected_page = [1, 1]
	_time = 0.0
	_closed = false
	_skip_input_frame = true
	_heart_position = _heart_target()
	_update_description()


func _exit_tree() -> void:
	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_menu = true
		player.swallow_confirm_until_release()
	super._exit_tree()


func close() -> void:
	if _closed:
		return
	_closed = true
	queue_free()


func _ensure_assets() -> void:
	if _font_cache == null:
		_font_cache = DrBattleAssets.font(&"main")
		if _font_cache == null:
			_font_cache = ThemeDB.fallback_font
	if _arrow_left_cache == null and ResourceLoader.exists(ArrowLeftPath):
		_arrow_left_cache = load(ArrowLeftPath) as Texture2D
	if _arrow_right_cache == null and ResourceLoader.exists(ArrowRightPath):
		_arrow_right_cache = load(ArrowRightPath) as Texture2D
	if _heart_cache == null and ResourceLoader.exists(HeartPath):
		_heart_cache = load(HeartPath) as Texture2D
	_font = _font_cache
	_arrow_left = _arrow_left_cache
	_arrow_right = _arrow_right_cache
	_heart_texture = _heart_cache


# ---------------------------------------------------------------------------------------
# Public state / accessors
# ---------------------------------------------------------------------------------------

func state() -> int:
	return _state


func active_list() -> int:
	return _active_list


func storage_ids() -> Array[String]:
	return _storage_ids.duplicate()


func selected_x(list : int = 0) -> int:
	var index : int = clampi((list if list > 0 else _active_list) - 1, 0, 1)
	return _selected_x[index]


func selected_y(list : int = 0) -> int:
	var index : int = clampi((list if list > 0 else _active_list) - 1, 0, 1)
	return _selected_y[index]


func selected_page(list : int = 0) -> int:
	var index : int = clampi((list if list > 0 else _active_list) - 1, 0, 1)
	return _selected_page[index]


## 1-based slot index in the selected list (Kristal getSelectedIndex).
func selected_index_1based(list : int = 0) -> int:
	var target : int = list if list > 0 else _active_list
	var index : int = clampi(target - 1, 0, 1)
	var page_offset : int = (_selected_page[index] - 1) * ItemsPerPage
	return page_offset + _selected_x[index] + (_selected_y[index] - 1) * 2


## 0-based slot index in the selected list, or -1 when out of capacity.
func selected_index(list : int = 0) -> int:
	var target : int = list if list > 0 else _active_list
	if not _is_selection_valid(target):
		return -1
	return selected_index_1based(target) - 1


func description_text() -> String:
	return _description_text


func heart_position() -> Vector2:
	return _heart_position


func heart_target() -> Vector2:
	return _heart_target()


func max_pages(list : int) -> int:
	var storage : DarkInventoryStorage = _get_storage(list)
	if storage == null:
		return 1
	return maxi(1, int(floor(float(storage.capacity - 1) / float(ItemsPerPage))) + 1)


func selected_item(list : int = 0):
	var target : int = list if list > 0 else _active_list
	if not _is_selection_valid(target):
		return null
	var storage : DarkInventoryStorage = _get_storage(target)
	if storage == null:
		return null
	var item_id : String = storage.get_at(selected_index_1based(target) - 1)
	if item_id.is_empty():
		return null
	var service : DarkInventoryService = _service()
	return service.get_item(item_id) if service != null else null


func _get_storage(list : int) -> DarkInventoryStorage:
	var service : DarkInventoryService = _service()
	if service == null:
		return null
	var index : int = clampi(list - 1, 0, _storage_ids.size() - 1)
	return service.get_storage(_storage_ids[index])


func _service() -> DarkInventoryService:
	var boot_ : GameBootstrap = boot
	return boot_.dark_inventory if boot_ != null else null


func _is_selection_valid(list : int) -> bool:
	var storage : DarkInventoryStorage = _get_storage(list)
	if storage == null:
		return false
	var index_1 : int = selected_index_1based(list)
	return index_1 >= 1 and index_1 <= storage.capacity


func _heart_target() -> Vector2:
	var index : int = clampi(_active_list - 1, 0, 1)
	return Vector2(
		TextX[index] + float(_selected_x[index] - 1) * ColumnSpacing + HeartOffset.x,
		TextY[index] + float(_selected_y[index] - 1) * RowHeight + HeartOffset.y)


func _update_description() -> void:
	var item : Variant = selected_item(_active_list)
	if item != null and item.has_method("get_description"):
		_description_text = String(item.call("get_description"))
	else:
		_description_text = _tr("ui.storage.empty", "---")


# ---------------------------------------------------------------------------------------
# Update
# ---------------------------------------------------------------------------------------

func _on_update(delta : float) -> void:
	if _closed:
		return
	_time += delta
	_update_heart(delta)
	if _skip_input_frame:
		_skip_input_frame = false
		_update_description()
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null:
		return
	var input : InputService = boot_.input
	if input == null:
		return

	if input.is_pressed(UtInput.Left):
		_move_x(-1)
	if input.is_pressed(UtInput.Right):
		_move_x(1)
	if input.is_pressed(UtInput.Up):
		_move_y(-1)
	if input.is_pressed(UtInput.Down):
		_move_y(1)

	if _state == State.SELECT:
		if input.is_pressed(UtInput.Confirm):
			if not _is_selection_valid(1):
				_play("ui_cant_select", "snd_menu_cancel")
			else:
				_state = State.SWAP
				_active_list = 2
		elif input.is_pressed(UtInput.Cancel):
			close()
			return
	elif _state == State.SWAP:
		if input.is_pressed(UtInput.Confirm):
			if not _is_selection_valid(2):
				_play("ui_cant_select", "snd_menu_cancel")
			else:
				var service : DarkInventoryService = _service()
				var ok : bool = service != null and service.swap_items(
					_storage_ids[0], selected_index(1),
					_storage_ids[1], selected_index(2))
				if ok:
					_play("ui_select", "snd_menu_confirm")
					_state = State.SELECT
					_active_list = 1
				else:
					_play("ui_cant_select", "snd_menu_cancel")
		elif input.is_pressed(UtInput.Cancel):
			_state = State.SELECT
			_active_list = 1

	_update_description()
	_update_heart(delta)


func _move_x(step : int) -> void:
	var index : int = _active_list - 1
	var pages : int = max_pages(_active_list)
	_selected_x[index] += step
	if _selected_x[index] < 1:
		_selected_x[index] = 2
		if _selected_page[index] > 1:
			_selected_page[index] -= 1
		else:
			_selected_page[index] = pages
	elif _selected_x[index] > 2:
		_selected_x[index] = 1
		if _selected_page[index] < pages:
			_selected_page[index] += 1
		else:
			_selected_page[index] = 1


func _move_y(step : int) -> void:
	var index : int = _active_list - 1
	_selected_y[index] += step
	if _selected_y[index] < 1:
		_selected_y[index] = 6
	elif _selected_y[index] > 6:
		_selected_y[index] = 1


func _update_heart(delta : float) -> void:
	var target : Vector2 = _heart_target()
	var dt_mult : float = delta * 30.0
	if absf(target.x - _heart_position.x) <= 2.0:
		_heart_position.x = target.x
	else:
		_heart_position.x += (target.x - _heart_position.x) * 0.5 * dt_mult
	if absf(target.y - _heart_position.y) <= 2.0:
		_heart_position.y = target.y
	else:
		_heart_position.y += (target.y - _heart_position.y) * 0.5 * dt_mult


func _play(sound_name : String, fallback : String = "") -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null:
		return
	var path : String = DrBattleAssets.sound_path(sound_name)
	if not path.is_empty():
		boot_.audio.play_sound(path)
	elif not fallback.is_empty() and boot_.audio.has_sound(fallback):
		boot_.audio.play_sound(fallback)


func _tr(key : String, fallback : String) -> String:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.lang == null:
		return fallback
	return boot_.lang.get_string(key, fallback)


# ---------------------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	_ensure_assets()
	_draw_description(view)
	_draw_storage_box(view, 1)
	_draw_storage_box(view, 2)
	_draw_heart(view)


func _draw_description(view : UiView) -> void:
	view.draw_rect(Rect2(0.0, 0.0, 640.0, DescriptionHeight), COL_FILL, true)
	if _font == null or _description_text.is_empty():
		return
	var baseline : Vector2 = Vector2(
		DescriptionPosition.x, DescriptionPosition.y + _font.get_ascent(DescriptionFontSize))
	# Use the font's native line spacing (same multiline renderer as DarkMenu's description).
	view.draw_multiline_string(_font, baseline, _description_text, HORIZONTAL_ALIGNMENT_LEFT,
		DescriptionWidth, DescriptionFontSize, -1, COL_TEXT)


func _draw_storage_box(view : UiView, list : int) -> void:
	var outer : Rect2 = BoxTopRect if list == 1 else BoxBottomRect
	var fill : Rect2 = BoxFillTop if list == 1 else BoxFillBottom
	view.draw_rect(fill, COL_FILL, true)
	view.draw_rect(outer, COL_BORDER, false, 4.0)

	var storage : DarkInventoryStorage = _get_storage(list)
	if storage == null:
		return
	var index : int = list - 1
	var text_x : float = TextX[index]
	var text_y : float = TextY[index]
	var name_pos : Vector2 = Vector2(text_x + NameOffset.x, text_y + NameOffset.y)
	var name_color : Color = COL_LIGHT_GRAY if _active_list == list else COL_DARK_GRAY
	var storage_name : String = _tr("ui.storage.pocket", "POCKET") \
		if storage.id == DarkInventoryService.StorageItems else storage.display_name
	_draw_text(view, name_pos, storage_name, name_color)

	var pages : int = max_pages(list)
	if pages > 1:
		var page_y : float = name_pos.y + PageNameOffsetY
		_draw_text(view, Vector2(name_pos.x, page_y), _tr("ui.storage.page", "Page"), name_color)
		_draw_text(view, Vector2(name_pos.x, page_y + PageNumberOffsetY),
			"%d/%d" % [_selected_page[index], pages], name_color)

	for col : int in range(1, ItemColumns + 1):
		for row : int in range(1, ItemRows + 1):
			var page_offset : int = (_selected_page[index] - 1) * ItemsPerPage
			var item_index_1 : int = page_offset + col + (row - 1) * 2
			var x : float = text_x + float(col - 1) * ColumnSpacing
			var y : float = text_y + float(row - 1) * RowHeight
			var color : Color = COL_TEXT
			if storage.capacity < item_index_1:
				color = COL_DARK_GRAY
			elif _active_list != list and list != 1:
				color = COL_GRAY
			elif _selected_x[index] == col and _selected_y[index] == row:
				color = COL_SELECTED
			var item_id : String = ""
			if item_index_1 <= storage.capacity:
				item_id = storage.get_at(item_index_1 - 1)
			var text : String = _tr("ui.storage.empty", "---")
			if not item_id.is_empty() and _service() != null:
				text = _service().get_item_name(item_id)
			_draw_text(view, Vector2(x, y), text, color)

	if _active_list == list and pages > 1:
		var offset : float = roundf(sin(_time * 5.0)) * 2.0
		var arrow_size : Vector2 = Vector2(8.0, 12.0) * ArrowScale
		if _arrow_left != null:
			view.draw_texture_rect(_arrow_left,
				Rect2(Vector2(LeftArrowX - offset, ArrowY[index]), arrow_size), false, Color.WHITE)
		if _arrow_right != null:
			view.draw_texture_rect(_arrow_right,
				Rect2(Vector2(RightArrowX + offset, ArrowY[index]), arrow_size), false, Color.WHITE)


func _draw_heart(view : UiView) -> void:
	if _heart_texture == null:
		return
	var size : Vector2 = _heart_texture.get_size()
	view.draw_texture_rect(_heart_texture,
		Rect2(_heart_position - size * 0.5, size), false, SOUL_COLOR)


func _text_width(text : String, size : int) -> float:
	if _font == null:
		return 0.0
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


func _draw_text(view : UiView, top_left : Vector2, text : String, color : Color,
		size : int = FontSize) -> void:
	if _font == null or text.is_empty():
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + _font.get_ascent(size))
	view.draw_string(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
