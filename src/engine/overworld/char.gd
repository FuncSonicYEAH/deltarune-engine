class_name Char
extends CharacterBody2D
## Base class of every overworld character.
##
## Two modes share this class:
## - Legacy UT port (default): four direction slots (dir, move_speed[], move[]), the
##   res_idle/res_move/res_talk sprite tables and manual image_index/image_speed stepping. Signs,
##   save points, boxes and other UT props still use this path.
## - Deltarune actor ([member actor_id] set): sprite frames, nominal body and hitbox come from an
##   [OverworldActorDef]; movement is handled by the subclass (CharPlayer) through [method move_dr]
##   and the helpers in [OverworldRules]. The node's origin is the actor's feet.
##
## In both modes position changes directly (the node's collision layer/mask stay 0): movement is
## resolved in small axis-separated steps against solid tilemaps, enabled Block instances and
## enabled Chars. Depth sorting is z = 2000 + y. Legacy reference GML: objects/char/Create_0.gml,
## Step_0.gml, Step_2.gml, Other_10.gml, Draw_0.gml, CleanUp_0.gml.

## Group every char registers into (the GML used with(char) object checks).
const GroupName : String = "char"

## Group of TileMapLayer nodes whose tiles block movement (TileSet physics layer 0 collision polygons).
const SolidTilemapGroupName : String = "solid_tilemap"

## Imported SpriteFrames animation name produced by GmImport.
const DefaultAnimationName : String = "default"

## Four direction slots: 0=Right, 1=Up, 2=Left, 3=Down. The GML indexed its arrays with the
## DIR values 0/90/180/270 (proc += 90); this is the same ordering, packed.
const DirCount : int = 4

# ---------------------------------------------------------------------------------------
# Exported configuration (object variables set in the room / Create_0.gml).
# ---------------------------------------------------------------------------------------

## sprite_index: sprite used for directions without a dedicated sprite (legacy UT mode).
@export var sprite_name : String = ""

## Deltarune actor definition id, e.g. "kris_dark". When set, the actor uses the definition's
## walk_frames, body_size and hitbox instead of the legacy sprite_name tables.
@export var actor_id : String = ""

## Light/dark world mode for actor-defined characters. In LIGHT mode an actor with a light-world
## sprite set (e.g. kris_dark -> kris_light, susie_dark -> susie_light) switches its
## SpriteFrames/body/hitbox automatically; actors without a light variant keep their sprite.
@export var world_mode : int = OverworldRules.DefaultWorldMode

## When false, Confirm interaction skips this character (the player itself sets this).
@export var interact_enabled : bool = true

## Sprite whose bounding box defines the body shape. Legacy UT mode only.
@export var collision_sprite : String = ""

## char_id: -1 for props, 0 for the player (only char_player uses 0).
@export var char_id : int = -1

## dir: initial facing (dir in Create_0.gml is DIR.DOWN).
@export var start_dir : int = Dir.Down

## dir_locked: when true movement/step does not change dir.
@export var dir_locked : bool = false

## talking: selects the res_talk_* sprite set.
@export var talking : bool = false

## collision: the GML flag that makes Step_0.gml test instance_place_list against blocks before
## moving. When false the char walks through every block.
@export var collision : bool = true

## block_enabled: inherited from objects/block; when false the char's collision shape is
## disabled so other chars walk through it.
@export var block_enabled : bool = true:
	get:
		return _blockEnabled
	set(value):
		_blockEnabled = value
		if _shape != null:
			_shape.disabled = not value

## Optional explicit body size (x width, y height); zero uses the sprite bbox.
@export var collision_size_override : Vector2 = Vector2.ZERO

## Scene child nodes that own this char's visuals and body shape (managed from object scenes).
@export var sprite_path : NodePath = ^"Sprite"
@export var collision_shape_path : NodePath = ^"CollisionShape"

## Step_2.gml: depth = -2000 - y. Disable for fixed-depth props.
@export var update_depth_from_y : bool = true

# ---------------------------------------------------------------------------------------
# Runtime state (reference fields: dir, res_override, _talking_previous, _dir_previous,
# _move_previous, image_index / image_speed / image_xscale).
# ---------------------------------------------------------------------------------------

## dir: current facing, kept in GameMaker angle values (see Dir: 90/270/180/0).
var dir : int = Dir.Down

## res_override: freeze the automatic sprite selection (set by cutscenes).
var res_override : bool = false

var _moveSpeed : Array[float] = [2.0, 2.0, 2.0, 2.0] # move_speed[DIR.*], px per reference frame
var _move : Array[int] = [0, 0, 0, 0] # move[DIR.*], movement slots left

