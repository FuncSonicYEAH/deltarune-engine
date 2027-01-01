class_name DrBattleNumberFont
extends RefCounted
## Kristal's floating battle number image fonts (`assets/fonts/bignumbers.png` and
## `goldnumbers.png`): 20x20 LÖVE ImageFont glyph cells separated by a 1 px spacer column.
## The PNGs are imported as-is and glyph cells are sliced at runtime, preserving the original
## pixel art, colours and 20 px advance. Tinting multiplies the PNG like LÖVE `setColor` does.

const GLYPHS : Dictionary = {
	"bignumbers": " 0123456789+-%/.einf",
	"goldnumbers": " 0123456789+-%/.einf$",
}

const GLYPH_SIZE : Vector2 = Vector2(20.0, 20.0)
## Spacer column at x=0, then one 20 px cell followed by a 1 px spacer per glyph.
const CELL_START_X : float = 1.0
const CELL_STRIDE : float = 21.0

const BIGNUMBERS : String = "bignumbers"
const GOLDNUMBERS : String = "goldnumbers"


## Loads (and caches through DrBattleAssets) the glyph strip texture for [param font_name].
static func texture(font_name : String) -> Texture2D:
	match font_name:
		GOLDNUMBERS:
			return DrBattleAssets.texture(DrBattleAssets.FONT_GOLDNUMBERS_PATH)
		_:
			return DrBattleAssets.texture(DrBattleAssets.FONT_BIGNUMBERS_PATH)


static func glyphs_for(font_name : String) -> String:
	return String(GLYPHS.get(font_name, GLYPHS[BIGNUMBERS]))


## Index of [param ch] in the image-font glyph table (falls back to the blank space cell).
static func glyph_index(font_name : String, ch : String) -> int:
	if ch.is_empty():
		return 0
	var glyphs : String = glyphs_for(font_name)
	var index : int = glyphs.find(ch)
	if index < 0:
		index = glyphs.find(ch.to_lower())
	if index < 0:
		index = 0
	return index


## Source rectangle of one glyph cell inside the strip.
static func glyph_source_rect(font_name : String, ch : String) -> Rect2:
	var index : int = glyph_index(font_name, ch)
	return Rect2(CELL_START_X + float(index) * CELL_STRIDE, 0.0, GLYPH_SIZE.x, GLYPH_SIZE.y)


## Text width in native pixels (each glyph advances 20 px, matching LÖVE ImageFont).
static func text_width(_font_name : String, text : String) -> float:
	return float(text.length()) * GLYPH_SIZE.x


## Draws [param text] with its top-left at [param top_left], scaled around that top-left corner.
static func draw_text(canvas : CanvasItem, font_name : String, text : String, top_left : Vector2,
		color : Color = Color.WHITE, scale : Vector2 = Vector2.ONE) -> void:
	if canvas == null or text.is_empty():
		return
	var strip : Texture2D = texture(font_name)
	if strip == null:
		return
	var pen_x : float = top_left.x
	var glyph_size : Vector2 = GLYPH_SIZE * scale
	for i : int in range(text.length()):
		var ch : String = text[i]
		var source : Rect2 = glyph_source_rect(font_name, ch)
		canvas.draw_texture_rect_region(strip, Rect2(pen_x, top_left.y, glyph_size.x, glyph_size.y),
			source, color)
		pen_x += glyph_size.x
