extends SceneTree
## Headless acceptance test for the Kristal-style overworld ChaserEnemy encounter feature.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_encounter.gd
##
## Covers:
## - EncounterService dummy encounter registration/name aliases;
## - OverworldEnemy actor setup (dvls dummy actor/hitbox/sprite, non-blocking, non-interactable);
## - path progress (line / closed / ellipse), pacing (wander / swing), alert sight + chase;
## - contact sequence -> direct battle TRANSITION/INTRO (no UT encounter_anim) -> return cleanup;
## - group defeat and persistent `once` dont_load behavior;
## - the demo room's built-in dummy enemy and its battle return to the preserved room.

const ROOM_MAIN : String = "res://src/game/rooms/room_dark_demo.tscn"
const TEST_SAVE_DIR : String = "overworld_encounter_verify"
const DUMMY_ALERT_PATH : String = "res://assets/dr/audio/alert.wav"
const DUMMY_HORN_PATH : String = "res://assets/dr/audio/tensionhorn.wav"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_overworld_encounter] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	_boot.world.encountering_enemy = false

	_check_registry()
	await _check_actor_and_motion()
	await _check_chase_and_alert()
	await _check_group_and_once()
	await _check_demo_room_battle_flow()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_overworld_encounter] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_encounter] FAIL: " + failure)
	print("[verify_overworld_encounter] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.05) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _remove_dir_recursive(path : String) -> void:
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry : String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child : String = path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(4)
			return scene as MapRoom
	return null


func _build_room(label : String) -> Dictionary:
	_boot.party.reset()
	_boot.world.encountering_enemy = false
	var room : OverworldRoom = OverworldRoom.new()
	room.name = label
	room.room_name = label
	room.room_size = Vector2(640.0, 480.0)
	var player : CharPlayer = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	player.name = "char_player"
	player.position = Vector2(100.0, 200.0)
	room.add_child(player)
	root.add_child(room)
	current_scene = room
	await _ticks(4)
	return {"room": room, "player": player}


func _make_enemy(scene_path : String, enemy_name : String, position_ : Vector2,
		properties : Dictionary = {}, manual : bool = false) -> OverworldEnemy:
	var packed : PackedScene = load(scene_path) as PackedScene
	if packed == null:
		return null
	var enemy : OverworldEnemy = packed.instantiate() as OverworldEnemy
	if enemy == null:
		return null
	enemy.name = enemy_name
	enemy.position = position_
	for key : Variant in properties.keys():
		enemy.set(String(key), properties[key])
	if manual:
		enemy.auto_update = false
	return enemy


func _dispose_room(room : Node) -> void:
	_clear_inputs()
	_boot.world.encountering_enemy = false
	if room != null and is_instance_valid(room):
		current_scene = null
		room.queue_free()
	await _ticks(4)
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(2)
	_boot.party.reset()
	_boot.world.overworld.reset()
	_boot.world.cutscenes.reset()


func _cleanup() -> void:
	_clear_inputs()
	for flag_key : String in [
		"overworld_enemy:room_dark_demo:dummy_enemy:dont_load",
		"overworld_enemy:encounter_group_room:group_a:dont_load",
		"overworld_enemy:encounter_group_room:group_b:dont_load",
		"overworld_enemy:encounter_group_room:other_enemy:dont_load",
	]:
		OverworldBridge.flag_erase(flag_key)
	if _boot != null:
		if _boot.world != null:
			_boot.world.encountering_enemy = false
			if _boot.world.overworld != null:
				_boot.world.overworld.reset()
			if _boot.world.cutscenes != null:
				_boot.world.cutscenes.reset()
			if _boot.world.ui_layer != null:
				for child : Node in _boot.world.ui_layer.get_children():
					if child is EncounterAnim or child is UiDialog or child is UiSave:
						child.queue_free()
		if _boot.save != null:
			_boot.save.save_root_path = _original_save_root
			_boot.save.save_slot = SaveService.DefaultSlot
			_boot.save.reset()
		_boot.party.reset()
		_boot.player.set_battle_active(false)
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(4)
	_remove_dir_recursive(_test_save_root)


# ---------------------------------------------------------------------------------------
# Registry
# ---------------------------------------------------------------------------------------

func _check_registry() -> void:
	var encounters : EncounterService = _boot.encounters
	_check(encounters != null, "GameBootstrap should expose EncounterService")
	if encounters == null:
		return
	_check(EncounterService.DummyEncounterId == 1 and EncounterService.DefaultOverworldEncounter == 1,
		"the built-in overworld dummy encounter should be id 1")
	_check(encounters.is_exists(EncounterService.DummyEncounterId),
		"dummy encounter should be registered by default")
	_check(encounters.get_enemy(EncounterService.DummyEncounterId, 1) == EncounterService.DefaultEnemyId,
		"dummy encounter should spawn the built-in battle_enemy dummy in slot 1")
	_check(not encounters.get_menu_dialog(EncounterService.DummyEncounterId).is_empty(),
		"dummy encounter should have an encounter/menu dialog")
	_check(encounters.resolve_encounter_id("dummy") == EncounterService.DummyEncounterId
		and encounters.resolve_encounter_id("training_dummy") == EncounterService.DummyEncounterId
		and encounters.resolve_encounter_id("0") == 0
		and encounters.resolve_encounter_id("missing") == -1,
		"encounter names should resolve through the alias table")
	_check(_boot.audio.has_sound(DUMMY_ALERT_PATH) and _boot.audio.has_sound(DUMMY_HORN_PATH),
		"overworld enemy alert + tensionhorn sounds should be imported")


# ---------------------------------------------------------------------------------------
# Actor setup / path / pacing
# ---------------------------------------------------------------------------------------

func _check_actor_and_motion() -> void:
	var ctx : Dictionary = await _build_room("encounter_motion_room")
	var room : OverworldRoom = ctx["room"] as OverworldRoom
	var player : CharPlayer = ctx["player"] as CharPlayer

	var marker_a : RoomMarker = RoomMarker.new()
	marker_a.marker_id = "wander_a"
	marker_a.position = Vector2(220.0, 200.0)
	room.add_child(marker_a)

	var enemy : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/overworld_enemy.tscn",
		"enemy_dummy", Vector2(300.0, 200.0), {
			"actor_id": "dummy",
			"encounter": "dummy",
			"chase": false,
		}, true)
	_check(enemy != null, "overworld_enemy.tscn should instantiate as OverworldEnemy")
	if enemy == null:
		await _dispose_room(room)
		return
	room.add_child(enemy)
	await _ticks(2)

	_check(enemy is ChaserEnemy, "enemy scene should use the ChaserEnemy alias class")
	_check(enemy.is_in_group(Char.GroupName) and enemy.is_in_group(OverworldEnemy.EnemyGroupName),
		"enemy should register as a Char and in the overworld_enemy group")
	_check(not enemy.block_enabled and not enemy.interact_enabled and enemy.char_id == -1,
		"enemy bodies should not block player movement or be Confirm-interactable")
	_check(enemy.get_actor_def() != null and enemy.get_actor_def().id == OverworldActors.DUMMY,
		"enemy should use the imported dummy actor definition")
	_check(enemy.get_actor_def().body_size == Vector2(27.0, 45.0)
		and enemy.get_actor_def().hitbox_offset == Vector2(0.0, 25.0)
		and enemy.get_actor_def().hitbox_size == Vector2(19.0, 14.0),
		"dummy actor should keep Kristal's 27x45 body / (0,25) 19x14 hitbox")
	_check(enemy.get_world_body_rect().is_equal_approx(Rect2(286.5, 180.0, 19.0, 14.0)),
		"dummy hitbox should be feet-anchored at the actor position (got %s)" % str(enemy.get_world_body_rect()))
	_check(enemy.sprite() != null and enemy.sprite().sprite_frames != null
		and enemy.sprite().sprite_frames.has_animation("idle")
		and enemy.sprite().sprite_frames.has_animation("hurt")
		and enemy.sprite().sprite_frames.has_animation("alerted")
		and enemy.sprite().sprite_frames.has_animation("chasing"),
		"dummy actor should expose idle/hurt/alerted/chasing animations")
	_check(enemy.sprite().animation == &"idle", "enemy should rest on the idle animation")
	_check(enemy.get_encounter_id() == EncounterService.DummyEncounterId,
		"enemy.encounter='dummy' should resolve to encounter 1")
	_check(enemy.z_index == 2000 + roundi(enemy.global_position.y),
		"enemy should depth-sort with z = 2000 + y")
	_check(not enemy._touches_player(player), "enemy far from the player should not touch it")

	# Path movement: line, open-end reverse, closed wrap and ellipse shape.
	enemy.path_points = PackedVector2Array([Vector2(100.0, 100.0), Vector2(200.0, 100.0)])
	enemy.speed = 6.0
	enemy.progress = 0.0
	enemy.reverse_progress = false
	enemy.path_closed = false
	enemy.snap_to_path()
	_check(enemy.global_position.is_equal_approx(Vector2(100.0, 100.0)),
		"path progress 0 should snap to the first waypoint")
	enemy.step(1.0 / 30.0)
	_check(_approx(enemy.global_position.x, 103.0, 0.01)
		and _approx(enemy.progress, 0.03, 0.001),
		"path speed 6 (Kristal) should move 3 world px per reference tick (got %s, %.3f)"
			% [str(enemy.global_position), enemy.progress])
	enemy.progress = 0.99
	enemy.snap_to_path()
	enemy.step(1.0 / 30.0)
	_check(_approx(enemy.progress, 1.0, 0.001) and enemy.reverse_progress,
		"open path should clamp at progress 1 and reverse at the end")
	enemy.path_closed = true
	enemy.progress = 0.98
	enemy.reverse_progress = false
	enemy.snap_to_path()
	enemy.step(1.0 / 30.0)
	_check(enemy.progress >= 0.0 and enemy.progress < 1.0,
		"closed path should wrap progress modulo 1")

	enemy.path_points = PackedVector2Array()
	enemy.path_shape = "ellipse"
	enemy.ellipse_center = Vector2(320.0, 200.0)
	enemy.ellipse_radii = Vector2(50.0, 20.0)
	enemy.progress = 0.0
	enemy.snap_to_path()
	_check(enemy.global_position.is_equal_approx(Vector2(370.0, 200.0)),
		"ellipse path progress 0 should be at centre + (rx,0)")
	enemy.progress = 0.25
	enemy.snap_to_path()
	_check(enemy.global_position.is_equal_approx(Vector2(320.0, 220.0)),
		"ellipse path progress 0.25 should be at centre + (0,ry)")

	# Swing pacing.
	enemy.path_shape = "line"
	enemy.global_position = Vector2(300.0, 200.0)
	enemy.spawn_x = 300.0
	enemy.spawn_y = 200.0
	enemy.pace_type = "horizontalswing"
	enemy.swing_length = 200.0
	enemy.swing_divisor = 24.0
	enemy.pace_timer = 0.0
	enemy.pace_movement(0.0)
	_check(_approx(enemy.global_position.x, 300.0, 0.01),
		"horizontalswing at sin=0 should sit at the midpoint/spawn_x (got %.2f)" % enemy.global_position.x)
	enemy.pace_movement(24.0 * PI * 0.5)
	_check(_approx(enemy.global_position.x, 400.0, 0.01)
		and _approx(enemy.global_position.y, 200.0, 0.01),
		"horizontalswing at sin=1 should reach spawn_x + length/2 (got %s)" % str(enemy.global_position))
	enemy.pace_type = "verticalswing"
	enemy.global_position = Vector2(300.0, 200.0)
	enemy.spawn_x = 300.0
	enemy.spawn_y = 200.0
	enemy.pace_timer = 0.0
	enemy.pace_movement(24.0 * PI * 0.5)
	_check(_approx(enemy.global_position.y, 300.0, 0.01),
		"verticalswing at sin=1 should reach spawn_y + length/2 (got %.2f)" % enemy.global_position.y)

	# Wander pacing between a RoomMarker and the spawn point.
	enemy.global_position = Vector2(300.0, 200.0)
	enemy.spawn_x = 300.0
	enemy.spawn_y = 200.0
	enemy.pace_type = "wander"
	enemy.pace_marker = PackedStringArray(["wander_a"])
	enemy.pace_interval = 1.0
	enemy.pace_speed = 4.0
	enemy.pace_return = true
	enemy.pace_timer = 0.0
	enemy.pace_index = 0
	enemy.wandering = false
	enemy.return_to_spawn = false
	enemy.pace_movement(1.0)
	_check(enemy._pace_has_target and enemy.wandering and enemy.return_to_spawn,
		"wander should start walking toward the first marker and schedule a return")
	for _i : int in 80:
		enemy.pace_movement(1.0)
		if not enemy._pace_has_target:
			break
	_check(enemy.global_position.is_equal_approx(Vector2(220.0, 200.0))
		and _approx(enemy.pace_timer, 0.0),
		"wander should arrive at marker wander_a and reset pace_timer (got %s)" % str(enemy.global_position))
	enemy.pace_movement(1.0)
	_check(enemy._pace_has_target and enemy.return_to_spawn,
		"after reaching the marker, wander should walk back to spawn")
	for _i : int in 100:
		enemy.pace_movement(1.0)
		if not enemy._pace_has_target:
			break
	_check(enemy.global_position.is_equal_approx(Vector2(300.0, 200.0)),
		"wander should return to its spawn position (got %s)" % str(enemy.global_position))

	await _dispose_room(room)