# res_idle_* / res_move_* / res_talk_* tables (one entry per direction slot).
var _idleSprite : Array[String] = ["", "", "", ""]
var _idleStartFrame : Array[int] = [0, 0, 0, 0]
var _idleAnimSpeed : Array[float] = [0.0, 0.0, 0.0, 0.0]
var _idleFlip : Array[bool] = [false, false, false, false]
var _moveSprite : Array[String] = ["", "", "", ""]
var _moveStartFrame : Array[int] = [0, 0, 0, 0]
var _moveAnimSpeed : Array[float] = [0.0, 0.0, 0.0, 0.0]
var _moveFlip : Array[bool] = [false, false, false, false]
var _talkSprite : Array[String] = ["", "", "", ""]
var _talkStartFrame : Array[int] = [0, 0, 0, 0]
var _talkAnimSpeed : Array[float] = [0.0, 0.0, 0.0, 0.0]
var _talkFlip : Array[bool] = [false, false, false, false]

var _collision : bool = true
var _blockEnabled : bool = true
var _talkingPrevious : bool = false
var _dirPrevious : int = -1
var _movePrevious : int = -1

var _sprite : AnimatedSprite2D = null
var _currentSpriteName : String = ""
var _spriteSize : Vector2 = Vector2(20.0, 20.0)
var _bodySize : Vector2 = Vector2(20.0, 20.0)
var _bodyOffset : Vector2 = Vector2(-10.0, -20.0)

var _frame : int = 0
var _frameAccumulator : float = 0.0
var _frameSpeed : float = 0.0

var _shape : CollisionShape2D = null
var _actorDef : OverworldActorDef = null
## Multiplicative grayscale for the overworld battle-area follower darkening (1 = normal).
var _overworld_shade : float = 1.0

## Result of the last [method move_dr] call: whether the X / Y axis was blocked.
var last_move_collided_x : bool = false
var last_move_collided_y : bool = false

# DR walk animation: _walkFrame is a continuous frame index (0..3; idle rests on DrIdleFrame).
# _lastWalkFrameSpeed is frames per second, set from the reference movement speed (px/tick).
var _walkFrame : float = float(DrIdleFrame)
var _lastWalkFrameSpeed : float = 4.0
var _cutsceneAnimOverride : bool = false

# True when the last DR movement tick actually displaced the character.
var _moving : bool = false

## Animations of an [OverworldActorDef] SpriteFrames (one per facing).
const DrAnimationDown : StringName = &"walk_down"
const DrAnimationUp : StringName = &"walk_up"
const DrAnimationLeft : StringName = &"walk_left"
const DrAnimationRight : StringName = &"walk_right"

## Index of the standing frame inside each four-frame DR walk cycle. SpriteFrames index 0 is
## the first imported PNG (*_1.png): frames 0 and 2 stand (contact), frames 1 and 3 step.
const DrIdleFrame : int = 0

## Frames per direction in the DR walk animations.
const DrWalkFrameCount : int = 4


## Body size in local pixels (the collision bbox, not the whole sprite).
func sprite_size() -> Vector2:
	return _spriteSize


## World-space centre of the overworld bullet soul hitbox (Kristal actor getSoulOffset).
func get_soul_position() -> Vector2:
	if _actorDef != null:
		return global_position + _actorDef.soul_position_from_feet() * global_scale.abs()
	return global_position + Vector2(0.0, -_bodySize.y * 0.35) * global_scale.abs()


## Applies the overworld battle-area follower dim (Kristal World:update
## `sprite:setColor(1 - battle_alpha * 0.52, ...)`). Pass 1.0 to restore white.
func set_overworld_shade(factor : float) -> void:
	_overworld_shade = clampf(factor, 0.0, 1.0)
	if _sprite != null and is_instance_valid(_sprite):
		_sprite.modulate = Color(_overworld_shade, _overworld_shade, _overworld_shade, 1.0)


func get_overworld_shade() -> float:
	return _overworld_shade


## True while moving: the DR walking flag for actor-defined chars, otherwise the legacy
## check for any active move[] slot.
func is_moving() -> bool:
	if _actorDef != null:
		return _moving
	for i in DirCount:
		if _move[i] > 0:
			return true
	return false


## The animated sprite drawn for this character (reference sprite_index).
func sprite() -> AnimatedSprite2D:
	return _sprite


## Height of the current sprite frame (reference sprite_height).
func sprite_height() -> float:
	if _sprite == null or _sprite.sprite_frames == null:
		return 0.0
	var texture : Texture2D = _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	return texture.get_height() if texture != null else 0.0


# ---------------------------------------------------------------------------------------
# Create_0.gml / CleanUp_0.gml
# ---------------------------------------------------------------------------------------

