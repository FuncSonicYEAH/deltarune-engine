class_name OverworldEnemy
extends Char
## Port of Kristal's ChaserEnemy (overworld enemy that wanders / chases and starts encounters).
##
## The node is a Deltarune overworld actor (usually the Kristal dvls `dummy` actor) placed at its
## feet position. It:
## - detects the player walking into its body and runs the Kristal contact sequence
##   (hurt pose + two tensionhorn sounds + 20 reference ticks) before calling
##   EncounterService.start(encounter_id), which loads the battle room directly into its Kristal
##   TRANSITION -> INTRO entry sequence;
## - can follow an exported path (polyline with progress 0..1), pace between RoomMarkers or
##   swing vertically/horizontally, and chase the player when they enter chase_dist with line of
##   sight;
## - supports Kristal's `group` (defeating one enemy in a group removes the whole group),
##   `once` (persist "dont_load" in the save's flag unit so it does not respawn on room reload)
##   and `remove_on_encounter`.
##
## ChaserEnemy extends Kristal's Character; this port extends [Char] so the existing feet-anchored
## actor sprite/hitbox/depth helpers are reused. Enemy bodies never block the player and are not
## Confirm-interactable, so the player can walk into one to trigger the encounter.

const EnemyGroupName : String = "overworld_enemy"

## Reference Kristal speed defaults (2x-scaled pixels per 30 Hz tick). They are converted to this
## project's source-pixel world units with [constant OverworldRules.KristalToWorldSpeed].
const DEFAULT_SPEED : float = 6.0
const DEFAULT_CHASE_SPEED : float = 9.0
const DEFAULT_PACE_SPEED : float = 4.0
const DEFAULT_CHASE_DIST : float = 200.0
const DEFAULT_PACE_INTERVAL : float = 24.0
const DEFAULT_SWING_DIVISOR : float = 24.0
const DEFAULT_SWING_LENGTH : float = 400.0
const DEFAULT_ALERT_TICKS : float = 20.0
const CONTACT_PHASE_2_TICKS : float = 8.0
const CONTACT_FINISH_TICKS : float = 20.0

const ALERT_SOUND_PATH : String = "res://assets/dr/audio/alert.wav"
const TENSIONHORN_SOUND_PATH : String = "res://assets/dr/audio/tensionhorn.wav"

## Encounter id started on contact; registered by EncounterService (dummy = 1 by default).
@export var encounter_id : int = EncounterService.DefaultOverworldEncounter

## Optional Kristal-style encounter name ("dummy", "training_dummy", "default", numeric string).
## When non-empty it takes precedence over [member encounter_id].
@export var encounter : String = ""

## Persistent identity override used for the `once` dont_load flag. Empty derives from room+node.
@export var enemy_id : String = ""

## Optional group id: enemies sharing a non-empty group are defeated/hidden together.
@export var group_id : String = ""

## Alias of [member group_id] matching Kristal's ChaserEnemy.group property.
var group : String:
	get:
		return group_id
	set(value):
		group_id = value

# ---------------------------------------------------------------------------------------
# Path movement (Kristal map path equivalent: absolute world-space polyline + progress)
# ---------------------------------------------------------------------------------------

## Path waypoints in world coordinates. Empty disables path movement.
@export var path_points : PackedVector2Array = PackedVector2Array()

## Whether the polyline loops back to the first point.
@export var path_closed : bool = false

## Speed along [member path_points] in Kristal speed units (halved for world movement).
@export var speed : float = DEFAULT_SPEED

## Normalised progress 0..1 along the path (or 0..1 ellipse angle when [member path_shape] is ellipse).
@export_range(0.0, 1.0, 0.001) var progress : float = 0.0

## Optional "line" (default) or "ellipse" path shape; ellipse is centred on [member ellipse_center].
@export var path_shape : String = "line"

## Ellipse/path centre and radii for [member path_shape] == "ellipse".
@export var ellipse_center : Vector2 = Vector2.ZERO
@export var ellipse_radii : Vector2 = Vector2(100.0, 100.0)

