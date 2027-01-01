class_name DrBattleUiDraw
extends RefCounted
## Shared drawing/text helpers for the Deltarune battle UI shell components.
##
## Kristal draws text from the top-left of the glyph box (`love.graphics.print`), while Godot's
## draw_string() takes a baseline; every helper converts the top-left position to a baseline and
## uses FontMetrics.draw_oversampling so the imported pixel fonts stay crisp.

const TAG_OPEN : String = "{"
const TAG_CLOSE : String = "}"


## Draws [param text] with [param top_left] as the visual top-left of the line.
static func text(canvas : CanvasItem, font : Font, top_left : Vector2, text_value : String,
		color : Color = Color.WHITE, size : int = DrBattleUiTheme.FONT_MAIN_SIZE) -> void:
	if canvas == null or font == null or text_value.is_empty():
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + font.get_ascent(size))
	canvas.draw_string(font, baseline, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color,
		3, 0, 0, FontMetrics.draw_oversampling(font))


## Draws text scaled around its top-left corner and restores the canvas transform afterwards.
static func text_scaled(canvas : CanvasItem, font : Font, top_left : Vector2, text_value : String,
		color : Color, size : int, scale : Vector2) -> void:
	if canvas == null or font == null or text_value.is_empty():
		return
	canvas.draw_set_transform(top_left, 0.0, scale)
	var baseline : Vector2 = Vector2(0.0, font.get_ascent(size))
	canvas.draw_string(font, baseline, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color,
		3, 0, 0, FontMetrics.draw_oversampling(font))
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Text width in pixels for the given font/size.
static func text_width(font : Font, text_value : String, size : int = DrBattleUiTheme.FONT_MAIN_SIZE) -> float:
	if font == null or text_value.is_empty():
		return 0.0
	return font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


## Resolves battle text markup into display text and per-character colours.
## Supports `{define NAME value}` / `{insert NAME}`, `{color NAME}` / `{color reset}` (and the
## `[color:NAME]` form), `[face:expr,x,y]` / `[facec:expr,x,y]` portrait commands, `{...}`
## command stripping, `&` line breaks, explicit newlines and the TextTyper backslash escape.
## Returns {"text": String, "colors": Array[Color], "face_events": Array[Dictionary]}; each
## face event is {"at": int (plain-text offset), "command": "face"/"facec", "arguments": PackedStringArray}.
static func parse_battle_markup(markup : String) -> Dictionary:
	var source : String = markup if markup != null else ""
	var output : String = ""
	var colors : Array[Color] = []
	var face_events : Array[Dictionary] = []
	var macros : Dictionary = {}
	var current_color : Color = Color.WHITE
	var i : int = 0
	var length : int = source.length()
	while i < length:
		var ch : String = source[i]
		if ch == "\\":
			i += 1
			if i < length:
				output += source[i]
				colors.append(current_color)
				i += 1
			continue
		if ch == TAG_OPEN:
			var close : int = source.find(TAG_CLOSE, i + 1)
			if close >= 0:
				var tokens : Array[String] = _markup_tokens(source.substr(i + 1, close - i - 1))
				if not tokens.is_empty():
					var command : String = tokens[0].to_lower()
					match command:
						"define":
							if tokens.size() >= 2:
								var value : String = ""
								for token_index : int in range(2, tokens.size()):
									if token_index > 2:
										value += " "
									value += tokens[token_index]
								macros[tokens[1]] = value
						"insert":
							if tokens.size() >= 2:
								var inserted : String = String(macros.get(tokens[1], ""))
								for inserted_char : String in inserted:
									output += inserted_char
									colors.append(current_color)
						"color", "color_text":
							if tokens.size() >= 2:
								current_color = battle_markup_color(tokens[1])
				i = close + 1
				continue
		if ch == "[":
			var close_bracket : int = source.find("]", i + 1)
			if close_bracket >= 0:
				var bracket_body : String = source.substr(i + 1, close_bracket - i - 1).strip_edges()
				var bracket_lower : String = bracket_body.to_lower()
				if bracket_lower.begins_with("color:"):
					current_color = battle_markup_color(bracket_body.substr(6))
					i = close_bracket + 1
					continue
				if bracket_lower == "color" or bracket_lower == "/color":
					current_color = Color.WHITE
					i = close_bracket + 1
					continue
				if bracket_lower == "face" or bracket_lower.begins_with("face:") \
						or bracket_lower == "facec" or bracket_lower.begins_with("facec:"):
					var colon : int = bracket_body.find(":")
					var face_command : String = (bracket_body if colon < 0
						else bracket_body.substr(0, colon)).strip_edges().to_lower()
					var face_args : PackedStringArray = PackedStringArray()
					if colon >= 0:
						face_args = split_dr_arguments(bracket_body.substr(colon + 1))
					face_events.append({
						"at": output.length(),
						"command": face_command,
						"arguments": face_args,
					})
					i = close_bracket + 1
					continue
		if ch == "&":
			output += "\n"
			colors.append(current_color)
			i += 1
			continue
		output += ch
		colors.append(current_color)
		i += 1
	return {"text": output, "colors": colors, "face_events": face_events}