func _ready() -> void:
	add_to_group(GroupName)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# Step_0.gml resolves movement against Block instances directly (instance_place_list);
	# chars do not physically collide with each other or with props, so the physics layers
	# stay empty and CharacterBody2D.move_and_slide is never used.
	collision_layer = 0
	collision_mask = 0
	dir = start_dir
	if not OverworldRules.is_valid_world_mode(world_mode):
		world_mode = OverworldRules.DefaultWorldMode

	_sprite = _find_sprite()
	if _sprite == null:
		_sprite = AnimatedSprite2D.new()
		_sprite.name = "Sprite"
		add_child(_sprite)

	_sprite.centered = false

	_actorDef = null
	if not actor_id.is_empty():
		_actorDef = OverworldActors.get_def_for_world(StringName(actor_id), world_mode)
		if _actorDef == null:
			push_error("[Char] unknown actor_id '" + actor_id + "' on " + name)

	if _actorDef != null:
		_setup_dr_actor()
	else:
		_configure_direction_sprites()
		_apply_shape()

		_talkingPrevious = not talking
		_dirPrevious = -1
		_movePrevious = -1
		refresh_sprite(true)
	_update_depth()


## Applies a Deltarune actor definition: sprite frames, feet-origin placement and hitbox.
## The texture is anchored at the nominal body's bottom-centre, matching Kristal's ActorSprite.
func _setup_dr_actor() -> void:
	_apply_dr_actor_def(_actorDef)


## Applies [param actor_def] to an actor-defined character (initial setup or a light/dark world
## sprite swap). Keeps the feet anchor, current facing and idle/walk animation state.
func _apply_dr_actor_def(actor_def : OverworldActorDef) -> void:
	if actor_def == null or _sprite == null:
		return
	_actorDef = actor_def
	_sprite.sprite_frames = _actorDef.walk_frames
	_sprite.centered = false
	_sprite.flip_h = false
	_sprite.stop()
	_sprite.offset = Vector2(-_actorDef.body_size.x * 0.5, -_actorDef.body_size.y)
	_spriteSize = _actorDef.body_size

	_apply_collision_rect(_actorDef.hitbox_rect_from_feet())
	_apply_dr_facing_animation(dir)
	_walkFrame = float(DrIdleFrame)
	_lastWalkFrameSpeed = 4.0
	_set_dr_frame(DrIdleFrame)


## Switches the character's light/dark world mode and swaps the active actor definition when
## the actor has a light-world variant (kris_dark -> kris_light, susie_dark -> susie_light).
## Non-actor legacy chars simply keep the mode value.
func set_world_mode(world_mode_value : int) -> void:
	if not OverworldRules.is_valid_world_mode(world_mode_value):
		return
	if world_mode == world_mode_value:
		return
	world_mode = world_mode_value
	if _actorDef == null or actor_id.is_empty():
		return
	var next_def : OverworldActorDef = OverworldActors.get_def_for_world(StringName(actor_id), world_mode)
	if next_def != null and next_def != _actorDef:
		_apply_dr_actor_def(next_def)


## Runtime actor swap for cutscenes: changes the actor definition id and rebuilds the visual,
## hitbox and body size immediately (preserving world mode and current facing).
func set_cutscene_actor_id(new_actor_id : String) -> bool:
	if new_actor_id.is_empty():
		return false
	var next_def : OverworldActorDef = OverworldActors.get_def_for_world(StringName(new_actor_id), world_mode)
	if next_def == null:
		push_warning("[Char] unknown cutscene actor_id '%s'" % new_actor_id)
		return false
	actor_id = new_actor_id
	_apply_dr_actor_def(next_def)
	return true


## Cutscene animation override: stops the normal idle/walk sprite refresh while a custom
## animation is being driven by OverworldCutscene.play_actor_animation().
func begin_cutscene_animation_override() -> void:
	_cutsceneAnimOverride = true


func end_cutscene_animation_override() -> void:
	_cutsceneAnimOverride = false


## The actor definition backing this character, or null for legacy UT props.
func get_actor_def() -> OverworldActorDef:
	return _actorDef


## True when this character uses a Deltarune actor definition.
func is_dr_actor() -> bool:
	return _actorDef != null


## Animation name for a facing direction in an OverworldActorDef SpriteFrames.
static func dr_animation_for_dir(direction : int) -> StringName:
	match direction:
		Dir.Up:
			return DrAnimationUp
		Dir.Left:
			return DrAnimationLeft
		Dir.Right:
			return DrAnimationRight
		_:
			return DrAnimationDown


