class_name MainMenuNameEntry
extends UiScreen
## Deltarune original name-entry screen, ported from Kristal FileNamer + GonerKeyboard +
## GonerChoice (src/engine/menu/objects/filenamer.lua, objects/gonerkeyboard.lua,
## objects/gonerchoice.lua). Shown after choosing Start on an empty file in MainMenuFileSelect.

enum EntryState { KEYBOARD, CONFIRM }

const Limit : int = 12
const KeyOrigin : Vector2 = Vector2(136.0, 140.0)
const KeyStep : float = 40.0
const NameCenterY : float = 80.0
const ConfirmChoiceOrigin : Vector2 = Vector2(220.0, 360.0)
const ConfirmYesOffsetX : float = 160.0
const GonerSpacing : float = 3.2
const TitleKeyboard : String = "ENTER YOUR OWN NAME."
const TitleConfirm : String = "THIS IS YOUR NAME."
const TitleKeyboardX : float = 136.0
const TitleConfirmX : float = 132.0
const TitleY : float = 40.0
const HeartPath : String = "res://assets/dr/sprites/player/heart_blur.png"

const White : Color = Color(1.0, 1.0, 1.0, 1.0)
const Yellow : Color = Color(1.0, 1.0, 0.0, 1.0)
const SoulRed : Color = Color(1.0, 0.0, 0.0, 1.0)

const KeyboardRows : Array = [
	["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"],
	["K", "L", "M", "N", "O", "P", "Q", "R", "S", "T"],
	["U", "V", "W", "X", "Y", "Z", "BACK", "<<", "END", "<<"],
]
const ConfirmRow : Array = [
	["NO", 0.0, 0.0],
	["<<", 0.0, 0.0],
	[">>", 0.0, 0.0],
	["YES", 160.0, 0.0],
]

signal name_confirmed(name_value: String)
signal cancelled

var entry_state : int = EntryState.KEYBOARD
var name_text : String = ""
var input_enabled : bool = true
## Alpha of the name-entry foreground only; the background child is untouched.
var content_alpha : float = 1.0
## MainMenuRoom sets this true so it can fade the name screen out before closing it.
var defer_external_actions : bool = false
var background : DrMainMenuBackground = null

## Keyboard grid cursor (1-based x/y), matching GonerChoice.
var selected_x : int = 1
var selected_y : int = 1
## Confirm row cursor: 1 NO, 2 hidden "<<" (initial between NO/YES), 4 YES.
var confirm_x : int = 2
var operator_alpha : float = 0.0
var name_zoom : float = 0.0
var heart_position : Vector2 = Vector2.ZERO
var heart_speed : float = 0.5
var heart_teleport : bool = true

var _closed : bool = false
var _elapsed : float = 0.0
var _heart_initialized : bool = false
var _initial_bg_sine : float = 0.0
var _initial_bg_alpha : float = 0.0
var _keyboard_cells : Array = []
var _confirm_cells : Array = []
var _font_main : Font = null
var _font_mono : Font = null
var _heart : Texture2D = null

static var _fontMainCache : Font = null
static var _fontMonoCache : Font = null
static var _heartCache : Texture2D = null


var is_open : bool:
	get:
		return not _closed and is_inside_tree()


static func open(boot_ : GameBootstrap = null, bg_sine : float = 0.0,
		bg_alpha : float = 0.0, initial_content_alpha : float = 1.0) -> MainMenuNameEntry:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null:
		return null
	var existing : MainMenuNameEntry = boot_.world.ui_layer.get_node_or_null(
		"MainMenuNameEntry") as MainMenuNameEntry
	if existing != null and is_instance_valid(existing):
		if existing.is_open:
			return existing
		existing.name = "MainMenuNameEntryClosing"
	var panel : MainMenuNameEntry = MainMenuNameEntry.new()
	panel.name = "MainMenuNameEntry"
	panel._initial_bg_sine = bg_sine
	panel._initial_bg_alpha = bg_alpha
	panel.content_alpha = clampf(initial_content_alpha, 0.0, 1.0)
	boot_.world.ui_layer.add_child(panel)
	return panel


func _on_init() -> void:
	_ensure_assets()
	_build_cells()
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
	_initialize_heart()


