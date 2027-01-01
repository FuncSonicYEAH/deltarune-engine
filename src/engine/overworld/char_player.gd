class_name CharPlayer
extends Char
## Deltarune overworld player controller (Kris).
##
## Movement, speed tiers, input facing and the interaction collider follow Kristal's Player:
## eight-direction walking, hold Cancel to run (light world 6 / dark world 4 base speed with
## +2/+4/+5 or +6 tiers, see [OverworldRules]), nearest interactable in the facing box, and a
## short interaction buffer. Sprites and the body hitbox come from the [OverworldActorDef]
## selected by [member actor_id] (kris_dark by default).
##
## Kept from the UT port because the UI, text typer and encounter animation depend on them:
## the [CharPlayer] class name, membership in the "char" group (char_id 0), the moveable_*
## flags / can_move(), swallow_confirm_until_release(), menu_requested and restore_camera().
## Room-start landmark placement and the persistent-world camera are unchanged.

## Confirm chose this player and opened a menu (ui_menu creation request).
signal menu_requested

## Seconds after a successful interaction during which Confirm cannot start another one.
const InteractionBufferTime : float = 5.0 / OverworldRules.ReferenceHz

## Camera zoom used by Deltarune overworld rooms.
const CameraZoom : float = 2.0

## Seconds of walked path kept for distance-based follower sampling before pruning.
const TrailRetentionSeconds : float = 2.0

## Camera2D offset in screen pixels (kept for rooms that framed the UT view).
@export var camera_offset : Vector2 = Vector2.ZERO

## Master switch for running; false behaves as if Cancel is never held for running.
@export var run_enabled : bool = true

## Kristal Player.battle_alpha: rises 0.04/tick to 0.8 inside battle/bullet areas, falls
## 0.08/tick outside. Drives the sprite darkening shader (BattleOutlineFX darkening layer).
var battle_alpha : float = 0.0

const BattleAlphaRisePerTick : float = 0.04
const BattleAlphaFallPerTick : float = 0.08
const BattleAlphaMax : float = 0.8
const BattleDarkenColor : Color = Color(32.0 / 255.0, 32.0 / 255.0, 32.0 / 255.0, 1.0)
const BATTLE_DARKEN_SHADER_CODE : String = """shader_type canvas_item;
uniform float darken_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 darken_color = vec4(0.125, 0.125, 0.125, 1.0);

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	tex.rgb = mix(tex.rgb, darken_color.rgb, darken_amount);
	COLOR = tex;
}
"""

var _battle_darken_material : ShaderMaterial = null

## Kristal's autoRun option: when true the player runs by default and holds Cancel to walk.
@export var auto_run : bool = false

## moveable: master switch for player control.
@export var moveable : bool = true

## _moveable_dialog: cleared while a dialog owns the player.
@export var moveable_dialog : bool = true

## _moveable_menu: cleared while the menu is open.
@export var moveable_menu : bool = true

## _moveable_save: cleared while the save menu is open.
@export var moveable_save : bool = true

## _moveable_warp: cleared by trigger_warp until the next room starts.
@export var moveable_warp : bool = true

## _moveable_encounter: cleared during encounters.
@export var moveable_encounter : bool = true

## _moveable_box: cleared while the box UI is open.
@export var moveable_box : bool = true

## _moveable_cutscene: cleared by OverworldCutsceneService while a cutscene is playing.
@export var moveable_cutscene : bool = true

var _camera : Camera2D = null
var _followCamera : bool = false
var _pendingWarpLandmark : bool = false
var _pendingCameraSetup : bool = false
var _swallowConfirm : bool = false

# Run state (seconds): _runTime mirrors Kristal's run_timer in reference ticks divided by 30.
var _runTime : float = 0.0
var _runGrace : float = 0.0

# Input history: true when any direction key was held on the previous physics tick.
var _wasDirectionHeld : bool = false