## Reverses path movement when true (automatically toggled at open-path ends).
var reverse_progress : bool = false

# ---------------------------------------------------------------------------------------
# Chasing
# ---------------------------------------------------------------------------------------

## Whether the enemy can notice and chase the player.
@export var chase : bool = true

## Whether the enemy starts already chasing the player on room entry.
@export var chasing : bool = false

## Sight/chase radius in world pixels.
@export var chase_dist : float = DEFAULT_CHASE_DIST

## "linear", "flee" or "multiplier".
@export var chase_type : String = "linear"

## Chase speed in Kristal speed units (halved for world movement).
@export var chase_speed : float = DEFAULT_CHASE_SPEED

## Optional maximum chase speed in Kristal units (0 = uncapped).
@export var chase_max : float = 0.0

## Linear acceleration (or multiplier growth for chase_type "multiplier"); 0 disables it.
@export var chase_accel : float = 0.0

# ---------------------------------------------------------------------------------------
# Idle pacing
# ---------------------------------------------------------------------------------------

## "", "wander", "randomwander", "verticalswing" or "horizontalswing".
## One of "", "wander", "randomwander", "verticalswing" or "horizontalswing".
@export var pace_type : String = ""

## RoomMarker ids used by wander/randomwander pacing.
@export var pace_marker : PackedStringArray = PackedStringArray()

## Pause in reference ticks between wander moves.
@export var pace_interval : float = DEFAULT_PACE_INTERVAL

## Return to the spawn point between wander destinations.
@export var pace_return : bool = true

## Pacing speed in Kristal speed units (halved for world movement).
@export var pace_speed : float = DEFAULT_PACE_SPEED

## Swing period divisor (higher = slower), matching Kristal's swingdiv.
@export var swing_divisor : float = DEFAULT_SWING_DIVISOR

## Full swing span in world pixels, matching Kristal's swinglength.
@export var swing_length : float = DEFAULT_SWING_LENGTH

# ---------------------------------------------------------------------------------------
# Encounter state / persistence
# ---------------------------------------------------------------------------------------

## Kristal `once`: after an encounter the enemy is remembered as dont_load and does not respawn.
@export var once : bool = false

## Optional aura (Chapter 2 style enemy aura); kept as data for custom drawing.
@export var aura : bool = false

## Kristal remove_on_encounter: remove after the encounter instead of showing it again.
@export var remove_on_encounter : bool = true

## Runtime: true once this enemy has entered an encounter/contact sequence.
var encountered : bool = false

## When false, _physics_process does nothing and callers/tests can drive [method step] manually.
var auto_update : bool = true

## Runtime: remaining alert-bubble lifetime in reference ticks (0 = no alert).
var alert_timer : float = 0.0

## Runtime: alert icon shown above the enemy.
var alert_icon : Node2D = null

var chase_timer : float = 0.0
var pace_timer : float = 0.0
var spawn_x : float = 0.0
var spawn_y : float = 0.0
var pace_index : int = 0
var wandering : bool = false
var return_to_spawn : bool = false
## Initial noclip state: path/pacing ignores collisions until the enemy starts chasing.
var noclip : bool = true

var _chase_init_speed : float = DEFAULT_CHASE_SPEED
var _alert_callback : Callable = Callable()
var _state_animation : String = ""
var _pace_target : Vector2 = Vector2.ZERO
var _pace_has_target : bool = false
var _pace_heading_to_spawn : bool = false
var _contact_stage : int = 0
var _contact_timer : float = 0.0
var _battle_pending : bool = false
var _encounter_finished : bool = false
var _path_suspended : bool = false


func _init() -> void:
	if actor_id.is_empty():
		actor_id = String(OverworldActors.DUMMY)
	interact_enabled = false
	char_id = -1


