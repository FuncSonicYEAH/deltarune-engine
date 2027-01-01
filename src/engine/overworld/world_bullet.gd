class_name WorldBullet
extends Node2D
## Kristal-style overworld bullet (port of game/world/worldbullet.lua).
##
## Spawn via [method World.spawn_bullet] or the pattern helpers on [World]
## ([method World.spawn_bullet_ring], [method World.spawn_bullet_fan],
## [method World.spawn_bullet_aimed]). Positions and velocities use this project's overworld world
## pixels (the overworld camera is 2x, so one world pixel is two screen pixels); use
## [method set_kristal_velocity] or the `kristal_speed` option to pass Kristal 2x-screen units.

signal hit_player(bullet: WorldBullet, soul: OverworldSoul, amount: int)
signal removed(bullet: WorldBullet)

const ReferenceHz : float = 30.0
const DefaultTextureName : String = "smallbullet"
const DefaultDamage : int = 10
## Kristal chapters 1/2 defaultInvulnTime (reference frames at 30 Hz).
const DefaultInvFrames : float = 40.0
const DefaultFrameDuration : float = 0.25
const FallbackVisualSize : Vector2 = Vector2(8.0, 8.0)
## Kristal WorldBullet removes itself 100 screen px outside the map; 50 world px at 2x zoom.
const DefaultOffscreenMargin : float = 50.0

## Owning persistent world (assigned by World.spawn_bullet).
var world : World = null

## Current animation frames (first frame is drawn when only one frame is provided).
var frames : Array[Texture2D] = []
var frame_index : int = 0
var frame_time : float = 0.0
## Seconds per animation frame; <= 0 keeps a static frame.
var frame_duration : float = DefaultFrameDuration
var loop_frames : bool = true

## Movement in world pixels per second.
var velocity : Vector2 = Vector2.ZERO
## Optional acceleration in world pixels per second squared.
var acceleration : Vector2 = Vector2.ZERO
## Rotation in radians per second.
var rotation_speed : float = 0.0

## Damage applied to the party on a vulnerable hit (Kristal default 10).
var damage : int = DefaultDamage
## Reference-frame invulnerability granted after a hit (40 frames = 4/3 s, chapters 1/2).
var inv_frames : float = DefaultInvFrames
## Whether the bullet is consumed on soul contact (even during invulnerability, like Kristal).
var destroy_on_hit : bool = false
## Multiply the draw alpha by World.battle_alpha (only visible in battle areas by default).
var battle_fade : bool = true
## Remove once beyond the current room bounds + offscreen_margin.
var remove_offscreen : bool = true
var offscreen_margin : float = DefaultOffscreenMargin

## Explicit collider size in local pixels; zero uses half the visual texture size (Kristal
## WorldBullet default: collider width/height = width/2, height/2).
var collider_size : Vector2 = Vector2.ZERO
var collider_offset : Vector2 = Vector2.ZERO
## Seconds until auto-removal; negative disables.
var lifetime : float = -1.0
var tint : Color = Color.WHITE
## Manual stepping gate (World calls step while active).
var active : bool = true
var finished : bool = false
var age : float = 0.0


## Optional constructor: WorldBullet.new("smallbullet", Vector2(100, 100), velocity).
func _init(p_texture : Variant = null, p_position : Vector2 = Vector2.ZERO,
		p_velocity : Vector2 = Vector2.ZERO) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = p_position
	velocity = p_velocity
	if p_texture != null:
		set_texture(p_texture)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


## Converts a Kristal speed (2x-scaled px per 30 Hz tick) to project world px/s.
static func kristal_speed_to_world_px_s(kristal_speed : float) -> float:
	return kristal_speed * OverworldRules.KristalToWorldSpeed * ReferenceHz


static func resolve_texture(source : String) -> Texture2D:
	if source.is_empty():
		return null
	if ResourceLoader.exists(source):
		return load(source) as Texture2D
	return DrBattleAssets.bullet_texture(source)


