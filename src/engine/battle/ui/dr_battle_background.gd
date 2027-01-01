class_name DrBattleBackground
extends Node2D
## Animated Deltarune battle background, ported from Kristal's battlebackground.lua: a black
## full-screen backdrop with two scrolling copies of the 50x50 `ui/battle/background` grid
## (the first at half alpha, the second at full alpha).

const SCREEN_SIZE : Vector2 = Vector2(DrBattleUiTheme.SCREEN_WIDTH, DrBattleUiTheme.SCREEN_HEIGHT)
const TILE_SIZE : Vector2 = Vector2(50.0, 50.0)

## Reference scroll offsets (both wrap at 100 px).
var scroll_x : float = 0.0
var scroll_y : float = 0.0

## Reference move_speed (1 by default).
var move_speed : float = 1.0

## Reference alpha, faded in from 0 at 0.1 per reference tick.
var alpha : float = 0.0

## True after fade_out() was requested; the node frees itself once alpha reaches 0.
var fading_out : bool = false

## Disable automatic processing (tests call step() directly).
var auto_update : bool = true

var _texture : Texture2D = null


func _ready() -> void:
	# Behind enemies (200), the board (600) and the UI (300).
	z_index = 100
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture = DrBattleAssets.battle_texture("background")


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


## Advances the background using Godot delta seconds (Kristal DTMULT = delta * 30).
func step(delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	scroll_x += (move_speed * 0.5) * dt_mult
	scroll_y += move_speed * dt_mult
	if scroll_x >= 100.0:
		scroll_x -= 100.0
	if scroll_y >= 100.0:
		scroll_y -= 100.0

	var target : float = 0.0 if fading_out else 1.0
	alpha = move_toward(alpha, target, 0.1 * dt_mult)
	if fading_out and alpha <= 0.0001:
		alpha = 0.0
		queue_free()
	queue_redraw()


## Requests the reference fadeOut(): fades to 0 then removes itself.
func fade_out() -> void:
	fading_out = true


func is_fading() -> bool:
	return fading_out


## Camera-parallax hook (Kristal BattleBackground:setParallax(0, 0)); the port has no camera offset
## in battle, so the background stays fixed to the screen.
func set_parallax(_x : float, _y : float) -> void:
	pass


func _draw() -> void:
	if alpha <= 0.0:
		return
	# Backdrop: black quad extending past the screen (Kristal -10..+10 overscan).
	draw_rect(Rect2(-10.0, -10.0, SCREEN_SIZE.x + 20.0, SCREEN_SIZE.y + 20.0),
		Color(0.0, 0.0, 0.0, alpha), true)

	if _texture == null:
		return
	var tile_size : Vector2 = _texture.get_size()
	if tile_size.x <= 0.0 or tile_size.y <= 0.0:
		tile_size = TILE_SIZE

	# First layer: (-100 + position, -100 + position) at alpha/2.
	var start_x1 : float = fposmod(-100.0 + roundf(scroll_x), tile_size.x) - tile_size.x
	var start_y1 : float = fposmod(-100.0 + roundf(scroll_x), tile_size.y) - tile_size.y
	_draw_tiled(start_x1, start_y1, tile_size, Color(1.0, 1.0, 1.0, alpha * 0.5))

	# Second layer: (-200 - position2, -210 - position2) at full alpha.
	var start_x2 : float = fposmod(-200.0 - roundf(scroll_y), tile_size.x) - tile_size.x
	var start_y2 : float = fposmod(-210.0 - roundf(scroll_y), tile_size.y) - tile_size.y
	_draw_tiled(start_x2, start_y2, tile_size, Color(1.0, 1.0, 1.0, alpha))


func _draw_tiled(start_x : float, start_y : float, tile_size : Vector2, tint : Color) -> void:
	if _texture == null:
		return
	var x : float = start_x
	while x < SCREEN_SIZE.x:
		var y : float = start_y
		while y < SCREEN_SIZE.y:
			draw_texture_rect(_texture, Rect2(x, y, tile_size.x, tile_size.y), false, tint)
			y += tile_size.y
		x += tile_size.x
