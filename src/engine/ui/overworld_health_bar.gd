class_name OverworldHealthBar
extends Node2D
## Persistent overworld party health strip (Kristal World.ui.healthbar.lua).
##
## Shown by World.hurt_party / World.show_health_bars in DARK mode; slides up from y=480 to
## y=417, stays while World.in_battle_state() or the dark menu is open, and slides out after 60
## reference ticks (2s) outside battle. Drawn in screen space under World.ui_layer using the same
## card art/layout as the DarkMenu bottom strip.

const ReferenceHz : float = 30.0
const AUTO_HIDE_TICKS : float = 60.0
const TEXTURE_ROOT : String = "res://assets/dr/sprites/"
const FONT_MAIN_PATH : String = "res://assets/dr/fonts/main.ttf"
const FONT_SMALL_PATH : String = "res://assets/dr/fonts/small.ttf"
const FONT_HP_PATH : String = "res://assets/dr/fonts/smallnumbers_imf.png"

static var _textures : Dictionary = {}
static var _font_main_cache : Font = null
static var _font_small_cache : Font = null
static var _font_hp_cache : Font = null

var world : World = null
var auto_update : bool = true
var animation_done : bool = false
var animation_timer : float = 0.0
## Kristal HealthBar.animation_y: -63 fully hidden below screen, 0 at y=417.
var animation_y : float = DarkMenu.HEALTH_BAR_HIDDEN
var animate_out : bool = false
var auto_hide_timer : float = 0.0


func _ready() -> void:
	z_index = 90
	if _font_main_cache == null:
		_font_main_cache = load(FONT_MAIN_PATH) as Font
	if _font_small_cache == null:
		_font_small_cache = load(FONT_SMALL_PATH) as Font
	if _font_hp_cache == null:
		_font_hp_cache = load(FONT_HP_PATH) as Font
	if _font_hp_cache == null:
		_font_hp_cache = _font_small_cache


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


func transition_in() -> void:
	if animate_out:
		animate_out = false
		animation_timer = 0.0
		animation_done = false
	auto_hide_timer = 0.0
	queue_redraw()


func transition_out() -> void:
	if not animate_out:
		animate_out = true
		animation_timer = 0.0
		animation_done = false
	queue_redraw()


func _dark_menu_exists() -> bool:
	if world == null or world.ui_layer == null:
		return false
	return world.ui_layer.get_node_or_null("DarkMenu") != null


func is_covered_by_dark_menu() -> bool:
	return _dark_menu_exists()


## Advances the HealthBar slide/auto-hide animation. Returns true when the node freed itself.
func step(delta : float) -> bool:
	if delta <= 0.0:
		return false
	var dt_mult : float = delta * ReferenceHz
	animation_timer += dt_mult
	auto_hide_timer += dt_mult
	var menu_open : bool = _dark_menu_exists()
	if menu_open or (world != null and world.in_battle_state()):
		auto_hide_timer = 0.0
	if auto_hide_timer > AUTO_HIDE_TICKS:
		transition_out()

	var max_time : float = 3.0 if animate_out else 8.0
	if animation_timer > max_time + 1.0:
		animation_done = true
		animation_timer = max_time + 1.0
		if animate_out:
			if world != null and world.health_bar == self:
				world.health_bar = null
			queue_free()
			return true

	if not animate_out:
		if animation_y < 0.0:
			if animation_y > -40.0:
				animation_y += ceilf(-animation_y / 2.5) * dt_mult
			else:
				animation_y += 30.0 * dt_mult
		else:
			animation_y = 0.0
	else:
		if animation_y > DarkMenu.HEALTH_BAR_HIDDEN:
			if animation_y > 0.0:
				animation_y -= maxf(1.0, floorf(animation_y / 2.5)) * dt_mult
			else:
				animation_y -= 30.0 * dt_mult
		else:
			animation_y = DarkMenu.HEALTH_BAR_HIDDEN
	queue_redraw()
	return false


func get_health_bar_top() -> float:
	return DarkMenu.HEALTH_BAR_Y - animation_y


func is_fully_shown() -> bool:
	return animation_y >= -0.001 and not animate_out


func _texture(relative_path : String) -> Texture2D:
	if _textures.has(relative_path):
		return _textures[relative_path] as Texture2D
	var full_path : String = TEXTURE_ROOT + relative_path
	var texture : Texture2D = null
	if ResourceLoader.exists(full_path):
		texture = load(full_path) as Texture2D
	_textures[relative_path] = texture
	return texture


