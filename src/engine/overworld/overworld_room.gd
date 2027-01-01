class_name OverworldRoom
extends MapRoom
## Root of a hand-authored overworld map scene (TileMapLayer terrain + instanced object scenes).
##
## In the Deltarune flow this node:
## 1. attaches the persistent World camera (clamped to room_size),
## 2. consumes the pending [RoomArrival] (leader on a named [RoomMarker], facing applied),
## 3. seeds the leader's follower trail and spawns [PartyFollower]s for the PartyService roster,
## 4. snaps the 2x camera, stores the save room name and tells the [OverworldDirector] that the
##    destination room is ready (fade-in).
##
## Followers are added in reverse party order and the player is moved last among the room's
## children so equal-depth draws put the leader above follower 1 above follower 2, while physics
## priority keeps the leader updating its trail before the followers read it.

## Playfield size in world pixels; the World camera clamps to this rectangle. At the player's
## 2x camera scale a 320x240 room fills the 640x480 window.
@export var room_size : Vector2 = Vector2(320.0, 240.0)

## Path (relative to this room) to the CharPlayer the camera follows; empty = search children.
@export var player_path : NodePath = ^"char_player"

## The value meaning "do not change the world type; inherit PartyService's current mode".
const WorldModeInherit : int = -1

## World-type adjustment for this overworld room (Kristal map.light): -1 = inherit the current
## PartyService mode (default, keeps save/transition state), 0 = LIGHT world, 1 = DARK world.
## A valid value is applied to PartyService when the room loads, before the player/followers sync,
## so speeds, animations, savepoint healing, menus, box skins and saves all use this world type.
@export_enum("Inherit:-1", "Light:0", "Dark:1") var world_mode : int = WorldModeInherit

## Optional cutscene played once when entering this room (after any room transition fade-in).
@export var enter_cutscene_scene : PackedScene = null

## Persistent flag written when [member enter_cutscene_scene] finishes; if the flag is already set
## on room entry the cutscene is skipped. Empty plays the cutscene on every room entry.
@export var enter_cutscene_flag : String = ""


func _ready() -> void:
	set_meta("room_size", room_size)

	var boot : GameBootstrap = GameBootstrap.instance
	var world : World = boot.world if boot != null else null
	if world == null:
		push_warning("[OverworldRoom] GameBootstrap missing; camera not attached for " + room_name)
		return

	# Ensure the persistent text/save presenter before the player can request a menu.
	UiRuntime.ensure(boot)

	var follow : Node2D = find_follow_target()
	var player : CharPlayer = follow as CharPlayer

	if boot.party != null:
		# Room-level world type (Kristal map.light -> Game:setLight) is applied before the
		# player/followers sync so every system in the room sees the chosen world.
		apply_world_mode(boot.party)
		_enter_party(player, boot.party)
	elif player != null:
		player.align_follower_trail(0)

	world.attach_room(self, follow)
	if player != null:
		# Apply the 2x zoom and snap the camera now rather than waiting for the first physics tick
		# (the director starts the fade-in as soon as this _ready returns).
		player.restore_camera()
		# A cutscene may have started this transition (OverworldCutscene.change_room): keep the
		# new room's player locked until that cutscene ends.
		if world.cutscenes != null and world.cutscenes.is_playing():
			world.cutscenes.capture_player_lock(player)

	if boot.save != null:
		boot.save.set_current_room_name(room_name)

	if world.overworld != null:
		world.overworld.notify_room_ready(self)

	if enter_cutscene_scene != null:
		_maybe_play_enter_cutscene()

	print("[OverworldRoom] " + room_name + ": " + str(get_child_count()) + " children, size " +
		str(room_size.x) + "x" + str(room_size.y))


## Schedules the authored room-entry cutscene after transition fades finish.
func _maybe_play_enter_cutscene() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	var world : World = boot.world if boot != null else null
	if world == null or world.cutscenes == null:
		return
	if not enter_cutscene_flag.is_empty() and bool(OverworldBridge.flag_get(enter_cutscene_flag, false)):
		return
	if world.overworld != null and world.overworld.is_transitioning():
		await world.overworld.transition_finished
	if not is_inside_tree() or world.cutscenes == null:
		return
	if not enter_cutscene_flag.is_empty() and bool(OverworldBridge.flag_get(enter_cutscene_flag, false)):
		return
	var played : OverworldCutscene = world.cutscenes.play(enter_cutscene_scene, self, {})
	if played == null:
		return
	if not enter_cutscene_flag.is_empty():
		var flag_key : String = enter_cutscene_flag
		if played._finished:
			OverworldBridge.flag_set(flag_key, true)
		else:
			played.finished.connect(func(completed : bool) -> void:
				if completed:
					OverworldBridge.flag_set(flag_key, true))


## Applies this room's world_mode override to [param party] when it is LIGHT / DARK. Returns
## true when a valid override was written; false for inherit (-1) or invalid values.
func apply_world_mode(party : PartyService) -> bool:
	if party == null or not OverworldRules.is_valid_world_mode(world_mode):
		return false
	return party.set_world_mode(world_mode)


## The player character the camera follows; also called by World when a preserved room returns
## from battle.
func find_follow_target() -> Node2D:
	if not player_path.is_empty():
		var node : Node = get_node_or_null(player_path)
		if node is Node2D and node is CharPlayer:
			return node as Node2D

	for child : Node in get_children():
		if child is CharPlayer:
			return child as Node2D

	return null


## Runtime followers spawned for this room (party order is their `index`: 1, 2, ...).
func get_party_followers() -> Array[PartyFollower]:
	var followers : Array[PartyFollower] = []
	for child : Node in get_children():
		if child is PartyFollower:
			followers.append(child as PartyFollower)
	followers.sort_custom(func(a : PartyFollower, b : PartyFollower) -> bool: return a.index < b.index)
	return followers


## Applies a queued arrival (if any) and spawns the party followers around [param player].
func _enter_party(player : CharPlayer, party : PartyService) -> void:
	if player == null:
		return

	# PartyService is the source of truth for LIGHT/DARK world mode; keep the player in sync
	# on room entry and while the room stays loaded.
	player.set_world_mode(party.get_world_mode())
	if not party.world_mode_changed.is_connected(player.set_world_mode):
		party.world_mode_changed.connect(player.set_world_mode)

	var arrival : RoomArrival = party.consume_pending_arrival()
	if arrival != null:
		player.apply_room_arrival(self, arrival)

	var follower_ids : Array[StringName] = party.get_follower_ids()
	player.align_follower_trail(follower_ids.size())

	# Add followers from the back of the line to the front: tree order ends up [.., follower N,
	# ..., follower 1, player], so equal z_index ties draw follower 1 above follower 2 and the
	# leader above both.
	for i : int in range(follower_ids.size() - 1, -1, -1):
		var index : int = i + 1
		var follower : PartyFollower = PartyFollower.new()
		follower.name = "PartyFollower%d" % index
		follower.actor_id = String(follower_ids[i])
		follower.index = index
		follower.target = player
		follower.world_mode = party.get_world_mode()
		add_child(follower)
		if not party.world_mode_changed.is_connected(follower.set_world_mode):
			party.world_mode_changed.connect(follower.set_world_mode)
		follower.snap_to_trail_target()

	player.process_physics_priority = -1 if not follower_ids.is_empty() else 0
	if not follower_ids.is_empty() and player.get_parent() == self:
		move_child(player, get_child_count() - 1)