# ---------------------------------------------------------------------------------------
# Sight / alert / chase
# ---------------------------------------------------------------------------------------

func _check_chase_and_alert() -> void:
	var ctx : Dictionary = await _build_room("encounter_chase_room")
	var room : OverworldRoom = ctx["room"] as OverworldRoom
	var player : CharPlayer = ctx["player"] as CharPlayer
	player.global_position = Vector2(100.0, 200.0)
	player.reset_movement_state()

	var enemy : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/chaser_enemy.tscn",
		"chaser", Vector2(260.0, 200.0), {
			"chase": true,
			"chase_dist": 200.0,
			"chase_speed": 9.0,
			"chase_type": "linear",
		}, true)
	_check(enemy != null, "chaser_enemy.tscn should instantiate")
	if enemy == null:
		await _dispose_room(room)
		return
	room.add_child(enemy)
	await _ticks(2)

	# Sight blocked by a solid Interactable in between.
	var blocker : Interactable = Interactable.new()
	blocker.name = "SightBlocker"
	blocker.solid = true
	blocker.interact_size = Vector2(24.0, 24.0)
	var from_center : Vector2 = enemy.get_world_body_rect().get_center()
	var to_center : Vector2 = player.get_world_body_rect().get_center()
	blocker.position = from_center.lerp(to_center, 0.5)
	room.add_child(blocker)
	await _ticks(1)
	enemy.step(1.0 / 30.0)
	_check(enemy.alert_timer <= 0.0 and not enemy.chasing,
		"enemy should not notice the player through a solid obstacle")
	blocker.queue_free()
	await _ticks(2)

	# Within chase_dist with clear sight -> alert bubble, then chase after the alert timer.
	var horn_before : int = _boot.audio.sfx_count(DUMMY_HORN_PATH)
	enemy.step(1.0 / 30.0)
	_check(enemy.alert_timer > 0.0 and enemy.alert_icon != null,
		"enemy in chase range should enter the alert state with a bubble")
	_check(enemy._state_animation == "alerted" and enemy.sprite().animation == &"alerted",
		"alert state should show the alerted animation")
	_check(enemy._path_suspended and not enemy.chasing,
		"alert state should suspend path/pacing and wait before chasing")
	for _i : int in 25:
		enemy.step(1.0 / 30.0)
		if enemy.chasing:
			break
	_check(enemy.chasing and enemy.alert_timer <= 0.0 and not enemy.noclip,
		"alert timer completion should start chasing with collisions enabled")
	_check(enemy.sprite().animation == &"chasing", "chasing state should show the chasing animation")
	var x_before : float = enemy.global_position.x
	for _i : int in 6:
		enemy.step(1.0 / 30.0)
	_check(enemy.global_position.x < x_before,
		"chasing enemy should move toward the player (x %.2f -> %.2f)" % [x_before, enemy.global_position.x])

	# A non-chasing enemy stays idle even inside chase range.
	var passive : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/overworld_enemy.tscn",
		"passive", Vector2(150.0, 200.0), {
			"chase": false,
			"chase_dist": 200.0,
		}, true)
	room.add_child(passive)
	await _ticks(1)
	passive.step(1.0 / 30.0)
	_check(passive.alert_timer <= 0.0 and not passive.chasing,
		"chase=false enemy should not alert or chase")

	# A manual alert call also fires the completion callback after its duration.
	var callback_hit : Array[bool] = [false]
	passive.alert(0.1, {"callback": func() -> void: callback_hit[0] = true, "play_sound": false})
	_check(passive.alert_timer > 0.0 and passive.alert_icon != null,
		"manual alert should create a timer and bubble")
	passive.step(0.12)
	_check(passive.alert_timer <= 0.0 and callback_hit[0],
		"manual alert callback should run when its timer expires")

	await _dispose_room(room)


