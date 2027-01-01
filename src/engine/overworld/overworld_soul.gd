class_name OverworldSoul
extends Node2D
## Port of Kristal's OverworldSoul: the player's circular bullet hitbox and heart marker in
## overworld battle areas. It follows the player's actor soul offset, fades with World.battle_alpha
## and blinks gray while the world invulnerability timer is active.
##
## One project world pixel is two screen pixels (2x overworld camera), so the reference 8 px
## screen radius/20 px heart are authored as radius 4 and a 0.5-scaled 20x20 heart sprite here.

const RADIUS : float = 4.0
const SOUL_COLOR : Color = Color(1.0, 0.0, 0.0, 1.0)
const INVULNERABLE_COLOR : Color = Color(0.5, 0.5, 0.5, 1.0)
const BLINK_STEP_TICKS : float = 4.0
const ReferenceHz : float = 30.0

var world : World = null
var radius : float = RADIUS
var inv_flash_timer : float = 0.0
var alpha : float = 0.0
var _texture : Texture2D = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_texture = DrBattleAssets.player_texture("heart_dodge")
	visible = false
	queue_redraw()


func get_center() -> Vector2:
	return global_position


func is_shown() -> bool:
	return alpha > 0.001


func get_flash_color() -> Color:
	if world != null and world.invulnerable_frames > 0.0:
		var amount : int = int(floor(inv_flash_timer / BLINK_STEP_TICKS))
		if amount % 2 == 1:
			return INVULNERABLE_COLOR
	return SOUL_COLOR


## Position refresh, visibility fade and invulnerability blink (Kristal OverworldSoul:update).
func step(delta : float) -> void:
	if world == null:
		return
	var player : CharPlayer = world.get_player()
	if player != null and is_instance_valid(player):
		position = player.get_soul_position()
	var target_alpha : float = clampf(world.battle_alpha * 2.0, 0.0, 1.0)
	alpha = target_alpha
	visible = is_shown()
	if world.invulnerable_frames > 0.0:
		inv_flash_timer += delta * ReferenceHz
	else:
		inv_flash_timer = 0.0
	queue_redraw()


func on_collide(bullet : WorldBullet) -> void:
	if bullet != null:
		bullet.on_collide(self)


## Called after a bullet actually damages the world/party; override for effects.
func on_damage(_bullet : WorldBullet, _amount : int) -> void:
	pass


func _draw() -> void:
	if _texture == null:
		return
	var size : Vector2 = _texture.get_size() * 0.5
	var color : Color = get_flash_color()
	color.a *= alpha
	# Keep the Bezier heart centred on the soul collider (reference origin 0.5, 0.5).
	draw_texture_rect(_texture, Rect2(-size * 0.5, size), false, color)
