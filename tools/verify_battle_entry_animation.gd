extends SceneTree
## Acceptance checks for the Kristal battle entry animation (TRANSITION -> INTRO -> ACTIONSELECT):
## party/enemy slide-in from their overworld screen positions with AfterImage ghosts over 10
## reference ticks, the 13-tick battle/intro weapon-draw pose with impact/weaponpull_fast, then the
## return to battle/idle and the slide-in of the BattleUI/DrBattleFlow.
##
## Run: godot --headless --path . --script res://tools/verify_battle_entry_animation.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_entry_animation] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()
	DrBattlePartySprite.clear_cache()

	_check_assets()
	_check_camera_reset_applies_immediately()
	await _check_entry_with_world_positions()
	await _check_entry_offscreen_enemy()
	await _check_offscreen_fallback_without_capture()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_entry_animation] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_entry_animation] FAIL: " + failure)
	print("[verify_battle_entry_animation] %d of %d checks failed" % [_failures.size(), _checks])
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


func _ghosts(battle : Battle) -> Array[DrBattleAfterImage]:
	var result : Array[DrBattleAfterImage] = []
	for child : Node in battle.get_children():
		if child is DrBattleAfterImage:
			result.append(child as DrBattleAfterImage)
	return result


func _new_entry_battle(party_starts : Array[Vector2], enemy_start : Vector2,
		has_enemy_start : bool, snapshot : Texture2D = null) -> Battle:
	_boot.party.reset()
	_boot.dialog.clear()
	var battle : Battle = Battle.new()
	battle.name = "VerifyBattleEntry"
	battle.entry_animation_requested = true
	battle.entry_party_positions = party_starts.duplicate()
	battle.entry_enemy_position = enemy_start
	battle.entry_has_enemy_position = has_enemy_start
	battle.entry_world_snapshot = snapshot
	battle.set_process(false)
	root.add_child(battle)
	return battle


func _check_assets() -> void:
	for sound_name : String in ["impact", "weaponpull_fast"]:
		var path : String = DrBattleAssets.sound_path(sound_name)
		_check(not path.is_empty() and ResourceLoader.exists(path),
			"battle intro sound should be imported: " + sound_name)
		if not path.is_empty() and ResourceLoader.exists(path):
			_check(load(path) is AudioStream, "battle intro sound should load as AudioStream: " + sound_name)
	var kris_sprite : DrBattlePartySprite = DrBattlePartySprite.new()
	var kris : BattlePartyMember = BattlePartyMember.create("kris_dark", false, _boot)
	var susie : BattlePartyMember = BattlePartyMember.create("susie_dark", false, _boot)
	kris_sprite.member = kris
	kris_sprite.play_animation("transition", true)
	_check(kris_sprite.anim_name == "transition" and kris_sprite.anim_frames.size() == 3,
		"Kris transition should use the 3-frame sword_jump_down animation")
	_check(kris_sprite.get_frame_draw_rect().size.x > 0.0
		and DrBattlePartySprite.battle_anim_offset_for(kris, "transition") == Vector2(-19.0, -5.0),
		"Kris transition should use the sword_jump_down offset")
	kris_sprite.member = susie
	kris_sprite.play_animation("intro", true)
	_check(kris_sprite.anim_name == "intro" and kris_sprite.anim_frames.size() == 6,
		"Susie intro should use the 6-frame battle/attack animation")
	kris_sprite.free()


func _check_camera_reset_applies_immediately() -> void:
	# The overworld camera is 2x; entering battle resets it to 1x. The reset must update the
	# Camera2D transform immediately so the first battle frame is not zoomed in.
	var camera : UtCamera = _boot.world.camera
	camera.view_scale_x = 2.0
	camera.view_scale_y = 2.0
	camera.snap_to_target()
	_check(camera.zoom == Vector2(2.0, 2.0), "precondition: overworld camera should be zoomed 2x")
	camera.reset()
	_check(camera.zoom == Vector2.ONE and camera.rotation == 0.0
		and camera.global_position == Vector2.ZERO,
		"camera.reset() should apply 1x zoom and origin immediately (no one-frame zoom-in)")
	camera.set_centre(Vector2(320.0, 240.0))
	_check(camera.zoom == Vector2.ONE and camera.global_position == Vector2(320.0, 240.0),
		"battle room camera should be 1x at the 640x480 room centre on its first frame")
	camera.reset()


