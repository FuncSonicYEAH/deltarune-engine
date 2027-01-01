class_name DrBattleEncounterText
extends Node2D
## Bottom battle encounter text (Kristal's BattleUI encounter_text: Textbox at screen (30, 378),
## width 610, main_mono at 32 px, line_offset 0 and no visible box).
##
## The node is a screen-space sibling of [BattleUi] (like Kristal's encounter_text on the text
## layer), so it stays visible while the action UI slides in/out during dialog and result states.
## Engine inline markup (`{...}`) is stripped for display; `&` becomes a line break and lines wrap
## to the 610 px text width. A lightweight typewriter reveals the wrapped text progressively at the
## TextTyper's `{speed N}` rate (default `{speed 2}` -> 30 chars/s at 60 Hz).
##
## Battle dialogue portraits follow Kristal's Textbox(battle_box=true): a 2x face sprite sits at
## the box anchor (-4, 2) plus the actor's portrait_offset / [face:...] / [facec:...] offsets,
## while text shifts right by 116 px and wraps to 494 px. Speaker metadata comes from
## portrait_path / portrait_offset / face (or actor_id) plus Kristal-style portrait/x/y aliases.

const TEXT_WIDTH : float = DrBattleUiTheme.ENCOUNTER_TEXT_WIDTH
const SCREEN_POSITION : Vector2 = DrBattleUiTheme.ENCOUNTER_TEXT_POSITION
const FACE_WIDTH : float = DrBattleUiTheme.ENCOUNTER_TEXT_FACE_WIDTH
const FACE_ANCHOR : Vector2 = DrBattleUiTheme.ENCOUNTER_FACE_ANCHOR
const FACE_SCALE : Vector2 = DrBattleUiTheme.ENCOUNTER_FACE_SCALE
const FACE_TEXT_SHIFT : float = DrBattleUiTheme.ENCOUNTER_FACE_TEXT_SHIFT
const DEFAULT_FACE_BASE_PATH : String = "face"

## Battle_SetDialog prefixes every battle string with `{speed 2}` -> 2/60 s per character.
const DEFAULT_SPEED_FRAMES : float = 2.0
const REFERENCE_FPS : float = 60.0

var text_color : Color = Color.WHITE
var font_size : int = DrBattleUiTheme.FONT_MAIN_MONO_SIZE
var line_height : float = DrBattleUiTheme.FONT_MAIN_MONO_LINE_HEIGHT

## Revealed character count within the wrapped text (0..total).
var revealed_char_count : int = 0

## True while characters are still being revealed.
var typing : bool = false

## Reveal rate derived from the markup `{speed N}` command (default 30 chars/s).
var chars_per_second : float = REFERENCE_FPS / DEFAULT_SPEED_FRAMES

var _font : Font = null
var _markup : String = ""
var _plain : String = ""
var _lines : Array[String] = []
var _display_text : String = ""
var _display_colors : Array[Color] = []
var _display_sources : Array[int] = []
var _source_colors : Array[Color] = []
var _accumulator : float = 0.0

## Battle dialogue face state (Kristal Textbox.face).
var _face_sprite : Sprite2D = null
var _speaker_meta : Dictionary = {}
var _face_portrait_path : String = ""
var _face_base_path : String = DEFAULT_FACE_BASE_PATH
var _face_initial_expression : String = ""
var _face_expression : String = ""
var _face_actor_offset : Vector2 = Vector2.ZERO
var _face_initial_command_offset : Vector2 = Vector2.ZERO
var _face_command_offset : Vector2 = Vector2.ZERO
var _face_events : Array[Dictionary] = []
var _face_event_index : int = 0


func _init() -> void:
	position = SCREEN_POSITION


func _ready() -> void:
	position = SCREEN_POSITION
	_font = DrBattleAssets.font(&"main_mono")
	_ensure_face_sprite()
	_refresh_face()
	visible = not _lines.is_empty() or not _markup.is_empty()


## Parses `{speed N}` from battle markup (N reference frames per character; 0 = one per frame).
static func markup_speed_frames(markup : String) -> float:
	var search_from : int = 0
	while true:
		var start : int = markup.find("{", search_from)
		if start < 0:
			break
		var end : int = markup.find("}", start + 1)
		if end < 0:
			break
		var body : String = markup.substr(start + 1, end - start - 1).strip_edges()
		if body.begins_with("speed"):
			var rest : String = body.substr(5).strip_edges()
			if not rest.is_empty() and rest.is_valid_float():
				return maxf(0.0, rest.to_float())
		search_from = end + 1
	return DEFAULT_SPEED_FRAMES