## Splits a markup command body into tokens, honouring backtick/single/double quoted values
## (`{define `EXP` 10}`).
static func _markup_tokens(body : String) -> Array[String]:
	var tokens : Array[String] = []
	var i : int = 0
	var length : int = body.length()
	while i < length:
		while i < length and (body[i] == " " or body[i] == "\t" or body[i] == "\n"):
			i += 1
		if i >= length:
			break
		var quote : String = body[i]
		if quote == "\"" or quote == "`" or quote == "'":
			i += 1
			var token : String = ""
			while i < length and body[i] != quote:
				if body[i] == "\\" and i + 1 < length:
					i += 1
				token += body[i]
				i += 1
			if i < length:
				i += 1
			tokens.append(token)
		else:
			var bare : String = ""
			while i < length and body[i] != " " and body[i] != "\t" and body[i] != "\n":
				bare += body[i]
				i += 1
			tokens.append(bare)
	return tokens


## Splits Kristal square-bracket command arguments (`[face:expr,x,y]`), honouring backslash
## escapes (\, \\ \]) like TextTyper._split_dr_arguments.
static func split_dr_arguments(raw : String) -> PackedStringArray:
	var arguments : PackedStringArray = PackedStringArray()
	var current : String = ""
	var escaped : bool = false
	for i : int in range(raw.length()):
		var ch : String = raw.substr(i, 1)
		if escaped:
			current += ch
			escaped = false
		elif ch == "\\":
			escaped = true
		elif ch == ",":
			arguments.append(current)
			current = ""
		else:
			current += ch
	if escaped:
		current += "\\"
	arguments.append(current)
	return arguments


## Battle colour name mapping for `{color NAME}` / `[color:NAME]`.
static func battle_markup_color(color_name : String) -> Color:
	var key : String = color_name.strip_edges().to_lower()
	if key.begins_with("#"):
		return Color.from_string(key, Color.WHITE)
	match key:
		"", "reset", "white":
			return Color.WHITE
		"black":
			return Color.BLACK
		"red":
			return Color(1.0, 0.0, 0.0, 1.0)
		"yellow":
			return Color(1.0, 1.0, 0.0, 1.0)
		"green":
			return Color(0.0, 1.0, 0.0, 1.0)
		"cyan", "aqua":
			return Color(0.0, 1.0, 1.0, 1.0)
		"blue":
			return Color(0.0, 0.4, 1.0, 1.0)
		"magenta", "pink":
			return Color(1.0, 0.4, 0.8, 1.0)
		"orange":
			return Color(1.0, 0.5, 0.0, 1.0)
		"purple":
			return Color(0.5, 0.0, 0.5, 1.0)
		"lime":
			return Color(0.5, 1.0, 0.0, 1.0)
		"gray", "grey":
			return Color(0.5, 0.5, 0.5, 1.0)
		_:
			return Color.WHITE


## Strips the engine inline markup (`{...}`), resolves `{define}`/`{insert}` and `{color}`,
## converts `&` to line breaks and preserves explicit newlines. Backslash-escaped characters are
## kept, matching the TextTyper's `\\` escape.
static func plain_text(markup : String) -> String:
	return String(parse_battle_markup(markup).get("text", ""))


## Wraps plain text to [param width] using the font's measured width. Explicit newlines are kept.
static func wrap_plain_text(font : Font, plain : String, width : float,
		size : int = DrBattleUiTheme.FONT_MAIN_SIZE) -> Array[String]:
	var lines : Array[String] = []
	if plain.is_empty():
		return lines
	for source_line : String in plain.split("\n", true):
		if source_line.is_empty():
			lines.append("")
			continue
		if font == null or width <= 0.0 or text_width(font, source_line, size) <= width:
			lines.append(source_line)
			continue
		var current : String = ""
		for word : String in source_line.split(" ", true):
			var candidate : String = word if current.is_empty() else current + " " + word
			if text_width(font, candidate, size) <= width:
				current = candidate
				continue
			if not current.is_empty():
				lines.append(current)
				current = ""
			# A single word wider than the line gets split at the pixel boundary.
			if text_width(font, word, size) <= width:
				current = word
				continue
			var chunk : String = ""
			for i : int in range(word.length()):
				var next_chunk : String = chunk + word[i]
				if not chunk.is_empty() and text_width(font, next_chunk, size) > width:
					lines.append(chunk)
					chunk = word[i]
				else:
					chunk = next_chunk
			current = chunk
		if not current.is_empty():
			lines.append(current)
	return lines


## Filled rectangle helper.
static func rect(canvas : CanvasItem, rect_ : Rect2, color : Color) -> void:
	if canvas == null:
		return
	canvas.draw_rect(rect_, color, true)