# ---------------------------------------------------------------------------------------
# Group defeat / persistent once / contact launch
# ---------------------------------------------------------------------------------------

func _check_group_and_once() -> void:
	var ctx : Dictionary = await _build_room("encounter_group_room")
	var room : OverworldRoom = ctx["room"] as OverworldRoom
	var player : CharPlayer = ctx["player"] as CharPlayer
	player.global_position = Vector2(100.0, 200.0)
	player.reset_movement_state()

	OverworldBridge.flag_erase("overworld_enemy:encounter_group_room:group_a:dont_load")
	OverworldBridge.flag_erase("overworld_enemy:encounter_group_room:group_b:dont_load")
	OverworldBridge.flag_erase("overworld_enemy:encounter_group_room:other_enemy:dont_load")

	var group_a : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/overworld_enemy.tscn",
		"group_a", Vector2(300.0, 200.0), {
			"group_id": "grp",
			"once": true,
			"remove_on_encounter": true,
			"chase": false,
			"encounter_id": EncounterService.DummyEncounterId,
		}, true)
	var group_b : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/overworld_enemy.tscn",
		"group_b", Vector2(340.0, 200.0), {
			"group_id": "grp",
			"once": true,
			"remove_on_encounter": true,
			"chase": false,
		}, true)
	var other : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/overworld_enemy.tscn",
		"other_enemy", Vector2(380.0, 200.0), {
			"group_id": "other",
			"once": true,
			"remove_on_encounter": true,
			"chase": false,
		}, true)
	_check(group_a != null and group_b != null and other != null, "group test enemies should instantiate")
	if group_a == null or group_b == null or other == null:
		await _dispose_room(room)
		return
	room.add_child(group_a)
	room.add_child(group_b)
	room.add_child(other)
	await _ticks(2)

	var grouped : Array[OverworldEnemy] = group_a.get_grouped_enemies(true)
	_check(grouped.size() == 2 and grouped.has(group_a) and grouped.has(group_b),
		"get_grouped_enemies(true) should return only same-group enemies in this room")
	_check(group_a.get_grouped_enemies(false).size() == 1 and group_a.get_grouped_enemies(false)[0] == group_b,
		"get_grouped_enemies(false) should exclude self")
	_check(group_a.encountered == false and group_a.is_active(),
		"enemy should be active before contact")

	# Trigger the contact sequence manually; contact starts the encounter. Temporarily detach the
	# World scene-change listener so this group-only scenario can inspect the request without
	# leaving the synthetic room.
	var encounters : EncounterService = _boot.encounters
	var world_callable : Callable = Callable(_boot.world, "_on_battle_requested")
	var world_was_connected : bool = encounters.battle_requested.is_connected(world_callable)
	if world_was_connected:
		encounters.battle_requested.disconnect(world_callable)
	group_a.on_collide(player)
	_check(group_a.encountered and _boot.world.encountering_enemy and not player.moveable_encounter,
		"on_collide should mark encountered, set world.encountering_enemy and lock the player")
	_check(group_a.sprite().animation == &"hurt",
		"contact should show the hurt pose/animation")
	var horn_count : int = _boot.audio.sfx_count(DUMMY_HORN_PATH)
	_check(horn_count >= 2 or _boot.audio.has_sound(DUMMY_HORN_PATH),
		"contact sequence should use the tensionhorn sound")
	for _i : int in 25:
		group_a.step(1.0 / 30.0)
		if group_a._contact_stage >= 3:
			break
	_check(group_a._contact_stage >= 3, "contact timer should launch the encounter after 20 reference ticks")
	_check(not _boot.world.encountering_enemy, "launching the encounter should clear world.encountering_enemy")
	_check(group_a.visible == false and group_b.visible == false,
		"encounter start should hide the whole enemy group")
	_check(group_b.encountered, "grouped enemies should be marked encountered on encounter start")
	# Kristal replaces the old UT "!"/blackout/soul animation with Battle's own entry transition.
	_check(_boot.world.ui_layer.get_node_or_null("EncounterAnim") == null,
		"Kristal-style encounter start should not spawn the legacy UT EncounterAnim")
	_check(encounters.pending_encounter_id == EncounterService.DummyEncounterId
		and encounters.pending_battle_entry_enabled,
		"contact should request the battle directly with its entry positions")
	_check(not player.moveable_encounter,
		"the player should stay locked until the preserved room returns from battle")

	# Simulate Battle_End notification: group members are removed, other group stays, once flags set.
	_boot.encounters.notify_battle_ended(false)
	await _ticks(3)
	_check(not is_instance_valid(group_a) or group_a.is_queued_for_deletion(),
		"primary group enemy should be removed after battle end")
	_check(not is_instance_valid(group_b) or group_b.is_queued_for_deletion(),
		"same-group enemy should be removed after battle end")
	_check(is_instance_valid(other) and not other.is_queued_for_deletion(),
		"enemy in another group should not be removed")
	_check(bool(OverworldBridge.flag_get("overworld_enemy:encounter_group_room:group_a:dont_load", false))
		and bool(OverworldBridge.flag_get("overworld_enemy:encounter_group_room:group_b:dont_load", false)),
		"once enemies should persist dont_load flags after battle end")

	# Clear the synthetic battle request and restore the World listener for the real demo flow.
	encounters.reset()
	if world_was_connected and not encounters.battle_requested.is_connected(world_callable):
		encounters.battle_requested.connect(world_callable)

	# A once-flagged enemy does not respawn on reload of a same-named room.
	if is_instance_valid(other):
		other.queue_free()
	await _ticks(2)
	current_scene = null
	room.queue_free()
	await _ticks(4)
	var room2 : OverworldRoom = OverworldRoom.new()
	room2.name = "encounter_group_room"
	room2.room_name = "encounter_group_room"
	room2.room_size = Vector2(640.0, 480.0)
	var player2 : CharPlayer = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	player2.name = "char_player"
	player2.position = Vector2(100.0, 200.0)
	room2.add_child(player2)
	root.add_child(room2)
	current_scene = room2
	await _ticks(4)
	var respawn : OverworldEnemy = _make_enemy("res://src/engine/overworld/scenes/overworld_enemy.tscn",
		"group_a", Vector2(300.0, 200.0), {"group_id": "grp", "once": true, "chase": false}, true)
	room2.add_child(respawn)
	await _ticks(4)
	_check(not is_instance_valid(respawn) or respawn.is_queued_for_deletion(),
		"once-flagged enemy should not respawn when the room reloads")
	await _dispose_room(room2)