static func chars_per_second_for(markup : String) -> float:
	return REFERENCE_FPS / maxf(1.0, markup_speed_frames(markup))


## True when the markup requests the legacy instant reveal (`{instant true}` / `{instant 1}`).
static func markup_is_instant(markup : String) -> bool:
	var search_from : int = 0
	while true:
		var start : int = markup.find("{", search_from)
		if start < 0:
			break
		var end : int = markup.find("}", start + 1)
		if end < 0:
			break
		var body : String = markup.substr(start + 1, end - start - 1).strip_edges()
		if body.begins_with("instant"):
			var rest : String = body.substr(7).strip_edges()
			if rest == "true" or rest == "1":
				return true
		search_from = end + 1
	return false


## Estimated time needed to reveal [param markup] completely (0 when instant/empty).
static func typing_duration_for(markup : String) -> float:
	if markup_is_instant(markup):
		return 0.0
	var plain : String = DrBattleUiDraw.plain_text(markup)
	if plain.is_empty():
		return 0.0
	return float(plain.length()) / chars_per_second_for(markup)


# ---------------------------------------------------------------------------------------
# Battle dialogue speaker metadata / face
# ---------------------------------------------------------------------------------------

## Applies speaker metadata for the next/current battle page. Supported keys:
##   portrait_path, portrait_offset, face (or portrait), actor_id (or actor)
##   offset / x / y (additional face offset, matching Kristal BattleCutscene:text options)
## An empty dictionary removes the portrait. Calling with unchanged metadata is a no-op.
func set_speaker(meta : Dictionary) -> void:
	var normalized : Dictionary = _normalize_speaker_meta(meta)
	if normalized == _speaker_meta:
		return
	_speaker_meta = normalized
	_face_portrait_path = String(normalized.get("portrait_path", ""))
	_face_actor_offset = normalized.get("portrait_offset", Vector2.ZERO) as Vector2
	_face_initial_expression = String(normalized.get("face", ""))
	_face_initial_command_offset = normalized.get("offset", Vector2.ZERO) as Vector2
	_reset_face_to_initial()
	if _markup.is_empty():
		queue_redraw()
		return

	var progress : int = _plain_progress_for_revealed()
	var was_complete : bool = not typing and revealed_char_count >= _display_text.length()
	if was_complete:
		progress = _plain.length()
	_apply_face_events_up_to(progress)
	_rebuild_layout()
	revealed_char_count = _display_count_for_plain_progress(progress)
	if was_complete:
		revealed_char_count = _display_text.length()
	_refresh_face()
	queue_redraw()


func clear_speaker() -> void:
	set_speaker({})


## Normalises speaker metadata and resolves actor_id through OverworldActors (Kristal actor defs).
static func _normalize_speaker_meta(meta : Dictionary) -> Dictionary:
	var source : Dictionary = meta if meta != null else {}

	var actor_id : String = ""
	if source.has("actor_id"):
		actor_id = _meta_string(source.get("actor_id"))
	elif source.has("actor"):
		actor_id = _meta_string(source.get("actor"))
	actor_id = actor_id.strip_edges()

	var actor_def : OverworldActorDef = null
	if not actor_id.is_empty():
		actor_def = OverworldActors.get_def(StringName(actor_id))

	var portrait_path : String = ""
	if source.has("portrait_path"):
		portrait_path = _meta_string(source.get("portrait_path"))
	elif actor_def != null:
		portrait_path = actor_def.portrait_path
	portrait_path = portrait_path.strip_edges()

	var portrait_offset : Vector2 = Vector2.ZERO
	if source.has("portrait_offset"):
		portrait_offset = _meta_vector2(source.get("portrait_offset"))
	elif actor_def != null:
		portrait_offset = actor_def.portrait_offset

	var expression : String = ""
	if source.has("face"):
		expression = _meta_string(source.get("face"))
	elif source.has("portrait"):
		expression = _meta_string(source.get("portrait"))
	elif actor_def != null:
		expression = actor_def.default_face
	expression = expression.strip_edges()

	var command_offset : Vector2 = Vector2.ZERO
	if source.has("offset"):
		command_offset = _meta_vector2(source.get("offset"))
	if source.has("x") or source.has("y"):
		command_offset = Vector2(_meta_float(source.get("x", 0.0)), _meta_float(source.get("y", 0.0)))

	var voice : String = ""
	if source.has("voice"):
		voice = _meta_string(source.get("voice")).strip_edges()
	elif actor_def != null:
		voice = actor_def.voice.strip_edges()

	return {
		"actor_id": actor_id,
		"portrait_path": portrait_path,
		"portrait_offset": portrait_offset,
		"face": expression,
		"offset": command_offset,
		"voice": voice,
	}