# Follower trail: samples of the leader's position/facing ordered oldest -> newest by time.
# _trail_time advances only on ticks where the leader actually moved, matching Kristal's
# Player:updateHistory (followers read samples at _trail_time - delay).
var _trail : Array[Dictionary] = []
var _trail_time : float = 0.0

var _interactBuffer : float = 0.0


func _ready() -> void:
	char_id = 0
	interact_enabled = false
	if actor_id.is_empty():
		actor_id = String(OverworldActors.KRIS_DARK)

	var boot_ : GameBootstrap = GameBootstrap.instance
	if boot_ != null and boot_.settings != null:
		auto_run = boot_.settings.auto_run

	super._ready()
	_ensure_battle_darken_material()

	if _actorDef == null:
		push_error("[CharPlayer] actor definition failed to load for actor_id '" + actor_id + "'")
	_apply_dr_facing_animation(dir)
	reset_dr_animation()
	reset_follower_trail()

	# Other_4.gml runs in Alarm_0 (one step after all instances exist): room-start landmark
	# placement and the 2x follow camera are deferred to the first physics step for the same reason.
	_pendingWarpLandmark = true
	_pendingCameraSetup = true


## Step_0.gml: can_move = moveable && _moveable_*.
func can_move() -> bool:
	return moveable and moveable_dialog and moveable_menu and moveable_save \
		and moveable_warp and moveable_encounter and moveable_box and moveable_cutscene


## Current run timer in seconds (0 after the run ended or was blocked for too long).
func get_run_time() -> float:
	return _runTime


## Current run grace timer in seconds.
func get_run_grace() -> float:
	return _runGrace


## Remaining interaction buffer in seconds.
func get_interaction_buffer() -> float:
	return _interactBuffer


## True when the movement flags currently allow player control.
func is_playing() -> bool:
	return can_move()


## The player's current DR speed in pixels per second for its run state.
func get_current_speed() -> float:
	return OverworldRules.pixels_per_second(world_mode, _is_run_requested(), _runTime)


## Overrides Char (legacy move[] slots) with the DR walking state.
func get_movement_input() -> Vector2:
	return OverworldRules.walk_axis(
		OverworldBridge.is_held(UtInput.Up),
		OverworldBridge.is_held(UtInput.Down),
		OverworldBridge.is_held(UtInput.Left),
		OverworldBridge.is_held(UtInput.Right))


## Sets the facing direction (and matching DR walk animation) immediately, resting on the idle frame.
func set_facing(direction : int) -> void:
	set_dr_facing(direction)


func _ensure_battle_darken_material() -> void:
	if _battle_darken_material == null:
		var shader : Shader = Shader.new()
		shader.code = BATTLE_DARKEN_SHADER_CODE
		_battle_darken_material = ShaderMaterial.new()
		_battle_darken_material.shader = shader
		_battle_darken_material.set_shader_parameter("darken_color", BattleDarkenColor)
		_battle_darken_material.set_shader_parameter("darken_amount", battle_alpha)
	if _sprite != null and is_instance_valid(_sprite):
		_sprite.material = _battle_darken_material


## Advances Player.battle_alpha (Kristal Player:update) and applies the dark outline-layer mix.
func step_battle_visual(delta : float, active : bool) -> void:
	if delta <= 0.0:
		return
	var dt : float = delta * OverworldRules.ReferenceHz
	if active:
		battle_alpha = minf(BattleAlphaMax, battle_alpha + BattleAlphaRisePerTick * dt)
	else:
		battle_alpha = maxf(0.0, battle_alpha - BattleAlphaFallPerTick * dt)
	_ensure_battle_darken_material()
	if _battle_darken_material != null:
		_battle_darken_material.set_shader_parameter("darken_amount", battle_alpha)