## Sets the bullet sprite from a texture, path/id, or array of frames. With no [param texture],
## clears the visual. Mirrors WorldBullet:setSprite(texture, 0.25, true).
func set_texture(p_texture : Variant, p_frame_duration : float = DefaultFrameDuration,
		p_loop : bool = true) -> void:
	var resolved : Array[Texture2D] = []
	if p_texture is Texture2D:
		resolved.append(p_texture as Texture2D)
	elif p_texture is String or p_texture is StringName:
		var texture : Texture2D = resolve_texture(String(p_texture))
		if texture != null:
			resolved.append(texture)
	elif p_texture is Array:
		for entry_value : Variant in p_texture as Array:
			var entry_texture : Texture2D = null
			if entry_value is Texture2D:
				entry_texture = entry_value as Texture2D
			elif entry_value is String or entry_value is StringName:
				entry_texture = resolve_texture(String(entry_value))
			if entry_texture != null:
				resolved.append(entry_texture)
	frames = resolved
	frame_duration = p_frame_duration
	loop_frames = p_loop
	frame_index = 0
	frame_time = 0.0
	queue_redraw()


func current_texture() -> Texture2D:
	if frames.is_empty():
		return null
	return frames[clampi(frame_index, 0, frames.size() - 1)]


func get_visual_size() -> Vector2:
	var texture : Texture2D = current_texture()
	if texture != null:
		return texture.get_size()
	return FallbackVisualSize


## Local collider size (before the node's scale).
func get_local_collider_size() -> Vector2:
	if collider_size.x > 0.0 and collider_size.y > 0.0:
		return collider_size
	return get_visual_size() * 0.5


## World-space collision rectangle used by the overworld soul overlap test.
func get_collider_rect() -> Rect2:
	var node_scale : Vector2 = global_scale.abs()
	var world_size : Vector2 = get_local_collider_size() * node_scale
	var center : Vector2 = global_position + collider_offset * global_scale
	return Rect2(center - world_size * 0.5, world_size)


## True when this bullet's collider intersects the circle (soul) at [param center]/[param radius].
func meets_circle(center : Vector2, radius : float) -> bool:
	var rect : Rect2 = get_collider_rect()
	var closest : Vector2 = Vector2(
		clampf(center.x, rect.position.x, rect.end.x),
		clampf(center.y, rect.position.y, rect.end.y))
	return center.distance_squared_to(closest) <= radius * radius + 0.000001


## Sets a Cartesian velocity from a speed in world px/s and an angle in radians.
func set_velocity_polar(speed_px_s : float, direction_rad : float) -> void:
	velocity = Vector2(cos(direction_rad), sin(direction_rad)) * speed_px_s


## Sets a velocity from a Kristal speed (2x screen px per 30 Hz tick) and angle in radians.
func set_kristal_velocity(kristal_speed : float, direction_rad : float) -> void:
	set_velocity_polar(kristal_speed_to_world_px_s(kristal_speed), direction_rad)


