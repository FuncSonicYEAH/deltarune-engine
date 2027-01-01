class_name DrBattleSpeechBubble
extends Node2D
## Kristal SpeechBubble port (src/engine/game/battle/ui/speechbubble.lua) for battle battlers.
##
## Draws the chapter 1 "round" bubble, the chapter 2+ "cyber" bubble or the fixed "long_right"
## bubble from the imported assets/dr/sprites/bubbles set, auto-sizes around a TextTyper and
## anchors its tail to the speaker's side. It can be spawned for enemies and party members.

signal finished

const DEFAULT_STYLE : String = "round"
const REFERENCE_FPS : float = 30.0

## Bubble layout metadata (Kristal assets/bubbles/*.json).
const STYLE_SPECS : Dictionary = {
	"round": {
		"auto": true,
		"sprites": {
			"left": "round_side", "right": "round_side", "top": "round_side",
			"bottom": "round_side", "top_left": "round_top_left",
			"top_right": "round_top_right", "bottom_left": "round_bottom_left",
			"bottom_right": "round_bottom_right", "tail": "round_tail", "fill": "fill",
		},
		"padding": Vector4(0.0, 0.0, 0.0, 0.0),
	},
	"cyber": {
		"auto": true,
		"sprites": {
			"left": "cyber", "right": "cyber", "top": "cyber", "bottom": "cyber",
			"top_left": null, "top_right": null, "bottom_left": null,
			"bottom_right": null, "tail": "cyber_tail", "fill": "fill",
		},
		# left, top, right, bottom
		"padding": Vector4(5.0, 5.0, 6.0, 5.0),
	},
	"long_right": {
		"auto": false,
		"sprites": "long_right",
		"text_bounds": Rect2(26.0, 5.0, 120.0, 80.0),
	},
}

const FONT_SIZES : Dictionary = {
	&"small": 16,
	&"main": 32,
	&"main_mono": 32,
}

var style_name : String = DEFAULT_STYLE
var right : bool = false
var auto_advance : bool = false
var advance_enabled : bool = true
var auto_update : bool = true
var speaker : Variant = null
var text_value : String = ""

## Current bubble frame dimensions and text layout, exposed for placement and checks.
var bubble_width : float = 0.0
var bubble_height : float = 0.0
var text_width : float = 0.0
var text_height : float = 0.0
var text_offset : Vector2 = Vector2.ZERO

var _text_typer : TextTyper = null
var _font_key : StringName = &"small"
var _font_size : int = 16
var _line_height : float = 16.0
var _text_color : Color = Color.BLACK
var _padding : Vector4 = Vector4.ZERO
var _text_bounds : Rect2 = Rect2()
var _layout_width : float = 0.0
var _layout_height : float = 0.0
var _shift : Vector2 = Vector2.ZERO
var _bubble_anim_timer : float = 0.0
var _bubble_speed : float = 0.5
var _finished : bool = false
var _callback : Callable = Callable()
var _line_callback : Callable = Callable()
var _speaker_cleared : bool = false


## Configures the bubble. [param p_text] may be a String or an Array of String pages.
func setup(p_text : Variant, options : Dictionary = {}) -> void:
	if p_text is Array:
		var parts : Array[String] = []
		for part : Variant in p_text as Array:
			parts.append(str(part))
		text_value = "&".join(parts)
	else:
		text_value = str(p_text) if p_text != null else ""

	var requested_style : String = str(options.get("style", "")).strip_edges()
	if requested_style.is_empty():
		requested_style = DEFAULT_STYLE
	style_name = requested_style if STYLE_SPECS.has(requested_style) else DEFAULT_STYLE
	right = bool(options.get("right", false))
	auto_advance = bool(options.get("auto", false))
	advance_enabled = bool(options.get("advance", true))
	_font_key = StringName(str(options.get("font", "small")).strip_edges().to_lower())
	if not FONT_SIZES.has(_font_key):
		_font_key = &"small"
	_font_size = int(options.get("font_size", int(FONT_SIZES.get(_font_key, 16))))
	_line_height = float(options.get("line_height", float(_font_size)))
	var text_color_value : Variant = options.get("text_color", Color.BLACK)
	_text_color = text_color_value as Color if text_color_value is Color else Color.BLACK
	var after_value : Variant = options.get("after", null)
	if after_value is Callable:
		_callback = after_value as Callable
	var line_callback_value : Variant = options.get("line_callback", null)
	if line_callback_value is Callable:
		_line_callback = line_callback_value as Callable
	if options.has("speaker"):
		speaker = options.get("speaker")
	_build_layout()


