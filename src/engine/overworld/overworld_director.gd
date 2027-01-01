class_name OverworldDirector
extends Node
## Persistent overworld flow controller owned by [World].
##
## Runs the Deltarune room transition as a small state machine:
##   IDLE -> FADING_OUT (fade to opaque, input locked) -> SWITCHING (queue the RoomArrival,
##   change scene) -> FADING_IN (destination OverworldRoom is ready) -> IDLE.
## The destination room consumes the queued arrival on _ready (leader on marker, followers
## behind, camera snapped) and then calls notify_room_ready(). The optional exit sound plays
## when the room becomes visible, after its exit_delay.
##
## Only one transition can run at a time; transition_to() returns false while busy or when the
## target scene/marker data is invalid, leaving control untouched.

enum Phase {
	IDLE,
	FADING_OUT,
	SWITCHING,
	FADING_IN,
}

## Safety timeout while waiting for the destination room's _ready (seconds).
const SwitchTimeout : float = 5.0

## Emitted when a transition is accepted (fade-out starts).
signal transition_started(arrival: RoomArrival)

## Emitted at the opaque midpoint when the scene change is requested.
signal room_change_requested(arrival: RoomArrival)

## Emitted once the destination is ready and the fade-in has finished.
signal transition_finished

var _phase : Phase = Phase.IDLE
var _request : RoomArrival = null
var _timer : float = 0.0
var _switch_timeout : float = 0.0
var _exit_sound_pending : String = ""
var _exit_sound_timer : float = 0.0


## Current state-machine phase.
func get_phase() -> Phase:
	return _phase


## True while a transition is in any non-idle phase.
func is_transitioning() -> bool:
	return _phase != Phase.IDLE


## True once the opaque midpoint has queued the arrival and asked for the scene change, until
## the destination room calls notify_room_ready().
func is_switching() -> bool:
	return _phase == Phase.SWITCHING


## Entry point for warps, doors and scripted room changes. Returns false without side effects
## when a transition is already running, the arrival is null, or the scene path is missing.
func transition_to(arrival : RoomArrival) -> bool:
	if _phase != Phase.IDLE:
		return false
	if arrival == null or arrival.target_scene.is_empty():
		push_warning("[OverworldDirector] transition_to needs an arrival with a target_scene")
		return false
	if not ResourceLoader.exists(arrival.target_scene):
		push_warning("[OverworldDirector] target scene does not exist: " + arrival.target_scene)
		return false

	_request = arrival
	_phase = Phase.FADING_OUT
	_timer = maxf(arrival.fade_out_time, 0.0)
	_switch_timeout = 0.0
	_exit_sound_pending = ""
	_exit_sound_timer = 0.0

	# Lock player input for the whole fade (the destination room's player is a fresh node).
	var player : Char = Char.find_player()
	if player is CharPlayer:
		(player as CharPlayer).moveable_warp = false

	OverworldBridge.request_fade(arrival.fade_color, 1.0, _timer)
	transition_started.emit(arrival)
	return true


## Called by OverworldRoom._ready after the arrival was applied and followers are in place.
func notify_room_ready(_room : Node) -> void:
	if _phase != Phase.SWITCHING or _request == null:
		return

	var request : RoomArrival = _request
	var fade_in : float = maxf(request.fade_in_time, 0.0)

	# Start the exit sound now, or schedule it for exit_delay seconds after the fade-in begins.
	_exit_sound_pending = request.exit_sound
	_exit_sound_timer = maxf(request.exit_delay, 0.0)
	if not _exit_sound_pending.is_empty() and _exit_sound_timer <= 0.0:
		OverworldBridge.request_sound(_exit_sound_pending)
		_exit_sound_pending = ""

	if fade_in <= 0.0:
		OverworldBridge.request_fade_from_current(0.0, 0.0)
		_finish_transition()
		return

	_phase = Phase.FADING_IN
	_timer = fade_in
	OverworldBridge.request_fade_from_current(0.0, fade_in)


## Cancels any pending/finished transition state (restart, tests). Does not change the scene.
func reset() -> void:
	_phase = Phase.IDLE
	_request = null
	_timer = 0.0
	_switch_timeout = 0.0
	_exit_sound_pending = ""
	_exit_sound_timer = 0.0


func _process(delta : float) -> void:
	match _phase:
		Phase.FADING_OUT:
			_timer -= delta
			if _timer <= 0.0:
				_begin_switch()
		Phase.SWITCHING:
			_switch_timeout -= delta
			if _switch_timeout <= 0.0:
				_recover_missing_room()
		Phase.FADING_IN:
			_timer -= delta
			if _timer <= 0.0:
				_finish_transition()

	if not _exit_sound_pending.is_empty():
		_exit_sound_timer -= delta
		if _exit_sound_timer <= 0.0:
			OverworldBridge.request_sound(_exit_sound_pending)
			_exit_sound_pending = ""


## Opaque midpoint: queue the arrival for the destination OverworldRoom and request the scene.
func _begin_switch() -> void:
	var request : RoomArrival = _request
	if request == null:
		reset()
		return

	_phase = Phase.SWITCHING
	_switch_timeout = SwitchTimeout

	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null:
		reset()
		return
	if boot.party != null:
		boot.party.queue_arrival(request)

	room_change_requested.emit(request)
	boot.world.change_room(request.target_scene)


func _finish_transition() -> void:
	_phase = Phase.IDLE
	_request = null
	_timer = 0.0
	_switch_timeout = 0.0
	transition_finished.emit()


## The scene change never produced a room (bad path at runtime, externally cancelled load):
## drop the pending arrival, unlock the player and fade back into the current room.
func _recover_missing_room() -> void:
	push_warning("[OverworldDirector] destination room did not become ready; cancelling transition")
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.party != null:
		boot.party.clear_pending_arrival()
	var player : Char = Char.find_player()
	if player is CharPlayer:
		(player as CharPlayer).moveable_warp = true
	_exit_sound_pending = ""
	_exit_sound_timer = 0.0
	_timer = 0.0
	_switch_timeout = 0.0
	_request = null
	_phase = Phase.IDLE
	OverworldBridge.request_fade_from_current(0.0, 0.1)
	transition_finished.emit()
