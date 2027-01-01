extends SceneTree
## Headless integration check for the Deltarune overworld M2: PartyService, PartyFollower,
## named RoomMarker, RoomArrival and the OverworldDirector fade transition.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_m2.gd
##
## Part 1 builds a throwaway OverworldRoom at runtime and verifies party spawning, initial
## formation, trail following (walk and run speeds), non-blocking followers, render/physics
## ordering and pause/resume catch-up. Part 2 loads tools/fixtures/m2_room_a.tscn, walks into a
## real WarpEvent and verifies the full fade-out -> scene change -> RoomMarker arrival ->
## follower alignment -> camera snap -> fade-in flow into m2_room_b.tscn.

const TICK_SECONDS : float = 1.0 / 60.0

var _boot : GameBootstrap = null
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null:
		printerr("[verify_overworld_m2] GameBootstrap/PartyService not initialised")
		quit(1)
		return

	_check_services()
	await _check_followers()
	await _check_transition()

	_clear_inputs()
	_boot.party.reset()
	if _boot.world != null and _boot.world.overworld != null:
		_boot.world.overworld.reset()

	if _failures.is_empty():
		print("[verify_overworld_m2] OK (%d checks)" % _checks)
		quit(0)
		return

	for failure : String in _failures:
		printerr("[verify_overworld_m2] FAIL: " + failure)
	print("[verify_overworld_m2] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _check_vec(actual : Vector2, expected : Vector2, tolerance : float, message : String) -> void:
	_check(_approx(actual.x, expected.x, tolerance) and _approx(actual.y, expected.y, tolerance),
		"%s (actual %s, expected %s)" % [message, str(actual), str(expected)])


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _hold(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Held)


func _release(input_id : int) -> void:
	_boot.input.remove_state_override(input_id)


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _find_followers(room : Node) -> Array[PartyFollower]:
	if room is OverworldRoom:
		return (room as OverworldRoom).get_party_followers()
	var result : Array[PartyFollower] = []
	for child : Node in room.get_children():
		if child is PartyFollower:
			result.append(child as PartyFollower)
	result.sort_custom(func(a : PartyFollower, b : PartyFollower) -> bool: return a.index < b.index)
	return result


func _set_formation(player : CharPlayer, followers : Array[PartyFollower], position : Vector2, facing : int) -> void:
	player.global_position = position
	player.set_facing(facing)
	player.reset_movement_state()
	player.align_follower_trail(followers.size())
	for follower : PartyFollower in followers:
		follower.following = true
		follower.returning = false
		follower.snap_to_trail_target()


# ---------------------------------------------------------------------------------------
# Part 1: services and party followers
# ---------------------------------------------------------------------------------------

func _check_services() -> void:
	var party : PartyService = _boot.party
	var default_party : Array[StringName] = party.get_party_ids()
	_check(default_party == [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK, OverworldActors.RALSEI_DARK],
		"PartyService default party should be Kris, Susie, Ralsei")
	_check(party.get_leader_id() == OverworldActors.KRIS_DARK, "Kris should be the default leader")
	_check(party.get_follower_ids() == [OverworldActors.SUSIE_DARK, OverworldActors.RALSEI_DARK],
		"default followers should be Susie then Ralsei")
	_check(party.get_follower_count() == 2, "default party should have two followers")
	_check(party.is_follower(OverworldActors.SUSIE_DARK) and not party.is_follower(OverworldActors.KRIS_DARK),
		"is_follower should only accept non-leader members")
	_check(party.get_leader_def() != null and party.get_leader_def().id == OverworldActors.KRIS_DARK,
		"leader definition should resolve to Kris")
	_check(party.get_world_mode() == OverworldRules.WorldMode.DARK, "default world mode should be DARK")

	# World mode validation and signal.
	var seen_mode : Array[int] = []
	var mode_listener : Callable = func(mode : int) -> void: seen_mode.append(mode)
	party.world_mode_changed.connect(mode_listener)
	_check(party.set_world_mode(OverworldRules.WorldMode.LIGHT) == true, "set_world_mode(LIGHT) should succeed")
	_check(party.get_world_mode() == OverworldRules.WorldMode.LIGHT, "world mode should be LIGHT")
	_check(seen_mode == [OverworldRules.WorldMode.LIGHT], "world_mode_changed should fire once with LIGHT")
	_check(party.set_world_mode(99) == false and party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"invalid world mode should be rejected")
	party.world_mode_changed.disconnect(mode_listener)

	# Roster validation.
	var custom_party : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK]
	_check(party.set_party(custom_party) == true, "set_party with two known actors should succeed")
	_check(party.get_party_ids() == custom_party and party.get_follower_ids() == [OverworldActors.SUSIE_DARK],
		"set_party should update leader/followers")
	_check(party.set_followers([OverworldActors.RALSEI_DARK]) == true, "set_followers should keep the leader")
	_check(party.get_party_ids() == [OverworldActors.KRIS_DARK, OverworldActors.RALSEI_DARK],
		"set_followers should replace followers only")

	var empty_party : Array[StringName] = []
	_check(party.set_party(empty_party) == false, "empty party should be rejected")
	var unknown_party : Array[StringName] = [OverworldActors.KRIS_DARK, &"unknown_actor"]
	_check(party.set_party(unknown_party) == false, "unknown actor should be rejected")
	_check(party.get_party_ids() == [OverworldActors.KRIS_DARK, OverworldActors.RALSEI_DARK],
		"rejected set_party should keep the previous roster")
	var too_many : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK,
		OverworldActors.RALSEI_DARK, OverworldActors.SUSIE_DARK]
	_check(party.set_party(too_many) == false, "party larger than MAX_PARTY_SIZE should be rejected")
	var wrong_leader : Array[StringName] = [OverworldActors.SUSIE_DARK, OverworldActors.KRIS_DARK]
	_check(party.set_party(wrong_leader) == false, "a party not led by Kris should be rejected")

	# RoomArrival factories and defaults.
	var by_marker : RoomArrival = RoomArrival.to_marker("res://tools/fixtures/m2_room_b.tscn", "entry", Dir.Left)
	_check(by_marker.target_scene == "res://tools/fixtures/m2_room_b.tscn" and by_marker.marker_id == "entry",
		"to_marker should store scene and marker")
	_check(by_marker.has_position == false and by_marker.facing == Dir.Left, "to_marker should store facing without a position")
	_check(_approx(by_marker.fade_out_time, 0.25) and _approx(by_marker.fade_in_time, 0.25),
		"RoomArrival default fades should be 0.25 s")
	var by_position : RoomArrival = RoomArrival.to_position("res://x.tscn", Vector2(10.0, 20.0))
	_check(by_position.has_position and by_position.position == Vector2(10.0, 20.0) and by_position.facing == -1,
		"to_position should set an explicit position and keep facing -1")

	# Pending arrival queue.
	party.clear_pending_arrival()
	_check(party.has_pending_arrival() == false, "pending arrival should start cleared")
	party.queue_arrival(by_marker)
	_check(party.has_pending_arrival() and party.peek_pending_arrival() == by_marker, "queue_arrival should store the arrival")
	_check(party.consume_pending_arrival() == by_marker, "consume_pending_arrival should return the queued arrival")
	_check(party.has_pending_arrival() == false, "consume_pending_arrival should clear the queue")
	party.queue_arrival(by_marker)
	party.clear_pending_arrival()
	_check(party.has_pending_arrival() == false, "clear_pending_arrival should drop the arrival")

	_check(_boot.world != null and _boot.world.overworld != null, "World should own an OverworldDirector")
	if _boot.world != null and _boot.world.overworld != null:
		_check(_boot.world.overworld.is_transitioning() == false, "director should start idle")

	party.reset()
	_check(party.get_world_mode() == OverworldRules.WorldMode.DARK and party.get_party_ids() == default_party,
		"PartyService.reset should restore DARK mode and the default party")