func _ready() -> void:
	# Enemies are contact hazards, not solid blockers or Confirm targets.
	block_enabled = false
	interact_enabled = false
	char_id = -1
	super._ready()
	add_to_group(EnemyGroupName)

	spawn_x = global_position.x
	spawn_y = global_position.y
	_chase_init_speed = chase_speed
	pace_timer = 0.0
	pace_index = 0
	wandering = false
	return_to_spawn = false
	_path_suspended = false

	if is_persisted_defeated():
		encountered = true
		visible = false
		set_physics_process(false)
		queue_free()
		return

	if path_shape == "ellipse" or path_points.size() >= 2:
		snap_to_path()
	if chasing:
		noclip = false
		_path_suspended = true
		_play_animation("chasing")
	elif _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("idle"):
		_sprite.animation = &"idle"
		_sprite.frame = 0
	_update_depth()


func _exit_tree() -> void:
	# A preserved overworld room is detached from the tree during battle; keep the battle_ended
	# connection alive in that case (the room is reattached after Battle_End). Only clean up a
	# contact sequence that was interrupted before the encounter was launched.
	if _contact_stage > 0 and _contact_stage < 3 and not _encounter_finished:
		_abort_contact()


# ---------------------------------------------------------------------------------------
# Activation / lifecycle queries
# ---------------------------------------------------------------------------------------

## True while this enemy may move, chase, or trigger an encounter.
func is_active() -> bool:
	if not is_inside_tree() or encountered or _battle_pending or _encounter_finished:
		return false
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null:
		if boot.world != null:
			if boot.world.encountering_enemy:
				return false
			if boot.world.overworld != null and boot.world.overworld.is_transitioning():
				return false
			if boot.world.cutscenes != null and boot.world.cutscenes.is_playing():
				return false
		if boot.player != null and boot.player.is_in_battle:
			return false
	var player : Char = Char.find_player()
	if player is CharPlayer and not (player as CharPlayer).can_move():
		return false
	return true


func _encounters() -> EncounterService:
	var boot : GameBootstrap = GameBootstrap.instance
	return boot.encounters if boot != null else null


func _resolve_encounter_id() -> int:
	if not encounter.is_empty():
		var service : EncounterService = _encounters()
		if service != null:
			var resolved : int = service.resolve_encounter_id(encounter)
			if resolved >= 0:
				return resolved
		elif encounter.strip_edges().is_valid_int():
			return int(encounter.strip_edges())
	return encounter_id


## The encounter id this enemy will start on contact.
func get_encounter_id() -> int:
	return _resolve_encounter_id()


func _find_room() -> Node:
	var node : Node = get_parent()
	while node != null:
		if node is MapRoom:
			return node
		node = node.get_parent()
	return get_parent()


func get_persistent_uid() -> String:
	if not enemy_id.is_empty():
		return enemy_id
	var room : Node = _find_room()
	var room_key : String = ""
	if room is MapRoom:
		room_key = (room as MapRoom).room_name
	elif room != null:
		room_key = String(room.name)
	return "%s:%s" % [room_key, name]


func get_persistent_flag(flag : String) -> String:
	return "overworld_enemy:%s:%s" % [get_persistent_uid(), flag]


func is_persisted_defeated() -> bool:
	return once and bool(OverworldBridge.flag_get(get_persistent_flag("dont_load"), false))


func mark_persisted_defeated() -> void:
	if once:
		OverworldBridge.flag_set(get_persistent_flag("dont_load"), true)


# ---------------------------------------------------------------------------------------
# Frame update: movement, sight, contact
# ---------------------------------------------------------------------------------------

func _physics_process(delta : float) -> void:
	if auto_update:
		step(delta)


