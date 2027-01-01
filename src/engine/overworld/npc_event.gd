class_name NpcEvent
extends Interactable
## Talking overworld NPC / character for the Deltarune overworld.
##
## Reuses an [OverworldActorDef] (walk_frames + body hitbox) as its visual; the node position
## is the NPC's feet, exactly like the player. Confirm starts the dialog and (optionally) turns
## the NPC toward the player; [member repeat_text], when set, replaces [member text] from the
## second interaction onward. While the dialog box is open the sprite can alternate between
## its two standing frames ([member talk_animation]), returning to frame 0 when it closes.
##
## To add new NPC art, register an OverworldActorDef in OverworldActors and set actor_id here.

## Actor definition id (see OverworldActors / OverworldActorDef). Unknown ids keep a text-only
## NPC with the default placeholder hitbox and no sprite.
@export var actor_id : String = "susie_dark"

## Facing used before the first interaction (Dir value).
@export var start_facing : int = Dir.Down

## Turn to face the player when interacted with (left/right/up/down by larger axis delta).
@export var turn_to_player : bool = true

## First / default dialog text.
@export_multiline var text : String = ""

## Optional text shown from the second interaction onward; empty repeats [member text].
@export_multiline var repeat_text : String = ""

## Optional expression file used when this NPC speaks (e.g. "smile", "annoyed"). Empty uses
## the actor definition's default_face; dialogue [face:...] commands can still switch it live.
@export var portrait_face : String = ""

## Alternate between the two standing frames while the dialog box is busy.
@export var talk_animation : bool = true

## Talk animation frame changes per second.
@export var talk_fps : float = 4.0

## Number of interactions so far (incremented on every Confirm).
var interaction_count : int = 0

var _actor_def : OverworldActorDef = null
var _sprite : AnimatedSprite2D = null
var _facing : int = Dir.Down
var _talking : bool = false
var _talk_timer : float = 0.0
var _talk_step : int = 0
var _world_mode : int = OverworldRules.DefaultWorldMode
var _party : PartyService = null
var _walk_frame : float = 0.0
var _cutsceneAnimOverride : bool = false


func _ready() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.party != null:
		_party = boot.party
		_world_mode = _party.get_world_mode()
		if not _party.world_mode_changed.is_connected(_on_world_mode_changed):
			_party.world_mode_changed.connect(_on_world_mode_changed)

	_apply_actor_def(OverworldActors.get_def_for_world(StringName(actor_id), _world_mode))

	_facing = start_facing if OverworldRules.is_facing(start_facing) else Dir.Down
	_apply_facing(_facing)
	super._ready()


func _exit_tree() -> void:
	if _party != null and is_instance_valid(_party) and _party.world_mode_changed.is_connected(_on_world_mode_changed):
		_party.world_mode_changed.disconnect(_on_world_mode_changed)
	_party = null


func _on_world_mode_changed(world_mode_value : int) -> void:
	if not OverworldRules.is_valid_world_mode(world_mode_value):
		return
	_world_mode = world_mode_value
	var next_def : OverworldActorDef = OverworldActors.get_def_for_world(StringName(actor_id), _world_mode)
	if next_def != null and next_def != _actor_def:
		_apply_actor_def(next_def)
		_apply_facing(_facing)


func _apply_actor_def(new_def : OverworldActorDef) -> void:
	_actor_def = new_def
	if _actor_def == null:
		if _sprite != null:
			_sprite.sprite_frames = null
		return
	# Feet-anchored actor hitbox from the definition.
	var hitbox : Rect2 = _actor_def.hitbox_rect_from_feet()
	interact_size = hitbox.size
	interact_offset = hitbox.position + hitbox.size * 0.5
	_ensure_sprite()


## Re-resolves the visual actor definition from [member actor_id] and the current world mode.
## Call this after changing actor_id at runtime (world mode changes already do it).
func refresh_actor_def() -> void:
	_apply_actor_def(OverworldActors.get_def_for_world(StringName(actor_id), _world_mode))
	_apply_facing(_facing)


## Runtime actor swap for cutscenes (preserves the current facing and world mode).
func set_cutscene_actor_id(new_actor_id : String) -> bool:
	if new_actor_id.is_empty():
		return false
	var next_def : OverworldActorDef = OverworldActors.get_def_for_world(StringName(new_actor_id), _world_mode)
	if next_def == null:
		push_warning("[NpcEvent] unknown cutscene actor_id '%s'" % new_actor_id)
		return false
	actor_id = new_actor_id
	_apply_actor_def(next_def)
	_apply_facing(_facing)
	return true


func begin_cutscene_animation_override() -> void:
	_cutsceneAnimOverride = true


func end_cutscene_animation_override() -> void:
	_cutsceneAnimOverride = false


## Current world mode used to pick the light/dark actor sprite.
func get_world_mode() -> int:
	return _world_mode


func _ensure_sprite() -> void:
	_sprite = get_node_or_null("Sprite") as AnimatedSprite2D
	if _sprite == null:
		_sprite = AnimatedSprite2D.new()
		_sprite.name = "Sprite"
		add_child(_sprite)
	_sprite.sprite_frames = _actor_def.walk_frames
	_sprite.centered = false
	_sprite.flip_h = false
	_sprite.offset = Vector2(-_actor_def.body_size.x * 0.5, -_actor_def.body_size.y)
	_sprite.stop()


