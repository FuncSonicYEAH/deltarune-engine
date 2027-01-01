class_name DrChapterSelect
extends UiScreen
## Deltarune chapter-select screen, ported from the Obscura Chapters Kristal library
## (ChapterSelect.lua): full-screen scrolling chapter list with chapter icons/names, save-slot
## stars, Play / Do Not inline confirmation, Quit / Options row, intro fade/scroll and cursor.
## Chapter definitions are data-driven through the `chapters` dictionary below (key = chapter
## number/id, value = {name, image, scene, optional unlocked/saves/enter_sound}). This template
## ships with only Chapter 1 ("Test Chapter"); missing rows become empty placeholders up to seven
## rows. `enter_sound` names the AudioService sound (or res:// path) played when entering the
## chapter; absent/empty uses DEFAULT_ENTER_SOUND, and "none" disables the sound.

enum State { SELECT, CHAPTER }

const DefaultChapterScene : String = "res://src/game/rooms/room_menu.tscn"
## Default transition sound played when a chapter has no custom `enter_sound`.
const DEFAULT_ENTER_SOUND : String = "ui_spooky_action"
const CHAPTER_ROW_COUNT : int = 7
const DEFAULT_CHAPTER_ICON_PATH : String = "res://assets/dr/sprites/chapters/ch1.png"
const DEFAULT_CHAPTER_ICON : Texture2D = preload(DEFAULT_CHAPTER_ICON_PATH)

## Default per-chapter definitions. Each entry combines the chapter name, chapter icon
## (`Texture2D`) and the room scene it jumps to.
const DEFAULT_CHAPTERS : Dictionary = {
	"1": {
		"name": "Test Chapter",
		"image": DEFAULT_CHAPTER_ICON,
		"scene": DefaultChapterScene,
		"saves": true,
		"enter_sound": DEFAULT_ENTER_SOUND,
	},
}

const ROW_X : float = 49.0
const ROW_Y : float = 15.0
const ROW_STEP : float = 60.0
const ROW_SEPARATOR_Y : float = 49.0
const BOTTOM_BAR_Y : float = 428.0
const BOTTOM_BAR_HEIGHT : float = 52.0
const QUIT_TEXT_POSITION : Vector2 = Vector2(210.0, 434.0)
const OPTIONS_TEXT_POSITION : Vector2 = Vector2(352.0, 434.0)
const QUIT_HEART_POSITION : Vector2 = Vector2(180.0, 442.0)
const OPTIONS_HEART_POSITION : Vector2 = Vector2(322.0, 442.0)
const CHAPTER_TEXT_OFFSET : Vector2 = Vector2(1.0, 1.0)
const NAME_CENTER_LOCAL_X : float = 311.0
const ICON_LOCAL_POSITION : Vector2 = Vector2(504.0, -5.0)
const PLAY_TEXT_LOCAL : Vector2 = Vector2(201.0, 1.0)
const DO_NOT_TEXT_LOCAL : Vector2 = Vector2(381.0, 1.0)
const PLAY_HEART_LOCAL_X : float = 171.0
const DO_NOT_HEART_LOCAL_X : float = 351.0
const NORMAL_HEART_LOCAL : Vector2 = Vector2(-29.0, 9.0)
const ROW_HEART_LOCAL_Y : float = 9.0
const STAR_LOCAL_POSITION : Vector2 = Vector2(131.0, 1.0)
const STAR_STEP_Y : float = 12.0
const FONT_SIZE : int = 32
const ROW_SEPARATOR_COLOR : Color = Color(43.0 / 255.0, 43.0 / 255.0, 43.0 / 255.0, 1.0)
const SOUL_COLOR : Color = Color(1.0, 0.0, 0.0, 1.0)
const COLOR_WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)
const COLOR_YELLOW : Color = Color(1.0, 1.0, 0.0, 1.0)
const COLOR_GRAY : Color = Color(0.5, 0.5, 0.5, 1.0)
const TEXTURE_ROOT : String = "res://assets/dr/sprites/chapters/"

signal quit_requested
signal options_requested
signal chapter_selected(scene_path: String)