## Advances enemy AI/contact logic for [param delta] seconds. Also called from _physics_process
## when [member auto_update] is enabled; tests/scripted sequences can call it directly.
func step(delta : float) -> void:
	if delta <= 0.0:
		return
	if _contact_stage > 0:
		_step_contact(delta)
		_update_depth()
		return
	if not is_active():
		_update_depth()
		return

	var dt_mult : float = delta * OverworldRules.ReferenceHz
	var player : Char = Char.find_player()
	var player_char : CharPlayer = player as CharPlayer

	if alert_timer > 0.0:
		_tick_alert(dt_mult)
	else:
		if not _path_suspended and (path_shape == "ellipse" or path_points.size() >= 2):
			_advance_path(dt_mult)
		elif _submenu_pace_allowed():
			pace_movement(dt_mult)

		if chasing:
			chase_movement(dt_mult)
		elif chase and player_char != null:
			_check_player_sight(player_char)

	if not encountered and player_char != null and _touches_player(player_char):
		on_collide(player_char)
	_update_depth()


func _submenu_pace_allowed() -> bool:
	return not pace_type.is_empty() and not _path_suspended and not chasing and alert_timer <= 0.0


func _touches_player(player : CharPlayer) -> bool:
	# Grow by one pixel so a chasing enemy that stops at the player's solid body still triggers
	# the encounter on contact (player motion ignores enemies so walking in overlaps directly).
	return get_world_body_rect().grow(1.0).intersects(player.get_world_body_rect())


func _tick_alert(dt_mult : float) -> void:
	alert_timer -= dt_mult
	if alert_timer > 0.0:
		return
	alert_timer = 0.0
	if alert_icon != null and is_instance_valid(alert_icon):
		alert_icon.queue_free()
	alert_icon = null
	var callback : Callable = _alert_callback
	_alert_callback = Callable()
	if callback.is_valid():
		callback.call()


# ---------------------------------------------------------------------------------------
# Alert / sight / chase (Kristal Character:alert + ChaserEnemy:update)
# ---------------------------------------------------------------------------------------

## Shows the alert bubble above the enemy. [param duration] is seconds; <= 0 uses 20 ticks.
## [param options] may be a Kristal-style dictionary ({callback, play_sound, offset_y}) or a
## Callable callback directly.
func alert(duration : float = 0.0, options : Variant = null) -> Node2D:
	var callback : Callable = Callable()
	var play_sound : bool = true
	var offset_y : float = 0.0
	if options is Dictionary:
		var dict : Dictionary = options as Dictionary
		var callback_value : Variant = dict.get("callback", null)
		if callback_value is Callable:
			callback = callback_value as Callable
		play_sound = bool(dict.get("play_sound", true))
		offset_y = float(dict.get("offset_y", 0.0))
	elif options is Callable:
		callback = options as Callable

	alert_timer = duration * OverworldRules.ReferenceHz if duration > 0.0 else DEFAULT_ALERT_TICKS
	_alert_callback = callback
	if play_sound:
		_play_sound(ALERT_SOUND_PATH)

	if alert_icon != null and is_instance_valid(alert_icon):
		alert_icon.queue_free()
	var icon : Exclamation = Exclamation.new()
	icon.name = "AlertIcon"
	icon.time = alert_timer / OverworldRules.ReferenceHz
	icon.position = Vector2(0.0, -maxf(sprite_size().y, 40.0) - 4.0 + offset_y)
	add_child(icon)
	alert_icon = icon
	return icon


func _check_player_sight(player : CharPlayer) -> void:
	var distance : float = global_position.distance_to(player.global_position)
	if distance > chase_dist:
		return
	if not _line_of_sight_clear(player):
		return
	_path_suspended = true
	on_alerted()
	_play_animation("alerted")
	alert(0.0, {"callback": Callable(self, "_on_alert_finished"), "play_sound": true})


func _line_of_sight_clear(player : CharPlayer) -> bool:
	var from : Vector2 = get_world_body_rect().get_center()
	var to : Vector2 = player.get_world_body_rect().get_center()
	var distance : float = from.distance_to(to)
	if distance <= 1.0:
		return true
	var steps : int = maxi(2, int(ceil(distance / 8.0)))
	for i : int in range(1, steps):
		var t : float = float(i) / float(steps)
		if t > 0.85:
			break
		var point : Vector2 = from.lerp(to, t)
		var probe : Rect2 = Rect2(point - Vector2(1.5, 1.5), Vector2(3.0, 3.0))
		if OverworldCollision.rect_blocked(probe, self):
			return false
	return true