## Clears the battle darkening immediately (room attach/reset/tests).
func reset_battle_visual() -> void:
	battle_alpha = 0.0
	_ensure_battle_darken_material()
	if _battle_darken_material != null:
		_battle_darken_material.set_shader_parameter("darken_amount", 0.0)


func get_battle_darken_amount() -> float:
	return battle_alpha


## Clears run, input-history, animation, trail and interaction-buffer state. Called when the
## player is repositioned (room load / cutscene teleport) and by tests. Callers that have party
## followers call [method align_follower_trail] afterwards.
func reset_movement_state() -> void:
	_runTime = 0.0
	_runGrace = 0.0
	_wasDirectionHeld = false
	_interactBuffer = 0.0
	reset_dr_animation()
	reset_follower_trail()


## World-space interaction box in front of the player for the current facing.
func get_interaction_rect() -> Rect2:
	return OverworldRules.interaction_rect(get_world_body_rect(), dir)


func _physics_process(delta : float) -> void:
	# A UI screen that closes on Confirm restores moveable_* in its own cleanup. Absorb that
	# closing press until release so it does not immediately re-trigger a world interaction.
	if _swallowConfirm and not OverworldBridge.is_held(UtInput.Confirm):
		_swallowConfirm = false

	if _interactBuffer > 0.0:
		_interactBuffer = maxf(0.0, _interactBuffer - delta)

	if _pendingWarpLandmark:
		_pendingWarpLandmark = false
		# A preserved room returns from battle at the saved position instead of running the
		# warp-landmark placement again.
		if not _try_restore_battle_return():
			_apply_warp_landmark()

	if _pendingCameraSetup:
		_pendingCameraSetup = false
		_setup_camera()

	var pressed_up : bool = OverworldBridge.is_held(UtInput.Up)
	var pressed_down : bool = OverworldBridge.is_held(UtInput.Down)
	var pressed_left : bool = OverworldBridge.is_held(UtInput.Left)
	var pressed_right : bool = OverworldBridge.is_held(UtInput.Right)
	var any_held : bool = pressed_up or pressed_down or pressed_left or pressed_right
	var was_direction_held : bool = _wasDirectionHeld
	_wasDirectionHeld = any_held

	if not can_move():
		_moving = false
		_update_dr_walk_animation(delta, false, 0.0, true)
		_update_depth()
		return

	_move_dr(delta, was_direction_held, pressed_up, pressed_down, pressed_left, pressed_right)

	if not _swallowConfirm and OverworldBridge.is_pressed(UtInput.Confirm):
		_try_interact()

	if not TextPresenterHook.is_busy() and OverworldBridge.is_pressed(UtInput.Menu):
		menu_requested.emit()

	_update_depth()


## One movement tick: facing, running speed, axis-separated sliding movement, run timer and
## walk animation. Mirrors Player:handleMovement in Kristal.
func _move_dr(delta : float, was_direction_held : bool, pressed_up : bool, pressed_down : bool,
		pressed_left : bool, pressed_right : bool) -> void:
	var walk_dir : int = OverworldRules.walk_direction(pressed_up, pressed_down, pressed_left, pressed_right)

	if not dir_locked:
		var new_facing : int = OverworldRules.facing_from_input(dir, walk_dir, was_direction_held,
			pressed_up, pressed_down, pressed_left, pressed_right)
		if new_facing != dir:
			_apply_dr_facing_animation(new_facing)

	var running : bool = _is_run_requested()
	var walk_speed : float = OverworldRules.move_speed(world_mode, running, _runTime)
	var axis : Vector2 = OverworldRules.walk_axis(pressed_up, pressed_down, pressed_left, pressed_right)
	var velocity : Vector2 = axis * walk_speed * OverworldRules.ReferenceHz
	var previous_position : Vector2 = global_position

	move_dr(velocity * delta)

	var moved_vector : Vector2 = global_position - previous_position
	var moved : bool = moved_vector.length_squared() > 0.0000001
	var collided : bool = last_move_collided_x or last_move_collided_y

	var run_state : Vector2 = OverworldRules.advance_run_timer(_runTime, _runGrace, running, moved, collided, delta)
	_runTime = run_state.x
	_runGrace = run_state.y
	_moving = moved

	if moved:
		_record_follower_trail(delta)
	_update_dr_walk_animation(delta, moved, OverworldRules.animation_speed(walk_speed), false)


