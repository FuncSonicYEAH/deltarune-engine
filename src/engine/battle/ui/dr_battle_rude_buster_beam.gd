class_name DrBattleRudeBusterBeam
extends Node2D
## Port of Kristal's effects/rudebusterbeam.lua: after the 15-frame cast windup, a steered beam
## flies from Susie toward the target, leaves fading afterimages, then bursts into 8 rays on hit.

const ReferenceHz : float = 30.0
const START_DELAY : float = 15.0 / 30.0
const HIT_RADIUS : float = 40.0
const MAX_AGE_TICKS : float = 180.0

var fx : DrBattleSpellFx = null
var red : bool = false
var target_position : Vector2 = Vector2.ZERO
var delay : float = START_DELAY
var started : bool = false
var finished : bool = false
var on_hit : Callable = Callable()

var frames : Array[Texture2D] = []
var frame_index : int = 0
var frame_time : float = 0.0
var alpha : float = 0.0
var speed : float = 24.0
var friction : float = -1.5
var afterimage_timer : float = 0.0
var age_ticks : float = 0.0
var bonus_anim : bool = false


func setup(origin : Vector2, target : Vector2, p_red : bool = false,
		p_fx : DrBattleSpellFx = null, p_on_hit : Callable = Callable()) -> void:
	position = origin
	target_position = target
	red = p_red
	fx = p_fx
	on_hit = p_on_hit
	frames = DrBattleAssets.effect_frames("rudebuster/beam_red" if red else "rudebuster/beam", 7)
	scale = Vector2(2.5, 2.5) if red else Vector2(2.0, 2.0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rotation = (target_position - position).angle() + deg_to_rad(20.0)
	speed = 24.0
	friction = -1.5
	alpha = 0.0
	delay = START_DELAY
	started = false
	finished = false
	afterimage_timer = 0.0
	age_ticks = 0.0


func step(delta : float) -> void:
	if finished or delta <= 0.0:
		return
	if not started:
		delay -= delta
		if delay > 0.0:
			return
		started = true
		DrBattleAssets.play_fx_sound("rudebuster_swing")
		queue_redraw()

	var dt : float = delta * ReferenceHz
	age_ticks += dt
	alpha = move_toward(alpha, 1.0, 0.25 * dt)

	var direction : float = (target_position - position).angle()
	rotation += wrapf(direction - rotation, -PI, PI) / 4.0 * dt

	if position.distance_to(target_position) <= HIT_RADIUS:
		_impact()
		return

	afterimage_timer += dt
	if afterimage_timer >= 1.0:
		afterimage_timer -= 1.0
		if fx != null and is_instance_valid(fx):
			fx.spawn_rude_buster_afterimage(position, rotation, maxf(0.0, alpha - 0.2),
				scale.x, red)

	# Object:updatePhysicsTransform: friction -1.5 accelerates the beam instead of slowing it.
	if friction < 0.0:
		speed += -friction * dt
	elif friction > 0.0:
		speed = move_toward(speed, 0.0, friction * dt)
	position += Vector2(cos(rotation), sin(rotation)) * speed * dt

	frame_time += delta
	var frame_duration : float = 1.0 / ReferenceHz
	while frame_time >= frame_duration:
		frame_time -= frame_duration
		frame_index = (frame_index + 1) % maxi(1, frames.size())

	if age_ticks >= MAX_AGE_TICKS:
		# Safety: always deliver the hit callback even if steering somehow never reaches the
		# target radius, so DrBattleFlow cannot wait forever on a pending spell impact.
		_impact()
		return
	queue_redraw()


func _impact() -> void:
	if finished:
		return
	DrBattleAssets.play_fx_sound("rudebuster_hit")
	if on_hit.is_valid():
		on_hit.call()
	if fx != null and is_instance_valid(fx):
		fx.spawn_rude_buster_bursts(target_position, red, bonus_anim)
	finished = true


func _draw() -> void:
	if not started or frames.is_empty() or alpha <= 0.0:
		return
	var tex : Texture2D = frames[clampi(frame_index, 0, frames.size() - 1)]
	if tex == null:
		return
	var size : Vector2 = tex.get_size()
	draw_texture_rect(tex, Rect2(-size * 0.5, size), false, Color(1.0, 1.0, 1.0, alpha))
