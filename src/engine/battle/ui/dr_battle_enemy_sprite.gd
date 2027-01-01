class_name DrBattleEnemySprite
extends Node2D
## Animated DR battle sprite for an enemy, using imported Kristal enemy art
## (assets/dr/sprites/enemies/<actor>/<anim>.png). Handles idle, hurt and defeat states plus
## the Kristal battler layout (2x scale, bottom-centre origin, enemy centre for popups).

const ANIM_PREFIXES : Dictionary = {
	"idle": ["idle"],
	"hurt": ["hurt"],
	"defeat": ["defeat"],
}

const ANIM_FPS : Dictionary = {
	"idle": 6.0,
	"hurt": 15.0,
	"defeat": 15.0,
}

const LOOPING_ANIMS : Array[String] = ["idle"]

## Kristal EnemyBattler:onDefeatRun (dark-world run-away defeat): 15 reference ticks of
## DefeatSweat shaking, then 15 ticks of ActorSprite:run_away 81-copy ghost trail before removal.
const DEFEAT_SWEAT_TICKS : float = 15.0
const DEFEAT_RUN_TICKS : float = 15.0
const DEFEAT_SWEAT_FRAME_DURATION : float = 5.0 / 30.0
## ActorSprite:draw run_away loop: for i = 0..80, offset i*2 local px and alpha
## (draw_alpha * 0.4 - run_away_timer / 8 + i / 200).
const RUN_AWAY_COPY_COUNT : int = 81
const RUN_AWAY_COPY_STEP_X : float = 2.0
const RUN_AWAY_BASE_ALPHA : float = 0.4
const RUN_AWAY_FADE_DIVISOR : float = 8.0
const RUN_AWAY_ALPHA_STEP : float = 1.0 / 200.0

## Kristal EnemyBattler:spare effect timing (5/30 s flash with sparkles, then two white
## AfterImage silhouettes replace the enemy; no ordinary fade-out).
const SPARE_FLASH_TICKS : float = 5.0
const SPARE_FLASH_PER_TICK : float = 0.2
const SPARE_SPARKLE_TICK_INTERVAL : float = 0.5
const SPARE_AFTERIMAGE_1_ALPHA : float = 0.7
const SPARE_AFTERIMAGE_1_FADE_SPEED : float = (1.0 / 25.0) * 0.7
const SPARE_AFTERIMAGE_1_SPEED_X : float = 4.0
const SPARE_AFTERIMAGE_2_ALPHA : float = 0.4
const SPARE_AFTERIMAGE_2_FADE_SPEED : float = (1.0 / 30.0) * 0.4
const SPARE_AFTERIMAGE_2_SPEED_X : float = 8.0
## Enemy battlers sit at z=200; sparkles are their layer +0.001 and afterimages sit just below.
const SPARE_SPARKLE_Z : int = 201
const SPARE_AFTERIMAGE_Z : int = 199

## Kristal actor metadata (actor.lua width/height). Enemy battlers draw at 2x with a bottom
## centre origin; the enemy node sits at the battler's bottom-centre position.
const ACTOR_ART : Dictionary = {
	"dummy": {
		"width": 27.0,
		"height": 45.0,
	},
}

const DEFAULT_ART : Dictionary = {
	"width": 27.0,
	"height": 45.0,
}

const FLASH_DURATION_TICKS : float = 9.5
const ReferenceHz : float = 30.0

static var _frame_cache : Dictionary = {}
static var _additive_material : CanvasItemMaterial = null
static var _spare_serial : int = 0

var battle : Battle = null
var enemy : BattleEnemy = null
var actor_id : String = ""
var anim_name : String = ""
var anim_frames : Array[Texture2D] = []
var frame_index : int = 0
var frame_time : float = 0.0
var anim_finished : bool = false
var current_texture : Texture2D = null
var defeat_started : bool = false
var defeat_completed : bool = false
var defeat_ticks : float = 0.0
var defeat_tick_accumulator : float = 0.0
var defeat_sweat : DrBattleFxSprite = null
var run_away : bool = false
var run_away_timer : float = 0.0

