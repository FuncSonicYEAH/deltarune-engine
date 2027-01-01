class_name DrBattleAfterImage
extends Node2D
## Kristal AfterImage helper for the battle entry/exit transitions and the spare flash:
## a frozen copy of a battler sprite frame fading out per reference tick and freeing itself once
## transparent. Spare afterimages additionally use ColorMaskFX (white silhouette) and move
## horizontally each tick.

const DEFAULT_ALPHA : float = 0.5
const DEFAULT_FADE_SPEED : float = 0.04

const COLOR_MASK_SHADER_CODE : String = """shader_type canvas_item;
uniform vec4 input_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float mask_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	tex.rgb = mix(tex.rgb, input_color.rgb, mask_amount);
	COLOR = tex;
}
"""

static var _color_mask_shader : Shader = null

var texture : Texture2D = null
var frame_rect : Rect2 = Rect2()
var alpha : float = 0.0
var fade_speed : float = DEFAULT_FADE_SPEED
## Movement in pixels per 30 Hz reference tick (Kristal AfterImage.physics.speed_x).
var velocity : Vector2 = Vector2.ZERO
## ColorMaskFX amount: 0 keeps the original sprite colours, 1 blends to color_mask_color.
var color_mask_amount : float = 0.0
var color_mask_color : Color = Color.WHITE
var auto_update : bool = true

var _mask_material : ShaderMaterial = null


## Creates the Kristal AddColor/ColorMaskFX canvas shader material used by spare effects.
static func make_color_mask_material(amount : float = 0.0,
		tint : Color = Color.WHITE) -> ShaderMaterial:
	if _color_mask_shader == null:
		_color_mask_shader = Shader.new()
		_color_mask_shader.code = COLOR_MASK_SHADER_CODE
	var mask_material : ShaderMaterial = ShaderMaterial.new()
	mask_material.shader = _color_mask_shader
	mask_material.set_shader_parameter("input_color", tint)
	mask_material.set_shader_parameter("mask_amount", clampf(amount, 0.0, 1.0))
	return mask_material


## Captures [param source]'s current texture/draw rect at [param world_position] (2x battle scale).
func setup(source_texture : Texture2D, source_rect : Rect2, source_scale : Vector2,
		world_position : Vector2, start_alpha : float = DEFAULT_ALPHA,
		speed : float = DEFAULT_FADE_SPEED) -> void:
	texture = source_texture
	frame_rect = source_rect
	scale = source_scale
	position = world_position
	alpha = start_alpha
	fade_speed = speed if speed > 0.0 else 0.0
	z_index = 219
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


## Applies Kristal ColorMaskFX (blend RGB toward [param tint] while preserving alpha).
func set_color_mask(amount : float, tint : Color = Color.WHITE) -> void:
	color_mask_amount = clampf(amount, 0.0, 1.0)
	color_mask_color = tint
	if color_mask_amount <= 0.0:
		material = null
		return
	if _mask_material == null:
		_mask_material = make_color_mask_material(color_mask_amount, tint)
	else:
		_mask_material.set_shader_parameter("input_color", tint)
		_mask_material.set_shader_parameter("mask_amount", color_mask_amount)
	material = _mask_material


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


func step(delta : float) -> void:
	if delta <= 0.0:
		return
	var dt : float = delta * OverworldRules.ReferenceHz
	if velocity != Vector2.ZERO:
		position += velocity * dt
	alpha = maxf(0.0, alpha - fade_speed * dt)
	if alpha <= 0.0000001:
		alpha = 0.0
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if texture == null or alpha <= 0.0:
		return
	draw_texture_rect(texture, frame_rect, false, Color(1.0, 1.0, 1.0, alpha))
