class_name BattleBulletSmall
extends BattleBullet
## Content bullet using the imported Kristal `bullets/smallbullet` texture (8x8, drawn at its
## native size like Kristal). Moves at constant velocity and frees itself once it leaves the screen.

const OffscreenMargin : float = 48.0

## Velocity in pixels per second.
var velocity : Vector2 = Vector2.ZERO

var _texture : Texture2D = null


func get_half_size() -> Vector2:
	if _texture != null:
		return _texture.get_size() * 0.5
	return Vector2(4.0, 4.0)


func get_sprite_name() -> String:
	# The DR bullet is hand-drawn from assets/dr/sprites/bullets instead of the legacy atlases.
	return ""


func _ready() -> void:
	super._ready()
	z_index = 500
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture = DrBattleAssets.bullet_texture("smallbullet")
	queue_redraw()


func step(delta : float) -> void:
	if destroyed:
		return
	position += velocity * delta
	super.step(delta)
	if destroyed:
		return
	var bounds : Rect2 = Rect2(0.0, 0.0, DrBattleUiTheme.SCREEN_WIDTH, DrBattleUiTheme.SCREEN_HEIGHT)
	if not bounds.grow(OffscreenMargin).has_point(position):
		on_turn_end()


func _draw() -> void:
	if _texture != null:
		var size : Vector2 = _texture.get_size()
		draw_texture_rect(_texture, Rect2(-size * 0.5, size), false, Color.WHITE)
	else:
		draw_rect(Rect2(-4.0, -4.0, 8.0, 8.0), Color(1.0, 0.9, 0.2, 1.0))