## Spare presentation state (Kristal ColorMask flash/sparkles + afterimages, no fade-out).
var spare_started : bool = false
var spare_completed : bool = false
var spare_pacified : bool = false
var spare_elapsed : float = 0.0
var spare_ticks : float = 0.0
var spare_tick_accumulator : float = 0.0
var spare_sparkle_timer : float = 0.0
var spare_flash_amount : float = 0.0
var spare_sparkles_spawned : int = 0
var _spare_mask_material : ShaderMaterial = null

## FlashFade-style additive flash used when targeted by skills.
var flash_timer : float = 0.0
var flash_elapsed : float = 0.0
var flash_tint : Color = Color.WHITE

## Kristal EnemyBattler:applyDamageShake() (sprite:shake(9, 0, 1, 2/30, true)).
var shake_x : float = 0.0
var shake_y : float = 0.0
var _shake_timer_ticks : float = 0.0
var _shake_ticking : bool = false
var _shake_base_position : Vector2 = Vector2.ZERO

## Disable automatic processing (tests call step() directly).
var auto_update : bool = true


static func actor_art(p_actor_id : String) -> Dictionary:
	if ACTOR_ART.has(p_actor_id):
		return ACTOR_ART[p_actor_id] as Dictionary
	return DEFAULT_ART


## Unscaled actor width/height.
static func actor_source_size(p_actor_id : String) -> Vector2:
	var art : Dictionary = actor_art(p_actor_id)
	return Vector2(float(art.get("width", 27.0)), float(art.get("height", 45.0)))


## Scaled on-screen actor size (2x like Kristal battlers).
static func actor_battle_size(p_actor_id : String) -> Vector2:
	return actor_source_size(p_actor_id) * 2.0


## Offset from the battler's bottom-centre position to the sprite's visual centre.
static func center_offset(p_actor_id : String) -> Vector2:
	return Vector2(0.0, -actor_source_size(p_actor_id).y)


static func _load_numbered_frames(directory : String, base_name : String) -> Array[Texture2D]:
	var frames : Array[Texture2D] = []
	var exact_path : String = directory + base_name + ".png"
	if ResourceLoader.exists(exact_path):
		var exact : Texture2D = load(exact_path) as Texture2D
		if exact != null:
			frames.append(exact)
		return frames

	for i : int in range(1, 65):
		var path : String = directory + base_name + "_" + str(i) + ".png"
		if not ResourceLoader.exists(path):
			path = directory + "%s_%02d.png" % [base_name, i]
		if not ResourceLoader.exists(path):
			break
		var texture : Texture2D = load(path) as Texture2D
		if texture == null:
			break
		frames.append(texture)
	return frames


## Loads (and caches) the frame textures for [param p_actor_id] / [param anim_key].
static func load_animation_frames(p_actor_id : String, anim_key : String) -> Array[Texture2D]:
	var cache_key : String = "%s|%s" % [p_actor_id, anim_key]
	if _frame_cache.has(cache_key):
		return _frame_cache[cache_key] as Array[Texture2D]

	var frames : Array[Texture2D] = []
	# Missing hurt/defeat art falls back to the idle sprite so the enemy stays visible.
	var candidate_keys : Array[String] = [anim_key]
	if anim_key != "idle":
		candidate_keys.append("idle")
	for key : String in candidate_keys:
		var key_prefixes : Array = ANIM_PREFIXES.get(key, [key]) as Array
		for prefix_value : Variant in key_prefixes:
			var prefix : String = String(prefix_value)
			frames = _load_numbered_frames(DrBattleAssets.ENEMY_ROOT + p_actor_id + "/", prefix)
			if not frames.is_empty():
				break
		if not frames.is_empty():
			break
	_frame_cache[cache_key] = frames
	return frames


static func animation_fps(anim_key : String) -> float:
	return float(ANIM_FPS.get(anim_key, 15.0))


static func animation_loops(anim_key : String) -> bool:
	return LOOPING_ANIMS.has(anim_key)


static func clear_cache() -> void:
	_frame_cache.clear()


func setup(p_enemy : BattleEnemy, p_actor_id : String) -> void:
	enemy = p_enemy
	battle = p_enemy.battle if p_enemy != null else null
	actor_id = p_actor_id
	scale = Vector2(2.0, 2.0)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 0
	_shake_base_position = position
	play_animation("idle", true)


