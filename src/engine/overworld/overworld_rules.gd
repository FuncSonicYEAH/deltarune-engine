class_name OverworldRules
extends RefCounted
## Deltarune overworld rule constants and pure speed helpers.
##
## Kristal runs its logic on a 30 Hz reference tick and expresses overworld movement in
## 2x-scaled world pixels: its Character objects are drawn with scale 2, so dark-world walking
## is 4 units per tick = 120 on-screen px/s. This project keeps character sprites at source
## size in world units and gets the 2x look from the overworld camera zoom instead. To match
## the on-screen speed (and the speed relative to the character's size), numeric speeds in
## this class are HALF of Kristal's values: dark walk 2, light walk 3 world px per reference
## tick. Times (run tiers, grace) are unchanged because they are independent of scale.

## World style. Light and dark worlds differ in base speed, run top speed and savepoint healing.
enum WorldMode {
	LIGHT = 0,
	DARK = 1,
}

## The reference logic rate all speed constants below were authored for.
const ReferenceHz : float = 30.0

## First playable slice defaults to chapter 1 dark world.
const DefaultWorldMode : WorldMode = WorldMode.DARK

## Running reaches tier 2 after 10 reference ticks and tier 3 after 60 reference ticks.
const RunTier2Time : float = 10.0 / ReferenceHz
const RunTier3Time : float = 60.0 / ReferenceHz

## One reference tick of run grace when the player stops running (direction changes keep it).
const RunGraceTime : float = 1.0 / ReferenceHz

## Returned by the input helpers when no direction is pressed.
const NoDirection : int = -1

## Zoom of overworld rooms in this project (source pixel -> 2 screen pixels).
const OverworldZoom : float = 2.0

## Converts Kristal's 2x-scaled movement units into this project's source-pixel world units.
const KristalToWorldSpeed : float = 1.0 / OverworldZoom

## Distance along the leader's trail each follower stays behind, in world pixels.
## Follower 1 keeps 30 px behind, follower 2 60 px, etc. This is a distance budget rather than
## a time delay, so the formation stays compact at running speed instead of stretching apart.
const FollowerSpacing : float = 30.0

## Extra world speed (world px per 30 Hz tick) followers may use to close a gap, on top of the
## world's top running speed. Lets them restore the 30/60 px formation after corners and blocks
## even while the leader is running.
const FollowerCatchUpBonus : float = 2.5 * KristalToWorldSpeed

# Base walking speed in world pixels per reference tick. Kristal: light 6 / dark 4; halved here.
const LightBaseSpeed : float = 6.0 * KristalToWorldSpeed
const DarkBaseSpeed : float = 4.0 * KristalToWorldSpeed

# Additive run bonus in world pixels per reference tick for tiers 1, 2, and 3.
# Kristal: +2 / +4 / +6 light or +5 dark; halved here.
const RunBonusTier1 : float = 2.0 * KristalToWorldSpeed
const RunBonusTier2 : float = 4.0 * KristalToWorldSpeed
const LightRunBonusTier3 : float = 6.0 * KristalToWorldSpeed
const DarkRunBonusTier3 : float = 5.0 * KristalToWorldSpeed


## True for the four Dir facing values (0 / 90 / 180 / 270).
static func is_facing(direction : int) -> bool:
	return direction == Dir.Up or direction == Dir.Down or direction == Dir.Left or direction == Dir.Right


static func is_valid_world_mode(world_mode : int) -> bool:
	return world_mode == WorldMode.LIGHT or world_mode == WorldMode.DARK


## Base walking speed in world pixels per reference tick (light 3, dark 2).
## Rendered at 2x zoom these are the Kristal values: light 6, dark 4.
static func base_walk_speed(world_mode : int) -> float:
	if world_mode == WorldMode.LIGHT:
		return LightBaseSpeed
	return DarkBaseSpeed


## Absolute speed in world pixels per reference tick. [param run_time] is the seconds the player
## has been running without interruption; [param running] false returns the base walk speed.
## Dark world: 2 -> 3 -> 4 -> 4.5 world px/tick (4 -> 6 -> 8 -> 9 in Kristal units).
## Light world: 3 -> 4 -> 5 -> 6 world px/tick (6 -> 8 -> 10 -> 12 in Kristal units).
static func move_speed(world_mode : int, running : bool, run_time : float = 0.0) -> float:
	var speed : float = base_walk_speed(world_mode)
	if not running:
		return speed

	if run_time > RunTier3Time:
		return speed + (LightRunBonusTier3 if world_mode == WorldMode.LIGHT else DarkRunBonusTier3)
	if run_time > RunTier2Time:
		return speed + RunBonusTier2
	return speed + RunBonusTier1


