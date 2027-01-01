class_name DrBattleSpellFx
extends Node2D
## Drives the short-lived spell/skill VFX for DrBattleFlow:
## - Rude Buster beam, afterimages and 8-way hit bursts (rudebusterbeam.lua/burst.lua)
## - Heal Prayer green star sparkles (healsparkle.lua / Battler:sparkle)
## - Pacify sleep "Z" particles (sparez.lua)
## - Ice Shock snowflake particles and expanding ring (icespelleffect.lua/burst.lua)

const ReferenceHz : float = 30.0
## Equivalent of Kristal BATTLE_LAYERS["above_battlers"] in this port's z layering (party 220,
## UI 300, board 600).
const LAYER_ABOVE_BATTLERS : int = 230
## Equivalent of BATTLE_LAYERS["above_ui"] (above UI 300, below the TensionBar/board).
const LAYER_ABOVE_UI : int = 310
const LAYER_PACIFY_Z : int = 205

var battle : Battle = null
## Disable automatic processing; DrBattleFlow.tick() calls step().
var auto_update : bool = false

var _scheduled : Array[Dictionary] = []
static var _serial : int = 0


func _ready() -> void:
	z_index = 0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


## Runs delayed spawn callbacks and advances active effect nodes.
func step(delta : float) -> void:
	if delta <= 0.0:
		return
	var children : Array[Node] = get_children()
	for child : Node in children:
		if not is_instance_valid(child):
			continue
		if child is DrBattleFxSprite:
			var sprite : DrBattleFxSprite = child as DrBattleFxSprite
			sprite.step(delta)
			if sprite.finished:
				remove_child(sprite)
				sprite.queue_free()
		elif child is DrBattleRudeBusterBeam:
			var beam : DrBattleRudeBusterBeam = child as DrBattleRudeBusterBeam
			beam.step(delta)
			if beam.finished:
				remove_child(beam)
				beam.queue_free()
		elif child is DrBattleIceSpellBurst:
			var burst : DrBattleIceSpellBurst = child as DrBattleIceSpellBurst
			burst.step(delta)
			if burst.finished:
				remove_child(burst)
				burst.queue_free()

	# Run staged spawns after existing effects so newly created particles start at age 0 on the
	# next tick (matching Kristal's timer -> addChild ordering).
	if not _scheduled.is_empty():
		var due : Array[Dictionary] = []
		var remaining : Array[Dictionary] = []
		for entry : Dictionary in _scheduled:
			var left : float = float(entry.get("time", 0.0)) - delta
			entry["time"] = left
			if left <= 0.000001:
				due.append(entry)
			else:
				remaining.append(entry)
		_scheduled = remaining
		for entry : Dictionary in due:
			var callback : Callable = entry.get("callback", Callable()) as Callable
			if callback.is_valid():
				callback.call()


func schedule(delay : float, callback : Callable) -> void:
	if not callback.is_valid():
		return
	_scheduled.append({"time": maxf(delay, 0.0), "callback": callback})


func active_effect_count() -> int:
	return get_child_count()


func scheduled_count() -> int:
	return _scheduled.size()


func has_active_effects() -> bool:
	return get_child_count() > 0 or not _scheduled.is_empty()


func clear() -> void:
	_scheduled.clear()
	for child : Node in get_children():
		remove_child(child)
		child.queue_free()


# ---------------------------------------------------------------------------------------
# Position helpers (Kristal getRelativePos with the battler's 2x bottom-centre origin)
# ---------------------------------------------------------------------------------------

static func party_cast_origin(battle_ref : Battle, member_index : int) -> Vector2:
	var position_value : Vector2 = Vector2.ZERO
	var actor_size : Vector2 = Vector2(19.0, 37.0)
	if battle_ref != null and member_index >= 0 and member_index < battle_ref.party_members.size():
		var member : BattlePartyMember = battle_ref.party_members[member_index]
		actor_size = DrBattlePartySprite.actor_source_size_for(member)
		if member_index < battle_ref.party_sprites.size():
			var sprite : DrBattlePartySprite = battle_ref.party_sprites[member_index]
			if sprite != null and is_instance_valid(sprite):
				position_value = sprite.position
	else:
		return Vector2.ZERO
	# user:getRelativePos(user.width, user.height/2 - 10)
	return position_value + Vector2(actor_size.x, -actor_size.y - 20.0)