func _build_cells() -> void:
	_keyboard_cells.clear()
	for row_index : int in range(KeyboardRows.size()):
		var source_row : Array = KeyboardRows[row_index] as Array
		var row : Array = []
		for col_index : int in range(source_row.size()):
			var key : String = String(source_row[col_index])
			row.append({
				"key": key,
				"x": KeyOrigin.x + float(col_index) * KeyStep,
				"y": KeyOrigin.y + float(row_index) * KeyStep,
				"hidden": _is_hidden_choice(key),
				"dir_x": _choice_dir_x(key),
				"dir_y": _choice_dir_y(key),
			})
		_keyboard_cells.append(row)
	_confirm_cells.clear()
	var confirm_row : Array = []
	for entry : Variant in ConfirmRow:
		var values : Array = entry as Array
		var key : String = String(values[0])
		confirm_row.append({
			"key": key,
			"x": float(values[1]),
			"y": float(values[2]),
			"hidden": _is_hidden_choice(key),
			"dir_x": _choice_dir_x(key),
			"dir_y": _choice_dir_y(key),
		})
	_confirm_cells.append(confirm_row)


static func _is_hidden_choice(key : String) -> bool:
	return key == "<<" or key == ">>" or key == "^^" or key == "vv"


static func _choice_dir_x(key : String) -> int:
	if key == "<<":
		return -1
	if key == ">>":
		return 1
	return 0


static func _choice_dir_y(key : String) -> int:
	if key == "^^":
		return -1
	if key == "vv":
		return 1
	return 0


func _initialize_heart() -> void:
	_heart_initialized = true
	if entry_state == EntryState.KEYBOARD:
		heart_speed = 0.5
		heart_teleport = true
		heart_position = _target_heart_center()
	else:
		heart_speed = 0.3
		heart_teleport = false
		heart_position = _target_heart_center()


func _on_update(delta : float) -> void:
	if _closed:
		return
	if _view != null and is_instance_valid(_view):
		_view.self_modulate = Color(1.0, 1.0, 1.0, content_alpha)
	_elapsed += delta * 30.0
	if operator_alpha < 1.0:
		operator_alpha = minf(1.0, operator_alpha + 0.1 * delta * 30.0)
	if entry_state == EntryState.CONFIRM and name_zoom < 100.0:
		name_zoom = minf(100.0, name_zoom + 2.0 * delta * 30.0)
	_update_heart(delta)
	if input_enabled and operator_alpha >= 1.0 and boot != null and boot.input != null:
		if entry_state == EntryState.KEYBOARD:
			_update_keyboard(boot.input)
		else:
			_update_confirm(boot.input)