var state : int = State.SELECT
var selected_x : int = 1
var selected_y : int = 1
var scroll : float = -40.0
var alpha : float = 0.0
var input_enabled : bool = true
var skip_input_frames : int = 0
## Obscura config `interactable_while_fading` defaults to true: the screen accepts input during
## the one-second intro fade/scroll.
var interactable_while_fading : bool = true
## Dictionary keyed by chapter number/id. Each value is a chapter definition dictionary with
## `name`, `image` (`Texture2D` chapter icon) and `scene` (target room), plus optional
## `unlocked`, `saves` and `enter_sound` (AudioService sound name/path, "none" for silent).
## Customize through ChapterSelectRoom's exported `chapters`.
var chapters : Dictionary = {}

var _closed : bool = false
var _font_main : Font = null
var _heart : Texture2D = null
var _textures : Dictionary = {}

var _scroll_from : float = -40.0
var _scroll_to : float = 0.0
var _scroll_time : float = 0.0
var _scroll_duration : float = 1.0
var _scroll_tween_kind : int = AnimTween.Quad
var _scroll_ease_kind : int = AnimEase.Out
var _scroll_active : bool = false
var _last_scroll_target : float = -40.0
var _slot_saves : Array[bool] = []
var _rows : Array[Dictionary] = []


var is_open : bool:
	get:
		return not _closed and is_inside_tree()


static func open(boot_ : GameBootstrap = null,
		chapter_definitions : Dictionary = {}) -> DrChapterSelect:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null:
		return null
	var existing : DrChapterSelect = boot_.world.ui_layer.get_node_or_null(
		"DrChapterSelect") as DrChapterSelect
	if existing != null and is_instance_valid(existing):
		if existing.is_open:
			if not chapter_definitions.is_empty():
				existing.set_chapters(chapter_definitions)
			return existing
		existing.name = "DrChapterSelectClosing"
	var panel : DrChapterSelect = DrChapterSelect.new()
	panel.name = "DrChapterSelect"
	panel.chapters = normalize_chapters(chapter_definitions)
	boot_.world.ui_layer.add_child(panel)
	return panel


## Reads a chapter's custom enter sound from its definition (supports common aliases).
## Returns "" when omitted/empty, "none" when muted, otherwise the sound name/path.
static func chapter_enter_sound(definition : Dictionary) -> String:
	if definition == null:
		return ""
	for key : String in ["enter_sound", "enter_sfx", "sound", "sfx", "enterSound"]:
		if definition.has(key):
			var value : Variant = definition[key]
			if value == null:
				return ""
			if value is bool:
				return "" if bool(value) else "none"
			return str(value).strip_edges()
	return ""


## Resolves a chapter definition's enter sound, defaulting to [constant DEFAULT_ENTER_SOUND].
static func resolved_chapter_enter_sound(definition : Dictionary) -> String:
	var sound : String = chapter_enter_sound(definition)
	return DEFAULT_ENTER_SOUND if sound.is_empty() else sound


## Deep-copies chapter definitions and falls back to the built-in default chapter when empty.
static func normalize_chapters(definitions : Dictionary) -> Dictionary:
	var result : Dictionary = {}
	for raw_key : Variant in definitions.keys():
		var value : Variant = definitions[raw_key]
		if value is Dictionary:
			# Shallow-copy the definition so Texture2D resources stay shared/referenceable.
			result[raw_key] = (value as Dictionary).duplicate(false)
	if result.is_empty():
		return DEFAULT_CHAPTERS.duplicate(true)
	return result


static func _chapter_key_sort_value(key : Variant) -> String:
	var text : String = str(key)
	if text.is_valid_int():
		return "%012d" % text.to_int()
	return "z" + text


## Replaces the chapter dictionary and rebuilds the visible rows/textures.
func set_chapters(definitions : Dictionary) -> void:
	chapters = normalize_chapters(definitions)
	_rebuild_rows()


## Sets one chapter definition (keyed by chapter number/id, e.g. "1"); an empty dictionary removes
## that chapter and leaves an empty placeholder row.
func set_chapter_definition(chapter_key : String, definition : Dictionary) -> void:
	var updated : Dictionary = chapters.duplicate(false)
	if definition.is_empty():
		updated.erase(chapter_key)
	else:
		updated[chapter_key] = definition.duplicate(false)
	set_chapters(updated)


