class_name OverworldBulletEmitter
extends Node2D
## Reusable overworld danmaku emitter. Place it in a room and set pattern/count/speed/interval to
## fire rings, fans, aimed shots or rain patterns into World.spawn_bullet. Speeds are authored in
## Kristal units (2x screen px per 30 Hz tick) unless [member speed_world_px_s] is >= 0.

const ReferenceHz : float = 30.0

## "ring", "fan", "aimed" or "rain".
@export var pattern : String = "ring"
## Bullet texture id under assets/dr/sprites/bullets (e.g. "smallbullet").
@export var texture_name : String = WorldBullet.DefaultTextureName
## Optional explicit res:// texture path; overrides texture_name when non-empty.
@export var texture_path : String = ""
## Bullets per burst (directions around a ring, fan rays, or rain drops).
@export var count : int = 8
## Kristal speed units (8 = fast battle-bullet speed).
@export var kristal_speed : float = 6.0
## If >= 0, overrides kristal_speed with world pixels per second.
@export var speed_world_px_s : float = -1.0
## Seconds between bursts.
@export var interval : float = 1.0
## Delay before the first burst in seconds.
@export var initial_delay : float = 0.0
## Number of bursts; -1 fires forever.
@export var burst_count : int = -1
## Base ring/fan angle in degrees.
@export var start_angle_deg : float = 0.0
## Full fan spread in degrees.
@export var fan_spread_deg : float = 60.0
## Added to start_angle_deg after every burst (spiral).
@export var spin_deg : float = 0.0
## Fan/aimed bursts aim at the player instead of start_angle_deg.
@export var aim_at_player : bool = true
## For "rain": horizontal span around the emitter and vertical velocity variation in degrees.
@export var rain_span : float = 200.0
@export var rain_tilt_deg : float = 15.0

@export var damage : int = WorldBullet.DefaultDamage
@export var inv_frames : float = WorldBullet.DefaultInvFrames
@export var destroy_on_hit : bool = false
@export var battle_fade : bool = true
@export var remove_offscreen : bool = true
@export var lifetime : float = -1.0

@export var auto_start : bool = true
@export var auto_update : bool = true

var active : bool = false
var timer : float = 0.0
var bursts_fired : int = 0
var angle_offset_deg : float = 0.0


func _ready() -> void:
	if auto_start:
		start()


func start() -> void:
	active = true
	bursts_fired = 0
	angle_offset_deg = 0.0
	timer = maxf(initial_delay, 0.0)


func stop() -> void:
	active = false


func _process(delta : float) -> void:
	if auto_update and active and delta > 0.0:
		step(delta)


func step(delta : float) -> void:
	if not active or delta <= 0.0:
		return
	timer -= delta
	var guard : int = 0
	while timer <= 0.000001 and active and guard < 64:
		guard += 1
		fire_once()
		timer += maxf(interval, 0.0001)


func _bullet_source() -> Variant:
	return texture_path if not texture_path.is_empty() else texture_name


func _speed_px_s() -> float:
	if speed_world_px_s >= 0.0:
		return speed_world_px_s
	return WorldBullet.kristal_speed_to_world_px_s(kristal_speed)


func _base_options() -> Dictionary:
	var options : Dictionary = {
		"damage": damage,
		"destroy_on_hit": destroy_on_hit,
		"battle_fade": battle_fade,
		"remove_offscreen": remove_offscreen,
	}
	if inv_frames >= 0.0:
		options["inv_frames"] = inv_frames
	if lifetime >= 0.0:
		options["lifetime"] = lifetime
	return options


func _aim_angle(world : World) -> float:
	if aim_at_player and world != null:
		var target : Vector2 = world.get_player_soul_position()
		var delta : Vector2 = target - global_position
		if delta.length_squared() > 0.000001:
			return delta.angle()
	return deg_to_rad(start_angle_deg + angle_offset_deg)


## Fires one burst and returns the spawned bullets. Increments bursts_fired and applies spin.
func fire_once() -> Array[WorldBullet]:
	var boot : GameBootstrap = GameBootstrap.instance
	var world : World = boot.world if boot != null else null
	if world == null:
		return []
	var speed_px_s : float = _speed_px_s()
	var source : Variant = _bullet_source()
	var options : Dictionary = _base_options()
	var spawned : Array[WorldBullet] = []
	match pattern:
		"fan":
			var center_angle : float = _aim_angle(world)
			spawned = world.spawn_bullet_fan(global_position, maxi(1, count), speed_px_s,
				center_angle, deg_to_rad(fan_spread_deg), options, source)
		"aimed":
			var angle : float = _aim_angle(world)
			var aimed : WorldBullet = world.spawn_bullet(source, global_position.x,
				global_position.y, options)
			if aimed != null:
				aimed.set_velocity_polar(speed_px_s, angle)
				spawned.append(aimed)
		"rain":
			spawned = world.spawn_bullet_rain(global_position, rain_span, maxi(1, count),
				speed_px_s, deg_to_rad(rain_tilt_deg), options, source)
		_:
			var start_angle : float = deg_to_rad(start_angle_deg + angle_offset_deg)
			spawned = world.spawn_bullet_ring(global_position, maxi(1, count), speed_px_s,
				options, start_angle, source)
	bursts_fired += 1
	angle_offset_deg += spin_deg
	if burst_count > 0 and bursts_fired >= burst_count:
		active = false
	return spawned