## Override hook: called when the enemy notices the player (cancels pacing).
func on_alerted() -> void:
	wandering = false
	_pace_has_target = false
	_pace_heading_to_spawn = false
	_path_suspended = true


func _on_alert_finished() -> void:
	chasing = true
	noclip = false
	_play_animation("chasing")


func _update_chase_speed(dt_mult : float) -> void:
	if chase_accel <= 0.0:
		return
	if chase_type == "multiplier":
		if chase_max <= 0.0 or chase_speed < chase_max:
			chase_speed = _chase_init_speed * pow(chase_accel, chase_timer)
	else:
		if chase_max <= 0.0 or chase_speed < chase_max:
			chase_speed += dt_mult * chase_accel
	if chase_max > 0.0:
		chase_speed = minf(chase_speed, chase_max)


## Moves toward (or away from, with chase_type "flee") the player.
func chase_movement(dt_mult : float = 1.0) -> void:
	if not chasing:
		return
	var player : Char = Char.find_player()
	if player == null:
		return
	chase_timer += dt_mult
	_update_chase_speed(dt_mult)

	var delta : Vector2 = player.global_position - global_position
	if delta.length_squared() <= 0.000001:
		return
	var direction : Vector2 = delta.normalized()
	if chase_type == "flee":
		direction = -direction
	elif chase_type == "multiplier":
		_update_multiplier_speed()

	var world_speed : float = chase_speed * OverworldRules.KristalToWorldSpeed
	var step : Vector2 = direction * world_speed * dt_mult
	_move_enemy(step)
	_face_motion(step)


func _update_multiplier_speed() -> void:
	if chase_accel <= 0.0:
		return
	if chase_max > 0.0 and chase_speed >= chase_max:
		return
	chase_speed = _chase_init_speed * pow(chase_accel, chase_timer)
	if chase_max > 0.0:
		chase_speed = minf(chase_speed, chase_max)


# ---------------------------------------------------------------------------------------
# Movement helpers
# ---------------------------------------------------------------------------------------

func _move_enemy(step : Vector2) -> Vector2:
	if noclip:
		global_position += step
		_update_depth()
		return step
	var before : Vector2 = global_position
	move_dr(step)
	_update_depth()
	return global_position - before


func _face_motion(motion : Vector2) -> void:
	if motion.length_squared() <= 0.000001 or dir_locked:
		return
	if not _state_animation.is_empty():
		return
	if absf(motion.x) >= absf(motion.y):
		set_dr_facing(Dir.Right if motion.x > 0.0 else Dir.Left)
	else:
		set_dr_facing(Dir.Down if motion.y > 0.0 else Dir.Up)


func _play_animation(animation_name : String) -> void:
	_state_animation = animation_name
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if _sprite.sprite_frames.has_animation(animation_name):
		_sprite.animation = StringName(animation_name)
		_sprite.frame = 0


func _reset_animation_state() -> void:
	_state_animation = ""
	if _sprite != null:
		_sprite.modulate = Color.WHITE
	if _actorDef != null:
		_apply_dr_facing_animation(dir)
		_set_dr_frame(DrIdleFrame)
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("idle"):
		_sprite.animation = &"idle"
		_sprite.frame = 0


func _clear_alert() -> void:
	if alert_icon != null and is_instance_valid(alert_icon):
		alert_icon.queue_free()
	alert_icon = null
	alert_timer = 0.0
	_alert_callback = Callable()


# ---------------------------------------------------------------------------------------
# Path / pacing
# ---------------------------------------------------------------------------------------