## Visible rows including the appended empty placeholders (read-only copy for tooling/tests).
func chapter_rows() -> Array[Dictionary]:
	return _rows.duplicate(true)


## Enter sound configured for the currently selected chapter (resolved default when omitted).
func selected_chapter_enter_sound() -> String:
	if selected_y < 1 or selected_y > _rows.size():
		return DEFAULT_ENTER_SOUND
	var sound : String = String((_rows[selected_y - 1] as Dictionary).get("enter_sound", "")).strip_edges()
	return DEFAULT_ENTER_SOUND if sound.is_empty() else sound


func _rebuild_rows() -> void:
	_rows.clear()
	var keys : Array = chapters.keys()
	keys.sort_custom(func(a : Variant, b : Variant) -> bool:
		return _chapter_key_sort_value(a) < _chapter_key_sort_value(b))
	for raw_key : Variant in keys:
		var value : Variant = chapters[raw_key]
		if not (value is Dictionary):
			continue
		var definition : Dictionary = value as Dictionary
		var key_text : String = str(raw_key)
		var number_text : String = str(key_text.to_int()) if key_text.is_valid_int() else key_text
		var placeholder : bool = bool(definition.get("placeholder", false))
		var entry_name : String = String(definition.get("name", ""))
		var raw_image : Variant = definition.get("image", null)
		var entry_image : Texture2D = raw_image as Texture2D if raw_image is Texture2D else null
		var entry_scene : String = String(definition.get("scene", ""))
		_rows.append({
			"key": key_text,
			"number": number_text,
			"name": entry_name,
			"image": entry_image,
			"scene": entry_scene,
			"unlocked": bool(definition.get("unlocked", true)) and not placeholder,
			"saves": bool(definition.get("saves", false)),
			"enter_sound": chapter_enter_sound(definition),
			"placeholder": placeholder,
		})
	var total_rows : int = maxi(CHAPTER_ROW_COUNT, _rows.size())
	for row_index : int in range(_rows.size(), total_rows):
		var placeholder_key : String = str(row_index + 1)
		_rows.append({
			"key": placeholder_key,
			"number": placeholder_key,
			"name": "",
			"image": null,
			"scene": "",
			"unlocked": false,
			"saves": false,
			"enter_sound": "",
			"placeholder": true,
		})


func _resolved_chapter_scene(chapter : Dictionary) -> String:
	var scene : String = String(chapter.get("scene", "")).strip_edges()
	if scene.is_empty():
		scene = DefaultChapterScene
	return scene


func _on_init() -> void:
	_font_main = DrBattleAssets.font(&"main")
	_heart = DrBattleAssets.player_texture("heart_menu")
	if chapters.is_empty():
		chapters = normalize_chapters(chapters)
	_rebuild_rows()
	_textures["star"] = _load_texture("star_1")
	_textures["empty_star"] = _load_texture("star_2")
	_textures["blank"] = _load_texture("blank")
	_textures["crystal"] = _load_texture("crystal")
	_textures["dot"] = _load_texture("dot")
	state = State.SELECT
	selected_x = 1
	selected_y = 1
	scroll = -40.0
	alpha = 0.0
	_closed = false
	input_enabled = true
	skip_input_frames = 0
	_last_scroll_target = scroll
	_refresh_slot_saves()
	# Obscura intro: 1s fade from alpha 0 and a 1s Out-Quad scroll from -40 to 0.
	_start_scroll_tween(0.0, 1.0, AnimTween.Quad, AnimEase.Out)


func _refresh_slot_saves() -> void:
	_slot_saves.clear()
	var boot_ : GameBootstrap = boot
	for slot_index : int in range(SaveService.SlotCount):
		var has_save : bool = false
		if boot_ != null and boot_.save != null:
			has_save = boot_.save.has_save(SaveService.slot_key(slot_index))
		_slot_saves.append(has_save)


func _load_texture(name : String) -> Texture2D:
	var path : String = name
	if not path.begins_with("res://"):
		path = TEXTURE_ROOT + name
		if path.get_extension().is_empty():
			path += ".png"
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _process(delta : float) -> void:
	super._process(delta)


