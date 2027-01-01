class_name PartyService
extends GameService
## Persistent party state for the Deltarune overworld: world mode, ordered party roster (leader
## first, followers after) and the one-shot [RoomArrival] waiting for the next OverworldRoom.
##
## Dark world defaults to Kris leading Susie and the non-chapter-1 Ralsei. Followers are spawned as
## [PartyFollower] nodes by OverworldRoom from [method get_follower_ids].

## Maximum party size for the current template (leader + two followers, as in chapter 1).
const MAX_PARTY_SIZE : int = 3

## Emitted after the roster changes (set_party / set_followers / reset).
signal party_changed(party_ids: Array[StringName])

## Emitted when the light/dark world mode changes (set_world_mode / reset).
signal world_mode_changed(world_mode: int)

var _world_mode : int = OverworldRules.DefaultWorldMode
var _party_ids : Array[StringName] = []
var _pending_arrival : RoomArrival = null


func init() -> void:
	reset()


## Restores the default dark world party and clears any pending arrival.
func reset() -> void:
	_world_mode = OverworldRules.DefaultWorldMode
	_party_ids = default_party_ids()
	_pending_arrival = null
	party_changed.emit(_party_ids.duplicate())
	world_mode_changed.emit(_world_mode)


## Kris (leader), Susie and the default non-chapter-1 Ralsei.
static func default_party_ids() -> Array[StringName]:
	return OverworldActors.default_party_dark()


# ---------------------------------------------------------------------------------------
# World mode
# ---------------------------------------------------------------------------------------

func get_world_mode() -> int:
	return _world_mode


## Sets LIGHT / DARK mode. Returns false (and leaves the mode unchanged) for invalid values.
func set_world_mode(world_mode : int) -> bool:
	if not OverworldRules.is_valid_world_mode(world_mode):
		return false
	if _world_mode == world_mode:
		return true
	_world_mode = world_mode
	world_mode_changed.emit(_world_mode)
	return true


# ---------------------------------------------------------------------------------------
# Party roster
# ---------------------------------------------------------------------------------------

## Current party order, leader first (a copy).
func get_party_ids() -> Array[StringName]:
	return _party_ids.duplicate()


## Actor id of the leader (first roster entry), or &"" for an empty roster.
func get_leader_id() -> StringName:
	return _party_ids[0] if not _party_ids.is_empty() else &""


## Actor ids of the followers in party order (empty when the leader walks alone).
func get_follower_ids() -> Array[StringName]:
	if _party_ids.size() <= 1:
		return []
	return _party_ids.slice(1)


func get_follower_count() -> int:
	return maxi(0, _party_ids.size() - 1)


func is_follower(actor_id : StringName) -> bool:
	return _party_ids.find(actor_id) > 0


## Replaces the whole roster. [param ids] is leader first; every id must resolve to an
## [OverworldActorDef] and the size must be 1..MAX_PARTY_SIZE. Returns false and keeps the
## previous roster when validation fails.
func set_party(ids : Array[StringName]) -> bool:
	if ids.is_empty() or ids.size() > MAX_PARTY_SIZE:
		return false
	# The overworld player scene always renders the leader as Kris; do not allow another leader.
	if ids[0] != OverworldActors.KRIS_DARK:
		return false

	var validated : Array[StringName] = []
	for actor_id : StringName in ids:
		if OverworldActors.get_def(actor_id) == null:
			return false
		validated.append(actor_id)

	_party_ids = validated
	party_changed.emit(_party_ids.duplicate())
	return true


## Keeps the current leader and replaces the follower order with [param follower_ids].
func set_followers(follower_ids : Array[StringName]) -> bool:
	if _party_ids.is_empty():
		return false
	var new_party : Array[StringName] = [_party_ids[0]]
	for actor_id : StringName in follower_ids:
		new_party.append(actor_id)
	return set_party(new_party)


## Actor definition of the current leader, or null.
func get_leader_def() -> OverworldActorDef:
	return OverworldActors.get_def(get_leader_id())


# ---------------------------------------------------------------------------------------
# Pending room arrival
# ---------------------------------------------------------------------------------------

## Queues [param arrival] for the next OverworldRoom that loads (replacing any older one).
func queue_arrival(arrival : RoomArrival) -> void:
	_pending_arrival = arrival


func has_pending_arrival() -> bool:
	return _pending_arrival != null


## Returns the queued arrival without clearing it.
func peek_pending_arrival() -> RoomArrival:
	return _pending_arrival


## Returns and clears the queued arrival (OverworldRoom calls this in _ready).
func consume_pending_arrival() -> RoomArrival:
	var arrival : RoomArrival = _pending_arrival
	_pending_arrival = null
	return arrival


func clear_pending_arrival() -> void:
	_pending_arrival = null