## Applies a dictionary of spawn/configuration options (shared by World.spawn_bullet and emitters).
func apply_options(options : Dictionary) -> void:
	if options.is_empty():
		return
	if options.has("name"):
		name = String(options.get("name"))
	if options.has("texture"):
		var texture_value : Variant = options.get("texture")
		if texture_value is Array:
			set_texture(texture_value, float(options.get("frame_duration", frame_duration)),
				bool(options.get("loop_frames", loop_frames)))
		else:
			set_texture(texture_value, float(options.get("frame_duration", frame_duration)),
				bool(options.get("loop_frames", loop_frames)))
	elif options.has("frame_duration"):
		frame_duration = float(options.get("frame_duration"))
	if options.has("loop_frames"):
		loop_frames = bool(options.get("loop_frames"))
	if options.has("position"):
		position = options.get("position") as Vector2
	if options.has("rotation"):
		rotation = float(options.get("rotation"))
	if options.has("scale"):
		var scale_value : Variant = options.get("scale")
		if scale_value is Vector2:
			scale = scale_value as Vector2
		else:
			scale = Vector2.ONE * float(scale_value)
	if options.has("velocity"):
		velocity = options.get("velocity") as Vector2
	if options.has("kristal_speed"):
		var direction : float = float(options.get("direction", 0.0))
		set_kristal_velocity(float(options.get("kristal_speed")), direction)
	elif options.has("speed"):
		var direction : float = float(options.get("direction", 0.0))
		set_velocity_polar(float(options.get("speed")), direction)
	if options.has("acceleration"):
		acceleration = options.get("acceleration") as Vector2
	if options.has("rotation_speed"):
		rotation_speed = float(options.get("rotation_speed"))
	if options.has("damage"):
		damage = int(options.get("damage"))
	if options.has("inv_frames"):
		inv_frames = float(options.get("inv_frames"))
	if options.has("destroy_on_hit"):
		destroy_on_hit = bool(options.get("destroy_on_hit"))
	if options.has("battle_fade"):
		battle_fade = bool(options.get("battle_fade"))
	if options.has("remove_offscreen"):
		remove_offscreen = bool(options.get("remove_offscreen"))
	if options.has("offscreen_margin"):
		offscreen_margin = float(options.get("offscreen_margin"))
	if options.has("collider_size"):
		collider_size = options.get("collider_size") as Vector2
	if options.has("collider_offset"):
		collider_offset = options.get("collider_offset") as Vector2
	if options.has("lifetime"):
		lifetime = float(options.get("lifetime"))
	if options.has("tint"):
		tint = options.get("tint") as Color
	if options.has("active"):
		active = bool(options.get("active"))


## Draw tint including battle_alpha fading (Kristal WorldBullet:getDrawColor).
func get_draw_color() -> Color:
	var color : Color = tint
	if battle_fade and world != null and is_instance_valid(world):
		color.a *= clampf(world.battle_alpha, 0.0, 1.0)
	return color


## Advances movement, animation and offscreen/lifetime cleanup for one frame.
func step(delta : float) -> void:
	if finished or not active or delta <= 0.0:
		return
	age += delta
	if acceleration != Vector2.ZERO:
		velocity += acceleration * delta
	position += velocity * delta
	if rotation_speed != 0.0:
		rotation += rotation_speed * delta
	_advance_frames(delta)
	if lifetime >= 0.0 and age >= lifetime:
		remove_bullet()
		return
	if remove_offscreen and world != null and is_instance_valid(world) \
			and world.is_bullet_offscreen(self, offscreen_margin):
		remove_bullet()
		return
	queue_redraw()


func _advance_frames(delta : float) -> void:
	if frames.size() <= 1 or frame_duration <= 0.0:
		return
	frame_time += delta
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
			break


func get_damage() -> int:
	return maxi(0, damage)


func get_invuln_frames() -> float:
	return maxf(0.0, inv_frames)


## Called by the soul when this bullet's collider overlaps it (Kristal onCollide).
func on_collide(soul : OverworldSoul) -> void:
	if finished or world == null or soul == null:
		return
	if not world.should_bullets_hurt():
		return
	if not DebugService.damage_blocked() and not world.has_invulnerability():
		on_damage(soul)
	if destroy_on_hit:
		remove_bullet()


## Applies damage, grants invulnerability and notifies the soul (Kristal onDamage).
func on_damage(soul : OverworldSoul) -> void:
	if world == null:
		return
	var amount : int = get_damage()
	if amount <= 0:
		return
	world.hurt_party(amount)
	world.set_invulnerability_frames(get_invuln_frames())
	if soul != null:
		soul.on_damage(self, amount)
	hit_player.emit(self, soul, amount)


## Removes this bullet immediately from the world list and frees its node.
func remove_bullet() -> void:
	if finished:
		return
	finished = true
	active = false
	if world != null and is_instance_valid(world):
		world.unregister_bullet(self)
	removed.emit(self)
	var parent : Node = get_parent()
	if parent != null:
		parent.remove_child(self)
	queue_free()


func _exit_tree() -> void:
	if world != null and is_instance_valid(world):
		world.unregister_bullet(self)


func _draw() -> void:
	var texture : Texture2D = current_texture()
	if texture == null:
		return
	var size : Vector2 = texture.get_size()
	draw_texture_rect(texture, Rect2(-size * 0.5, size), false, get_draw_color())