func _on_update(delta : float) -> void:
	if _closed:
		return
	if alpha < 1.0:
		alpha = minf(1.0, alpha + delta)
	_update_scroll_tween(delta)
	if skip_input_frames > 0:
		skip_input_frames -= 1
		return
	if not input_enabled or (alpha < 1.0 and not interactable_while_fading):
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.input == null:
		return
	if state == State.SELECT:
		_update_select(boot_, boot_.input)
	else:
		_update_chapter(boot_, boot_.input)


func _start_scroll_tween(target : float, duration : float, kind : int, ease_kind : int) -> void:
	_scroll_from = scroll
	_scroll_to = target
	_scroll_time = 0.0
	_scroll_duration = maxf(0.0001, duration)
	_scroll_tween_kind = kind
	_scroll_ease_kind = ease_kind
	_scroll_active = true


func _update_scroll_tween(delta : float) -> void:
	if not _scroll_active:
		return
	_scroll_time += delta
	var t : float = clampf(_scroll_time / _scroll_duration, 0.0, 1.0)
	scroll = Easing.tween_float(_scroll_from, _scroll_to, t, _scroll_tween_kind, _scroll_ease_kind)
	if t >= 1.0:
		scroll = _scroll_to
		_scroll_active = false
		if is_zero_approx(_scroll_to) and _last_scroll_target < 0.0:
			# Obscura intro tween callback: last_scroll_target = 0; updateScroll().
			_last_scroll_target = 0.0


func _scroll_target() -> float:
	if selected_y > _rows.size():
		return _last_scroll_target
	var target : float = 0.0
	if selected_y <= 4:
		target = 0.0
	elif selected_y > _rows.size() - 4:
		target = 60.0 * float(_rows.size() - 7)
	else:
		target = 60.0 * float(selected_y - 4)
	_last_scroll_target = maxf(0.0, target)
	return _last_scroll_target


func _update_scroll() -> void:
	var target : float = _scroll_target()
	if is_equal_approx(target, scroll) or (_scroll_active and is_equal_approx(target, _scroll_to)):
		return
	var duration : float = lerpf(1.0, 0.3, clampf(alpha, 0.0, 1.0))
	_start_scroll_tween(target, duration, AnimTween.Quint, AnimEase.Out)


func _is_valid_selection(y : int) -> bool:
	if y < 1 or y > _rows.size():
		return true
	var row : Dictionary = _rows[y - 1] as Dictionary
	return bool(row.get("unlocked", true)) and not bool(row.get("placeholder", false))


func _wrap_selection(y : int) -> int:
	var count : int = _rows.size() + 1
	return posmod(y - 1, count) + 1


func _update_select(boot_ : GameBootstrap, input : InputService) -> void:
	var old_x : int = selected_x
	var old_y : int = selected_y
	if input.is_pressed(UtInput.Down):
		var guard : int = 0
		while guard < 64:
			selected_y += 1
			guard += 1
			if _is_valid_selection(selected_y):
				break
	elif input.is_pressed(UtInput.Up):
		var guard : int = 0
		while guard < 64:
			selected_y -= 1
			guard += 1
			if _is_valid_selection(selected_y):
				break
	elif input.is_pressed(UtInput.Left):
		selected_x = 1
	elif input.is_pressed(UtInput.Right):
		selected_x = 2
	if selected_y != _rows.size() + 1:
		selected_x = 1
	selected_y = _wrap_selection(selected_y)
	if old_x != selected_x or old_y != selected_y:
		_play(boot_, "ui_move")
	if input.is_pressed(UtInput.Confirm):
		if selected_y <= _rows.size():
			_handle_chapter(boot_, selected_y)
		elif selected_x == 1:
			_play(boot_, "ui_select")
			input_enabled = false
			quit_requested.emit()
		else:
			_play(boot_, "ui_select")
			input_enabled = false
			options_requested.emit()
	_update_scroll()


func _handle_chapter(boot_ : GameBootstrap, position : int) -> void:
	if position < 1 or position > _rows.size():
		return
	var chapter : Dictionary = _rows[position - 1] as Dictionary
	if not bool(chapter.get("unlocked", true)) or bool(chapter.get("placeholder", false)):
		return
	_play(boot_, "ui_select")
	state = State.CHAPTER
	selected_x = 1