func _draw_texture(relative_path : String, at_position : Vector2) -> void:
	var texture : Texture2D = _texture(relative_path)
	if texture != null:
		draw_texture_rect(texture, Rect2(at_position, texture.get_size()), false, Color.WHITE)


func _draw_text(top_left : Vector2, text : String, color : Color, font : Font, font_size : int) -> void:
	if text.is_empty() or font == null:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + font.get_ascent(font_size))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


static func _health_card_x(index : int, count : int) -> float:
	if count >= 3:
		return float(index) * DarkMenu.HEALTH_CARD_WIDTH
	if count == 2:
		return 105.0 if index == 0 else 325.0
	if count == 1:
		return 213.0
	return float(index) * DarkMenu.HEALTH_CARD_WIDTH


func _draw() -> void:
	if world == null or is_covered_by_dark_menu():
		return
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.party == null:
		return
	if boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT:
		return
	var party : Array[Dictionary] = DarkMenuModel.build_party(boot)
	if party.is_empty():
		return
	var bar_y : float = DarkMenu.HEALTH_BAR_Y - animation_y
	draw_rect(Rect2(0.0, bar_y + 2.0, 640.0, 62.0), DarkMenu.COL_FILL, true)
	for index : int in range(party.size()):
		_draw_action_box(party[index], index, party.size(),
			Vector2(_health_card_x(index, party.size()), bar_y))


func _draw_action_box(member : Dictionary, _index : int, _count : int, top_left : Vector2) -> void:
	var x : float = top_left.x
	var y : float = top_left.y
	var line_color : Color = DarkMenu.COL_ACTION_STRIP
	draw_line(Vector2(x, y + 1.0), Vector2(x + DarkMenu.HEALTH_CARD_WIDTH, y + 1.0), line_color, 2.0)
	draw_line(Vector2(x, y + 2.0), Vector2(x + 2.0, y + 2.0), line_color, 2.0)
	draw_line(Vector2(x + DarkMenu.HEALTH_CARD_WIDTH - 2.0, y + 2.0),
		Vector2(x + DarkMenu.HEALTH_CARD_WIDTH, y + 2.0), line_color, 2.0)

	_draw_texture(String(member.get("head_icon", "")), Vector2(x + 13.0, y + 13.0))
	var name_sprite : String = String(member.get("name_sprite", ""))
	if not name_sprite.is_empty():
		_draw_texture(name_sprite, Vector2(x + 51.0, y + 16.0))
	else:
		_draw_text(Vector2(x + 51.0, y + 8.0), String(member.get("name", "")).to_upper(),
			DarkMenu.COL_WHITE, _font_small_cache, 16)

	_draw_texture("ui/hp.png", Vector2(x + 109.0, y + 24.0))
	var bar_rect : Rect2 = Rect2(x + 128.0, y + 24.0, 76.0, 9.0)
	draw_rect(bar_rect, DarkMenu.COL_HEALTH_BG, true)
	var hp : int = int(member.get("hp", 0))
	var hp_max : int = maxi(1, int(member.get("hp_max", 1)))
	var health_width : float = clampf(float(hp) / float(hp_max), 0.0, 1.0) * 76.0
	var member_color_value : Variant = member.get("color", DarkMenu.COL_WHITE)
	var member_color : Color = member_color_value if member_color_value is Color else DarkMenu.COL_WHITE
	if health_width > 0.0:
		draw_rect(Rect2(bar_rect.position, Vector2(ceilf(health_width), 9.0)), member_color, true)

	var number_color : Color = DarkMenu.COL_WHITE
	if hp <= 0:
		number_color = DarkMenu.COL_HEALTH_DOWN
	elif hp <= int(floor(float(hp_max) / 4.0)):
		number_color = DarkMenu.COL_HEALTH_LOW

	var hp_text : String = str(hp)
	var hp_x : float = x + 152.0 - float(maxi(0, hp_text.length() - 1)) * DarkMenu.HP_FONT_ADVANCE
	_draw_text(Vector2(hp_x, y + 11.0), hp_text, number_color, _font_hp_cache, DarkMenu.HP_FONT_SIZE)
	_draw_text(Vector2(x + 161.0, y + 11.0), "/", DarkMenu.COL_WHITE, _font_hp_cache,
		DarkMenu.HP_FONT_SIZE)
	var max_text : String = str(hp_max)
	_draw_text(Vector2(x + 205.0 - float(max_text.length()) * DarkMenu.HP_FONT_ADVANCE, y + 11.0),
		max_text, number_color, _font_hp_cache, DarkMenu.HP_FONT_SIZE)
