class_name SaveOverworldUnit
extends SaveUnit
## Deltarune overworld state persisted in a save slot (static.json, unit "overworld").
##
## A Deltarune save made at a save point records where the save point respawns the party
## instead of raw player coordinates: the world mode, the room scene and map name, the named
## [RoomMarker] the leader spawns on, the facing at save time and the party actor ids. The UT
## player record and battle fields stay in their existing static keys.
##
## Legacy rooms such as room_area_0 still save through CharSave without a DR RoomMarker. Those
## saves use a party-only snapshot ([method set_party_snapshot]): world_mode, room scene/name,
## facing and party_ids are recorded, [method has_party] is true, [method has_state] is false
## because there is no marker arrival; loading restores the party roster while the old
## room_name -> scene mapping keeps handling the room change.

const KeyWorldMode : String = "world_mode"
const KeyRoomScene : String = "room_scene"
const KeyRoomName : String = "room_name"
const KeyMarkerId : String = "marker_id"
const KeyFacing : String = "facing"
const KeyPartyIds : String = "party_ids"

## WorldMode (LIGHT / DARK) active when the save was written.
var world_mode : int = OverworldRules.DefaultWorldMode

## res:// scene path of the room containing the save point.
var room_scene : String = ""

## Reference room name of that room (save menu display / legacy info field).
var room_name : String = ""

## Named RoomMarker in [member room_scene] where the leader respawns.
var marker_id : String = ""

## Facing at save time; -1 lets the marker / player's authored start direction decide.
var facing : int = -1

## Ordered party roster, leader first (OverworldActorDef ids).
var party_ids : Array[StringName] = []


## True when this unit carries a complete Deltarune savepoint snapshot (room + marker + party).
func has_state() -> bool:
	return not room_scene.is_empty() and not marker_id.is_empty() and not party_ids.is_empty()


## True when this unit carries the saved party roster (full DR snapshot or legacy party-only).
func has_party() -> bool:
	return not party_ids.is_empty()


## Resets every field to empty defaults.
func clear() -> void:
	world_mode = OverworldRules.DefaultWorldMode
	room_scene = ""
	room_name = ""
	marker_id = ""
	facing = -1
	party_ids.clear()


## Fills the unit from a save-point request. Returns false (and clears it) for incomplete data.
func set_state(world_mode_value : int, room_scene_value : String, room_name_value : String,
		marker_id_value : String, facing_value : int, roster : Array[StringName]) -> bool:
	clear()
	if not OverworldRules.is_valid_world_mode(world_mode_value):
		return false
	if room_scene_value.is_empty() or marker_id_value.is_empty() or roster.is_empty():
		return false
	world_mode = world_mode_value
	room_scene = room_scene_value
	room_name = room_name_value
	marker_id = marker_id_value
	facing = facing_value if OverworldRules.is_facing(facing_value) else -1
	party_ids = roster.duplicate()
	return true


## Fills a legacy (CharSave / room_area_0) party-only snapshot. There is no marker arrival:
## marker_id stays empty so [method has_state] is false and the caller keeps the legacy room
## change path, but party_ids/world_mode/room_scene/room_name/facing are still recorded.
func set_party_snapshot(world_mode_value : int, room_scene_value : String, room_name_value : String,
		facing_value : int, roster : Array[StringName]) -> bool:
	clear()
	if not OverworldRules.is_valid_world_mode(world_mode_value) or roster.is_empty():
		return false
	world_mode = world_mode_value
	room_scene = room_scene_value
	room_name = room_name_value
	facing = facing_value if OverworldRules.is_facing(facing_value) else -1
	party_ids = roster.duplicate()
	return true


## Port of StorageZoneStruct.OnWrite(): {} when no Deltarune overworld state is present.
func on_write() -> Variant:
	if not has_party():
		return {}
	var serialized_party : Array[String] = []
	for actor_id : StringName in party_ids:
		serialized_party.append(String(actor_id))
	return {
		KeyWorldMode: world_mode,
		KeyRoomScene: room_scene,
		KeyRoomName: room_name,
		KeyMarkerId: marker_id,
		KeyFacing: facing,
		KeyPartyIds: serialized_party,
	}


## Parses a saved unit defensively. A snapshot without party ids is discarded; a legacy
## party-only snapshot is kept (has_party true, has_state false because marker_id is empty).
func on_read(from : Variant) -> void:
	clear()
	if not (from is Dictionary):
		return
	var source : Dictionary = from

	var parsed_party : Array[StringName] = []
	var raw_party : Variant = source.get(KeyPartyIds)
	if raw_party is Array:
		for raw_id : Variant in raw_party as Array:
			var actor_id : String = _read_string(raw_id)
			if not actor_id.is_empty():
				parsed_party.append(StringName(actor_id))
	if parsed_party.is_empty():
		return

	var parsed_mode : int = _read_int(source.get(KeyWorldMode), OverworldRules.DefaultWorldMode)
	if not OverworldRules.is_valid_world_mode(parsed_mode):
		parsed_mode = OverworldRules.DefaultWorldMode
	var parsed_facing : int = _read_int(source.get(KeyFacing), -1)

	world_mode = parsed_mode
	room_scene = _read_string(source.get(KeyRoomScene))
	room_name = _read_string(source.get(KeyRoomName))
	marker_id = _read_string(source.get(KeyMarkerId))
	facing = parsed_facing if OverworldRules.is_facing(parsed_facing) else -1
	party_ids = parsed_party


## Port of StorageZoneStruct.OnClear().
func on_clear() -> void:
	clear()


static func _read_string(value : Variant) -> String:
	match typeof(value):
		TYPE_STRING, TYPE_STRING_NAME:
			return String(value)
		TYPE_NIL:
			return ""
		_:
			return ""


static func _read_int(value : Variant, fallback : int) -> int:
	match typeof(value):
		TYPE_INT:
			return int(value)
		TYPE_FLOAT:
			return int(value)
		TYPE_BOOL:
			return 1 if bool(value) else 0
		TYPE_STRING, TYPE_STRING_NAME:
			var text : String = String(value).strip_edges()
			if text.is_valid_int():
				return text.to_int()
			return fallback
		_:
			return fallback