func _update_chapter(boot_ : GameBootstrap, input : InputService) -> void:
	var old_x : int = selected_x
	if input.is_pressed(UtInput.Right):
		selected_x += 1
	elif input.is_pressed(UtInput.Left):
		selected_x -= 1
	selected_x = clampi(selected_x, 1, 2)
	if old_x != selected_x:
		_play(boot_, "ui_move")
	if input.is_pressed(UtInput.Confirm) and selected_x == 1:
		_start_enter_chapter(boot_)
		return
	if input.is_pressed(UtInput.Cancel) or input.is_pressed(UtInput.Confirm):
		_play(boot_, "ui_cancel")
		selected_x = 1
		state = State.SELECT


func _start_enter_chapter(boot_ : GameBootstrap) -> void:
	var chapter : Dictionary = _rows[selected_y - 1] as Dictionary
	var scene : String = _resolved_chapter_scene(chapter)
	if scene.is_empty():
		return
	input_enabled = false
	_play(boot_, "ui_select")
	chapter_selected.emit(scene)


func _play(boot_ : GameBootstrap, sound_name : String) -> void:
	if boot_ == null or boot_.audio == null:
		return
	var path : String = DrBattleAssets.sound_path(sound_name)
	if not path.is_empty():
		boot_.audio.play_sound(path)


func close() -> void:
	if _closed:
		return
	_closed = true
	queue_free()


# ---------------------------------------------------------------------------------------
# Drawing (Obscura ChapterSelect:draw / drawChapter)
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	view.draw_rect(Rect2(0.0, 0.0, 640.0, 480.0), Color.BLACK, true)
	var content_alpha : float = clampf(alpha, 0.0, 1.0)
	var row_y : float = ROW_Y - scroll
	for index : int in range(_rows.size()):
		_draw_chapter(view, index + 1, _rows[index] as Dictionary, row_y, content_alpha)
		row_y += ROW_STEP
	_draw_bottom_bar(view, content_alpha)


func _chapter_color(index : int, chapter : Dictionary, content_alpha : float) -> Color:
	var color : Color = COLOR_WHITE
	if selected_y == index:
		color = COLOR_YELLOW
	elif not bool(chapter.get("unlocked", true)):
		color = COLOR_GRAY
	color.a = content_alpha
	return color


func _draw_separator(view : UiView, row_y : float, content_alpha : float) -> void:
	var separator : Color = ROW_SEPARATOR_COLOR
	separator.a = content_alpha
	view.draw_line(Vector2(0.0, row_y + ROW_SEPARATOR_Y),
		Vector2(640.0, row_y + ROW_SEPARATOR_Y), separator, 2.0)