## Cancel is the run key while Cancel is held (or, with auto_run, while it is not held).
func _is_run_requested() -> bool:
	if not run_enabled:
		return false
	var cancel_held : bool = OverworldBridge.is_held(UtInput.Cancel)
	if auto_run:
		return not cancel_held
	return cancel_held


# ---------------------------------------------------------------------------------------
# Follower trail (distance-based formation)
# ---------------------------------------------------------------------------------------

## Seeds the trail so followers line up behind the leader along its facing: follower 1 is
## FollowerSpacing (30 px) behind, follower 2 another 30 px behind, etc.
func align_follower_trail(follower_count : int) -> void:
	_trail.clear()
	_trail_time = 0.0
	var back : Vector2 = -Char.direction_vector(dir)
	for i : int in range(follower_count, 0, -1):
		_trail.append({
			"position": global_position + back * (OverworldRules.FollowerSpacing * float(i)),
			"facing": dir,
			"time": -0.1 * float(i),
		})
	_trail.append({"position": global_position, "facing": dir, "time": 0.0})


## Resets the trail to just the current position/facing (no followers behind).
func reset_follower_trail() -> void:
	_trail.clear()
	_trail_time = 0.0
	_trail.append({"position": global_position, "facing": dir, "time": 0.0})


## Current trail clock in seconds (advances only while the leader moves; used for pruning).
func get_trail_time() -> float:
	return _trail_time


func _record_follower_trail(delta : float) -> void:
	_trail_time += delta
	_trail.append({"position": global_position, "facing": dir, "time": _trail_time})

	# Keep a generous amount of the walked path so the deepest follower's 30 px step always has
	# a full distance budget to measure along, even at light-world top running speed.
	var oldest_allowed : float = _trail_time - TrailRetentionSeconds
	while _trail.size() > 2 and float(_trail[0]["time"]) < oldest_allowed:
		_trail.remove_at(0)


## Point on the leader's walked path [param distance] pixels behind the newest position, measured
## by path length (not time), with linear interpolation inside a segment. This keeps the party
## at a constant 30/60 px spacing whether walking or running. Facing comes from the newer sample
## of the segment. Returns {"position": Vector2, "facing": int}.
func sample_follower_trail(distance : float) -> Dictionary:
	if _trail.is_empty():
		return {"position": global_position, "facing": dir}

	var newest : Dictionary = _trail[_trail.size() - 1]
	if distance <= 0.0:
		return {"position": newest["position"], "facing": int(newest["facing"])}

	var remaining : float = distance
	for i : int in range(_trail.size() - 1, 0, -1):
		var newer : Dictionary = _trail[i]
		var older : Dictionary = _trail[i - 1]
		var newer_position : Vector2 = newer["position"]
		var older_position : Vector2 = older["position"]
		var segment_length : float = newer_position.distance_to(older_position)
		if segment_length <= 0.0001:
			continue

		if remaining <= segment_length:
			var weight : float = remaining / segment_length
			return {
				"position": newer_position.lerp(older_position, weight),
				"facing": int(newer["facing"]),
			}
		remaining -= segment_length

	var oldest : Dictionary = _trail[0]
	return {"position": oldest["position"], "facing": int(oldest["facing"])}