## Movement speed in WORLD pixels per second, ready to multiply by a physics delta.
## Dark world: 60 / 90 / 120 / 135 world px/s (120 / 180 / 240 / 270 on screen at 2x zoom).
## Light world: 90 / 120 / 150 / 180 world px/s (180 / 240 / 300 / 360 on screen at 2x zoom).
static func pixels_per_second(world_mode : int, running : bool, run_time : float = 0.0) -> float:
	return move_speed(world_mode, running, run_time) * ReferenceHz


## Walking-animation frame rate for a world speed (world px per reference tick). Kristal feeds
## its scaled walk_speed straight into the animation, so multiplying by the zoom restores the
## 4..9 fps (dark) / 6..12 fps (light) the sprites were authored for.
static func animation_speed(world_speed : float) -> float:
	return world_speed * OverworldZoom


## Movement direction on one axis. Kristal applies the positive key first and the negative key
## second, so holding both resolves to the negative direction (left / up).
static func axis_direction(negative_pressed : bool, positive_pressed : bool) -> float:
	if negative_pressed:
		return -1.0
	if positive_pressed:
		return 1.0
	return 0.0


## Unit movement vector for the four held inputs. X and Y are independent, so diagonals move at
## full speed on both axes exactly like Kristal's Player:checkWalkInput (no normalisation).
static func walk_axis(pressed_up : bool, pressed_down : bool, pressed_left : bool, pressed_right : bool) -> Vector2:
	return Vector2(
		axis_direction(pressed_left, pressed_right),
		axis_direction(pressed_up, pressed_down))


## The direction Kristal uses as walk_direction: inputs are checked right, left, down, up and
## later checks overwrite earlier ones, giving Up > Down > Left > Right priority.
static func walk_direction(pressed_up : bool, pressed_down : bool, pressed_left : bool, pressed_right : bool) -> int:
	if pressed_up:
		return Dir.Up
	if pressed_down:
		return Dir.Down
	if pressed_left:
		return Dir.Left
	if pressed_right:
		return Dir.Right
	return NoDirection


## Port of Kristal's Player:getFacingFromInput. [param was_moving] is true when any direction
## was held on the previous update. Diagonals keep the current facing while that direction is
## still held, and switch once only the other axis remains.
static func facing_from_input(current_facing : int, walk_dir : int, was_moving : bool,
		pressed_up : bool, pressed_down : bool, pressed_left : bool, pressed_right : bool) -> int:
	var facing : int = current_facing

	if not was_moving and walk_dir != NoDirection:
		facing = walk_dir

	if facing == Dir.Up:
		if pressed_down:
			facing = Dir.Down
		if not pressed_up and walk_dir != NoDirection:
			facing = walk_dir

	if facing == Dir.Down:
		if pressed_up:
			facing = Dir.Up
		if not pressed_down and walk_dir != NoDirection:
			facing = walk_dir

	if facing == Dir.Left:
		if pressed_right:
			facing = Dir.Right
		if not pressed_left and walk_dir != NoDirection:
			facing = walk_dir

	if facing == Dir.Right:
		if pressed_left:
			facing = Dir.Left
		if not pressed_right and walk_dir != NoDirection:
			facing = walk_dir

	return facing


## Port of Kristal's Player:setActor interaction colliders. [param body_rect] is the player's
## world-space overworld hitbox; [param facing] picks the collider in that direction. The
## asymmetric extents (13 sideways, 19 up, 14 down) are the Deltarune ones.
static func interaction_rect(body_rect : Rect2, facing : int) -> Rect2:
	var x : float = body_rect.position.x
	var y : float = body_rect.position.y
	var width : float = body_rect.size.x
	var height : float = body_rect.size.y

	match facing:
		Dir.Up:
			return Rect2(x, y - 19.0, width, height / 2.0 + 19.0)
		Dir.Left:
			return Rect2(x - 13.0, y, width / 2.0 + 13.0, height)
		Dir.Right:
			return Rect2(x + width / 2.0, y, width / 2.0 + 13.0, height)
		_:
			return Rect2(x, y + height / 2.0, width, height / 2.0 + 14.0)


## Advances the run timer and grace timer by [param delta] seconds. Returns a Vector2 where x is
## the new run time and y is the new grace time. Running counts only while the player actually
## moved and was not blocked; stopping keeps the timer for [constant RunGraceTime], exactly like
## Kristal's one-tick grace at 30 Hz.
static func advance_run_timer(run_time : float, grace_time : float, running : bool, moved : bool,
		collided : bool, delta : float) -> Vector2:
	if running and moved and not collided:
		return Vector2(run_time + delta, 0.0)

	if run_time > 0.0:
		var grace : float = grace_time + delta
		if grace >= RunGraceTime:
			return Vector2.ZERO
		return Vector2(run_time, grace)

	return Vector2(run_time, 0.0)
