extends SceneTree
## Acceptance checks for the reverse battle exit animation (TransitionOut):
## 10-tick reverse TRANSITION: party/enemy slide back to their entry starts with ExitAfterImage
## ghosts while the battle background fades from alpha 1 back to the frozen overworld snapshot.
## Member sprite textures/animations are deliberately NOT changed or advanced during the exit.
##
## Run: godot --headless --path . --script res://tools/verify_battle_exit_animation.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_exit_animation] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()
	DrBattlePartySprite.clear_cache()

	await _check_reverse_exit_with_world_snapshot()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_exit_animation] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_exit_animation] FAIL: " + failure)
	print("[verify_battle_exit_animation] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _approx_vec(actual : Vector2, expected : Vector2, tolerance : float = 0.01) -> bool:
	return _approx(actual.x, expected.x, tolerance) and _approx(actual.y, expected.y, tolerance)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _ghosts_named(battle : Battle, prefix : String) -> Array[DrBattleAfterImage]:
	var result : Array[DrBattleAfterImage] = []
	for child : Node in battle.get_children():
		if child is DrBattleAfterImage and String(child.name).begins_with(prefix):
			result.append(child as DrBattleAfterImage)
	return result


func _check_reverse_exit_with_world_snapshot() -> void:
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.encounters.battle_return_scene = ""
	var starts : Array[Vector2] = [Vector2(480.0, 356.0), Vector2(430.0, 362.0), Vector2(380.0, 368.0)]
	var enemy_start : Vector2 = Vector2(470.0, 360.0)
	var snapshot_image : Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	snapshot_image.fill(Color(0.1, 0.3, 0.7, 1.0))
	var snapshot_texture : ImageTexture = ImageTexture.create_from_image(snapshot_image)

	var battle : Battle = Battle.new()
	battle.name = "VerifyBattleExit"
	battle.entry_animation_requested = true
	battle.entry_party_positions = starts.duplicate()
	battle.entry_enemy_position = enemy_start
	battle.entry_has_enemy_position = true
	battle.entry_world_snapshot = snapshot_texture
	battle.set_process(false)
	root.add_child(battle)
	battle.background.auto_update = false
	battle.ui.auto_update = false
	for sprite : DrBattlePartySprite in battle.party_sprites:
		sprite.auto_update = false

	# Complete the normal entry animation first (TRANSITION 10 + INTRO 13) and reach Menu.
	for _i : int in range(10):
		battle._process(TICK)
		battle.background.step(TICK)
	for _i : int in range(13):
		battle._process(TICK)
	_check(battle.state == BattleState.Menu and _approx(battle.background.alpha, 1.0)
		and battle.party_sprites[0].anim_name == "idle",
		"precondition: entry animation should finish with opaque background and idle party")
	_check(battle.get_node_or_null("ExitWorldSnapshot") == null,
		"exit snapshot node should not exist before the exit animation")

	var ended_events : Array[bool] = []
	var on_ended : Callable = func(won : bool) -> void: ended_events.append(won)
	battle.battle_ended.connect(on_ended)
	var fader : Fader = _boot.world.fader
	fader.alpha = 0.5
	var first_sprite : DrBattlePartySprite = battle.party_sprites[0]
	var texture_before_exit : Texture2D = first_sprite.current_texture
	var anim_before_exit : String = first_sprite.anim_name
	var frame_before_exit : int = first_sprite.frame_index
	_check(texture_before_exit != null and anim_before_exit == "idle",
		"precondition: party sprite has a visible idle texture before exit")

	# End battle -> reverse TRANSITION starts immediately, freezing member sprites.
	_check(battle.end_battle(true), "end_battle should start the reverse exit animation")
	_check(battle.state == BattleState.TransitionOut and not battle._ended,
		"end_battle should enter TransitionOut without ending immediately")
	_check(_approx(battle.transition_out_timer, 0.0) and battle.exit_afterimage_count == 0,
		"TransitionOut should start its reverse-slide timers at zero")
	_check(not battle.end_battle(true), "a second end_battle call during exit should be rejected")
	_check(not battle.ui.shown and _approx(battle.ui.position.y, DrBattleUiTheme.UI_HIDDEN_Y),
		"battle UI should stay hidden during the exit animation")
	_check(battle.encounter_text == null or battle.encounter_text.is_empty(),
		"result text should be cleared when the exit animation starts")
	_check(battle.darkener == null or not battle.darkener.darken,
		"battle darkener should stay cleared during exit")
	_check(first_sprite.anim_name == anim_before_exit
		and first_sprite.current_texture == texture_before_exit
		and first_sprite.frame_index == frame_before_exit,
		"entering exit must not change or reset the member sprite texture/animation")
	# Manual time step during TransitionOut is ignored: texture and frame stay frozen.
	first_sprite.step(1.0 / 15.0)
	_check(first_sprite.anim_name == anim_before_exit
		and first_sprite.current_texture == texture_before_exit
		and first_sprite.frame_index == frame_before_exit,
		"member sprite frames must stay frozen throughout TransitionOut")

	var exit_snapshot : DrBattleEntryWorldSnapshot = battle.get_node_or_null("ExitWorldSnapshot") as DrBattleEntryWorldSnapshot
	_check(exit_snapshot != null and exit_snapshot.texture == snapshot_texture
		and exit_snapshot.z_index == 50 and exit_snapshot.get_parent() == battle,
		"reverse exit should re-show the frozen overworld snapshot under the battle background")
	_check(battle.background.fading_out and _approx(battle.background.alpha, 1.0),
		"battle background should start fading out behind the snapshot")

	# Tick 1: move 1/10 toward starts, still no exit ghost, background alpha 0.9.
	battle._process(TICK)
	battle.background.step(TICK)
	_check(_approx(battle.transition_out_timer, 1.0)
		and _approx_vec(battle.party_sprites[0].position,
			battle.battler_targets[0].lerp(starts[0], 0.1)),
		"reverse slide should interpolate 1/10 toward the original party start on tick 1")
	_check(_approx(battle.background.alpha, 0.9),
		"battle background alpha should fall to 0.9 on the first reverse transition tick")
	_check(_ghosts_named(battle, "ExitAfterImage").is_empty(),
		"no exit afterimage should spawn on the first reverse transition tick")
	_check(first_sprite.current_texture == texture_before_exit and first_sprite.anim_name == anim_before_exit,
		"party sprite texture should remain unchanged while sliding out")

	# Tick 2: spawn ExitAfterImage ghosts at 1/10 along the reversed path.
	battle._process(TICK)
	battle.background.step(TICK)
	var exit_ghosts : Array[DrBattleAfterImage] = _ghosts_named(battle, "ExitAfterImage")
	_check(exit_ghosts.size() == 3,
		"every party member should leave an exit afterimage at the 1/10 mark")
	if not exit_ghosts.is_empty():
		var ghost : DrBattleAfterImage = exit_ghosts[0]
		var expected_ghost_pos : Vector2 = battle.battler_targets[0].lerp(starts[0], 0.1)
		_check(ghost.alpha == 0.5 and ghost.scale == Vector2(2.0, 2.0)
			and ghost.z_index == 219 and ghost.texture == texture_before_exit,
			"exit afterimage should copy the unchanged member texture at 2x, z=219, alpha 0.5")
		_check(_approx_vec(ghost.position, expected_ghost_pos),
			"exit afterimage should record the 1/10 reversed path position (got %s, expected %s)"
				% [str(ghost.position), str(expected_ghost_pos)])
	_check(_approx(battle.background.alpha, 0.8),
		"battle background alpha should reach 0.8 on the second reverse transition tick")

	# Ticks 3..9 keep sliding, spawning ghosts and fading the background.
	for _i : int in range(7):
		battle._process(TICK)
		battle.background.step(TICK)
	_check(_approx(battle.transition_out_timer, 9.0)
		and _approx(battle.background.alpha, 0.1)
		and battle.exit_afterimage_count == 8,
		"reverse TRANSITION should last 10 ticks with 9 afterimage steps")
	_check(_approx_vec(battle.party_sprites[0].position,
		battle.battler_targets[0].lerp(starts[0], 0.9)),
		"party sprites should be 9/10 toward their original starts before the last tick")
	var enemy : BattleEnemy = battle.enemy_at(1)
	var enemy_target_start : Vector2 = Vector2(550.0, 200.0).lerp(enemy_start, 0.9)
	_check(enemy != null and _approx_vec(enemy.position, enemy_target_start),
		"enemy should slide back toward its entry start during reverse TRANSITION")
	var exit_snapshot_before_last : DrBattleEntryWorldSnapshot = battle.get_node_or_null("ExitWorldSnapshot") as DrBattleEntryWorldSnapshot
	_check(exit_snapshot_before_last != null and not exit_snapshot_before_last.is_queued_for_deletion(),
		"overworld snapshot should stay visible until reverse transition finishes")
	_check(not battle._ended and ended_events.is_empty(),
		"battle should not end before the reverse transition completes")
	_check(first_sprite.current_texture == texture_before_exit and first_sprite.anim_name == anim_before_exit
		and first_sprite.frame_index == frame_before_exit,
		"member sprite texture/animation should still be unchanged at 9/10 of the exit")

	# Tick 10: slide finishes, battle returns, animation state cleans up.
	battle._process(TICK)
	battle.background.step(TICK)
	_check(_approx(battle.transition_out_timer, 10.0) and battle.exit_afterimage_count == 9,
		"10th reverse tick should finish the slide and emit all 9 afterimage steps")
	_check(_ghosts_named(battle, "ExitAfterImage").size() == 27,
		"3 party members x 9 exit afterimage steps should be spawned")
	for i : int in range(battle.party_sprites.size()):
		_check(battle.party_sprites[i].position == starts[i],
			"party sprite %d should reach its original overworld start position" % i)
	_check(enemy != null and _approx_vec(enemy.position, enemy_start),
		"enemy should reach its captured overworld start position")
	_check(battle._ended and ended_events == [true],
		"reverse exit should finish and emit battle_ended(true)")
	_check(not battle._exit_animation_started, "exit animation flag should clear after the return")
	_check(first_sprite.current_texture == texture_before_exit and first_sprite.anim_name == anim_before_exit
		and first_sprite.frame_index == frame_before_exit,
		"member sprite texture/animation should remain unchanged through the entire exit")
	_check(_approx(battle.background.alpha, 0.0) and battle.background.is_queued_for_deletion(),
		"battle background should finish fading to alpha 0 and remove itself")
	_check(battle._exit_world_snapshot_node == null and exit_snapshot_before_last.is_queued_for_deletion(),
		"exit snapshot should be cleared when the battle finishes without a return room")
	_check(_approx(fader.alpha, 0.0),
		"finishing the reverse exit should leave the world fader transparent (no black flash)")
	await _free_battle(battle)


func _free_battle(battle : Battle) -> void:
	if battle != null and is_instance_valid(battle):
		battle.queue_free()
	await _ticks(2)


func _cleanup() -> void:
	for child : Node in root.get_children():
		if child is Battle:
			child.queue_free()
	await _ticks(2)
	if _boot != null:
		if _boot.audio != null:
			_boot.audio.release()
		if _boot.party != null:
			_boot.party.reset()
		if _boot.dialog != null:
			_boot.dialog.clear()
		if _boot.encounters != null:
			_boot.encounters.reset()