func _ready() -> void:
	z_index = 850
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_text_typer()
	_refresh_typer_position()


func _exit_tree() -> void:
	_clear_speaker_bubble()


func _process(delta : float) -> void:
	if not auto_update:
		return
	step(delta)


## Advances bubble animation and optional auto-advance.
func step(delta : float) -> void:
	if _finished:
		return
	_bubble_anim_timer += maxf(0.0, delta)
	if auto_advance and is_typing():
		# Let the TextTyper reveal the text; the next step after completion removes the bubble.
		return
	if auto_advance and _text_typer != null and _text_typer.is_done and not _finished:
		finish()


## True once finish() removed the bubble.
func is_finished() -> bool:
	return _finished


## True while the bubble still participates in DIALOG/TURN_PREPARATION gating.
func is_active_for_battle() -> bool:
	return not _finished


## True for auto-sizing styles (round/cyber); false for fixed-size styles (long_right).
func is_auto_size() -> bool:
	var spec : Dictionary = STYLE_SPECS[style_name] as Dictionary
	return bool(spec.get("auto", false))


## True while the typewriter is still revealing characters.
func is_typing() -> bool:
	return _text_typer != null and is_instance_valid(_text_typer) and not _text_typer.is_done


## True once the bubble is done (removed or all text typed when auto-advancing).
func is_done() -> bool:
	if _finished:
		return true
	if _text_typer == null or not is_instance_valid(_text_typer):
		return false
	return _text_typer.is_done and auto_advance


## First advance completes the reveal; the next advance removes the bubble.
func advance() -> void:
	if _finished or not advance_enabled:
		return
	if _text_typer != null and is_instance_valid(_text_typer) and not _text_typer.is_done:
		_text_typer.finish()
		if auto_advance:
			finish()
		return
	finish()


## Removes the bubble and runs the after callback.
func finish() -> void:
	if _finished:
		return
	_finished = true
	_clear_speaker_bubble()
	var callback : Callable = _callback
	_callback = Callable()
	finished.emit()
	if callback.is_valid():
		callback.call()
	queue_free()


func _clear_speaker_bubble() -> void:
	if _speaker_cleared or speaker == null:
		return
	_speaker_cleared = true
	if is_instance_valid(speaker) and speaker is Object:
		var obj : Object = speaker as Object
		if obj.get("bubble") == self:
			obj.set("bubble", null)


func _build_text_typer() -> void:
	if _text_typer != null and is_instance_valid(_text_typer):
		_text_typer.queue_free()
	var font : Font = DrBattleAssets.font(_font_key)
	var engine_font : EngineFont = EngineFont.make(font, _font_size, false) if font != null else null
	_text_typer = TextTyper.new()
	_text_typer.name = "Text"
	_text_typer.font_override = engine_font
	_text_typer.line_height_override = _line_height
	var voice_path : String = ""
	if speaker != null and is_instance_valid(speaker):
		if speaker.has_method("get_speaker_meta"):
			var meta_value : Variant = speaker.call("get_speaker_meta")
			if meta_value is Dictionary:
				voice_path = OverworldActors.voice_sound_for_meta(meta_value as Dictionary)
		if voice_path.is_empty() and speaker.has_method("get_actor_id"):
			voice_path = OverworldActors.voice_sound_for_actor(speaker.call("get_actor_id"))
	if voice_path.is_empty():
		_text_typer.voice = -1
	else:
		_text_typer.voice = 0
		_text_typer.voice_sound = voice_path
	_text_typer.skippable = false
	_text_typer.shadow = false
	_text_typer.outline = false
	_text_typer.text_color = [_text_color, _text_color, _text_color, _text_color]
	_text_typer.text_value = text_value
	add_child(_text_typer)