## Sets dir and selects the matching DR walk animation (the frame index is left to the caller).
func _apply_dr_facing_animation(direction : int) -> void:
	dir = direction
	if _sprite == null or _sprite.sprite_frames == null:
		return

	var animation : StringName = dr_animation_for_dir(direction)
	if _sprite.sprite_frames.has_animation(animation):
		_sprite.animation = animation
	_sprite.flip_h = false


## Shows one frame of the current DR animation, wrapping into the frame count.
func _set_dr_frame(frame_index : int) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var count : int = _sprite.sprite_frames.get_frame_count(_sprite.animation)
	if count <= 0:
		return
	_sprite.frame = posmod(frame_index, count)


## Sets a DR actor's facing and selects the matching walk animation immediately, resting on the
## idle frame. Invalid directions are ignored. Legacy UT props keep using [member dir].
func set_dr_facing(direction : int) -> void:
	if not OverworldRules.is_facing(direction):
		return
	_apply_dr_facing_animation(direction)
	_walkFrame = float(DrIdleFrame)
	_set_dr_frame(DrIdleFrame)


## Resets the DR walking animation to its idle state (after a snap, cutscene or return).
func reset_dr_animation() -> void:
	_moving = false
	_walkFrame = float(DrIdleFrame)
	_lastWalkFrameSpeed = 4.0
	_set_dr_frame(DrIdleFrame)


## Public cutscene helpers: scripted facing / movement / teleport on any Char (player,
## follower or legacy actor). The cutscene runner keeps input locked while these run.
func set_cutscene_facing(direction : int) -> void:
	if not OverworldRules.is_facing(direction):
		return
	_cutsceneAnimOverride = false
	if _actorDef != null:
		set_dr_facing(direction)
	else:
		dir = direction
		refresh_sprite(true)


## One scripted movement step with normal overworld collision. Returns the distance moved.
func move_cutscene_step(step : Vector2, delta : float, animation_speed : float = 6.0) -> Vector2:
	var before : Vector2 = global_position
	move_dr(step)
	var moved : Vector2 = global_position - before
	if _actorDef != null:
		_moving = moved.length_squared() > 0.0001
		_update_dr_walk_animation(delta, _moving, animation_speed, false)
	else:
		refresh_sprite(true)
	_update_depth()
	return moved


## Stops any scripted walk animation and rests on the standing frame.
func stop_cutscene_walk() -> void:
	if _actorDef != null:
		reset_dr_animation()
	else:
		refresh_sprite(true)


## Teleports the character for a cutscene, optionally applying a facing.
func teleport_cutscene(target_position : Vector2, facing : int = -1) -> void:
	_cutsceneAnimOverride = false
	global_position = target_position
	if _actorDef != null:
		reset_dr_animation()
	if OverworldRules.is_facing(facing):
		set_cutscene_facing(facing)
	elif _actorDef != null:
		_apply_dr_facing_animation(dir)
		_set_dr_frame(DrIdleFrame)
	_update_depth()


## Advances the four-frame DR walk cycle. [param speed] is the walk frame rate in frames per
## second on Kristal's scale (walk_speed 4..12, see OverworldRules.animation_speed).
## When [param moved] is false, a mid-step frame (odd index: *_2.png / *_4.png) is finished into
## the next standing frame (even index), then the sprite rests on DrIdleFrame (*_1.png).
## [param force_idle] skips that finish (used while movement is locked).
func _update_dr_walk_animation(delta : float, moved : bool, speed : float, force_idle : bool) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if _cutsceneAnimOverride:
		return

	if moved:
		_lastWalkFrameSpeed = maxf(4.0, speed)
		_walkFrame += delta * _lastWalkFrameSpeed
		_set_dr_frame(floori(_walkFrame) % DrWalkFrameCount)
		return

	if force_idle:
		_walkFrame = float(DrIdleFrame)
		_set_dr_frame(DrIdleFrame)
		return

	var frame_index : int = floori(_walkFrame) % DrWalkFrameCount
	if frame_index % 2 == 1:
		# Mid-step: play the following standing/contact frame before going idle.
		_walkFrame += delta * _lastWalkFrameSpeed
		_set_dr_frame(floori(_walkFrame) % DrWalkFrameCount)
		return

	_walkFrame = float(DrIdleFrame)
	_set_dr_frame(DrIdleFrame)


## Moves the character by [param offset] pixels with Deltarune-style sliding collision.
## Each axis is moved independently in steps of at most 2 px; if an axis is blocked the other
## axis still moves. Returns the distance actually moved and records per-axis blocking in
## [member last_move_collided_x] / [member last_move_collided_y].
func move_dr(offset : Vector2) -> Vector2:
	var moved_x : float = _move_dr_axis(offset.x, true)
	var moved_y : float = _move_dr_axis(offset.y, false)
	last_move_collided_x = not is_zero_approx(offset.x) and not is_equal_approx(moved_x, offset.x)
	last_move_collided_y = not is_zero_approx(offset.y) and not is_equal_approx(moved_y, offset.y)
	return Vector2(moved_x, moved_y)