func _check_followers() -> void:
	_boot.party.reset()
	# Start in LIGHT mode so room entry can prove the player syncs from PartyService, then switch
	# back to DARK at runtime (through the signal) before the movement checks below.
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	var room : OverworldRoom = OverworldRoom.new()
	room.name = "M2FollowerRoom"
	room.room_name = "m2_follower_room"
	room.room_size = Vector2(1600.0, 480.0)
	room.player_path = ^"char_player"
	var player : CharPlayer = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	player.name = "char_player"
	player.position = Vector2(160.0, 160.0)
	room.add_child(player)
	root.add_child(room)
	current_scene = room
	await _ticks(4)

	_check(player.world_mode == OverworldRules.WorldMode.LIGHT, "room entry should sync the LIGHT world mode from PartyService")
	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	await _ticks(1)
	_check(player.world_mode == OverworldRules.WorldMode.DARK, "changing PartyService world mode should update the player")

	var followers : Array[PartyFollower] = _find_followers(room)
	_check(followers.size() == 2, "OverworldRoom should spawn two followers for the default party")
	if followers.size() != 2:
		_cleanup_scene()
		await _ticks(2)
		return

	var susie : PartyFollower = followers[0]
	var ralsei : PartyFollower = followers[1]
	_check(susie.index == 1 and susie.actor_id == String(OverworldActors.SUSIE_DARK), "follower 1 should be Susie")
	_check(ralsei.index == 2 and ralsei.actor_id == String(OverworldActors.RALSEI_DARK), "follower 2 should be Ralsei")
	_check(susie.get_actor_def().display_name == "Susie" and ralsei.get_actor_def().display_name == "Ralsei",
		"followers should resolve their DR actor definitions")
	_check(susie.sprite().sprite_frames != null and ralsei.sprite().sprite_frames != null,
		"followers should have DR walk SpriteFrames")
	_check(not susie.is_in_group(Char.GroupName) and susie.is_in_group(PartyFollower.FollowerGroupName),
		"followers should leave the char group and join party_follower")
	_check(not ralsei.is_in_group(Char.GroupName), "Ralsei should not be in the char group either")
	_check(Char.find_player() == player, "Char.find_player should still return Kris only")
	_check(not susie.is_interactable() or not susie.interact_enabled, "followers must not be interaction targets")
	_check(room.get_child(room.get_child_count() - 1) == player, "player should be moved after followers for equal-depth rendering")
	_check(susie.get_index() > ralsei.get_index(), "follower 1 should be after follower 2 in tree order (draws above)")
	_check(player.process_physics_priority < susie.process_physics_priority,
		"player should update its trail before followers tick")
	var spacing : float = OverworldRules.FollowerSpacing
	_check(_approx(susie.get_follow_distance(), spacing) and _approx(ralsei.get_follow_distance(), spacing * 2.0),
		"follow distances should be one and two FollowerSpacing steps (%.1f px / %.1f px)" % [spacing, spacing * 2.0])

	# Directed straight down from (160,160): followers line up above the leader at 30 px spacing.
	_check_vec(susie.global_position, Vector2(160.0, 160.0 - spacing), 0.05, "Susie should spawn one spacing behind Kris")
	_check_vec(ralsei.global_position, Vector2(160.0, 160.0 - spacing * 2.0), 0.05, "Ralsei should spawn two spacings behind Kris")
	_check_vec(player.global_position, Vector2(160.0, 160.0), 0.05, "leader should stay at the authored spawn")
	_check(susie.dir == Dir.Down and ralsei.dir == Dir.Down, "followers should face the leader's facing on arrival")

	# Walk right 2 s: no blocks, player moves 120 world px (60 px/s = 120 on-screen px/s at 2x);
	# followers settle on the trail 30/60 px behind.
	_hold(UtInput.Right)
	await _ticks(120)
	_release(UtInput.Right)
	_check(_approx(player.global_position.x, 280.0, 0.05), "leader walk distance should be 120 world px in 2 s (unchanged by followers)")
	_check_vec(susie.global_position, Vector2(280.0 - spacing, 160.0), 3.0, "Susie should keep one FollowerSpacing behind the leader")
	_check_vec(ralsei.global_position, Vector2(280.0 - spacing * 2.0, 160.0), 3.0, "Ralsei should keep two FollowerSpacing steps behind the leader")
	_check(susie.dir == Dir.Right and ralsei.dir == Dir.Right, "followers should face the leader's movement direction")
	_check(susie.sprite().animation == &"walk_right" and ralsei.sprite().animation == &"walk_right",
		"followers should play their DR walk_right animation")
	_check(susie.is_in_formation() and ralsei.is_in_formation(), "followers should be in formation while walking")

	# Add 12 idle ticks: they finish their steps and rest on the first frame PNG (*_1.png).
	await _ticks(12)
	_check(susie.sprite().frame == Char.DrIdleFrame and ralsei.sprite().frame == Char.DrIdleFrame,
		"followers should idle on the first frame")
	for follower : PartyFollower in followers:
		var idle_texture : Texture2D = follower.sprite().sprite_frames.get_frame_texture(
			follower.sprite().animation, follower.sprite().frame)
		_check(idle_texture != null and idle_texture.resource_path.ends_with("/walk/right_1.png"),
			"idle follower %d should display walk/right_1.png (got %s)" % [follower.index,
				idle_texture.resource_path if idle_texture != null else "<none>"])
	_check(susie.is_moving() == false and ralsei.is_moving() == false, "idle followers should not report moving")

	# Run right for 2 s from a fresh formation: reachable distance ~229.5 world px (tier 1 then tier 2).
	_set_formation(player, followers, Vector2(160.0, 160.0), Dir.Down)
	await _ticks(2)
	_hold(UtInput.Right)
	_hold(UtInput.Cancel)
	await _ticks(120)
	_release(UtInput.Right)
	_release(UtInput.Cancel)
	var run_distance : float = player.global_position.x - 160.0
	_check(run_distance > 225.0 and run_distance < 234.0, "leader run distance should be about 229.5 world px (got %.2f)" % run_distance)
	_check(player.get_run_time() > 1.9, "leader run timer should reach about 2 s")
	var susie_goal : Vector2 = player.sample_follower_trail(spacing)["position"] as Vector2
	var ralsei_goal : Vector2 = player.sample_follower_trail(spacing * 2.0)["position"] as Vector2
	_check_vec(susie.global_position, susie_goal, 4.0, "Susie should stay on her trail goal at run speed")
	_check_vec(ralsei.global_position, ralsei_goal, 4.0, "Ralsei should stay on his trail goal at run speed")
	_check(susie_goal.x > 340.0 and ralsei_goal.x > 310.0, "run followers should keep pace with the running leader")
	# Distance-based formation: the running gap must stay compact (30/60 px), not stretch with speed.
	_check(absf((player.global_position.x - susie.global_position.x) - spacing) < 5.0,
		"Susie should stay about 30 px behind while running (gap %.2f)" % (player.global_position.x - susie.global_position.x))
	_check(absf((player.global_position.x - ralsei.global_position.x) - spacing * 2.0) < 6.0,
		"Ralsei should stay about 60 px behind while running (gap %.2f)" % (player.global_position.x - ralsei.global_position.x))
	await _ticks(20)

	# Diagonal run (right + down) from a fresh formation: both followers keep pace on both axes.
	_set_formation(player, followers, Vector2(160.0, 160.0), Dir.Down)
	await _ticks(2)
	_hold(UtInput.Right)
	_hold(UtInput.Down)
	_hold(UtInput.Cancel)
	await _ticks(150)
	_release(UtInput.Right)
	_release(UtInput.Down)
	_release(UtInput.Cancel)
	_check(player.global_position.x > 430.0 and player.global_position.y > 430.0,
		"diagonal run should move the leader on both axes (pos %s)" % str(player.global_position))
	_check_vec(susie.global_position, player.sample_follower_trail(spacing)["position"] as Vector2, 4.0,
		"Susie should keep her diagonal trail goal")
	_check_vec(ralsei.global_position, player.sample_follower_trail(spacing * 2.0)["position"] as Vector2, 4.0,
		"Ralsei should keep his diagonal trail goal")
	_check(absf(player.global_position.distance_to(susie.global_position) - spacing) < 5.0,
		"Susie should stay about 30 px behind along a diagonal run (gap %.2f)" % player.global_position.distance_to(susie.global_position))
	_check(susie.dir == Dir.Down and ralsei.dir == Dir.Down,
		"diagonal down+right run keeps facing Down via walk_direction priority")

	# Pause Susie, walk the leader left 60 world px from a fresh formation: Susie stays put; Ralsei keeps
	# following its trail target (two 30 px spacing steps behind).
	_set_formation(player, followers, Vector2(200.0, 160.0), Dir.Down)
	await _ticks(2)
	var paused_position : Vector2 = susie.global_position
	var ralsei_before : Vector2 = ralsei.global_position
	susie.pause_following()
	_hold(UtInput.Left)
	await _ticks(60)
	_release(UtInput.Left)
	_check_vec(susie.global_position, paused_position, 0.001, "paused follower should stay in place")
	_check(ralsei.global_position.distance_to(ralsei.get_goal_position()) < 4.0,
		"unpaused follower should keep following the leader's trail (pos %s, goal %s)" % [str(ralsei.global_position), str(ralsei.get_goal_position())])
	_check(ralsei.global_position.distance_to(ralsei_before) > 1.0, "unpaused follower should have moved with the trail")
	_check(susie.is_in_formation() == false, "paused follower should not be in formation")

	# Resume: Susie returns to her trail goal at return speed and re-enters formation.
	susie.resume_following(3.0)
	_check(susie.is_in_formation() == false, "resumed follower away from its goal should be returning")
	await _ticks(120)
	_check(susie.is_in_formation() == true, "returning follower should re-enter formation after catching up")
	_check_vec(susie.global_position, susie.get_goal_position(), 1.0, "returned follower should stand on its trail goal")

	# Arrival helpers directly: position + facing and missing-marker fallback.
	var position_arrival : RoomArrival = RoomArrival.to_position("", Vector2(220.0, 200.0), Dir.Up)
	player.apply_room_arrival(room, position_arrival)
	_check_vec(player.global_position, Vector2(220.0, 200.0), 0.001, "position arrival should place the leader")
	_check(player.dir == Dir.Up and player.sprite().animation == &"walk_up", "position arrival should apply its facing")
	var missing_marker : RoomArrival = RoomArrival.to_marker("", "no_such_marker", Dir.Left)
	player.apply_room_arrival(room, missing_marker)
	_check_vec(player.global_position, Vector2(220.0, 200.0), 0.001, "missing marker should keep the current position")
	_check(player.dir == Dir.Left, "missing marker should still apply an explicit arrival facing")

	# Named marker lookup inside the room.
	var marker : RoomMarker = RoomMarker.new()
	marker.name = "TestMarker"
	marker.marker_id = "test_point"
	marker.position = Vector2(333.0, 222.0)
	room.add_child(marker)
	await _ticks(1)
	_check(RoomMarker.find_in_room(room, "test_point") == marker, "find_in_room should return the named marker")
	_check(RoomMarker.find_in_room(room, "missing") == null, "find_in_room should return null for an unknown marker")
	var marker_arrival : RoomArrival = RoomArrival.to_marker("", "test_point", -1)
	player.apply_room_arrival(room, marker_arrival)
	_check_vec(player.global_position, Vector2(333.0, 222.0), 0.001, "marker arrival should place the leader on the marker")

	await _cleanup_scene()
	await _ticks(2)