## Positions the player at a room marker / position for a new room, applying the arrival facing
## (arrival facing, then the marker facing, then the player's authored start_dir).
func apply_room_arrival(room : Node, arrival : RoomArrival) -> void:
	if arrival == null:
		return

	reset_movement_state()

	var marker : RoomMarker = null
	if arrival.has_position:
		global_position = arrival.position
	else:
		marker = RoomMarker.find_in_room(room, arrival.marker_id)
		if marker != null:
			global_position = marker.global_position
		elif not arrival.marker_id.is_empty():
			push_warning("[CharPlayer] room arrival marker '%s' not found in %s; keeping authored position" % [arrival.marker_id, room.name])

	var final_facing : int = arrival.facing
	if not OverworldRules.is_facing(final_facing):
		if marker != null and OverworldRules.is_facing(marker.facing):
			final_facing = marker.facing
		else:
			final_facing = start_dir
	set_facing(final_facing)


## Ignore the Confirm press currently in flight until the key is released. UI screens call this
## from their cleanup when they close on Confirm.
func swallow_confirm_until_release() -> void:
	_swallowConfirm = true


## Finds the nearest interactable whose hitbox overlaps the facing interaction box, or null.
## Candidates are Deltarune [Interactable] events (signs, NPCs, save points, chests, doors...)
## and legacy UT Chars (signs, save point, box) still present in old rooms. Distance is measured
## from the player to the candidate's interaction centre; scene order is irrelevant.
func find_interactable() -> Node2D:
	if not is_inside_tree():
		return null

	var area : Rect2 = get_interaction_rect()
	var best : Node2D = null
	var best_distance_squared : float = INF

	# Legacy UT characters in the "char" group.
	for node : Node in get_tree().get_nodes_in_group(GroupName):
		if node == self or not (node is Char):
			continue
		var target : Char = node as Char
		if not is_instance_valid(target) or not target.is_inside_tree():
			continue
		if not target.interact_enabled or not target.is_interactable():
			continue
		if not target.get_world_body_rect().intersects(area):
			continue

		var distance_squared : float = global_position.distance_squared_to(target.get_interaction_center())
		if distance_squared < best_distance_squared:
			best = target
			best_distance_squared = distance_squared

	# Deltarune interactable events.
	for node : Node in get_tree().get_nodes_in_group(Interactable.GroupName):
		if not (node is Interactable):
			continue
		var interactable : Interactable = node as Interactable
		if not is_instance_valid(interactable) or not interactable.is_inside_tree():
			continue
		if not interactable.is_interactable():
			continue
		if not interactable.get_world_hitbox_rect().intersects(area):
			continue

		var distance_squared : float = global_position.distance_squared_to(interactable.get_interaction_center())
		if distance_squared < best_distance_squared:
			best = interactable
			best_distance_squared = distance_squared

	return best


## Confirm: interact with the nearest valid target in front of the player. Sets the interaction
## buffer for the 5/30 s, like Kristal's Player:interact.
func _try_interact() -> void:
	if _interactBuffer > 0.0:
		return

	var target : Node2D = find_interactable()
	if target == null:
		return

	if target is Interactable:
		(target as Interactable).interact(self, dir)
	elif target is Char:
		(target as Char).interact()
	_interactBuffer = InteractionBufferTime


## Companion of EncounterService's FLAG_TEMP_BATTLE_ROOM_RETURN write: this room was left by
## Encounter_Start, so put the player back where the battle started and consume the saved
## placement. Returns false for ordinary room entries.
func _try_restore_battle_return() -> bool:
	var parent : Node = get_parent()
	if not (parent is MapRoom):
		return false
	var room_host : MapRoom = parent as MapRoom

	var save_service : SaveService = null
	if GameBootstrap.instance != null:
		save_service = GameBootstrap.instance.save
	var temp : SaveZone = save_service.temp_general if save_service != null else null
	if temp == null:
		return false

	var return_room : String = temp.get_string(Flags.TempBattleRoomReturn, "")
	if return_room.is_empty() or return_room != room_host.room_name:
		return false
	if not temp.has(Flags.TempBattlePlayerX) or not temp.has(Flags.TempBattlePlayerY):
		return false

	global_position = Vector2(
		float(temp.get_double(Flags.TempBattlePlayerX, global_position.x)),
		float(temp.get_double(Flags.TempBattlePlayerY, global_position.y)))
	var saved_dir : int = temp.get_int(Flags.TempBattlePlayerDir, dir)
	if saved_dir == Dir.Up or saved_dir == Dir.Down or saved_dir == Dir.Left or saved_dir == Dir.Right:
		set_facing(saved_dir)

	temp.remove(Flags.TempBattlePlayerX)
	temp.remove(Flags.TempBattlePlayerY)
	temp.remove(Flags.TempBattlePlayerDir)
	temp.remove(Flags.TempBattleRoomReturn)
	return true


