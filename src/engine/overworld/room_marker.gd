class_name RoomMarker
extends Node2D
## Named placement point in an overworld room, looked up by [RoomArrival].
##
## Replaces the integer HintLandmark for the Deltarune flow: put a RoomMarker under the
## OverworldRoom at the desired feet position, give it a readable marker_id ("spawn", "entry",
## "save_1", ...) and optionally a default facing. Room start, warps, saves and cutscene
## teleports all resolve the same marker id. The node draws nothing at runtime.

## Group every marker registers into.
const GroupName : String = "room_marker"

## Readable id resolved by RoomArrival.marker_id. "spawn" is the conventional room default.
@export var marker_id : String = "spawn"

## Default facing for arrivals that do not specify one (Dir value); -1 inherits the player's
## authored start_dir.
@export var facing : int = -1


func _enter_tree() -> void:
	add_to_group(GroupName)
	# Markers are invisible metadata; the editor still shows their Node2D gizmo.
	visible = false


## Finds the marker with [param marker_id] inside [param room], or null. Duplicate ids prefer the
## first marker in tree order and emit a warning.
static func find_in_room(room : Node, marker_id : String) -> RoomMarker:
	if room == null or marker_id.is_empty() or not room.is_inside_tree():
		return null

	var found : RoomMarker = null
	for node : Node in room.get_tree().get_nodes_in_group(GroupName):
		if not (node is RoomMarker) or not is_instance_valid(node):
			continue
		var marker : RoomMarker = node as RoomMarker
		if marker.marker_id != marker_id or not room.is_ancestor_of(marker):
			continue
		if found == null:
			found = marker
		elif found != marker:
			push_warning("[RoomMarker] duplicate marker_id '%s' in %s; using the first one" % [marker_id, room.name])
	return found


## Returns every marker under [param room] in tree order (useful for editor tools and tests).
static func all_in_room(room : Node) -> Array[RoomMarker]:
	var result : Array[RoomMarker] = []
	if room == null or not room.is_inside_tree():
		return result
	for node : Node in room.get_tree().get_nodes_in_group(GroupName):
		if node is RoomMarker and is_instance_valid(node) and room.is_ancestor_of(node):
			result.append(node as RoomMarker)
	return result