func _refresh_typer_position() -> void:
	if _text_typer != null and is_instance_valid(_text_typer):
		_text_typer.position = _shift + text_offset


func _style_sprite(name : String) -> Texture2D:
	var spec : Dictionary = STYLE_SPECS[style_name] as Dictionary
	if bool(spec.get("auto", false)):
		var sprites : Dictionary = spec.get("sprites", {}) as Dictionary
		var sprite_name : Variant = sprites.get(name)
		if sprite_name == null or str(sprite_name).is_empty():
			return null
		return DrBattleAssets.bubble_texture(str(sprite_name))
	var single_name : String = str(spec.get("sprites", ""))
	if name == "single" and not single_name.is_empty():
		return DrBattleAssets.bubble_texture(single_name)
	return null


func _build_layout() -> void:
	var spec : Dictionary = STYLE_SPECS[style_name] as Dictionary
	var is_auto : bool = bool(spec.get("auto", false))
	var font : Font = DrBattleAssets.font(_font_key)
	var plain : String = DrBattleUiDraw.plain_text(text_value)
	var lines : Array[String] = []
	for line_value : String in plain.split("\n", true):
		lines.append(line_value)
	if lines.is_empty():
		lines.append("")
	var max_width : float = 1.0
	for line : String in lines:
		max_width = maxf(max_width, DrBattleUiDraw.text_width(font, line, _font_size))
	text_width = max_width
	text_height = maxf(_line_height, float(lines.size()) * _line_height)
	text_offset = Vector2.ZERO

	if not is_auto:
		var single : Texture2D = _style_sprite("single")
		var tile_size : Vector2 = single.get_size() if single != null else Vector2(150.0, 86.0)
		_layout_width = tile_size.x
		_layout_height = tile_size.y
		_text_bounds = spec.get("text_bounds", Rect2(0.0, 0.0, _layout_width, _layout_height)) as Rect2
		text_offset = _text_bounds.position
		bubble_width = _layout_width
		bubble_height = _layout_height
	else:
		_padding = spec.get("padding", Vector4.ZERO) as Vector4
		var tail : Texture2D = _style_sprite("tail")
		var right_side : Texture2D = _style_sprite("right")
		var tail_width : float = tail.get_size().x if tail != null else 0.0
		var right_width : float = right_side.get_size().x if right_side != null else 0.0
		# Kristal SpeechBubble:updateSize auto width/height formulas.
		_layout_width = text_width + tail_width + right_width + _padding.z
		_layout_height = text_height
		bubble_width = _layout_width
		bubble_height = _layout_height
		if right:
			text_offset = Vector2(tail_width + _padding.x + right_width + 1.0, 0.0)
		else:
			text_offset = Vector2.ZERO
	_shift = Vector2(0.0 if right else -_layout_width, -_layout_height * 0.5)