func _update_keyboard(input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		if name_text.is_empty():
			_play("ui_cancel")
			closed_emit_cancel()
		else:
			_play("ui_cancel")
			erase_character()
		return
	if input.is_pressed(UtInput.Confirm):
		_select_keyboard_key()
		return
	var dx : int = (1 if input.is_pressed(UtInput.Right) else 0) - (1 if input.is_pressed(UtInput.Left) else 0)
	var dy : int = (1 if input.is_pressed(UtInput.Down) else 0) - (1 if input.is_pressed(UtInput.Up) else 0)
	if dx != 0 or dy != 0:
		var moved : Vector2i = _moved_selection(_keyboard_cells, selected_x, selected_y,
			dx, dy, true, true)
		if moved.x != selected_x or moved.y != selected_y:
			selected_x = moved.x
			selected_y = moved.y
			_play("ui_move")


func _select_keyboard_key() -> void:
	if selected_y < 1 or selected_y > _keyboard_cells.size():
		return
	var row : Array = _keyboard_cells[selected_y - 1] as Array
	if selected_x < 1 or selected_x > row.size():
		return
	var cell : Dictionary = row[selected_x - 1] as Dictionary
	var key : String = String(cell.get("key", ""))
	if bool(cell.get("hidden", false)):
		return
	if key == "BACK":
		_play("ui_cancel")
		erase_character()
		return
	if key == "END":
		if not name_text.is_empty():
			_play("ui_select")
			enter_confirm()
		return
	if name_text.length() < Limit:
		_play("ui_select")
		name_text += key


func _update_confirm(input : InputService) -> void:
	var dx : int = (1 if input.is_pressed(UtInput.Right) else 0) - (1 if input.is_pressed(UtInput.Left) else 0)
	if dx != 0:
		var moved : Vector2i = _moved_selection(_confirm_cells, confirm_x, 1, dx, 0, false, false)
		if moved.x != confirm_x:
			confirm_x = moved.x
			_play("ui_move")
	if not input.is_pressed(UtInput.Confirm):
		return
	if confirm_x == 1:
		_play("ui_cancel")
		back_to_keyboard()
	elif confirm_x == 4:
		_play("ui_select")
		closed_emit_confirm()


## Port of GonerChoice:moveSelection. [param start_x]/[param start_y] are 1-based; dx/dy are the
## pressed directions and also the initial one-cell step.
func _moved_selection(rows : Array, start_x : int, start_y : int, dx : int, dy : int,
		wrap_x : bool, wrap_y : bool) -> Vector2i:
	var x : int = start_x + dx
	var y : int = start_y + dy
	for _guard : int in range(128):
		if rows.is_empty():
			return Vector2i(start_x, start_y)
		if wrap_y:
			y = posmod(y - 1, rows.size()) + 1
		else:
			y = clampi(y, 1, rows.size())
		var row : Array = rows[y - 1] as Array
		if wrap_x:
			x = posmod(x - 1, row.size()) + 1
		else:
			x = clampi(x, 1, row.size())
		var cell : Dictionary = row[x - 1] as Dictionary
		var new_dx : int = int(cell.get("dir_x", 0))
		var new_dy : int = int(cell.get("dir_y", 0))
		if dx != 0 and new_dx == -dx:
			new_dx = dx
		if dy != 0 and new_dy == -dy:
			new_dy = dy
		x += new_dx
		y += new_dy
		if not bool(cell.get("hidden", false)):
			break
	return Vector2i(x, y)


func erase_character() -> void:
	if not name_text.is_empty():
		name_text = name_text.substr(0, name_text.length() - 1)


func enter_confirm() -> void:
	entry_state = EntryState.CONFIRM
	confirm_x = 2
	operator_alpha = 0.0
	name_zoom = 0.0
	heart_speed = 0.3
	heart_teleport = false
	_heart_initialized = true
	heart_position = _target_heart_center()


func back_to_keyboard() -> void:
	entry_state = EntryState.KEYBOARD
	selected_x = 1
	selected_y = 1
	operator_alpha = 0.0
	name_zoom = 0.0
	heart_speed = 0.5
	heart_teleport = true
	_heart_initialized = true
	heart_position = _target_heart_center()



func _update_heart(delta : float) -> void:
	var target : Vector2 = _target_heart_center()
	if not _heart_initialized:
		heart_position = target
		_heart_initialized = true
		return
	if absf(target.x - heart_position.x) <= 2.0:
		heart_position.x = target.x
	if absf(target.y - heart_position.y) <= 2.0:
		heart_position.y = target.y
	var dt_mult : float = delta * 30.0
	var move_x : float = (target.x - heart_position.x) * heart_speed
	var move_y : float = (target.y - heart_position.y) * heart_speed
	if heart_teleport and absf(move_x) > 60.0:
		heart_position.x = target.x
	else:
		heart_position.x += move_x * dt_mult
	if heart_teleport and absf(move_y) > 60.0:
		heart_position.y = target.y
	else:
		heart_position.y += move_y * dt_mult


func _target_heart_center() -> Vector2:
	if entry_state == EntryState.CONFIRM:
		if confirm_x == 1:
			return _choice_heart_center("NO", ConfirmChoiceOrigin.x)
		if confirm_x == 4:
			return _choice_heart_center("YES", ConfirmChoiceOrigin.x + ConfirmYesOffsetX)
		return Vector2(ConfirmChoiceOrigin.x + 80.0,
			ConfirmChoiceOrigin.y + _line_center_offset())
	if selected_y < 1 or selected_y > _keyboard_cells.size():
		return Vector2.ZERO
	var row : Array = _keyboard_cells[selected_y - 1] as Array
	if selected_x < 1 or selected_x > row.size():
		return Vector2.ZERO
	var cell : Dictionary = row[selected_x - 1] as Dictionary
	return _choice_heart_center(String(cell.get("key", "")), float(cell.get("x", 0.0)),
		float(cell.get("y", 0.0)))


func _choice_heart_center(text : String, x : float, y : float = -1.0) -> Vector2:
	var width : float = _text_width(_font_main, text, 32)
	var text_top : float = ConfirmChoiceOrigin.y if y < 0.0 else y
	return Vector2(x + width * 0.5, text_top + _line_center_offset())


func _line_center_offset() -> float:
	if _font_main == null:
		return 16.0
	return _font_main.get_height(32) * 0.5


func heart_target() -> Vector2:
	return _target_heart_center()



func closed_emit_cancel() -> void:
	if _closed:
		return
	if not defer_external_actions:
		_closed = true
		cancelled.emit()
		queue_free()
		return
	cancelled.emit()


func closed_emit_confirm() -> void:
	if _closed:
		return
	if not defer_external_actions:
		_closed = true
		name_confirmed.emit(name_text)
		queue_free()
		return
	name_confirmed.emit(name_text)


func close() -> void:
	if _closed:
		return
	_closed = true
	queue_free()


# ---------------------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	_ensure_assets()
	var title_x : float = TitleKeyboardX if entry_state == EntryState.KEYBOARD else TitleConfirmX
	var title : String = TitleKeyboard if entry_state == EntryState.KEYBOARD else TitleConfirm
	_draw_goner_text(view, title, Vector2(title_x, TitleY))

	if entry_state == EntryState.KEYBOARD:
		_draw_keyboard(view)
	else:
		_draw_confirm(view)


func _draw_keyboard(view : UiView) -> void:
	# Typed name centered at y=80; yellow when the limit is reached.
	var name_color : Color = Yellow if name_text.length() >= Limit else White
	var name_width : float = _text_width(_font_main, name_text, 32)
	_draw_text(view, _font_main, Vector2(320.0 - name_width * 0.5, NameCenterY), name_text,
		name_color, 32)

	for y : int in range(_keyboard_cells.size()):
		var row : Array = _keyboard_cells[y] as Array
		for x : int in range(row.size()):
			var cell : Dictionary = row[x - 1] as Dictionary
			if bool(cell.get("hidden", false)):
				continue
			var selected : bool = selected_x == x + 1 and selected_y == y + 1
			var color : Color = Yellow if selected else White
			color.a = operator_alpha
			_draw_text(view, _font_main, Vector2(float(cell.x), float(cell.y)),
				String(cell.key), color, 32)
	_draw_blur_heart(view, 0.5)


func _draw_confirm(view : UiView) -> void:
	# Name preview: scale 1 -> 2, y 80 -> 180, slight per-frame rotation.
	var preview_scale : float = 1.0 + name_zoom / 100.0
	var preview_angle : float = -deg_to_rad(1.0 + randf_range(0.0, 4.0))
	var preview_width : float = _text_width(_font_main, name_text, 32)
	view.draw_set_transform(Vector2(320.0, NameCenterY + name_zoom), preview_angle,
		Vector2(preview_scale, preview_scale))
	_draw_text(view, _font_main, Vector2(-preview_width * 0.5, 0.0), name_text, White, 32)
	view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	for entry : Variant in ConfirmRow:
		var values : Array = entry as Array
		var key : String = String(values[0])
		if _is_hidden_choice(key):
			continue
		var is_no : bool = key == "NO"
		var selected : bool = (is_no and confirm_x == 1) or (not is_no and confirm_x == 4)
		var color : Color = Yellow if selected else White
		color.a = operator_alpha
		var pos_x : float = ConfirmChoiceOrigin.x + (0.0 if is_no else ConfirmYesOffsetX)
		_draw_text(view, _font_main, Vector2(pos_x, ConfirmChoiceOrigin.y), key, color, 32)
	_draw_blur_heart(view, 0.6)


func _draw_blur_heart(view : UiView, alpha : float) -> void:
	if _heart == null:
		return
	var size : Vector2 = _heart.get_size() * 2.0
	var color : Color = SoulRed
	color.a = alpha * operator_alpha
	view.draw_texture_rect(_heart, Rect2(heart_position - size * 0.5, size), false, color)


func _draw_goner_text(view : UiView, text : String, position_ : Vector2) -> void:
	if _font_mono == null or text.is_empty():
		return
	var pulse : float = sin(_elapsed / 14.0)
	var near_alpha : float = 0.3 + pulse * 0.1
	var far_alpha : float = 0.08 + pulse * 0.04
	var pen_x : float = position_.x
	for i : int in range(text.length()):
		var ch : String = text.substr(i, 1)
		var glyph_pos : Vector2 = Vector2(pen_x, position_.y)
		_draw_text(view, _font_mono, glyph_pos, ch, Color(1, 1, 1, 1), 32)
		var near_color : Color = Color(1, 1, 1, near_alpha)
		for offset : Vector2 in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
			_draw_text(view, _font_mono, glyph_pos + offset, ch, near_color, 32)
		var far_color : Color = Color(1, 1, 1, far_alpha)
		for offset : Vector2 in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
			_draw_text(view, _font_mono, glyph_pos + offset, ch, far_color, 32)
		pen_x += _text_width(_font_mono, ch, 32) + GonerSpacing


func _draw_text(view : UiView, font : Font, position_ : Vector2, text : String, color : Color,
		size : int) -> void:
	if font == null or text.is_empty() or color.a <= 0.0:
		return
	var baseline : Vector2 = Vector2(position_.x, position_.y + font.get_ascent(size))
	view.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_width(font : Font, text : String, size : int) -> float:
	if font == null or text.is_empty():
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


func _ensure_assets() -> void:
	if _fontMainCache == null:
		_fontMainCache = DrBattleAssets.font(&"main")
	if _fontMonoCache == null:
		_fontMonoCache = DrBattleAssets.font(&"main_mono")
	if _heartCache == null and ResourceLoader.exists(HeartPath):
		_heartCache = load(HeartPath) as Texture2D
	_font_main = _fontMainCache
	_font_mono = _fontMonoCache
	_heart = _heartCache


func _play(sound_name : String) -> void:
	if boot != null and boot.audio != null:
		var path : String = DrBattleAssets.sound_path(sound_name)
		boot.audio.play_sound(path if not path.is_empty() else sound_name)
