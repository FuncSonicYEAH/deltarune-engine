class_name RoomArrival
extends RefCounted
## One-shot description of how the party enters (or is repositioned in) an overworld room.
##
## Replaces the UT trigger_warp temporary flags for the Deltarune flow: a warp sets the target
## scene, a named [RoomMarker] (or explicit position) and an optional facing. The same object
## carries the transition options consumed by [OverworldDirector]. Either queue it on
## [PartyService] for the next OverworldRoom that loads, or pass it to
## [method OverworldDirector.transition_to] to run the full fade-out -> change scene -> fade-in flow.

## Default DR/Kristal fade duration for the fade-out and fade-in halves (seconds).
const DefaultFadeTime : float = 0.25

## Scene to load. Empty for an arrival-only request applied to the room that is already open.
var target_scene : String = ""

## Named RoomMarker to place the leader on (used when [member has_position] is false).
var marker_id : String = ""

## When true, [member position] is used instead of a marker.
var has_position : bool = false

## Explicit leader position when [member has_position] is true.
var position : Vector2 = Vector2.ZERO

## Facing direction (Dir values) for the leader. -1 = use the marker's facing, then the player's
## authored start_dir.
var facing : int = -1

## Transition fade colour.
var fade_color : Color = Color.BLACK

## Seconds to fade to opaque before changing scenes.
var fade_out_time : float = DefaultFadeTime

## Seconds to fade back in after the destination room is ready.
var fade_in_time : float = DefaultFadeTime

## Optional sound played when the destination room becomes visible (res:// path).
var exit_sound : String = ""

## Seconds to wait after arrival before playing [member exit_sound] (Kristal exit_delay).
var exit_delay : float = 0.0


## Arrival on the marker named [param marker] (optionally overriding its facing).
static func to_marker(scene_path : String, marker : String, arrival_facing : int = -1) -> RoomArrival:
	var arrival : RoomArrival = RoomArrival.new()
	arrival.target_scene = scene_path
	arrival.marker_id = marker
	arrival.facing = arrival_facing
	return arrival


## Arrival at an explicit world position (used for cutscenes, spawn points without a marker, tests).
static func to_position(scene_path : String, arrival_position : Vector2, arrival_facing : int = -1) -> RoomArrival:
	var arrival : RoomArrival = RoomArrival.new()
	arrival.target_scene = scene_path
	arrival.has_position = true
	arrival.position = arrival_position
	arrival.facing = arrival_facing
	return arrival