func _polyline_length() -> float:
	if path_points.size() < 2:
		return 0.0
	var total : float = 0.0
	for i : int in range(path_points.size() - 1):
		total += path_points[i].distance_to(path_points[i + 1])
	if path_closed:
		total += path_points[path_points.size() - 1].distance_to(path_points[0])
	return total


func _point_on_path(distance : float) -> Vector2:
	if path_points.is_empty():
		return global_position
	if path_points.size() == 1:
		return path_points[0]
	var remaining : float = distance
	var segment_count : int = path_points.size() - 1
	for i : int in range(segment_count):
		var a : Vector2 = path_points[i]
		var b : Vector2 = path_points[i + 1]
		var segment : float = a.distance_to(b)
		if remaining <= segment or i == segment_count - 1:
			var weight : float = clampf(remaining / maxf(segment, 0.0001), 0.0, 1.0)
			return a.lerp(b, weight)
		remaining -= segment
	if path_closed:
		var a_closed : Vector2 = path_points[path_points.size() - 1]
		var b_closed : Vector2 = path_points[0]
		var closing : float = a_closed.distance_to(b_closed)
		return a_closed.lerp(b_closed, clampf(remaining / maxf(closing, 0.0001), 0.0, 1.0))
	return path_points[path_points.size() - 1]


## Places the enemy at [member progress] along its path / ellipse.
func snap_to_path() -> void:
	if path_shape == "ellipse":
		var center : Vector2 = ellipse_center if ellipse_center != Vector2.ZERO else Vector2(spawn_x, spawn_y)
		var angle : float = progress * TAU
		global_position = center + Vector2(cos(angle) * ellipse_radii.x, sin(angle) * ellipse_radii.y)
		_update_depth()
		return
	if path_points.size() < 2:
		return
	var total : float = _polyline_length()
	if total <= 0.0001:
		global_position = path_points[0]
		_update_depth()
		return
	var before : Vector2 = global_position
	var next_position : Vector2 = _point_on_path(clampf(progress, 0.0, 1.0) * total)
	global_position = next_position
	_face_motion(next_position - before)
	_update_depth()


## Advances path progress by [param dt_mult] reference ticks.
func _advance_path(dt_mult : float) -> void:
	if path_shape == "ellipse":
		var total_ellipse : float = maxf(PI * (ellipse_radii.x + ellipse_radii.y), 1.0)
		var delta_progress : float = (speed * OverworldRules.KristalToWorldSpeed / total_ellipse) * dt_mult
		progress = fposmod(progress + (-delta_progress if reverse_progress else delta_progress), 1.0)
		snap_to_path()
		return
	var total : float = _polyline_length()
	if total <= 0.0001:
		return
	var delta_progress_linear : float = (speed * OverworldRules.KristalToWorldSpeed / total) * dt_mult
	if reverse_progress:
		progress -= delta_progress_linear
	else:
		progress += delta_progress_linear
	if path_closed:
		progress = fposmod(progress, 1.0)
	elif progress > 1.0 or progress < 0.0:
		progress = clampf(progress, 0.0, 1.0)
		reverse_progress = not reverse_progress
	snap_to_path()


func _pace_marker_positions() -> Array[Vector2]:
	var result : Array[Vector2] = []
	if pace_marker.is_empty():
		return result
	var room : Node = _find_room()
	for marker_id : String in pace_marker:
		var marker : RoomMarker = RoomMarker.find_in_room(room, marker_id)
		if marker != null:
			result.append(marker.global_position)
	return result