func _ready() -> void:
	if current_texture == null and anim_name.is_empty():
		play_animation("idle", true)


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


func play_animation(anim_key : String, force : bool = false) -> void:
	if not force and anim_key == anim_name and not anim_frames.is_empty():
		return
	if actor_id.is_empty():
		return
	var frames : Array[Texture2D] = load_animation_frames(actor_id, anim_key)
	if frames.is_empty() and anim_key != "idle":
		frames = load_animation_frames(actor_id, "idle")
		anim_key = "idle"
	anim_name = anim_key
	anim_frames = frames
	frame_index = 0
	frame_time = 0.0
	anim_finished = false
	current_texture = frames[0] if not frames.is_empty() else null
	queue_redraw()


## Starts the Kristal EnemyBattler:onDefeatRun presentation: a two-frame sweat sprite plays for
## 15 reference ticks, then the sprite switches to ActorSprite:run_away (81-copy rightward ghost
## trail fading by run_away_timer/8) for 15 more ticks before the enemy is removed. No alpha fade.
func play_defeat() -> void:
	if defeat_started:
		return
	stop_shake()
	defeat_started = true
	defeat_completed = false
	defeat_ticks = 0.0
	defeat_tick_accumulator = 0.0
	run_away = false
	run_away_timer = 0.0
	flash_timer = 0.0
	flash_elapsed = 0.0
	if material == _additive_material:
		material = null
	modulate = Color.WHITE
	if enemy != null:
		enemy.hurt_timer = 0.0
	play_animation("defeat", true)
	_spawn_defeat_sweat()
	DrBattleAssets.play_fx_sound("defeatrun")
	queue_redraw()


func _spawn_defeat_sweat() -> void:
	_remove_defeat_sweat()
	var frames : Array[Texture2D] = DrBattleAssets.effect_frames("defeat/sweat", 2)
	if frames.is_empty():
		return
	var sweat : DrBattleFxSprite = DrBattleFxSprite.new()
	sweat.name = "DefeatSweat"
	sweat.setup_frames(frames, DEFEAT_SWEAT_FRAME_DURATION, true)
	# Kristal: sweat = Sprite("effects/defeat/sweat"); origin (0.5, 0.5); layer 100; self:addChild.
	# Under the battler's 2x bottom-centre transform, child local (0,0) is the actor's top-left.
	var source_size : Vector2 = actor_source_size(actor_id)
	sweat.position = Vector2(-source_size.x * 0.5, -source_size.y)
	sweat.scale = Vector2.ONE
	sweat.tint = Color.WHITE
	sweat.alpha = 1.0
	sweat.auto_update = false
	add_child(sweat)
	defeat_sweat = sweat


func _remove_defeat_sweat() -> void:
	if defeat_sweat != null and is_instance_valid(defeat_sweat):
		if defeat_sweat.get_parent() == self:
			remove_child(defeat_sweat)
		defeat_sweat.queue_free()
	defeat_sweat = null


func _defeat_tick() -> void:
	defeat_ticks += 1.0
	if defeat_ticks == DEFEAT_SWEAT_TICKS:
		_remove_defeat_sweat()
		run_away = true
		run_away_timer = 0.0
	elif defeat_ticks > DEFEAT_SWEAT_TICKS:
		run_away_timer += 1.0
	if defeat_ticks >= DEFEAT_SWEAT_TICKS + DEFEAT_RUN_TICKS:
		defeat_completed = true
		_remove_defeat_sweat()
		if enemy != null and is_instance_valid(enemy):
			enemy.queue_free()
		else:
			queue_free()


func _step_defeat(delta : float) -> void:
	if defeat_completed:
		return
	if defeat_sweat != null and is_instance_valid(defeat_sweat):
		defeat_sweat.step(delta)
	defeat_tick_accumulator += delta * ReferenceHz
	var guard : int = 0
	while defeat_tick_accumulator >= 1.0 - 0.000001 and not defeat_completed and guard < 64:
		guard += 1
		defeat_tick_accumulator = maxf(0.0, defeat_tick_accumulator - 1.0)
		_defeat_tick()
	queue_redraw()