static func _meta_string(value : Variant) -> String:
	return "" if value == null else str(value)


static func _meta_float(value : Variant) -> float:
	if value is float or value is int:
		return float(value)
	if value is String and not (value as String).strip_edges().is_empty():
		var text : String = (value as String).strip_edges()
		if text.is_valid_float():
			return text.to_float()
	return 0.0


static func _meta_vector2(value : Variant) -> Vector2:
	if value is Vector2:
		return value as Vector2
	if value is Vector2i:
		return Vector2(value as Vector2i)
	if value is Array and (value as Array).size() >= 2:
		var arr : Array = value as Array
		return Vector2(_meta_float(arr[0]), _meta_float(arr[1]))
	return Vector2.ZERO


func _ensure_face_sprite() -> void:
	if _face_sprite != null and is_instance_valid(_face_sprite):
		return
	_face_sprite = Sprite2D.new()
	_face_sprite.name = "Face"
	_face_sprite.centered = false
	_face_sprite.scale = FACE_SCALE
	_face_sprite.visible = false
	_face_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_face_sprite)


func _reset_face_to_initial() -> void:
	_face_base_path = _face_portrait_path if not _face_portrait_path.is_empty() else DEFAULT_FACE_BASE_PATH
	_face_expression = _face_initial_expression
	_face_command_offset = _face_initial_command_offset
	_face_event_index = 0
	_refresh_face()


## Applies every face event whose plain-text offset is <= [param progress]. Returns true when the
## face visibility changed (the caller must then reflow wrapped text for the 116 px column).
func _apply_face_events_up_to(progress : int) -> bool:
	var was_visible : bool = face_visible()
	while _face_event_index < _face_events.size():
		var event : Dictionary = _face_events[_face_event_index]
		var at : int = int(event.get("at", 0))
		if at > progress:
			break
		_apply_face_event(event)
		_face_event_index += 1
	return was_visible != face_visible()


func _apply_face_event(event : Dictionary) -> void:
	var command : String = String(event.get("command", "")).to_lower()
	var arguments : PackedStringArray = PackedStringArray()
	var args_value : Variant = event.get("arguments", null)
	if args_value is PackedStringArray:
		arguments = args_value as PackedStringArray
	elif args_value is Array:
		for arg : Variant in args_value as Array:
			arguments.append(str(arg))
	match command:
		"face":
			# Kristal Textbox: [face] restores the actor's portrait path when one is defined.
			if not _face_portrait_path.is_empty():
				_face_base_path = _face_portrait_path
			_face_expression = arguments[0].strip_edges() if arguments.size() > 0 else ""
			_face_command_offset = Vector2(_face_argument_float(arguments, 1),
				_face_argument_float(arguments, 2))
		"facec":
			_face_base_path = DEFAULT_FACE_BASE_PATH
			_face_expression = arguments[0].strip_edges() if arguments.size() > 0 else ""
			# Kristal subtracts the actor offset before setFace adds it back, so [facec] offsets
			# are absolute from the textbox face anchor.
			_face_command_offset = Vector2(_face_argument_float(arguments, 1),
				_face_argument_float(arguments, 2)) - _face_actor_offset
	_refresh_face()


static func _face_argument_float(arguments : PackedStringArray, index : int) -> float:
	if index < 0 or index >= arguments.size():
		return 0.0
	var text_value : String = arguments[index].strip_edges()
	if text_value.is_empty() or not text_value.is_valid_float():
		return 0.0
	return text_value.to_float()


func _refresh_face() -> void:
	_ensure_face_sprite()
	if _face_sprite == null:
		return
	var texture : Texture2D = null
	if not _face_expression.is_empty():
		texture = DrFaceLibrary.texture(_face_base_path, _face_expression)
	_face_sprite.texture = texture
	_face_sprite.visible = texture != null and not _plain.is_empty()
	_face_sprite.scale = FACE_SCALE
	_face_sprite.position = FACE_ANCHOR + _face_actor_offset + _face_command_offset


func face_sprite() -> Sprite2D:
	if _face_sprite != null and is_instance_valid(_face_sprite):
		return _face_sprite
	return null


## True while a portrait texture is visible beside the current text.
func face_visible() -> bool:
	var sprite : Sprite2D = face_sprite()
	return sprite != null and sprite.visible and sprite.texture != null


