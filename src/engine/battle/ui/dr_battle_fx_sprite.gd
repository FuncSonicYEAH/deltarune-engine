class_name DrBattleFxSprite
extends Node2D
## Generic short-lived battle spell effect sprite ported from Kristal's Sprite/Object physics
## (pixels and speeds are expressed per 30 Hz reference tick, matching DTMULT/DTMULT usage in
## rudebusterburst.lua, healsparkle.lua, sparez.lua and icespelleffect.lua).

const ReferenceHz : float = 30.0

var frames : Array[Texture2D] = []
var frame_index : int = 0
var frame_time : float = 0.0
## Seconds per animation frame; <= 0 keeps a static single texture.
var frame_duration : float = -1.0
var loop_frames : bool = true
var frame_finished : bool = false

var tint : Color = Color.WHITE
var alpha : float = 1.0
var delay : float = 0.0
var age_ticks : float = 0.0
var finished : bool = false

## Cartesian physics: velocity in pixels/tick, friction approaches it to 0 per tick.
var velocity : Vector2 = Vector2.ZERO
var velocity_friction : float = 0.0

## Polar physics (Kristal physics.speed/direction/friction) in pixels/tick and radians/tick.
var polar_speed : float = 0.0
var polar_direction : float = 0.0
var polar_friction : float = 0.0
## Multiplicative per-tick decay (1.0 disables; Rude Buster bursts use 0.75 / 0.8).
var polar_speed_decay : float = 1.0
var polar_direction_spin : float = 0.0
var match_rotation : bool = false

var rotation_speed : float = 0.0
var scale_velocity : Vector2 = Vector2.ZERO
var scale_x_per_tick : float = 1.0
var remove_when_shrunk : bool = false

var fade_speed : float = 0.0
var fade_after_ticks : float = -1.0
var lifetime_ticks : float = -1.0

## When true the sprite steps itself in _process and frees itself on completion. Spell/skill
## effects driven manually by DrBattleSpellFx keep this false; standalone spare sparkles set it.
var auto_update : bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta : float) -> void:
	if not auto_update or finished or delta <= 0.0:
		return
	step(delta)
	if finished:
		queue_free()


func setup_single(tex : Texture2D) -> void:
	frames.clear()
	if tex != null:
		frames.append(tex)
	frame_index = 0
	frame_time = 0.0
	frame_finished = false
	queue_redraw()


func setup_frames(p_frames : Array[Texture2D], p_frame_duration : float, p_loop : bool = true) -> void:
	frames = p_frames.duplicate()
	frame_index = 0
	frame_time = 0.0
	frame_duration = p_frame_duration
	loop_frames = p_loop
	frame_finished = false
	queue_redraw()


func step(delta : float) -> void:
	if finished or delta <= 0.0:
		return
	var local_delta : float = delta
	if delay > 0.0:
		delay -= delta
		if delay > 0.0:
			return
		local_delta = -delay
		delay = 0.0
		if local_delta <= 0.0:
			queue_redraw()
			return

	var dt : float = local_delta * ReferenceHz
	age_ticks += dt

	if polar_speed != 0.0 or polar_direction_spin != 0.0:
		position += Vector2(cos(polar_direction), sin(polar_direction)) * polar_speed * dt
		if not is_equal_approx(polar_speed_decay, 1.0):
			polar_speed *= pow(polar_speed_decay, dt)
		elif polar_friction != 0.0:
			polar_speed = move_toward(polar_speed, 0.0, polar_friction * dt)
		polar_direction += polar_direction_spin * dt
		if match_rotation:
			rotation = polar_direction
	elif velocity != Vector2.ZERO:
		position += velocity * dt
		if velocity_friction != 0.0:
			velocity = velocity.move_toward(Vector2.ZERO, velocity_friction * dt)

	if rotation_speed != 0.0:
		rotation += rotation_speed * dt
	if scale_velocity != Vector2.ZERO:
		scale += scale_velocity * dt
	if not is_equal_approx(scale_x_per_tick, 1.0):
		scale.x *= pow(scale_x_per_tick, dt)
	if remove_when_shrunk and (scale.x <= 0.0 or scale.y <= 0.0):
		finished = true
		return

	if fade_speed != 0.0 and (fade_after_ticks < 0.0 or age_ticks >= fade_after_ticks):
		alpha = move_toward(alpha, 0.0, fade_speed * dt)
		if alpha <= 0.0000001:
			alpha = 0.0
			finished = true
			return
	if lifetime_ticks >= 0.0 and age_ticks >= lifetime_ticks:
		finished = true
		return

	if frames.size() > 1 and frame_duration > 0.0 and not frame_finished:
		frame_time += local_delta
		var guard : int = 0
		while frame_time >= frame_duration and guard < 64:
			guard += 1
			frame_time -= frame_duration
			if frame_index + 1 < frames.size():
				frame_index += 1
			elif loop_frames:
				frame_index = 0
			else:
				frame_index = frames.size() - 1
				frame_finished = true
				break
	queue_redraw()


func _draw() -> void:
	if frames.is_empty() or delay > 0.0 or alpha <= 0.0:
		return
	var tex : Texture2D = frames[clampi(frame_index, 0, frames.size() - 1)]
	if tex == null:
		return
	var size : Vector2 = tex.get_size()
	var draw_color : Color = Color(tint.r, tint.g, tint.b, tint.a * alpha)
	draw_texture_rect(tex, Rect2(-size * 0.5, size), false, draw_color)