func _move_dr_axis(amount : float, horizontal : bool) -> float:
	if is_zero_approx(amount):
		return 0.0

	if not collision:
		if horizontal:
			global_position.x += amount
		else:
			global_position.y += amount
		return amount

	var direction_sign : float = signf(amount)
	var remaining : float = absf(amount)
	var moved : float = 0.0

	while remaining > 0.00001:
		var step : float = minf(2.0, remaining)
		var step_offset : Vector2 = Vector2(step * direction_sign, 0.0) if horizontal \
			else Vector2(0.0, step * direction_sign)
		var next_position : Vector2 = global_position + step_offset
		if _overlaps_enabled_block(next_position):
			break
		global_position = next_position
		moved += step
		remaining -= step

	return moved * direction_sign


## Fill the res_idle/res_move/res_talk tables. Char defaults every direction to sprite_name
## (Create_0.gml used sprite_index); subclasses override this to supply direction-specific sprites.
func _configure_direction_sprites() -> void:
	for i in DirCount:
		var flip : bool = index_dir(i) == Dir.Left

		_idleSprite[i] = sprite_name
		_idleStartFrame[i] = 0
		_idleAnimSpeed[i] = 0.0
		_idleFlip[i] = flip

		_moveSprite[i] = sprite_name
		_moveStartFrame[i] = 1
		_moveAnimSpeed[i] = 1.0 / 3.0
		_moveFlip[i] = flip

		_talkSprite[i] = sprite_name
		_talkStartFrame[i] = 1
		_talkAnimSpeed[i] = 1.0 / 2.0
		_talkFlip[i] = flip


## Assigns the res_* sprite/flip entries of one direction slot.
func _apply_direction_sprites(direction: int, sprite_name_for_dir: String, flip: bool = false, talk: bool = true) -> void:
	var i : int = dir_index(direction)
	_idleSprite[i] = sprite_name_for_dir
	_moveSprite[i] = sprite_name_for_dir
	_idleFlip[i] = flip
	_moveFlip[i] = flip

	if not talk:
		return
	_talkSprite[i] = sprite_name_for_dir
	_talkFlip[i] = flip


func _find_sprite() -> AnimatedSprite2D:
	if not sprite_path.is_empty():
		var node : Node = get_node_or_null(sprite_path)
		if node is AnimatedSprite2D:
			return node as AnimatedSprite2D
	for child : Node in get_children():
		if child is AnimatedSprite2D:
			return child as AnimatedSprite2D
	return null


# ---------------------------------------------------------------------------------------
# Collision body (the reference relied on the sprite mask; here it is an explicit shape so
# scale_x / scale_y scale it like GameMaker's scaled mask).
# ---------------------------------------------------------------------------------------

## Builds the RectangleShape2D from the bbox of collision_sprite.
func _apply_shape() -> void:
	var collision_sprite_name : String = collision_sprite
	if collision_sprite_name.is_empty():
		collision_sprite_name = sprite_name if not sprite_name.is_empty() else _idleSprite[dir_index(Dir.Down)]

	var local : Rect2 = Rect2(0.0, 0.0, 0.0, 0.0)
	if collision_size_override != Vector2.ZERO:
		local = Rect2(Vector2(-collision_size_override.x / 2.0, -collision_size_override.y), collision_size_override)
	elif not collision_sprite_name.is_empty():
		local = SpriteLibrary.bounds(collision_sprite_name)
	else:
		local = Rect2(-10.0, -20.0, 20.0, 20.0)

	_apply_collision_rect(local)


## Builds the collision shape from a rectangle in local coordinates (top-left + size).
func _apply_collision_rect(local : Rect2) -> void:
	_bodySize = local.size
	_bodyOffset = local.position

	_shape = _get_or_create_shape()
	var rectangle : RectangleShape2D = _shape.shape as RectangleShape2D
	if rectangle == null:
		rectangle = RectangleShape2D.new()
		_shape.shape = rectangle

	rectangle.size = local.size
	_shape.position = local.position + local.size / 2.0
	_shape.disabled = not _blockEnabled