func _draw_chapter(view : UiView, index : int, chapter : Dictionary, row_y : float,
		content_alpha : float) -> void:
	if bool(chapter.get("placeholder", false)):
		_draw_separator(view, row_y, content_alpha)
		return
	var color : Color = _chapter_color(index, chapter, content_alpha)
	var x : float = ROW_X
	_draw_text(view, _font_main, Vector2(x + CHAPTER_TEXT_OFFSET.x, row_y + CHAPTER_TEXT_OFFSET.y),
		_t("ui.chapter_select.chapter", "Chapter") + " " + String(chapter.get("number", str(index))),
		color)
	var icon : Texture2D = chapter.get("image", null) as Texture2D
	if icon == null:
		icon = _textures.get("blank") as Texture2D
	if icon != null:
		view.draw_texture_rect(icon, Rect2(x + ICON_LOCAL_POSITION.x, row_y + ICON_LOCAL_POSITION.y,
			icon.get_width() * 2.0, icon.get_height() * 2.0), false, color)
	if state == State.CHAPTER and selected_y == index:
		var play_color : Color = COLOR_YELLOW if selected_x == 1 else COLOR_WHITE
		play_color.a = content_alpha
		var do_not_color : Color = COLOR_YELLOW if selected_x == 2 else COLOR_WHITE
		do_not_color.a = content_alpha
		_draw_text(view, _font_main, Vector2(x + PLAY_TEXT_LOCAL.x, row_y + PLAY_TEXT_LOCAL.y),
			_t("ui.chapter_select.play", "Play"), play_color)
		_draw_text(view, _font_main, Vector2(x + DO_NOT_TEXT_LOCAL.x, row_y + DO_NOT_TEXT_LOCAL.y),
			_t("ui.chapter_select.do_not", "Do Not"), do_not_color)
		var heart_x : float = x + (PLAY_HEART_LOCAL_X if selected_x == 1 else DO_NOT_HEART_LOCAL_X)
		_draw_heart(view, Vector2(heart_x, row_y + ROW_HEART_LOCAL_Y), content_alpha)
	else:
		var name_text : String = String(chapter.get("name", ""))
		_draw_text_centered(view, _font_main, x + NAME_CENTER_LOCAL_X,
			row_y + CHAPTER_TEXT_OFFSET.y, name_text, color)
		if selected_y == index:
			_draw_heart(view, Vector2(x + NORMAL_HEART_LOCAL.x, row_y + NORMAL_HEART_LOCAL.y),
				content_alpha)
	# Save-slot stars (completion_file/normal_file in Obscura; this template uses existing saves).
	if bool(chapter.get("saves", false)):
		var star : Texture2D = _textures.get("star") as Texture2D
		if star != null:
			for slot_index : int in range(mini(SaveService.SlotCount, _slot_saves.size())):
				if bool(_slot_saves[slot_index]):
					var star_alpha : Color = COLOR_WHITE
					star_alpha.a = content_alpha
					view.draw_texture_rect(star, Rect2(
						x + STAR_LOCAL_POSITION.x, row_y + STAR_LOCAL_POSITION.y
							+ STAR_STEP_Y * float(slot_index),
						star.get_width(), star.get_height()), false, star_alpha)
	# Separator under the row.
	_draw_separator(view, row_y, content_alpha)


func _draw_bottom_bar(view : UiView, content_alpha : float) -> void:
	# Full-width opaque black bar covering the scrolled rows below the visible list.
	view.draw_rect(Rect2(0.0, BOTTOM_BAR_Y, 640.0, BOTTOM_BAR_HEIGHT), Color.BLACK, true)

	var bottom_row : int = _rows.size() + 1
	var quit_selected : bool = selected_y == bottom_row and selected_x == 1
	var options_selected : bool = selected_y == bottom_row and selected_x == 2
	var quit_color : Color = COLOR_YELLOW if quit_selected else COLOR_WHITE
	quit_color.a = content_alpha
	var options_color : Color = COLOR_YELLOW if options_selected else COLOR_WHITE
	options_color.a = content_alpha
	_draw_text(view, _font_main, QUIT_TEXT_POSITION, _t("ui.chapter_select.quit", "Quit"), quit_color)
	_draw_text(view, _font_main, OPTIONS_TEXT_POSITION,
		_t("ui.chapter_select.options", "Options"), options_color)
	if quit_selected:
		_draw_heart(view, QUIT_HEART_POSITION, content_alpha)
	if options_selected:
		_draw_heart(view, OPTIONS_HEART_POSITION, content_alpha)


## Current save-slot star flags captured when the screen opens (slot 0..2).
func slot_save_flags() -> Array[bool]:
	return _slot_saves.duplicate()


func _draw_heart(view : UiView, top_left : Vector2, content_alpha : float) -> void:
	if _heart == null:
		return
	var color : Color = SOUL_COLOR
	color.a = content_alpha
	view.draw_texture_rect(_heart, Rect2(top_left, _heart.get_size() * 2.0), false, color)


func _draw_text(view : UiView, font : Font, top_left : Vector2, text : String, color : Color,
		size : int = FONT_SIZE) -> void:
	if font == null or text.is_empty() or color.a <= 0.0:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + font.get_ascent(size))
	view.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _draw_text_centered(view : UiView, font : Font, center_x : float, top_y : float,
		text : String, color : Color) -> void:
	if font == null or text.is_empty() or color.a <= 0.0:
		return
	var width : float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
	_draw_text(view, font, Vector2(center_x - width * 0.5, top_y), text, color)


func _t(key : String, fallback : String) -> String:
	if key.is_empty():
		return fallback
	if boot != null and boot.lang != null:
		return boot.lang.get_string(key, fallback)
	return fallback