## Starts the Kristal EnemyBattler:spare presentation: a ColorMaskFX white flash ramps over 5
## reference ticks while SpareSparkle stars spawn inside the actor bounds; on the 5th tick two
## white AfterImage silhouettes (speed_x 4/8, fade 25/30 ticks) replace the enemy atomically.
func play_spare(pacified : bool = false) -> void:
	stop_shake()
	spare_started = true
	spare_completed = false
	spare_pacified = pacified
	spare_elapsed = 0.0
	spare_ticks = 0.0
	spare_tick_accumulator = 0.0
	spare_sparkle_timer = 0.0
	spare_flash_amount = 0.0
	spare_sparkles_spawned = 0
	flash_timer = 0.0
	flash_elapsed = 0.0
	modulate = Color.WHITE
	_spare_mask_material = DrBattleAfterImage.make_color_mask_material(0.0, Color.WHITE)
	material = _spare_mask_material
	if enemy != null:
		enemy.hurt_timer = 0.0
	play_animation("idle", true)
	_apply_spare_flash()
	queue_redraw()


func _apply_spare_flash() -> void:
	if _spare_mask_material != null:
		_spare_mask_material.set_shader_parameter("mask_amount", spare_flash_amount)


func _spare_tick() -> void:
	spare_ticks += 1.0
	spare_elapsed = spare_ticks / ReferenceHz
	spare_flash_amount = minf(1.0, spare_flash_amount + SPARE_FLASH_PER_TICK)
	spare_sparkle_timer += 1.0
	if spare_sparkle_timer >= SPARE_SPARKLE_TICK_INTERVAL:
		spare_sparkle_timer -= SPARE_SPARKLE_TICK_INTERVAL
		_spawn_spare_sparkle()
	_apply_spare_flash()
	if spare_ticks >= SPARE_FLASH_TICKS:
		spare_flash_amount = 1.0
		_apply_spare_flash()
		_finish_spare()


func _step_spare(delta : float) -> void:
	if spare_completed:
		return
	spare_tick_accumulator += delta * ReferenceHz
	var guard : int = 0
	while spare_tick_accumulator >= 1.0 - 0.000001 and not spare_completed and guard < 64:
		guard += 1
		spare_tick_accumulator = maxf(0.0, spare_tick_accumulator - 1.0)
		_spare_tick()


func _spare_effect_parent() -> Node:
	if battle != null and is_instance_valid(battle):
		return battle
	if enemy != null and is_instance_valid(enemy) and enemy.get_parent() != null:
		return enemy.get_parent()
	return get_parent()


func _spare_origin_position() -> Vector2:
	if enemy != null and is_instance_valid(enemy):
		return enemy.position
	return position


func _spawn_spare_sparkle() -> void:
	var parent : Node = _spare_effect_parent()
	if parent == null:
		return
	var source_size : Vector2 = actor_source_size(actor_id)
	# Kristal: SpareSparkle(self:getRelativePos(random(0,width), random(0,height))).
	# The battler origin is bottom-centre at 2x scale, so x spans +/-width and y spans -2h..0.
	var local_x : float = (randf() * source_size.x - source_size.x * 0.5) * scale.x
	var local_y : float = (randf() * source_size.y - source_size.y) * scale.y
	var sparkle : DrBattleFxSprite = DrBattleFxSprite.new()
	_spare_serial += 1
	sparkle.name = "SpareSparkle%d" % _spare_serial
	sparkle.z_index = SPARE_SPARKLE_Z
	sparkle.setup_frames(DrBattleAssets.effect_frames("spare/star", 6), 0.25, true)
	sparkle.position = _spare_origin_position() + Vector2(local_x, local_y)
	sparkle.tint = Color.WHITE
	sparkle.scale = Vector2(2.0, 2.0)
	sparkle.alpha = 2.0
	sparkle.rotation = randf() * TAU
	sparkle.velocity = Vector2(-3.0, 0.0)
	sparkle.velocity_friction = 0.05
	sparkle.rotation_speed = deg_to_rad(10.0)
	sparkle.fade_speed = 0.1
	sparkle.auto_update = auto_update
	parent.add_child(sparkle)
	spare_sparkles_spawned += 1