func _get_or_create_shape() -> CollisionShape2D:
	if _shape != null and is_instance_valid(_shape):
		return _shape

	if not collision_shape_path.is_empty():
		var node : Node = get_node_or_null(collision_shape_path)
		if node is CollisionShape2D:
			_shape = node as CollisionShape2D
			return _shape

	for child : Node in get_children():
		if child is CollisionShape2D:
			_shape = child as CollisionShape2D
			return _shape

	_shape = CollisionShape2D.new()
	_shape.name = "CollisionShape"
	add_child(_shape)
	return _shape


## World-space rect of the collision body, used for interaction and trigger tests
## (the GML used collision_rectangle / place_meeting against the sprite mask).
func get_world_body_rect() -> Rect2:
	var node_scale : Vector2 = global_scale.abs()
	return Rect2(global_position + _bodyOffset * node_scale, _bodySize * node_scale)


# ---------------------------------------------------------------------------------------
# Sprite state (Step_0.gml refresh block: sprite_index / image_index / image_speed /
# image_xscale follow the move > talk > idle priority).
# ---------------------------------------------------------------------------------------

## Loads a SpriteFrames resource and applies the GameMaker origin as the offset.
func _set_sprite(name: String) -> void:
	if _sprite == null or name.is_empty():
		return
	if _currentSpriteName == name and _sprite.sprite_frames != null:
		return

	_currentSpriteName = name
	var frames : SpriteFrames = SpriteLibrary.frames(name)
	_sprite.sprite_frames = frames

	if frames != null:
		if frames.has_animation(DefaultAnimationName):
			_sprite.animation = DefaultAnimationName
		else:
			var animations : PackedStringArray = frames.get_animation_names()
			if animations.size() > 0:
				_sprite.animation = animations[0]

		if _sprite.is_playing():
			_sprite.stop()
		_spriteSize = SpriteLibrary.size(name)
	else:
		_spriteSize = Vector2(20.0, 20.0)

	_sprite.centered = false
	_sprite.offset = -SpriteLibrary.origin(name)
	_apply_frame()


## Re-evaluates the sprite table entry for the current dir / talking / moving state.
## `force` reapplies even when no input changed (used from _ready and by subclasses).
func refresh_sprite(force: bool = false) -> void:
	if _sprite == null:
		return
	if _cutsceneAnimOverride:
		return

	var index : int = dir_index(dir)
	var moving : bool = is_moving()
	# char/Step_0.gml:44 compares the move slot of the *current* direction against
	# _move_previous to decide whether to refresh, while line 46 still enters the move branch
	# when any of the four slots is active. Keep both checks separate.
	var dir_moving : bool = get_move(dir) > 0
	var changed : bool = force or dir != _dirPrevious or talking != _talkingPrevious or dir_moving != (_movePrevious > 0)

	if changed and not res_override:
		var sprite_to_use : String = ""
		var start_frame : int = 0
		var speed : float = 0.0
		var flip : bool = false

		if moving:
			sprite_to_use = _moveSprite[index]
			start_frame = _moveStartFrame[index]
			speed = _moveAnimSpeed[index]
			flip = _moveFlip[index]
		elif talking:
			sprite_to_use = _talkSprite[index]
			start_frame = _talkStartFrame[index]
			speed = _talkAnimSpeed[index]
			flip = _talkFlip[index]
		else:
			sprite_to_use = _idleSprite[index]
			start_frame = _idleStartFrame[index]
			speed = _idleAnimSpeed[index]
			flip = _idleFlip[index]

		if not sprite_to_use.is_empty():
			_set_sprite(sprite_to_use)
		_frame = start_frame
		_frameAccumulator = 0.0
		_frameSpeed = speed
		_sprite.flip_h = flip
		_apply_frame()

	_talkingPrevious = talking
	_dirPrevious = dir
	_movePrevious = 1 if dir_moving else 0


func _apply_frame() -> void:
	if _sprite == null:
		return
	var frames : SpriteFrames = _sprite.sprite_frames
	if frames == null:
		return

	var count : int = frames.get_frame_count(_sprite.animation)
	if count <= 0:
		return

	if _frame < 0:
		_frame = 0
	if _frame >= count:
		_frame %= count
	_sprite.frame = _frame


## GML image_speed is in "frames per reference step"; the imported animations are manual here,
## so whole frames are advanced at speed * playback fps.
func step_animation(delta: float) -> void:
	if _sprite == null or _frameSpeed <= 0.0 or _cutsceneAnimOverride:
		return

	var frames : SpriteFrames = _sprite.sprite_frames
	if frames == null:
		return

	var count : int = frames.get_frame_count(_sprite.animation)
	if count <= 0:
		return

	# GameMaker image_speed is a multiplier of the sprite's playback speed (the .yy files use
	# playbackSpeed 15, encoded as the SpriteFrames animation speed): image_speed 1/3 = 5 fps.
	var playback : float = float(frames.get_animation_speed(_sprite.animation))
	if playback <= 0.0:
		playback = GameConstants.FramesPerSecond
	_frameAccumulator += _frameSpeed * playback * delta
	while _frameAccumulator >= 1.0:
		_frameAccumulator -= 1.0
		_frame += 1
		if _frame >= count:
			_frame = 0

	_apply_frame()