# ---------------------------------------------------------------------------------------
# Part 2: real scene transition through WarpEvent + OverworldDirector
# ---------------------------------------------------------------------------------------

func _check_transition() -> void:
	var spacing : float = OverworldRules.FollowerSpacing
	_boot.party.reset()
	_boot.world.overworld.reset()
	_clear_inputs()

	var old_room : OverworldRoom = (load("res://tools/fixtures/m2_room_a.tscn") as PackedScene).instantiate() as OverworldRoom
	root.add_child(old_room)
	current_scene = old_room
	await _ticks(4)

	var old_player : CharPlayer = old_room.find_follow_target() as CharPlayer
	var old_followers : Array[PartyFollower] = _find_followers(old_room)
	_check(old_room.room_name == "m2_room_a" and old_player != null, "fixture room A should load with its player")
	_check(old_followers.size() == 2, "fixture room A should spawn the two followers")
	_check(RoomMarker.find_in_room(old_room, "spawn") != null, "fixture room A should expose its spawn marker")
	_check_vec(old_player.global_position, Vector2(160.0, 160.0), 0.01, "fixture room A player should use its authored position")
	_check(old_followers.size() == 2 and old_followers[0].global_position.is_equal_approx(
		Vector2(160.0, 160.0 - OverworldRules.FollowerSpacing)),
		"fixture room A Susie should line up behind the player")

	var warp : WarpEvent = old_room.get_node_or_null("warp_to_b") as WarpEvent
	_check(warp != null, "fixture room A should contain the warp_to_b WarpEvent")
	if old_player == null or warp == null:
		await _cleanup_scene()
		return
	_check(warp.get_trigger_rect().is_equal_approx(Rect2(180.0, 140.0, 20.0, 20.0)),
		"WarpEvent trigger should be a 20x20 rect centred on the node (got %s)" % str(warp.get_trigger_rect()))
	_check(warp.is_triggered() == false, "warp should start untriggered")

	# Walk right into the trigger: the player starts outside it.
	_hold(UtInput.Right)
	var triggered : bool = false
	for _i : int in 30:
		await _ticks(1)
		if warp.is_triggered():
			triggered = true
			break
	_check(triggered, "walking right into warp_to_b should trigger the transition")
	_release(UtInput.Right)
	_check(warp.is_triggered(), "warp should report triggered")
	_check(_boot.world.overworld.is_transitioning(), "director should be transitioning after the warp triggers")
	_check(old_player.moveable_warp == false, "player input should be locked during the fade")

	# A second transition request while busy must be refused.
	var busy_arrival : RoomArrival = RoomArrival.to_marker("res://tools/fixtures/m2_room_b.tscn", "entry")
	_check(_boot.world.overworld.transition_to(busy_arrival) == false, "director should refuse a transition while busy")

	# The player stops moving as soon as input is locked.
	var locked_position : Vector2 = old_player.global_position
	await _ticks(3)
	_check_vec(old_player.global_position, locked_position, 0.001, "locked player should not drift during fade-out")

	# Wait for the scene switch; the destination is fully placed before fade-in starts.
	var new_room : OverworldRoom = null
	for _i : int in 120:
		await _ticks(1)
		if current_scene is OverworldRoom and current_scene != old_room and (current_scene as OverworldRoom).room_name == "m2_room_b":
			new_room = current_scene as OverworldRoom
			break
	_check(new_room != null, "transition should load fixture room B as the current scene")
	if new_room == null:
		await _cleanup_scene()
		return

	var new_player : CharPlayer = new_room.find_follow_target() as CharPlayer
	var new_followers : Array[PartyFollower] = _find_followers(new_room)
	_check(new_player != null, "fixture room B should have a player")
	_check(new_followers.size() == 2, "fixture room B should spawn the two followers")
	if new_player == null or new_followers.size() != 2:
		await _cleanup_scene()
		return

	# Arrival lands on the "entry" marker (400,240); facing -1 uses the marker's 180 (Left).
	_check_vec(new_player.global_position, Vector2(400.0, 240.0), 0.01, "leader should land on the entry marker")
	_check(new_player.dir == Dir.Left and new_player.sprite().animation == &"walk_left",
		"leader should face the marker's 180 (Left) direction")
	_check_vec(new_followers[0].global_position, Vector2(400.0 + spacing, 240.0), 0.05, "Susie should line up one spacing behind on the entry marker")
	_check_vec(new_followers[1].global_position, Vector2(400.0 + spacing * 2.0, 240.0), 0.05, "Ralsei should line up two spacings behind on the entry marker")
	_check(new_followers[0].actor_id == String(OverworldActors.SUSIE_DARK) and new_followers[1].actor_id == String(OverworldActors.RALSEI_DARK),
		"destination followers should use the PartyService roster order")
	_check(new_followers[0].dir == Dir.Left and new_followers[1].dir == Dir.Left,
		"destination followers should face the arrival direction")
	_check(_boot.world.camera.target == new_player, "camera should target the destination player")
	_check_vec(_boot.world.camera.zoom, Vector2(2.0, 2.0), 0.0001, "camera zoom should be 2x in the destination room")
	_check_vec(_boot.world.camera.global_position, Vector2(400.0, 240.0), 0.01, "camera should snap to the entry marker immediately")
	_check(_boot.party.has_pending_arrival() == false, "destination room should consume the queued arrival")
	_check(RoomMarker.find_in_room(new_room, "entry") != null, "destination entry marker should exist")
	_check(RoomMarker.find_in_room(new_room, "spawn") != null, "destination spawn marker should exist")

	# Fade-in completes and the director returns to idle with a fully transparent fader.
	for _i : int in 90:
		await _ticks(1)
		if not _boot.world.overworld.is_transitioning():
			break
	_check(_boot.world.overworld.is_transitioning() == false, "director should finish the transition")
	await _ticks(3)
	_check(_approx(_boot.world.fader.alpha, 0.0, 0.01), "fader should be transparent after the fade-in (alpha %.3f)" % _boot.world.fader.alpha)
	_check(not is_instance_valid(old_room), "old room A should be freed after the transition")
	_check(_boot.world.current_room == new_room, "World.current_room should be the destination room")

	# No input is held, so the party stays aligned on the marker.
	await _ticks(10)
	_check_vec(new_player.global_position, Vector2(400.0, 240.0), 0.01, "destination leader should remain idle after fade-in")
	_check_vec(new_followers[0].global_position, Vector2(400.0 + spacing, 240.0), 0.05, "destination Susie should remain aligned after fade-in")
	_check_vec(new_followers[1].global_position, Vector2(400.0 + spacing * 2.0, 240.0), 0.05, "destination Ralsei should remain aligned after fade-in")

	# Walk left in the new room: followers stay on the trail.
	_hold(UtInput.Left)
	await _ticks(60)
	_release(UtInput.Left)
	_check(_approx(new_player.global_position.x, 340.0, 0.05), "destination leader should walk left 60 world px in 1 s")
	# While walking left the trail behind the leader lies to its right: Susie one follower delay
	# of travel behind and Ralsei deeper, so player.x < Susie.x < Ralsei.x and both face Left.
	_check(new_player.global_position.x < new_followers[0].global_position.x
		and new_followers[0].global_position.x < new_followers[1].global_position.x,
		"destination followers should trail to the right of a leader walking left (%.1f, %.1f, %.1f)" % [
			new_player.global_position.x, new_followers[0].global_position.x, new_followers[1].global_position.x])
	_check(new_followers[0].dir == Dir.Left and new_followers[1].dir == Dir.Left,
		"destination followers should face Left while walking left")

	await _cleanup_scene()
	await _ticks(3)


func _cleanup_scene() -> void:
	current_scene = null
	var scene : Node = root.get_node_or_null("M2FollowerRoom")
	if scene != null:
		scene.queue_free()
	# current_scene was already detached by setting it null above only for manually added rooms;
	# when a fixture is current, free it explicitly through its parent.
	for child : Node in root.get_children():
		if child is OverworldRoom:
			child.queue_free()
	_clear_inputs()