static func party_sparkle_bounds(battle_ref : Battle, member_index : int) -> Rect2:
	var position_value : Vector2 = Vector2.ZERO
	var actor_size : Vector2 = Vector2(19.0, 37.0)
	if battle_ref != null:
		if member_index >= 0 and member_index < battle_ref.party_members.size():
			actor_size = DrBattlePartySprite.actor_source_size_for(battle_ref.party_members[member_index])
		if member_index >= 0 and member_index < battle_ref.party_sprites.size():
			var sprite : DrBattlePartySprite = battle_ref.party_sprites[member_index]
			if sprite != null and is_instance_valid(sprite):
				position_value = sprite.position
	# Battler draw box in screen space: 2 * actor size anchored at the bottom-centre position.
	return Rect2(position_value - Vector2(actor_size.x, actor_size.y * 2.0),
		actor_size * 2.0)


# ---------------------------------------------------------------------------------------
# Rude Buster
# ---------------------------------------------------------------------------------------

func spawn_rude_buster(origin : Vector2, target : Vector2, red : bool = false,
		on_hit : Callable = Callable()) -> DrBattleRudeBusterBeam:
	var beam : DrBattleRudeBusterBeam = DrBattleRudeBusterBeam.new()
	beam.name = "RudeBusterBeam"
	beam.z_index = LAYER_ABOVE_UI
	beam.setup(origin, target, red, self, on_hit)
	add_child(beam)
	return beam


func spawn_rude_buster_afterimage(at_position : Vector2, angle : float, start_alpha : float,
		beam_scale : float, red : bool = false) -> DrBattleFxSprite:
	var ghost : DrBattleFxSprite = DrBattleFxSprite.new()
	_serial += 1
	ghost.name = "RudeBusterAfterimage%d" % _serial
	ghost.z_index = LAYER_ABOVE_UI - 1
	ghost.position = at_position
	ghost.rotation = angle
	ghost.frames = DrBattleAssets.effect_frames("rudebuster/beam_red" if red else "rudebuster/beam", 7)
	ghost.frame_duration = 1.0 / 15.0
	ghost.loop_frames = true
	if red:
		ghost.scale = Vector2(beam_scale, beam_scale)
	else:
		ghost.scale = Vector2(beam_scale, beam_scale * 0.9)
	ghost.alpha = start_alpha
	ghost.scale_velocity = Vector2(0.0, -0.1)
	ghost.remove_when_shrunk = true
	ghost.fade_speed = 0.04
	add_child(ghost)
	return ghost


func spawn_rude_buster_bursts(target : Vector2, red : bool = false,
		bonus_anim : bool = false) -> void:
	var frames : Array[Texture2D] = DrBattleAssets.effect_frames(
		"rudebuster/beam_red" if red else "rudebuster/beam", 7)
	for i : int in range(1, 9):
		var burst : DrBattleFxSprite = DrBattleFxSprite.new()
		burst.name = "RudeBusterBurst%d" % i
		burst.z_index = LAYER_ABOVE_UI + i
		burst.position = target
		burst.frames = frames
		burst.frame_duration = 1.0 / 15.0
		burst.loop_frames = true
		burst.scale = Vector2(2.0, 2.0)
		var angle : float = deg_to_rad(45.0 + float((i - 1) * 90))
		burst.rotation = angle
		burst.polar_direction = angle
		burst.polar_speed = 40.0 if bonus_anim else 25.0
		var slow : bool = i > 4
		burst.polar_speed_decay = 0.8 if slow else 0.75
		burst.scale_x_per_tick = 0.8
		burst.fade_speed = 0.04
		add_child(burst)


# ---------------------------------------------------------------------------------------
# Heal Prayer (HealSparkle + Battler:sparkle)
# ---------------------------------------------------------------------------------------

func spawn_heal(member_index : int) -> void:
	var bounds : Rect2 = party_sparkle_bounds(battle, member_index)
	var frames : Array[Texture2D] = DrBattleAssets.effect_frames("spare/star", 6)
	for i : int in range(8):
		var sparkle : DrBattleFxSprite = DrBattleFxSprite.new()
		sparkle.name = "HealSparkle%d" % (i + 1)
		sparkle.z_index = LAYER_ABOVE_BATTLERS
		sparkle.frames = frames
		sparkle.frame_duration = 4.0 / 30.0
		sparkle.loop_frames = true
		sparkle.tint = Color(0.0, 1.0, 0.0, 1.0)
		sparkle.scale = Vector2(2.0, 2.0)
		sparkle.alpha = 2.0
		sparkle.rotation = randf() * TAU
		# Battler:sparkle uses ((rand*width)-width/2)*2 around x and y - rand*height*2.
		sparkle.position = Vector2(
			bounds.position.x + randf() * bounds.size.x,
			bounds.position.y + (1.0 - randf()) * bounds.size.y)
		sparkle.velocity = Vector2(2.0 - randf() * 2.0, -3.0 - randf() * 2.0)
		sparkle.velocity_friction = 0.2
		sparkle.rotation_speed = deg_to_rad(-10.0)
		sparkle.fade_speed = 0.1
		sparkle.delay = float(1 + i / 2) / 30.0
		add_child(sparkle)
	if battle != null and member_index >= 0 and member_index < battle.party_sprites.size():
		var sprite : DrBattlePartySprite = battle.party_sprites[member_index]
		if sprite != null and is_instance_valid(sprite):
			sprite.flash()