func face_texture() -> Texture2D:
	var sprite : Sprite2D = face_sprite()
	return sprite.texture if sprite != null and sprite.visible else null


## Current portrait base path (actor portrait_path, or "face" after [facec:...]).
func face_path() -> String:
	return _face_base_path


## Actor portrait_path of the current speaker (unchanged by [facec:...]).
func face_source_portrait_path() -> String:
	return _face_portrait_path


## Resolved Kristal voice name for the current battle speaker ("" for none).
func speaker_voice() -> String:
	return String(_speaker_meta.get("voice", ""))


func face_expression() -> String:
	return _face_expression


## Effective local face offset from the textbox anchor (actor offset + command offset).
func face_offset() -> Vector2:
	return _face_actor_offset + _face_command_offset


## Screen-space rectangle covered by the scaled face texture; empty when no face is shown.
func face_rect() -> Rect2:
	if not face_visible():
		return Rect2()
	var texture : Texture2D = _face_sprite.texture
	var sprite_scale : Vector2 = _face_sprite.scale.abs()
	return Rect2(position + _face_sprite.position, texture.get_size() * sprite_scale)


## Screen-space origin of the text (shifted right by 116 px while a face is visible).
func text_position() -> Vector2:
	return position + Vector2(_text_x_offset(), 0.0)


func _text_x_offset() -> float:
	return FACE_TEXT_SHIFT if face_visible() else 0.0


func text_wrap_width() -> float:
	return TEXT_WIDTH - _text_x_offset()


# ---------------------------------------------------------------------------------------
# Typewriter / layout
# ---------------------------------------------------------------------------------------

## Replaces the displayed markup and restarts the typewriter. Same markup is a no-op unless
## [param force] is true. [param instant] reveals the full text immediately without playing the
## typewriter (Kristal setEncounterText(..., true) when switching action-select party members).
func set_markup(value : String, force : bool = false, instant : bool = false) -> void:
	var next : String = value if value != null else ""
	if not force and next == _markup:
		return
	_markup = next
	var parsed : Dictionary = DrBattleUiDraw.parse_battle_markup(next)
	_plain = String(parsed.get("text", ""))
	_source_colors.clear()
	var colors_value : Variant = parsed.get("colors", [])
	if colors_value is Array:
		for color_value : Variant in colors_value as Array:
			_source_colors.append(color_value as Color if color_value is Color else text_color)
	_face_events.clear()
	var events_value : Variant = parsed.get("face_events", [])
	if events_value is Array:
		for event_value : Variant in events_value as Array:
			if event_value is Dictionary:
				_face_events.append((event_value as Dictionary).duplicate(true))
	chars_per_second = chars_per_second_for(next)
	_accumulator = 0.0

	_reset_face_to_initial()
	var reveal_immediately : bool = instant or markup_is_instant(next)
	if reveal_immediately:
		_apply_face_events_up_to(_plain.length())
	else:
		_apply_face_events_up_to(0)
	_rebuild_layout()
	if reveal_immediately:
		revealed_char_count = _display_text.length()
		typing = false
	else:
		revealed_char_count = 0
		typing = not _display_text.is_empty()
	visible = not _lines.is_empty()
	queue_redraw()


## Clears the encounter textbox.
func clear() -> void:
	set_markup("")


## Advances the typewriter by [param delta] seconds (called from BattleUi.step / _process).
func step(delta : float) -> void:
	if not typing or delta <= 0.0:
		return
	_accumulator += delta * chars_per_second
	var advance : int = int(floor(_accumulator + 0.000001))
	if advance <= 0:
		return
	_accumulator -= float(advance)
	revealed_char_count = mini(_display_text.length(), revealed_char_count + advance)
	_sync_face_events_for_revealed_progress()
	if revealed_char_count >= _display_text.length():
		revealed_char_count = _display_text.length()
		typing = false
		_accumulator = 0.0
	queue_redraw()


## Applies face markup up to the current reveal position and reflows if visibility changed.
func _sync_face_events_for_revealed_progress() -> void:
	var progress : int = _plain_progress_for_revealed()
	var visibility_changed : bool = _apply_face_events_up_to(progress)
	if visibility_changed:
		_rebuild_layout()
		revealed_char_count = _display_count_for_plain_progress(progress)


## Reveals the entire text immediately.
func finish_typing() -> void:
	var visibility_changed : bool = _apply_face_events_up_to(_plain.length())
	if visibility_changed:
		_rebuild_layout()
	revealed_char_count = _display_text.length()
	typing = false
	_accumulator = 0.0
	queue_redraw()


func is_typing() -> bool:
	return typing


