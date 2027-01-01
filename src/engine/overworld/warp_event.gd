class_name WarpEvent
extends Interactable
## Room transition event for the Deltarune overworld.
##
## Two modes, both using the rectangle centred on this node ([member trigger_size], scaled by
## the node's scale):
## - walk-in trigger (default, interact_mode = false): the player's overworld hitbox walking
##   into the rectangle starts the transition (if the player can currently move).
## - interact door (interact_mode = true): the player must face the door and press Confirm;
##   the event counts as an interactable, so it is also in the "interactable" group and solid
##   blocking is off.
## Either way the persistent OverworldDirector runs the fade-out -> scene change -> RoomMarker
## arrival -> fade-in flow. It fires once; the room is normally freed by the transition, and
## reset_trigger() re-arms it for tests or cutscenes.
##
## exit_sound takes a res:// path; imported DR door sounds live in
## res://assets/dr/audio/ (dooropen.wav, doorclose.wav).

## Scene to load (res:// path).
@export_file("*.tscn") var target_scene : String = ""

## Named RoomMarker in the destination room.
@export var target_marker : String = "spawn"

## Facing on arrival (Dir value); -1 uses the marker's facing, then the destination player's
## authored start_dir.
@export var facing : int = -1

## Trigger rectangle size in world pixels, centred on this node.
@export var trigger_size : Vector2 = Vector2(20.0, 20.0)

## Seconds to fade to opaque before changing scenes.
@export var fade_out_time : float = RoomArrival.DefaultFadeTime

## Seconds to fade back in after the destination room is ready.
@export var fade_in_time : float = RoomArrival.DefaultFadeTime

## Fade colour.
@export var fade_color : Color = Color.BLACK

## Optional sound played when the destination room appears (res:// path).
@export var exit_sound : String = ""

## Seconds after arrival before playing exit_sound.
@export var exit_delay : float = 0.0

## When false the warp cannot be used (set by flags or cutscenes).
@export var enabled : bool = true

## When true the warp is used by facing it and pressing Confirm instead of walking into it.
@export var interact_mode : bool = false

var _triggered : bool = false


func _ready() -> void:
	visible = false
	update_depth_from_y = false
	solid = false
	interact_enabled = interact_mode
	super._ready()


## True once a transition was accepted from this warp.
func is_triggered() -> bool:
	return _triggered


## Re-arms the warp (after a cancelled/failed transition or for tests).
func reset_trigger() -> void:
	_triggered = false


## World-space trigger rectangle (centred on the node, respecting its scale).
func get_trigger_rect() -> Rect2:
	var world_size : Vector2 = trigger_size * global_scale.abs()
	return Rect2(global_position - world_size * 0.5, world_size)


## The interaction / trigger box is the same rectangle.
func get_world_hitbox_rect() -> Rect2:
	return get_trigger_rect()


func is_interactable() -> bool:
	return interact_mode and enabled and not _triggered and super.is_interactable()


## Interact mode: called by CharPlayer on Confirm while facing the warp.
func interact(_player : Node2D, _facing : int) -> void:
	if not interact_mode or _triggered or not enabled:
		return
	_try_start_transition()


func _physics_process(_delta : float) -> void:
	if interact_mode or _triggered or not enabled or not is_inside_tree() or target_scene.is_empty():
		return

	var found : Char = Char.find_player()
	if not (found is CharPlayer):
		return
	var player : CharPlayer = found as CharPlayer
	if not player.can_move():
		return
	if not player.get_world_body_rect().intersects(get_trigger_rect()):
		return

	_try_start_transition()


func _try_start_transition() -> bool:
	if _triggered or target_scene.is_empty():
		return false
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null or boot.world.overworld == null:
		push_warning("[WarpEvent] no persistent World/OverworldDirector; warp ignored")
		return false

	var arrival : RoomArrival = RoomArrival.to_marker(target_scene, target_marker, facing)
	arrival.fade_out_time = fade_out_time
	arrival.fade_in_time = fade_in_time
	arrival.fade_color = fade_color
	arrival.exit_sound = exit_sound
	arrival.exit_delay = exit_delay

	if not boot.world.overworld.transition_to(arrival):
		return false

	_triggered = true
	interacted.emit(Char.find_player())
	return true