## Idle pacing (wander / randomwander / verticalswing / horizontalswing).
func pace_movement(dt_mult : float = 1.0) -> void:
	if pace_type.is_empty():
		return
	pace_timer += dt_mult

	if pace_type == "verticalswing" or pace_type == "horizontalswing":
		var divisor : float = maxf(swing_divisor, 0.0001)
		var wave_t : float = sin(pace_timer / divisor)
		if pace_type == "verticalswing":
			var min_y : float = spawn_y - swing_length * 0.5
			var max_y : float = spawn_y + swing_length * 0.5
			global_position = Vector2(global_position.x, min_y + (wave_t * 0.5 + 0.5) * (max_y - min_y))
		else:
			var min_x : float = spawn_x - swing_length * 0.5
			var max_x : float = spawn_x + swing_length * 0.5
			global_position = Vector2(min_x + (wave_t * 0.5 + 0.5) * (max_x - min_x), global_position.y)
		_update_depth()
		return

	if pace_type != "wander" and pace_type != "randomwander":
		return

	if _pace_has_target:
		var to_target : Vector2 = _pace_target - global_position
		var max_step : float = pace_speed * OverworldRules.KristalToWorldSpeed * dt_mult
		if max_step <= 0.0 or to_target.length_squared() <= max_step * max_step:
			global_position = _pace_target
			_pace_has_target = false
			wandering = false
			pace_timer = 0.0
			if _pace_heading_to_spawn:
				_pace_heading_to_spawn = false
				return_to_spawn = false
			_update_depth()
			return
		var step : Vector2 = to_target.normalized() * max_step
		_move_enemy(step)
		_face_motion(step)
		return

	if pace_timer < pace_interval:
		return

	if return_to_spawn:
		_pace_target = Vector2(spawn_x, spawn_y)
		_pace_has_target = true
		_pace_heading_to_spawn = true
		wandering = true
		return

	var markers : Array[Vector2] = _pace_marker_positions()
	if markers.is_empty():
		return

	_pace_heading_to_spawn = false
	if pace_type == "randomwander":
		_pace_target = markers[randi() % markers.size()]
		if pace_return:
			return_to_spawn = true
	else:
		if pace_index < 0 or pace_index >= markers.size():
			pace_index = 0
		_pace_target = markers[pace_index]
		if pace_return or pace_index == markers.size() - 1:
			return_to_spawn = true
		pace_index = (pace_index + 1) % markers.size()
	_pace_has_target = true
	wandering = true


# ---------------------------------------------------------------------------------------
# Encounter contact sequence (Kristal ChaserEnemy:onCollide)
# ---------------------------------------------------------------------------------------

## Called when the player's body overlaps this enemy. Starts the 20-tick tensionhorn sequence
## and then starts the encounter through EncounterService.
func on_collide(player : Node) -> void:
	if not is_active() or encountered:
		return
	if not (player is CharPlayer):
		return
	_clear_alert()
	encountered = true
	_contact_stage = 1
	_contact_timer = 0.0
	_play_animation("hurt")
	_play_sound(TENSIONHORN_SOUND_PATH, 1.0, 1.0)

	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.world != null:
		boot.world.encountering_enemy = true
	var player_char : CharPlayer = player as CharPlayer
	if player_char != null:
		player_char.moveable_encounter = false


func _step_contact(delta : float) -> void:
	_contact_timer += delta
	if _contact_stage == 1 and _contact_timer >= CONTACT_PHASE_2_TICKS / OverworldRules.ReferenceHz:
		_contact_stage = 2
		_play_sound(TENSIONHORN_SOUND_PATH, 1.0, 1.1)
	elif _contact_stage == 2 and _contact_timer >= CONTACT_FINISH_TICKS / OverworldRules.ReferenceHz:
		_contact_stage = 3
		_launch_encounter()


func _launch_encounter() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	var encounters : EncounterService = _encounters()
	var id : int = _resolve_encounter_id()
	if boot == null or encounters == null or not encounters.is_exists(id):
		_abort_contact()
		return

	# Keep moveable_encounter locked until the overworld room is restored after Battle_End
	# (World._restore_preserved_room unlocks the player), matching Kristal's immediate Game.state
	# switch without letting a frame of movement slip in before the scene change.
	if boot.world != null:
		boot.world.encountering_enemy = false

	var grouped : Array[OverworldEnemy] = get_grouped_enemies(true)
	for enemy : OverworldEnemy in grouped:
		if enemy != null and is_instance_valid(enemy):
			enemy._prepare_for_encounter(self)

	encounters.register_pending_entry_enemy(self)
	if not encounters.start(id, true, true):
		encounters.register_pending_entry_enemy(null)
		for enemy : OverworldEnemy in grouped:
			if enemy != null and is_instance_valid(enemy):
				enemy._cancel_prepared_encounter()
		_abort_contact()