## Room-start warp placement: teleport onto the hint_landmark named by
## FLAG_TEMP_TRIGGER_WARP_LANDMARK and face FLAG_TEMP_TRIGGER_WARP_DIR (verbatim reference flag
## writes keep the upstream typo: the second write repeats the landmark flag instead of clearing
## the direction flag).
func _apply_warp_landmark() -> void:
	var landmark : int = OverworldBridge.temp_get_int(Flags.TempTriggerWarpLandmark, -1)
	# No stored direction flag (direct room entry) keeps the player's start_dir; trigger_warp
	# always writes this flag before changing rooms.
	var warp_dir : int = OverworldBridge.temp_get_int(Flags.TempTriggerWarpDir, -1)

	if landmark != -1:
		# Other_4.gml visits every landmark in instance order, so the last match wins.
		for node : Node in get_tree().get_nodes_in_group(HintLandmark.GroupName):
			if node is HintLandmark:
				var hint : HintLandmark = node as HintLandmark
				if hint.landmark_id == landmark:
					global_position = hint.global_position

	# Other_4.gml: if(warp_dir != -1){ dir = warp_dir; }
	if warp_dir == Dir.Up or warp_dir == Dir.Down or warp_dir == Dir.Left or warp_dir == Dir.Right:
		set_facing(warp_dir)

	OverworldBridge.temp_set(Flags.TempTriggerWarpLandmark, -1)
	OverworldBridge.temp_set(Flags.TempTriggerWarpLandmark, 0)


## Re-applies the camera setup when a preserved room is reattached after battle.
func restore_camera() -> void:
	_setup_camera()


## Alarm_0.gml: 2x follow camera. The persistent World camera owns following and clamping, so
## configure it (view scale, target, offset, immediate snap) instead of creating a local camera.
func _setup_camera() -> void:
	_camera = null
	_followCamera = false

	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.is_initialised and boot.world != null and boot.world.camera != null:
		var world_camera : UtCamera = boot.world.camera
		_camera = world_camera
		world_camera.view_scale_x = CameraZoom
		world_camera.view_scale_y = CameraZoom
		world_camera.offset = camera_offset
		world_camera.target = self
		world_camera.snap_to_target()
		world_camera.make_current()
		return

	for child : Node in get_children():
		if child is Camera2D:
			_camera = child as Camera2D
			break

	if _camera == null:
		var scene : Node = get_tree().current_scene
		if scene != null and scene != self:
			for node : Node in scene.find_children("*", "Camera2D", true, false):
				if node is Camera2D:
					_camera = node as Camera2D
					break

	if _camera == null:
		var camera : Camera2D = Camera2D.new()
		camera.name = "Camera2D"
		add_child(camera)
		_camera = camera

	_followCamera = _camera.get_parent() != self
	_camera.zoom = Vector2(CameraZoom, CameraZoom)
	_camera.offset = camera_offset
	_camera.make_current()


## Camera follow for a fallback camera that is not a child of the player (camera.target).
func _process(_delta : float) -> void:
	if not _followCamera or _camera == null or not is_instance_valid(_camera):
		return
	_camera.global_position = global_position