func _check_entry_with_world_positions() -> void:
	var starts : Array[Vector2] = [Vector2(480.0, 356.0), Vector2(430.0, 362.0), Vector2(380.0, 368.0)]
	var snapshot_image : Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	snapshot_image.fill(Color(0.1, 0.3, 0.7, 1.0))
	var snapshot_texture : ImageTexture = ImageTexture.create_from_image(snapshot_image)
	var battle : Battle = _new_entry_battle(starts, Vector2(470.0, 360.0), true, snapshot_texture)
	var snapshot_node : DrBattleEntryWorldSnapshot = battle.get_node_or_null("EntryWorldSnapshot") as DrBattleEntryWorldSnapshot
	# Creation does not run the action menu yet.
	_check(battle.state == BattleState.Transition and battle.transitioned,
		"entry battle should start in TRANSITION")
	_check(battle.transition_timer == 0.0 and battle.intro_timer == 0.0 and battle.afterimage_count == 0,
		"TRANSITION should start its reference timers at zero")
	_check(battle.party_beginning_positions == starts,
		"party start positions should come from the captured overworld screen positions")
	_check(battle.battler_targets == [Vector2(103.0, 126.0), Vector2(111.0, 218.0), Vector2(105.0, 302.0)],
		"party target positions should use the Kristal battle layout (default non-ch1 Ralsei at 105,302)")
	_check(battle.entry_has_enemy_position and battle.enemy_number == 1,
		"entry battle should spawn the dummy enemy")
	var enemy : BattleEnemy = battle.enemy_at(1)
	_check(enemy != null and _approx_vec(enemy.position, Vector2(470.0, 360.0)),
		"world enemy battler should start at its overworld screen position")
	_check(not battle.ui.shown and _approx(battle.ui.position.y, 480.0),
		"BattleUI should stay hidden during TRANSITION")
	_check(not battle.board.visible and not battle.is_soul_visible,
		"board and soul should stay hidden during TRANSITION")
	_check(not battle.dr_flow.owns_menu(), "action flow should not own the menu during TRANSITION")
	# Overworld freeze-frame sits below DrBattleBackground: the background's black overlay then
	# dims the overworld while its grid alpha rises (Kristal BattleBackground fade-in).
	_check(snapshot_node != null and snapshot_node.texture == snapshot_texture
		and snapshot_node.z_index == 50 and snapshot_node.get_parent() == battle,
		"entry should show the captured overworld frame under the battle background")
	_check(battle.background.z_index == 100 and _approx(battle.background.alpha, 0.0),
		"battle background should start transparent over the frozen overworld")
	_check(not battle.ui.shown and not battle.encounter_text.visible
		and not battle.tension_bar.shown,
		"battle UI elements should remain hidden before the intro finishes")
	for i : int in range(battle.party_sprites.size()):
		var sprite : DrBattlePartySprite = battle.party_sprites[i]
		_check(sprite.position == starts[i] and sprite.anim_name == "transition",
			"party sprite %d should start at its slide-in position with the transition clip" % i)

	# Tick 1: move 1/10 along the path; no ghosts yet (afterimage_count < floor(timer) is false).
	battle._process(TICK)
	battle.background.step(TICK)
	_check(battle.state == BattleState.Transition and _approx(battle.transition_timer, 1.0),
		"after 1 tick the battle should still be sliding in")
	_check(_approx_vec(battle.party_sprites[0].position, starts[0].lerp(Vector2(103.0, 126.0), 0.1)),
		"party sprite should interpolate 1/10 on the first transition tick")
	_check(_approx_vec(enemy.position, Vector2(470.0, 360.0).lerp(Vector2(550.0, 200.0), 0.1)),
		"enemy should interpolate 1/10 on the first transition tick")
	_check(_ghosts(battle).is_empty(), "no afterimage should spawn on the first transition tick")
	# Tick 2: spawns the 1/10 AfterImage ghosts (one per party member, alpha 0.5, 2x scale, z 219).
	battle._process(TICK)
	battle.background.step(TICK)
	var ghosts : Array[DrBattleAfterImage] = _ghosts(battle)
	_check(ghosts.size() == 3, "every party member should leave an afterimage at the 1/10 mark")
	if not ghosts.is_empty():
		var first_ghost : DrBattleAfterImage = ghosts[0]
		_check(first_ghost.alpha == 0.5 and first_ghost.scale == Vector2(2.0, 2.0)
			and first_ghost.z_index == 219 and first_ghost.texture != null,
			"afterimage should copy the sprite frame at 2x, z=219 and alpha 0.5")
		_check(_approx_vec(first_ghost.position, starts[0].lerp(Vector2(103.0, 126.0), 0.1)),
			"afterimage should record the 1/10 position along the party member's path")
		# AfterImage default fade speed is 0.04 per reference tick (alpha 0.5 -> 13 ticks).
		first_ghost.auto_update = false
		first_ghost.step(TICK)
		_check(_approx(first_ghost.alpha, 0.46), "afterimage should fade by 0.04 per reference tick")
		for _i : int in range(12):
			first_ghost.step(TICK)
		_check(first_ghost.alpha == 0.0 and first_ghost.is_queued_for_deletion(),
			"afterimage should remove itself once faded out")

	# Ticks 3..9 keep interpolating while the background brightens over the dimming world.
	for _i : int in range(7):
		battle._process(TICK)
		battle.background.step(TICK)
	_check(battle.state == BattleState.Transition and _approx(battle.transition_timer, 9.0),
		"transition should last 10 reference ticks")
	_check(_approx_vec(battle.party_sprites[0].position, starts[0].lerp(Vector2(103.0, 126.0), 0.9)),
		"party sprite should be at 9/10 before the last transition tick")
	_check(_approx(battle.background.alpha, 0.9),
		"battle background alpha should reach 0.9 on the 9th transition tick")
	_check(snapshot_node != null and not snapshot_node.is_queued_for_deletion(),
		"overworld snapshot should stay visible until the transition finishes")

	# Tick 10: finish the slide, enter INTRO, play the intro clip and reach final positions.
	battle._process(TICK)
	battle.background.step(TICK)
	_check(battle.state == BattleState.Intro and _approx(battle.transition_timer, 10.0),
		"10th transition tick should enter INTRO")
	_check(_approx(battle.background.alpha, 1.0),
		"battle background should be fully opaque after the 10-tick transition")
	_check(snapshot_node == null or snapshot_node.is_queued_for_deletion(),
		"frozen overworld should be freed once the opaque battle background covers it")
	_check(battle.intro_timer == 0.0, "INTRO should start its 13-tick timer at zero")
	_check(battle.afterimage_count == 9, "transition should emit 9 afterimage steps")
	_check(_ghosts(battle).size() == 27, "3 party members x 9 afterimage steps should be spawned")
	for i : int in range(battle.party_sprites.size()):
		var sprite : DrBattlePartySprite = battle.party_sprites[i]
		_check(sprite.position == battle.battler_targets[i] and sprite.anim_name == "intro",
			"party sprite %d should reach its target and play battle/intro on INTRO entry" % i)
	_check(_approx_vec(enemy.position, Vector2(550.0, 200.0)),
		"enemy should reach its target position at the end of TRANSITION")
	_check(not battle.ui.shown and not battle.board.visible,
		"BattleUI/board stay hidden during INTRO")

	# 12 more ticks: still INTRO, then the 13th returns to idle and opens ACTIONSELECT (Menu).
	for _i : int in range(12):
		battle._process(TICK)
	_check(battle.state == BattleState.Intro and _approx(battle.intro_timer, 12.0),
		"INTRO should last 13 reference ticks")
	_check(not battle.ui.shown and not battle.tension_bar.shown,
		"BattleUI and TensionBar should stay hidden throughout INTRO")
	for sprite : DrBattlePartySprite in battle.party_sprites:
		_check(sprite.anim_name == "intro", "party should hold battle/intro during the intro ticks")
	battle._process(TICK)
	_check(battle.state == BattleState.Menu and _approx(battle.intro_timer, 13.0),
		"13th intro tick should enter action select (Menu)")
	for sprite : DrBattlePartySprite in battle.party_sprites:
		_check(sprite.anim_name == "idle", "party should return to battle/idle after INTRO")
	_check(battle.ui.shown and battle.ui.animation_done == false,
		"BattleUI should begin its slide-in when entering Menu")
	_check(battle.tension_bar != null and battle.tension_bar.shown,
		"TensionBar should show with the BattleUI")
	_check(battle.dr_flow.mode == DrBattleFlow.Mode.ACTION_SELECT and battle.dr_flow.owns_menu(),
		"action flow should become active when Menu starts")
	_check(not battle.board.visible, "board remains hidden on the action-select menu")

	battle.queue_free()
	await _ticks(2)