func get_markup() -> String:
	return _markup


func get_plain_text() -> String:
	return _plain


## Wrapped text with the currently revealed prefix only.
func get_revealed_text() -> String:
	return _display_text.substr(0, revealed_char_count)


func get_lines() -> Array[String]:
	return _lines.duplicate()


func is_empty() -> bool:
	return _plain.is_empty()


func _rebuild_layout() -> void:
	if _plain.is_empty():
		_lines.clear()
		_display_text = ""
		_display_colors.clear()
		_display_sources.clear()
		return
	_lines = DrBattleUiDraw.wrap_plain_text(_font, _plain, text_wrap_width(), font_size)
	_display_text = "\n".join(PackedStringArray(_lines))
	var built : Dictionary = _build_display_metadata(_plain, _source_colors, _lines)
	_display_colors.clear()
	var colors_value : Variant = built.get("colors", [])
	if colors_value is Array:
		for color_value : Variant in colors_value as Array:
			_display_colors.append(color_value as Color)
	_display_sources.clear()
	var sources_value : Variant = built.get("sources", [])
	if sources_value is Array:
		for source_value : Variant in sources_value as Array:
			_display_sources.append(int(source_value))


## Plain-text progress (number of source characters consumed) for the current displayed prefix.
func _plain_progress_for_revealed() -> int:
	var progress : int = 0
	var limit : int = mini(revealed_char_count, _display_sources.size())
	for i : int in range(limit):
		var source_index : int = _display_sources[i]
		if source_index >= 0 and source_index + 1 > progress:
			progress = source_index + 1
	return progress


## Number of displayed characters covering the first [param progress] plain characters.
func _display_count_for_plain_progress(progress : int) -> int:
	if progress <= 0:
		return 0
	if progress >= _plain.length():
		return _display_text.length()
	var count : int = 0
	for i : int in range(_display_sources.size()):
		var source_index : int = _display_sources[i]
		if source_index >= 0 and source_index >= progress:
			break
		count = i + 1
	return count


## Maps the parsed unwrapped color list onto the wrapped display string (which inserts line
## breaks and drops the space at word-wrap points) by walking source and display in order.
## Returns {"colors": Array[Color], "sources": Array[int]} with a parallel plain source index
## per display character (-1 for wrap-inserted newlines).
func _build_display_metadata(plain : String, source_colors : Array[Color],
		lines : Array[String]) -> Dictionary:
	var result : Array[Color] = []
	var sources : Array[int] = []
	var source_index : int = 0
	var plain_length : int = plain.length()
	for line_index : int in range(lines.size()):
		var line : String = lines[line_index]
		for char_index : int in range(line.length()):
			var wanted : String = line[char_index]
			while source_index < plain_length and plain[source_index] != wanted:
				var skipped : String = plain[source_index]
				if skipped == " " or skipped == "\t" or skipped == "\n":
					source_index += 1
				else:
					break
			if source_index < plain_length and plain[source_index] == wanted:
				result.append(source_colors[source_index] as Color if source_index < source_colors.size() else text_color)
				sources.append(source_index)
				source_index += 1
			else:
				result.append(text_color)
				sources.append(-1)
		if line_index < lines.size() - 1:
			result.append(text_color)
			sources.append(-1)
	return {"colors": result, "sources": sources}


func _draw() -> void:
	if _font == null or _lines.is_empty() or revealed_char_count <= 0:
		return
	var origin_x : float = _text_x_offset()
	var remaining : int = revealed_char_count
	var display_index : int = 0
	for i : int in range(_lines.size()):
		if remaining <= 0:
			break
		var line : String = _lines[i]
		if not line.is_empty():
			var visible_count : int = mini(line.length(), remaining)
			if visible_count > 0:
				var run_start : int = 0
				var run_color : Color = _display_colors[display_index] \
					if display_index < _display_colors.size() else text_color
				var x_pos : float = 0.0
				for char_index : int in range(1, visible_count + 1):
					var next_color : Color = _display_colors[display_index + char_index] \
						if display_index + char_index < _display_colors.size() else run_color
					if char_index == visible_count or next_color != run_color:
						var segment : String = line.substr(run_start, char_index - run_start)
						if not segment.is_empty():
							DrBattleUiDraw.text(self, _font,
								Vector2(origin_x + x_pos, float(i) * line_height), segment, run_color, font_size)
							x_pos += DrBattleUiDraw.text_width(_font, segment, font_size)
						run_start = char_index
						run_color = next_color
		display_index += line.length() + 1
		remaining -= line.length() + 1