func _finish_spare() -> void:
	if spare_completed:
		return
	spare_completed = true
	_spawn_spare_afterimages()
	if enemy != null and is_instance_valid(enemy):
		enemy.queue_free()
	else:
		queue_free()


func _spawn_spare_afterimages() -> void:
	if current_texture == null:
		return
	var parent : Node = _spare_effect_parent()
	if parent == null:
		return
	var tex_size : Vector2 = current_texture.get_size()
	var source_rect : Rect2 = Rect2(-tex_size.x * 0.5, -tex_size.y, tex_size.x, tex_size.y)
	var world_position : Vector2 = _spare_origin_position()
	_spawn_spare_afterimage("SpareAfterImage1", SPARE_AFTERIMAGE_1_ALPHA,
		SPARE_AFTERIMAGE_1_FADE_SPEED, SPARE_AFTERIMAGE_1_SPEED_X, source_rect,
		world_position, parent)
	_spawn_spare_afterimage("SpareAfterImage2", SPARE_AFTERIMAGE_2_ALPHA,
		SPARE_AFTERIMAGE_2_FADE_SPEED, SPARE_AFTERIMAGE_2_SPEED_X, source_rect,
		world_position, parent)


func _spawn_spare_afterimage(ghost_name : String, start_alpha : float, fade_speed : float,
		speed_x : float, source_rect : Rect2, world_position : Vector2, parent : Node) -> void:
	var ghost : DrBattleAfterImage = DrBattleAfterImage.new()
	ghost.name = ghost_name
	ghost.setup(current_texture, source_rect, scale, world_position, start_alpha, fade_speed)
	ghost.velocity = Vector2(speed_x, 0.0)
	ghost.z_index = SPARE_AFTERIMAGE_Z
	ghost.auto_update = auto_update
	ghost.set_color_mask(1.0, Color.WHITE)
	parent.add_child(ghost)


## Kristal EnemyBattler:applyDamageShake(): shake the active sprite horizontally by 9 px,
## bouncing 9 -> -8 -> +7 -> ... with 1 px decay every 2/30 seconds (ignores sprite scale).
func apply_damage_shake(amount : float = 9.0) -> void:
	_shake_base_position = position - Vector2(ceilf(shake_x), ceilf(shake_y))
	shake_x = amount
	shake_y = 0.0
	_shake_timer_ticks = 0.0
	_shake_ticking = true
	position = _shake_base_position + Vector2(ceilf(shake_x), ceilf(shake_y))
	queue_redraw()


func stop_shake() -> void:
	if _shake_ticking or shake_x != 0.0 or shake_y != 0.0:
		position = _shake_base_position
	shake_x = 0.0
	shake_y = 0.0
	_shake_timer_ticks = 0.0
	_shake_ticking = false


func is_shaking() -> bool:
	return _shake_ticking


func _step_shake(delta : float) -> void:
	if not _shake_ticking or delta <= 0.0:
		return
	_shake_timer_ticks += delta * ReferenceHz
	while _shake_timer_ticks >= 2.0 and _shake_ticking:
		_shake_timer_ticks -= 2.0
		# Object:updateGraphicsTransform() flips the decaying offset each 2/30s delay.
		shake_x = move_toward(shake_x, 0.0, 1.0) * -1.0
		shake_y = move_toward(shake_y, 0.0, 1.0) * -1.0
		if shake_x == 0.0 and shake_y == 0.0:
			stop_shake()
			queue_redraw()
			return
	position = _shake_base_position + Vector2(ceilf(shake_x), ceilf(shake_y))
	queue_redraw()


func flash(tint : Color = Color.WHITE, ticks : float = FLASH_DURATION_TICKS) -> void:
	if _additive_material == null:
		_additive_material = CanvasItemMaterial.new()
		_additive_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flash_timer = maxf(flash_timer, ticks)
	flash_elapsed = 0.0
	flash_tint = tint
	material = _additive_material
	queue_redraw()