# ---------------------------------------------------------------------------------------
# Movement (Step_0.gml): the GML moved 0.05 px per repeat, move_speed*20 repeats per step,
# i.e. move_speed px per reference frame.
# ---------------------------------------------------------------------------------------

## Consumes every active move[] slot for this physics tick, exactly like Step_0.gml:
## repeat(4){ if(move[proc]>0){ dir=proc; repeat(move_speed[proc]*20){ if(collision &&
## instance_place_list(x+move_x,y+move_y,block) has an enabled block) break; x+=move_x; ... }
## move[proc]-=1; } proc+=90; }. A blocked step stops the whole slot (no sliding).
func _step_movement() -> void:
	for i in DirCount:
		if _move[i] <= 0:
			continue

		var direction : int = index_dir(i)
		if not dir_locked:
			dir = direction

		var step : Vector2 = direction_vector(direction) * 0.05
		var iterations : int = maxi(0, roundi(_moveSpeed[i] * 20.0))
		for s in iterations:
			var next : Vector2 = global_position + step
			if _collision and _overlaps_enabled_block(next):
				break
			global_position = next

		_move[i] -= 1


## instance_place_list(x+move_x, y+move_y, block) + the inst.block_enabled check: true
## when the body mask placed at `candidate` intersects any enabled block.
func _overlaps_enabled_block(candidate: Vector2) -> bool:
	if not is_inside_tree():
		return false

	var node_scale : Vector2 = global_scale.abs()
	var body : Rect2 = Rect2(candidate + _bodyOffset * node_scale, _bodySize * node_scale)
	for node : Node in get_tree().get_nodes_in_group(Block.GroupName):
		if node is Block:
			var block : Block = node as Block
			if block.is_inside_tree() and block.block_enabled and body.intersects(block.get_world_rect()):
				return true

	# TileMapLayer walls (TileSet physics layer 0 collision polygons): the overworld map's
	# `Walls` layer registers in this group so painted wall tiles block chars.
	for node : Node in get_tree().get_nodes_in_group(SolidTilemapGroupName):
		if node is TileMapLayer:
			var layer : TileMapLayer = node as TileMapLayer
			if layer.enabled and layer.collision_enabled and _overlaps_solid_tilemap(layer, body):
				return true

	# char inherits block in the reference (objects/char/char.yy parentObjectId is block, and
	# char/Create_0.gml starts with event_inherited(), so block_enabled is true for every char).
	# instance_place_list(..., block, ...) therefore returns chars too: the save star, the sign,
	# the box, NPCs and other chars all block movement. Only the calling char is skipped.
	for node : Node in get_tree().get_nodes_in_group(GroupName):
		if node == self or not (node is Char):
			continue
		var other : Char = node as Char
		if other.is_inside_tree() and other.block_enabled and body.intersects(other.get_world_body_rect()):
			return true

	# Deltarune interactables with solid = true (NPCs, save points, chests, signs, ...).
	for node : Node in get_tree().get_nodes_in_group(Interactable.GroupName):
		if not (node is Interactable):
			continue
		var interactable : Interactable = node as Interactable
		if interactable.is_inside_tree() and interactable.blocks_movement() \
				and body.intersects(interactable.get_world_hitbox_rect()):
			return true

	return false


## True when the world-space body rect overlaps a tile with a collision polygon on the
## TileMapLayer's TileSet physics layer 0 (the Wall tiles of the overworld map).
func _overlaps_solid_tilemap(layer : TileMapLayer, world_rect : Rect2) -> bool:
	var tile_set : TileSet = layer.tile_set
	if tile_set == null or tile_set.get_physics_layers_count() == 0:
		return false

	var tile_size : Vector2 = Vector2(tile_set.tile_size)
	if tile_size.x <= 0.0 or tile_size.y <= 0.0:
		return false

	# World rect -> TileMapLayer local cell coordinates (handles the layer's position/scale).
	var inv : Transform2D = layer.global_transform.affine_inverse()
	var a : Vector2 = inv * world_rect.position
	var b : Vector2 = inv * (world_rect.position + world_rect.size)
	var min_p : Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var max_p : Vector2 = Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	if max_p.x - min_p.x <= 0.0001 or max_p.y - min_p.y <= 0.0001:
		return false

	var start_x : int = floori(min_p.x / tile_size.x)
	var end_x : int = floori((max_p.x - 0.0001) / tile_size.x)
	var start_y : int = floori(min_p.y / tile_size.y)
	var end_y : int = floori((max_p.y - 0.0001) / tile_size.y)

	for cy : int in range(start_y, end_y + 1):
		for cx : int in range(start_x, end_x + 1):
			var tile_data : TileData = layer.get_cell_tile_data(Vector2i(cx, cy))
			if tile_data != null and tile_data.get_collision_polygons_count(0) > 0:
				return true

	return false