func _prepare_for_encounter(primary : OverworldEnemy) -> void:
	encountered = true
	_battle_pending = true
	_encounter_finished = false
	visible = false
	_clear_alert()
	var encounters : EncounterService = _encounters()
	if encounters != null and not encounters.battle_ended.is_connected(_on_battle_ended):
		encounters.battle_ended.connect(_on_battle_ended)


func _cancel_prepared_encounter() -> void:
	var encounters : EncounterService = _encounters()
	if encounters != null and encounters.battle_ended.is_connected(_on_battle_ended):
		encounters.battle_ended.disconnect(_on_battle_ended)
	_battle_pending = false
	encountered = false
	_contact_stage = 0
	_contact_timer = 0.0
	visible = true
	_reset_animation_state()


func _abort_contact() -> void:
	_contact_stage = 0
	_contact_timer = 0.0
	_encounter_finished = false
	_battle_pending = false
	encountered = false
	visible = true
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.world != null:
		boot.world.encountering_enemy = false
	var player : Char = Char.find_player()
	if player is CharPlayer:
		(player as CharPlayer).moveable_encounter = true
	_reset_animation_state()


func _on_battle_ended(_won : bool) -> void:
	var encounters : EncounterService = _encounters()
	if encounters != null and encounters.battle_ended.is_connected(_on_battle_ended):
		encounters.battle_ended.disconnect(_on_battle_ended)
	on_encounter_end(true, null)


## Enemies sharing this enemy's non-empty group in the same room, optionally including self.
func get_grouped_enemies(include_self : bool = false) -> Array[OverworldEnemy]:
	var group_result : Array[OverworldEnemy] = []
	if include_self:
		group_result.append(self)
	if group_id.is_empty() or not is_inside_tree():
		return group_result
	var room : Node = _find_room()
	if room == null:
		return group_result
	for node : Node in get_tree().get_nodes_in_group(EnemyGroupName):
		if node == self or not (node is OverworldEnemy):
			continue
		var other : OverworldEnemy = node as OverworldEnemy
		if other == null or not is_instance_valid(other) or other.group_id != group_id:
			continue
		if room != null and not room.is_ancestor_of(other):
			continue
		group_result.append(other)
	return group_result


## Called by the battle context when an encounter starts: hides the enemy (Kristal onEncounterStart).
func on_encounter_start(_primary : bool = true, _encounter : Variant = null) -> void:
	encountered = true
	visible = false


## Port of Kristal ChaserEnemy:onEncounterEnd: remove after the battle, or show again when
## remove_on_encounter is false, and persist the once flag.
func on_encounter_end(_primary : bool = true, _encounter : Variant = null) -> void:
	if _encounter_finished:
		return
	_encounter_finished = true
	_battle_pending = false
	_contact_stage = 0
	_clear_alert()
	mark_persisted_defeated()
	if remove_on_encounter:
		encountered = true
		visible = false
		queue_free()
	else:
		encountered = true
		visible = true
		_reset_animation_state()


## Placeholder for Kristal's ChaserEnemy:onEncounterTransitionOut (frozen enemies are not part of
## this milestone; kept for callers/hook compatibility).
func on_encounter_transition_out(_primary : bool = true, _encounter : Variant = null) -> void:
	pass


func _play_sound(path : String, volume : float = 1.0, pitch : float = 1.0) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	if ResourceLoader.exists(path):
		boot.audio.play_sfx(path, volume, pitch)
	elif boot.audio.has_sound(path):
		boot.audio.play_sound(path)