# ---------------------------------------------------------------------------------------
# Pacify (SpareZ)
# ---------------------------------------------------------------------------------------

func spawn_pacify(target : Vector2) -> void:
	DrBattleAssets.play_fx_sound("spell_pacify")
	var tex : Texture2D = DrBattleAssets.effect_texture("spare/z")
	for i : int in range(8):
		var z : DrBattleFxSprite = DrBattleFxSprite.new()
		z.name = "SpareZ%d" % (i + 1)
		z.z_index = LAYER_PACIFY_Z
		z.setup_single(tex)
		z.position = target
		z.scale = Vector2(1.0, 1.0)
		z.scale_velocity = Vector2(0.2, 0.2)
		z.polar_speed = 12.0
		z.polar_direction = deg_to_rad(float((i + 1) * -40))
		z.polar_friction = 1.0
		z.fade_speed = 0.1
		z.delay = float(i + 1) / 15.0
		add_child(z)


# ---------------------------------------------------------------------------------------
# Ice Shock
# ---------------------------------------------------------------------------------------

func spawn_ice_shock(target : Vector2, on_impact : Callable = Callable()) -> void:
	var p1 : Vector2 = target + Vector2(-25.0, -20.0)
	var p2 : Vector2 = target + Vector2(25.0, -20.0)
	var p3 : Vector2 = target + Vector2(0.0, 20.0)
	schedule(1.0 / 30.0, Callable(self, "_ice_spawn_first_particle").bind(p1))
	schedule(4.0 / 30.0, Callable(self, "_ice_spawn_particle").bind(p2, 7.0))
	schedule(7.0 / 30.0, Callable(self, "_ice_spawn_particle").bind(p3, 4.0))
	schedule(10.0 / 30.0, Callable(self, "_ice_burst_and_effects").bind(target, [p1, p2, p3]))
	if on_impact.is_valid():
		schedule(14.0 / 30.0, on_impact)


func _ice_spawn_first_particle(at_position : Vector2) -> void:
	DrBattleAssets.play_fx_sound("icespell")
	_ice_spawn_particle(at_position, 10.0)


func _ice_spawn_particle(at_position : Vector2, lifetime : float) -> void:
	var particle : DrBattleFxSprite = DrBattleFxSprite.new()
	_serial += 1
	particle.name = "IceShockSnowflake%d" % _serial
	particle.z_index = LAYER_ABOVE_BATTLERS
	particle.setup_single(DrBattleAssets.effect_texture("icespell/snowflake"))
	particle.position = at_position
	particle.scale = Vector2(1.5, 1.5)
	particle.lifetime_ticks = lifetime
	add_child(particle)


func _ice_burst_and_effects(center : Vector2, particles : Array) -> void:
	var burst : DrBattleIceSpellBurst = DrBattleIceSpellBurst.new()
	burst.name = "IceShockBurst"
	burst.z_index = LAYER_ABOVE_BATTLERS + 1
	burst.position = center
	add_child(burst)
	var tex : Texture2D = DrBattleAssets.effect_texture("icespell/snowflake")
	for particle_value : Variant in particles:
		var particle_pos : Vector2 = particle_value as Vector2
		for i : int in range(6):
			var effect : DrBattleFxSprite = DrBattleFxSprite.new()
			_serial += 1
			effect.name = "IceShockEffect%d" % _serial
			effect.z_index = LAYER_ABOVE_BATTLERS - 1
			effect.setup_single(tex)
			effect.position = particle_pos
			effect.scale = Vector2(0.75, 0.75)
			effect.rotation_speed = deg_to_rad(8.0)
			effect.polar_speed = 8.0
			effect.polar_direction = deg_to_rad(float(60 * i))
			effect.polar_friction = 0.2
			effect.polar_direction_spin = deg_to_rad(12.0)
			effect.fade_after_ticks = 10.0
			effect.fade_speed = 0.1
			add_child(effect)
