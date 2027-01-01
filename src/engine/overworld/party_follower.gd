class_name PartyFollower
extends Char
## A party member trailing the leader in the Deltarune overworld (Susie, Ralsei, ...).
##
## Followers read the leader's [CharPlayer] trail at a fixed distance behind along the walked
## path: follower 1 keeps FollowerSpacing (30 px) behind, follower 2 60 px, etc. Because the
## budget is measured in distance rather than time, the formation stays compact while running
## instead of stretching apart as the leader speeds up. They move with axis-separated collision
## like the player, with a small speed bonus over the leader's top running speed so gaps caused
## by corners or blocks close even at a full run.
##
## Followers are not in the "char" group: they do not block the player, each other, or interact.
## Idle/walk animation and depth sorting reuse [Char]: z = 2000 + y, with OverworldRoom placing
## the player last in the tree so the leader draws over followers at equal depth.

## Group every follower registers into ("char" is deliberately removed in _ready).
const FollowerGroupName : String = "party_follower"

## 1-based follower position: 1 keeps 30 px behind the leader, 2 keeps 60 px, etc.
@export var index : int = 1

## Optional extra world speed (pixels per 30 Hz tick) used while returning to formation.
## The effective returning speed is never lower than the normal catch-up speed.
@export var return_speed : float = 3.0

## Leader whose trail this follower samples. Set by OverworldRoom before add_child.
var target : CharPlayer = null

## True while in normal formation following.
var following : bool = true

## True while catching up to the trail after pause_following()/resume_following().
var returning : bool = false


func _ready() -> void:
	interact_enabled = false
	super._ready()
	# Followers must not block the leader/each other via Char._overlaps_enabled_block, and the
	# old UI wiring must not treat them as interactable "char" objects.
	remove_from_group(Char.GroupName)
	add_to_group(FollowerGroupName)
	_moving = false


## Distance along the leader's walked path this follower keeps, in world pixels.
func get_follow_distance() -> float:
	return float(maxi(1, index)) * OverworldRules.FollowerSpacing


## True when standing in normal following formation (not paused, not returning).
func is_in_formation() -> bool:
	return following and not returning


## Current goal on the leader's trail, or the follower's own position when no target is set.
func get_goal_position() -> Vector2:
	if target == null or not is_instance_valid(target):
		return global_position
	return target.sample_follower_trail(get_follow_distance())["position"] as Vector2


## Places this follower on its current trail goal immediately (room arrival / formation snap).
func snap_to_trail_target() -> void:
	if target == null or not is_instance_valid(target):
		return
	var sample : Dictionary = target.sample_follower_trail(get_follow_distance())
	global_position = sample["position"] as Vector2
	var facing : int = int(sample["facing"])
	if OverworldRules.is_facing(facing):
		set_dr_facing(facing)
	reset_dr_animation()
	_update_depth()


## Stops following in place (cutscene / scripted movement).
func pause_following() -> void:
	following = false
	returning = false


## Resumes following. When the follower is away from its trail goal it first walks back to
## formation; [param speed] (> 0) can raise the returning speed above the default catch-up.
func resume_following(speed : float = -1.0) -> void:
	if speed > 0.0:
		return_speed = speed
	if target == null or not is_instance_valid(target):
		following = true
		returning = false
		return
	var goal : Vector2 = get_goal_position()
	if global_position.distance_to(goal) <= 0.5:
		following = true
		returning = false
	else:
		following = false
		returning = true


func _physics_process(delta : float) -> void:
	if target == null or not is_instance_valid(target) or _actorDef == null:
		_moving = false
		_update_dr_walk_animation(delta, false, 0.0, true)
		_update_depth()
		return

	if not following and not returning:
		_moving = false
		_update_dr_walk_animation(delta, false, 0.0, true)
		_update_depth()
		return

	var sample : Dictionary = target.sample_follower_trail(get_follow_distance())
	var goal : Vector2 = sample["position"] as Vector2
	var goal_facing : int = int(sample["facing"])
	if OverworldRules.is_facing(goal_facing) and goal_facing != dir:
		_apply_dr_facing_animation(goal_facing)

	var to_goal : Vector2 = goal - global_position

	# Top per-axis speed of the current world mode in world units (dark 4.5, light 6 px/tick),
	# plus a bonus so a follower can close gaps while the leader is running at full speed.
	# Clamping each axis separately matches the unnormalised diagonal movement.
	var top_speed : float = OverworldRules.move_speed(target.world_mode, true,
		OverworldRules.RunTier3Time + 1.0)
	var catch_up_speed : float = top_speed + OverworldRules.FollowerCatchUpBonus
	var speed_reference : float = catch_up_speed
	if returning and not following:
		speed_reference = maxf(catch_up_speed, return_speed)

	var max_step : float = speed_reference * OverworldRules.ReferenceHz * delta
	var step : Vector2 = Vector2(clampf(to_goal.x, -max_step, max_step), clampf(to_goal.y, -max_step, max_step))
	var reaches_goal : bool = absf(to_goal.x) <= max_step + 0.0001 and absf(to_goal.y) <= max_step + 0.0001

	var previous_position : Vector2 = global_position
	move_dr(step)
	var moved_vector : Vector2 = global_position - previous_position
	var moved : bool = moved_vector.length_squared() > 0.0000001
	_moving = moved

	if returning and not following and reaches_goal:
		following = true
		returning = false

	# Match the leader's walk frame rate while following: fastest axis in world px per reference
	# tick, capped at the leader's top speed so a catch-up burst does not look frantic, then
	# converted back to Kristal's animation scale (4..9 fps dark, 6..12 fps light).
	var reference_speed : float = maxf(absf(moved_vector.x), absf(moved_vector.y)) \
		/ maxf(OverworldRules.ReferenceHz * delta, 0.000001)
	_update_dr_walk_animation(delta, moved,
		OverworldRules.animation_speed(minf(reference_speed, top_speed)), false)
	_update_depth()