func _check_entry_offscreen_enemy() -> void:
	var starts : Array[Vector2] = [Vector2(100.0, 300.0), Vector2(80.0, 320.0), Vector2(60.0, 340.0)]
	var battle : Battle = _new_entry_battle(starts, Vector2.ZERO, false)
	var enemy : BattleEnemy = battle.enemy_at(1)
	_check(enemy != null and _approx_vec(enemy.position, Vector2(640.0 + 200.0, 200.0)),
		"queued enemies should slide in from SCREEN_WIDTH + 200 when no world enemy exists")
	for _i : int in range(10):
		battle._process(TICK)
	_check(_approx_vec(enemy.position, Vector2(550.0, 200.0)),
		"offscreen enemy should settle at its encounter layout position after 10 ticks")
	battle.queue_free()
	await _ticks(2)


func _check_offscreen_fallback_without_capture() -> void:
	# Missing party capture falls back to Kristal's screen-centre start (320, 240) and still plays INTRO.
	var battle : Battle = _new_entry_battle([] as Array[Vector2], Vector2.ZERO, false)
	var center_fallback : Array[Vector2] = [Vector2(320.0, 240.0), Vector2(320.0, 240.0), Vector2(320.0, 240.0)]
	_check(battle.party_beginning_positions == center_fallback,
		"missing party start capture should fall back to the screen centre (320, 240)")
	for _i : int in range(10):
		battle._process(TICK)
	_check(battle.state == BattleState.Intro, "entry without captured positions should still reach INTRO")
	for _i : int in range(13):
		battle._process(TICK)
	_check(battle.state == BattleState.Menu, "entry without captured positions should reach Menu after INTRO")
	# EncounterService handoff is consumed once and cleared.
	var service : EncounterService = _boot.encounters
	service.pending_battle_entry_enabled = true
	service.pending_battle_entry_party_positions = [Vector2(1.0, 2.0)] as Array[Vector2]
	service.pending_battle_entry_has_enemy_position = true
	service.pending_battle_entry_enemy_position = Vector2(3.0, 4.0)
	var consumed : Dictionary = service.consume_pending_battle_entry()
	_check(consumed.get("party_positions", []) == [Vector2(1.0, 2.0)]
		and bool(consumed.get("has_enemy_position", false))
		and (consumed.get("enemy_position", Vector2.ZERO) as Vector2) == Vector2(3.0, 4.0),
		"consume_pending_battle_entry should return the captured positions")
	_check(not service.pending_battle_entry_enabled
		and service.consume_pending_battle_entry().is_empty(),
		"consume_pending_battle_entry should clear the one-shot handoff")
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