func _draw() -> void:
	var spec : Dictionary = STYLE_SPECS[style_name] as Dictionary
	if not bool(spec.get("auto", false)):
		var single : Texture2D = _style_sprite("single")
		if single != null:
			draw_texture_rect(single, Rect2(_shift, Vector2(single.get_width(), single.get_height())), false)
		return

	var fill : Texture2D = _style_sprite("fill")
	var tail : Texture2D = _style_sprite("tail")
	var left : Texture2D = _style_sprite("left")
	var top : Texture2D = _style_sprite("top")
	var right_side : Texture2D = _style_sprite("right")
	var bottom : Texture2D = _style_sprite("bottom")
	var top_left : Texture2D = _style_sprite("top_left")
	var top_right : Texture2D = _style_sprite("top_right")
	var bottom_left : Texture2D = _style_sprite("bottom_left")
	var bottom_right : Texture2D = _style_sprite("bottom_right")

	var inner_left : float = -_padding.x
	var inner_top : float = -_padding.y
	var inner_right : float = text_width + _padding.z
	var inner_bottom : float = text_height + _padding.w
	var inner_width : float = _padding.x + inner_right
	var inner_height : float = _padding.y + inner_bottom
	var offset : float = 0.0
	if right:
		var left_width : float = left.get_width() if left != null else 0.0
		var tail_width : float = tail.get_width() if tail != null else 0.0
		offset = tail_width + _padding.x + left_width + 1.0

	_draw_texture_stretched(fill, Vector2(offset + inner_left, inner_top), Vector2(inner_width, inner_height))
	_draw_stretched_edge(left, Vector2(offset + inner_left - _width(left), inner_top), Vector2(-1.0, inner_height), true)
	_draw_stretched_edge(top, Vector2(offset + inner_left, inner_top - _height(top)), Vector2(inner_width, -1.0), false)
	_draw_stretched_edge(right_side, Vector2(offset + inner_right, inner_top), Vector2(-1.0, inner_height), true)
	_draw_stretched_edge(bottom, Vector2(offset + inner_left, inner_bottom), Vector2(inner_width, -1.0), false)
	_draw_texture_at(top_left, Vector2(offset + inner_left - _width(top_left), inner_top - _height(top_left)))
	_draw_texture_at(top_right, Vector2(offset + inner_right, inner_top - _height(top_right)))
	_draw_texture_at(bottom_left, Vector2(offset + inner_left - _width(bottom_left), inner_bottom))
	_draw_texture_at(bottom_right, Vector2(offset + inner_right, inner_bottom))

	var tail_scale : float = 0.5 if text_height < 35.0 else 1.0
	if tail != null:
		var tail_size : Vector2 = tail.get_size() * tail_scale
		if not right:
			var right_width : float = right_side.get_width() if right_side != null else 0.0
			var tail_pos : Vector2 = Vector2(inner_right + right_width,
				(text_height * 0.5 - 1.0) * tail_scale - tail.get_height() * tail_scale * 0.5)
			_draw_tail(tail, tail_pos, tail_scale, false)
		else:
			var left_width : float = left.get_width() if left != null else 0.0
			var tail_pos : Vector2 = Vector2(offset + inner_left - left_width,
				(text_height * 0.5 - 1.0) * tail_scale - tail.get_height() * tail_scale * 0.5)
			_draw_tail(tail, tail_pos, tail_scale, true)


func _width(texture : Texture2D) -> float:
	return texture.get_width() if texture != null else 0.0


func _height(texture : Texture2D) -> float:
	return texture.get_height() if texture != null else 0.0


func _draw_texture_at(texture : Texture2D, raw_position : Vector2, texture_scale : float = 1.0) -> void:
	if texture == null:
		return
	var size : Vector2 = texture.get_size() * texture_scale
	draw_texture_rect(texture, Rect2(_shift + raw_position, size), false)


func _draw_texture_stretched(texture : Texture2D, raw_position : Vector2, size : Vector2) -> void:
	if texture == null:
		return
	draw_texture_rect(texture, Rect2(_shift + raw_position, size), false)


func _draw_stretched_edge(texture : Texture2D, raw_position : Vector2, size : Vector2, stretch_vertical : bool) -> void:
	if texture == null:
		return
	var edge_size : Vector2
	if stretch_vertical:
		edge_size = Vector2(texture.get_width(), size.y)
	else:
		edge_size = Vector2(size.x, texture.get_height())
	draw_texture_rect(texture, Rect2(_shift + raw_position, edge_size), false)


func _draw_tail(texture : Texture2D, raw_position : Vector2, vertical_scale : float,
		flip_horizontal : bool) -> void:
	if texture == null:
		return
	# Kristal scales the tail's height only (scale y = 0.5 for bubbles shorter than 35 px).
	var size : Vector2 = Vector2(texture.get_width(), texture.get_height() * vertical_scale)
	if not flip_horizontal:
		draw_texture_rect(texture, Rect2(_shift + raw_position, size), false)
		return
	# Mirror the tail to the left of the frame for bubbles placed to the right of a battler.
	draw_set_transform(_shift + raw_position, 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