func _step_flash(delta : float) -> void:
	if flash_timer <= 0.0:
		return
	var dt : float = delta * ReferenceHz
	flash_timer = maxf(0.0, flash_timer - dt)
	flash_elapsed += dt
	if flash_timer <= 0.0:
		material = null
	queue_redraw()


## Advances hurt timers, state animation and frame timing.
func step(delta : float) -> void:
	_step_flash(delta)
	_step_shake(delta)
	if enemy != null and enemy.hurt_timer > 0.0:
		enemy.hurt_timer = maxf(0.0, enemy.hurt_timer - delta * 60.0)
	if spare_started:
		_step_spare(delta)
		_advance_frames(delta)
		queue_redraw()
		return
	if defeat_started:
		_step_defeat(delta)
		_advance_frames(delta)
		queue_redraw()
		return

	var desired : String = _desired_animation()
	if desired != anim_name:
		play_animation(desired)
	_advance_frames(delta)
	queue_redraw()


func _advance_frames(delta : float) -> void:
	if anim_frames.size() <= 1 or anim_finished:
		return
	var fps : float = animation_fps(anim_name)
	if fps <= 0.0:
		return
	var duration : float = 1.0 / fps
	frame_time += delta
	var guard : int = 0
	while frame_time >= duration and guard < 64:
		guard += 1
		frame_time -= duration
		if frame_index + 1 < anim_frames.size():
			frame_index += 1
		elif animation_loops(anim_name):
			frame_index = 0
		else:
			frame_index = anim_frames.size() - 1
			anim_finished = true
			break
	current_texture = anim_frames[clampi(frame_index, 0, anim_frames.size() - 1)]


func _desired_animation() -> String:
	if defeat_started:
		return "defeat"
	if enemy != null and enemy.hurt_timer > 0.0:
		return "hurt"
	return "idle"


func _draw_color() -> Color:
	if flash_timer > 0.0:
		var flash_alpha : float = clampf(sin(flash_elapsed / 3.0), 0.0, 1.0)
		return Color(flash_tint.r, flash_tint.g, flash_tint.b, flash_alpha)
	if enemy != null and enemy.hurt_timer > 0.0:
		var flash : float = clampf(enemy.hurt_timer / 15.0, 0.0, 1.0)
		return Color.WHITE.lerp(Color(1.0, 0.45, 0.45, 1.0), flash * 0.8)
	if battle != null and battle.darkener != null and is_instance_valid(battle.darkener):
		var dark_factor : float = clampf(battle.darkener.dark_amount / 15.0, 0.0, 1.0)
		if dark_factor > 0.0:
			return Color.WHITE.lerp(Color(0.65, 0.65, 0.72, 1.0), dark_factor)
	return Color.WHITE


## Alpha of run-away ghost copy [param copy_index] (0..80) for the current run_away_timer.
func run_away_copy_alpha(copy_index : int, draw_alpha : float = 1.0) -> float:
	return draw_alpha * RUN_AWAY_BASE_ALPHA - run_away_timer / RUN_AWAY_FADE_DIVISOR \
		+ float(copy_index) * RUN_AWAY_ALPHA_STEP


func _draw() -> void:
	if current_texture == null:
		return
	var size : Vector2 = current_texture.get_size()
	var draw_rect : Rect2 = Rect2(-size.x * 0.5, -size.y, size.x, size.y)
	if run_away:
		# ActorSprite:draw run_away mode: draw the current frame 81 times with offsets i*2 and
		# alpha = draw_alpha*0.4 - run_away_timer/8 + i/200 (trail smears to the right and fades).
		var base_color : Color = _draw_color()
		for i : int in range(RUN_AWAY_COPY_COUNT):
			var copy_alpha : float = run_away_copy_alpha(i, base_color.a)
			if copy_alpha <= 0.0:
				continue
			var copy_rect : Rect2 = draw_rect
			copy_rect.position.x += float(i) * RUN_AWAY_COPY_STEP_X
			draw_texture_rect(current_texture, copy_rect, false,
				Color(base_color.r, base_color.g, base_color.b, clampf(copy_alpha, 0.0, 1.0)))
		return
	draw_texture_rect(current_texture, draw_rect, false, _draw_color())