func _physics_process(delta: float) -> void:
	_step_movement()
	refresh_sprite()
	step_animation(delta)
	_update_depth()


## Step_2.gml: depth = -2000 - y; Godot draws higher z_index in front.
func _update_depth() -> void:
	if not update_depth_from_y:
		return
	z_index = clampi(2000 + roundi(global_position.y), -4096, 4096)


# ---------------------------------------------------------------------------------------
# Other_10.gml (event_user(0)): turn to face the player unless dir_locked.
# ---------------------------------------------------------------------------------------

## Whether Confirm interaction may target this character. New DR event types override this;
## the player itself returns false.
func is_interactable() -> bool:
	return true


## World-space point used to rank overlapping interactables by distance (Kristal uses the object's
## centre). Chars use the centre of their overworld body.
func get_interaction_center() -> Vector2:
	return get_world_body_rect().get_center()


## Port of the char interaction event (Other_10). Overridden by interactables.
func interact() -> void:
	if dir_locked:
		return

	var player : Char = find_player()
	if player != null and player != self:
		dir = opposite(player.dir)


# ---------------------------------------------------------------------------------------
# Public helpers used by the subclasses / scene layer.
# ---------------------------------------------------------------------------------------

## move_speed[dir] in reference pixels per frame.
func get_move_speed(direction: int) -> float:
	return _moveSpeed[dir_index(direction)]


## Sets move_speed[dir] (2 by default, char_player keeps the GML value).
func set_move_speed(direction: int, speed: float) -> void:
	_moveSpeed[dir_index(direction)] = speed


## move[dir]: remaining movement slots.
func get_move(direction: int) -> int:
	return _move[dir_index(direction)]


## move[dir] = steps (char_player sets 2 every frame a direction is held).
func set_move(direction: int, steps: int) -> void:
	_move[dir_index(direction)] = maxi(0, steps)


## Overrides every res_*_speed entry, e.g. char_save's spd = 1/3.
func set_all_animation_speeds(speed: float) -> void:
	for i in DirCount:
		_idleAnimSpeed[i] = speed
		_moveAnimSpeed[i] = speed
		_talkAnimSpeed[i] = speed

	if _sprite != null:
		refresh_sprite(true)


## The player char (char_id 0) in the current scene, or null.
static func find_player() -> Char:
	var main_loop : MainLoop = Engine.get_main_loop()
	if not (main_loop is SceneTree):
		return null
	var tree : SceneTree = main_loop as SceneTree

	for node : Node in tree.get_nodes_in_group(GroupName):
		if node is Char:
			var character : Char = node as Char
			if character.char_id == 0:
				return character

	return null


## char_player.dir, the reference global the props face.
static func player_direction() -> int:
	var player : Char = find_player()
	return player.dir if player != null else Dir.Down


## (dir + 180) % 360, as used by Other_10.gml.
static func opposite(direction: int) -> int:
	return (direction + 180) % 360


## Unit vector of a four-direction angle.
static func direction_vector(direction: int) -> Vector2:
	match direction:
		Dir.Up:
			return Vector2(0.0, -1.0)
		Dir.Down:
			return Vector2(0.0, 1.0)
		Dir.Left:
			return Vector2(-1.0, 0.0)
		Dir.Right:
			return Vector2(1.0, 0.0)
		_:
			return Vector2.ZERO


## Packs a Dir into its array slot (0=Right, 1=Up, 2=Left, 3=Down).
static func dir_index(direction: int) -> int:
	match direction:
		Dir.Right:
			return 0
		Dir.Up:
			return 1
		Dir.Left:
			return 2
		_:
			return 3


## Unpacks an array slot into a Dir.
static func index_dir(index: int) -> int:
	match index:
		0:
			return Dir.Right
		1:
			return Dir.Up
		2:
			return Dir.Left
		_:
			return Dir.Down


## Rect between two corners with positive size (collision_rectangle allows any order).
static func normalized_rect(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(
		Vector2(minf(a.x, b.x), minf(a.y, b.y)),
		Vector2(absf(a.x - b.x), absf(a.y - b.y)))