func _apply_facing(direction : int) -> void:
	if not OverworldRules.is_facing(direction):
		return
	_facing = direction
	_cutsceneAnimOverride = false
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var animation : StringName = Char.dr_animation_for_dir(direction)
	if _sprite.sprite_frames.has_animation(animation):
		_sprite.animation = animation
	_set_frame(0)


func _set_frame(index : int) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var count : int = _sprite.sprite_frames.get_frame_count(_sprite.animation)
	if count > 0:
		_sprite.frame = posmod(index, count)


# ---------------------------------------------------------------------------------------
# Cutscene actor helpers (handled uniformly with Char by CutsceneActor)
# ---------------------------------------------------------------------------------------

## Public facing setter used by cutscene actions.
func set_cutscene_facing(direction : int) -> void:
	if not OverworldRules.is_facing(direction):
		return
	_walk_frame = 0.0
	_apply_facing(direction)


## World-space body rectangle used for cutscene collision.
func get_cutscene_body_rect(at_position : Vector2 = global_position) -> Rect2:
	if _actor_def != null:
		var rect : Rect2 = _actor_def.body_rect_from_feet()
		var node_scale : Vector2 = global_scale.abs()
		return Rect2(at_position + rect.position * node_scale, rect.size * node_scale)
	return Rect2(at_position - Vector2(10.0, 20.0), Vector2(20.0, 20.0))


## One collision-aware scripted step. Returns the actual world displacement.
func move_cutscene_step(step : Vector2, delta : float, animation_speed : float = 6.0) -> Vector2:
	var before : Vector2 = global_position
	var moved_x : float = _move_cutscene_axis(step.x, true)
	var moved_y : float = _move_cutscene_axis(step.y, false)
	var moved : Vector2 = Vector2(moved_x, moved_y)
	if moved.length_squared() > 0.0001:
		_walk_frame += delta * maxf(4.0, animation_speed)
		_set_frame(floori(_walk_frame))
	_update_depth()
	return moved


func _move_cutscene_axis(amount : float, horizontal : bool) -> float:
	if is_zero_approx(amount):
		return 0.0
	if solid == false:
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
		if OverworldCollision.rect_blocked(get_cutscene_body_rect(next_position), self):
			break
		global_position = next_position
		moved += step
		remaining -= step
	return moved * direction_sign


func stop_cutscene_walk() -> void:
	_walk_frame = 0.0
	_set_frame(0)


func start_talking() -> void:
	_talking = true
	_talk_timer = 0.0
	_talk_step = 0


func stop_talking() -> void:
	_talking = false
	_talk_step = 0
	_set_frame(0)


## Current facing direction (Dir value).
func get_facing() -> int:
	return _facing


## Actor definition backing the visual, or null for a text-only NPC.
func get_actor_def() -> OverworldActorDef:
	return _actor_def


## The AnimatedSprite2D used by the NPC (created in _ready), or null before ready.
func sprite() -> AnimatedSprite2D:
	return _sprite


## Turns the NPC toward the larger-axis side of [param player].
func face_player(player : Node2D) -> void:
	if player == null:
		return
	var delta : Vector2 = player.global_position - global_position
	if absf(delta.x) > absf(delta.y):
		_apply_facing(Dir.Right if delta.x > 0.0 else Dir.Left)
	else:
		_apply_facing(Dir.Down if delta.y > 0.0 else Dir.Up)


## Text that the next interaction will show.
func get_next_text() -> String:
	if interaction_count > 0 and not repeat_text.is_empty():
		return repeat_text
	return text if not text.is_empty() else LangService.translate("world.npc.default")


## Deltarune dialog-box speaker metadata for the NPC's current actor/world definition.
## Returns an empty dictionary for text-only NPCs / actors without a portrait (Kris, Frisk).
func get_speaker_meta() -> Dictionary:
	if _actor_def == null:
		return {}
	var has_portrait : bool = not _actor_def.portrait_path.is_empty()
	if not has_portrait and _actor_def.voice.is_empty():
		return {}
	var meta : Dictionary = {"actor_id": String(_actor_def.id)}
	if has_portrait:
		var face : String = portrait_face.strip_edges()
		if face.is_empty():
			face = _actor_def.default_face
		meta["portrait_path"] = _actor_def.portrait_path
		meta["portrait_offset"] = _actor_def.portrait_offset
		meta["face"] = face
	if not _actor_def.voice.is_empty():
		meta["voice"] = _actor_def.voice
	return meta


func interact(player : Node2D, facing : int) -> void:
	if turn_to_player and player != null:
		face_player(player)

	if try_play_cutscene(player, facing):
		interaction_count += 1
		interacted.emit(player)
		return

	var message : String = get_next_text()
	interaction_count += 1
	_talking = true
	_talk_timer = 0.0
	_talk_step = 0
	show_text(message, get_speaker_meta())
	interacted.emit(player)


func _process(delta : float) -> void:
	super._process(delta)
	if not _talking:
		return

	if not TextPresenterHook.is_busy():
		_talking = false
		_talk_step = 0
		_set_frame(0)
		return

	if talk_animation and not _cutsceneAnimOverride and _sprite != null and _sprite.sprite_frames != null:
		_talk_timer += delta * talk_fps
		while _talk_timer >= 1.0:
			_talk_timer -= 1.0
			_talk_step = 1 - _talk_step
		# Frames 0 and 2 are the two standing contacts of the four-frame DR walk cycle.
		_set_frame(_talk_step * 2)