# ---------------------------------------------------------------------------------------
# Real demo room -> direct Kristal battle TRANSITION/INTRO -> return to preserved room
# ---------------------------------------------------------------------------------------

func _check_demo_room_battle_flow() -> void:
	OverworldBridge.flag_erase("overworld_enemy:room_dark_demo:dummy_enemy:dont_load")
	_boot.party.reset()
	_boot.save.reset()
	var scene : MapRoom = await _change_room(ROOM_MAIN)
	var room : OverworldRoom = scene as OverworldRoom
	_check(room != null and room.room_name == "room_dark_demo", "demo room should load for encounter test")
	if room == null:
		return
	var enemy : OverworldEnemy = room.get_node_or_null("dummy_enemy") as OverworldEnemy
	_check(enemy != null, "demo room should contain the dummy_overworld enemy")
	if enemy == null:
		return
	_check(enemy.once and not enemy.chase and enemy.get_encounter_id() == EncounterService.DummyEncounterId,
		"demo enemy should be a once-only stationary dummy using encounter 1")
	var player : CharPlayer = room.find_follow_target() as CharPlayer
	_check(player != null, "demo room should have a player for the encounter")
	if player == null:
		return

	# Force contact by placing the player on the enemy (also proves non-blocking overlap). Reset
	# the enemy's onset state so the test is independent from any earlier physics frame.
	var contact_position : Vector2 = enemy.global_position + Vector2(0.0, -2.0)
	player.global_position = contact_position
	player.set_facing(Dir.Right)
	player.reset_movement_state()
	_boot.world.camera.snap_to_target()
	await _ticks(2)
	_check(enemy.encountered and _boot.world.encountering_enemy,
		"walking into the demo enemy should start the contact sequence")
	_check(not player.can_move(), "contact sequence should lock the player until battle entry")
	for _i : int in 80:
		await _ticks(1)
		if enemy._contact_stage >= 3:
			break
	_check(enemy._contact_stage >= 3, "contact sequence should finish after 20 reference ticks")
	_check(_boot.world.ui_layer.get_node_or_null("EncounterAnim") == null,
		"demo enemy encounter should not play the legacy UT EncounterAnim")
	_check(enemy.visible == false, "enemy should be hidden during its encounter")
	var battle : Battle = null
	for _i : int in 180:
		await _ticks(1)
		if current_scene is MapRoom and (current_scene as MapRoom).room_name == "room_battle":
			battle = current_scene.get_node_or_null("battle") as Battle
			if battle != null:
				break
	_check(battle != null and battle.encounter_id == EncounterService.DummyEncounterId,
		"contact should load the battle directly with encounter id 1")
	if battle == null:
		return
	_check(battle.entry_animation_requested and battle.transitioned
		and battle.party_beginning_positions.size() == 3,
		"overworld encounters should hand off party/enemy start positions to the battle entry animation")
	_check(battle.entry_has_enemy_position and battle.enemy_number == 1
		and battle.enemy_for_menu_choice(0) is BattleEnemyDummy,
		"the overworld dummy encounter should spawn the battle Dummy enemy at the world enemy position")
	_check(battle.menu_dialog == LangService.translate("battle.encounter.dummy"),
		"battle should show the dummy encounter text (got '%s')" % battle.menu_dialog)
	_check(_boot.player.is_in_battle, "battle should mark PlayerService in battle")

	# End the battle and verify the preserved overworld room comes back with the enemy removed.
	_check(battle.end_battle(false), "Battle.end_battle should accept the return to the preserved room")
	var restored_room : OverworldRoom = null
	for _i : int in 180:
		await _ticks(1)
		var current : Node = current_scene
		if current is OverworldRoom and (current as OverworldRoom).room_name == "room_dark_demo":
			restored_room = current as OverworldRoom
			break
	_check(restored_room == room, "battle return should reattach the same preserved demo room")
	if restored_room == null:
		return
	await _ticks(4)
	_check(restored_room.get_node_or_null("dummy_enemy") == null,
		"encountered demo enemy should be removed after the battle")
	_check(bool(OverworldBridge.flag_get("overworld_enemy:room_dark_demo:dummy_enemy:dont_load", false)),
		"once demo enemy should write its persistent dont_load flag after battle")
	var restored_player : CharPlayer = restored_room.find_follow_target() as CharPlayer
	_check(restored_player != null and restored_player.can_move(),
		"player should regain control in the restored overworld room")
	if restored_player != null:
		_check(restored_player.global_position.is_equal_approx(contact_position)
			and restored_player.moveable_encounter and not _boot.player.is_in_battle,
			"battle return should restore the player at the encounter spot and clear encounter locks")
	_check(not _boot.world.encountering_enemy and not _boot.player.is_in_battle,
		"returning from the battle should clear encountering_enemy and battle-active state")
	var temp : SaveZone = _boot.save.temp_general
	_check(not temp.has(Flags.TempBattleRoomReturn) and not temp.has(Flags.TempBattlePlayerX)
		and not temp.has(Flags.TempBattlePlayerY) and not temp.has(Flags.TempBattlePlayerDir),
		"battle-return temporary flags should be consumed after restoring the room (remaining: %s, room=%s)" % [
			str(temp.data.keys()), restored_room.room_name])
