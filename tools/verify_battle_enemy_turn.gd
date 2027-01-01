extends SceneTree
## UT enemy-turn acceptance checks after removing the Kristal wave layer:
## enemy content turn setup, UT TurnPreparation/TurnStart/TurnEnd ordering, timer and explicit
## end, content-owned Dummy attacks, multiple enemies, graze TP without turn extension, result
## cleanup, Kristal speech bubbles on enemies and party members, and board/arena transforms.
##
## Run: godot --headless --path . --script res://tools/verify_battle_enemy_turn.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null
var _battle : Battle = null
var _ui : BattleUi = null
var _turn_ended_count : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_enemy_turn] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()
	DrBattleEnemySprite.clear_cache()

	_check_assets_and_content_tables()
	await _create_battle()
	_check_enemy_layout_and_hurt()
	await _check_preparation_events_and_transforms()
	await _check_preparation_waits_for_speech_bubble()
	await _check_timer_and_explicit_turn_end()
	_check_basic_attack_and_collision()
	_check_runtime_arena_adjustment()
	_check_aiming_sparks_rain()
	_check_multi_enemy_content_attacks()
	_check_graze_without_turn_extension()
	_check_result_cleanup()
	_check_speech_bubbles_on_enemy_and_party()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_enemy_turn] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_enemy_turn] FAIL: " + failure)
	print("[verify_battle_enemy_turn] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _press(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.set_state_override(input_id, UtInputState.Released)
	await _ticks(1)


func _on_turn_ended() -> void:
	_turn_ended_count += 1


func _enemy(slot : int = 1) -> BattleEnemy:
	return _battle.enemy_at(slot) if _battle != null else null


func _set_default_arena() -> void:
	_battle.board.set_arena_geometry(BattleBoardDefault.X, BattleBoardDefault.Y,
		BattleBoardDefault.Up, BattleBoardDefault.Down,
		BattleBoardDefault.Left, BattleBoardDefault.Right)
	_battle.board.arena_mode = false
	_battle.board._arena_animating = false
	_battle.board._arena_opening = false
	_battle.board._arena_timer = 0.0
	_battle.board.arena_scale = 1.0
	_battle.board.arena_rotation = 0.0
	_battle.board.arena_alpha = 1.0
	_battle.board._arena_ghosts.clear()


func _set_dr_arena() -> void:
	_battle.board.set_arena_geometry(DrBattleUiTheme.ARENA_CENTER_X, DrBattleUiTheme.ARENA_CENTER_Y,
		DrBattleUiTheme.ARENA_WIDTH * 0.5, DrBattleUiTheme.ARENA_WIDTH * 0.5,
		DrBattleUiTheme.ARENA_HEIGHT * 0.5, DrBattleUiTheme.ARENA_HEIGHT * 0.5)
	_battle.board.arena_mode = false
	_battle.board._arena_animating = false
	_battle.board._arena_opening = false
	_battle.board._arena_timer = 0.0
	_battle.board.arena_scale = 1.0
	_battle.board.arena_rotation = 0.0
	_battle.board.arena_alpha = 1.0
	_battle.board._arena_ghosts.clear()


func _check_assets_and_content_tables() -> void:
	var idle_tex : Texture2D = DrBattleAssets.enemy_texture("dummy/idle")
	_check(idle_tex != null and idle_tex.get_size() == Vector2(27.0, 45.0),
		"dummy idle enemy texture should load at 27x45")
	var bullet_tex : Texture2D = DrBattleAssets.bullet_texture("smallbullet")
	_check(bullet_tex != null and bullet_tex.get_size() == Vector2(8.0, 8.0),
		"smallbullet texture should load at 8x8")
	_check(BattleDummyAttack.SpawnIntervals.size() == 4
		and _approx(float(BattleDummyAttack.SpawnIntervals["basic"]), 1.0 / 3.0)
		and _approx(float(BattleDummyAttack.SpawnIntervals["aiming"]), 0.5)
		and _approx(float(BattleDummyAttack.SpawnIntervals["sparks"]), 0.6)
		and _approx(float(BattleDummyAttack.SpawnIntervals["rain"]), 0.45),
		"content Dummy attacks should expose the original four pattern intervals")
	_check(_approx(float(BattleDummyAttack.BulletSpeeds["basic"]), 240.0)
		and _approx(float(BattleDummyAttack.BulletSpeeds["aiming"]), 240.0)
		and _approx(float(BattleDummyAttack.BulletSpeeds["sparks"]), 105.0)
		and _approx(float(BattleDummyAttack.BulletSpeeds["rain"]), 90.0),
		"content Dummy attack speeds should match the original reference rates")
	_check(DrBattleUiTheme.ARENA_CENTER_X == 320.0 and _approx(DrBattleUiTheme.ARENA_CENTER_Y, 172.5)
		and DrBattleUiTheme.ARENA_WIDTH == 142.0 and DrBattleUiTheme.ARENA_HEIGHT == 142.0,
		"DR arena defaults should stay centered 142x142 at (320,172.5)")
	var bullet : BattleBulletSmall = BattleBulletSmall.new()
	_check(bullet.get_half_size() == Vector2(4.0, 4.0) and bullet.get_sprite_name() == "",
		"small bullet should report its 4x4 half-size and use DR bullet art")
	bullet.free()


func _create_battle() -> void:
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.player.hp = _boot.player.hp_max
	_battle = Battle.new()
	_battle.name = "VerifyEnemyTurn"
	root.add_child(_battle)
	_battle.set_process(false)
	_ui = _battle.ui
	_ui.auto_update = false
	_ui.background.auto_update = false
	_ui.darkener.auto_update = false
	_ui.tension_bar.auto_update = false
	_ui.menu_layer.auto_update = false
	for box : DrBattleActionBox in _ui.action_boxes:
		box.auto_update = false
		for button : DrBattleActionButton in box.buttons:
			button.auto_update = false
	await _ticks(1)
	_disable_enemy_sprite_auto(_enemy())
	_battle.turn_ended.connect(_on_turn_ended)


func _disable_enemy_sprite_auto(enemy : BattleEnemy) -> void:
	if enemy != null and enemy.dr_sprite != null:
		enemy.dr_sprite.auto_update = false


func _reset_scenario(attack_override : String = "") -> void:
	_clear_inputs()
	_battle.clear_speech_bubbles()
	_battle._clear_turn_bullets()
	_boot.anim.destroy(_battle.board)
	for slot : int in [0, 2]:
		var extra : BattleEnemy = _battle.enemy_at(slot)
		if extra != null:
			_battle.remove_enemy(slot)
			extra.queue_free()
	_battle.set_enemy("battle_enemy", 1)
	var enemy : BattleEnemy = _enemy(1)
	_disable_enemy_sprite_auto(enemy)
	if enemy != null:
		enemy.hp_max = 500.0
		enemy.hp = 500.0
		enemy.atk = 4.0
		enemy.def = 0.0
		enemy.hurt_timer = 0.0
		enemy.mercy = 0.0
		enemy.tired = false
		enemy.spareable = false
		enemy.dialogue_bubble = ""
		enemy.dialogue_offset = Vector2.ZERO
		var patterns : Array[String] = ["basic", "aiming", "sparks", "rain"]
		enemy.attack_patterns = patterns
		enemy.attack_override = attack_override
		enemy.attack_index = 0
	if _boot.dialog != null:
		_boot.dialog.clear()
	if _boot.player != null:
		_boot.player.hp = _boot.player.hp_max
	if _battle.party_members.size() >= 3:
		for member : BattlePartyMember in _battle.party_members:
			if member == null:
				continue
			member.hp = member.hp_max
			member.hp = member.hp_max
			member.down = false
			member.defending = false
			member.hurt_timer = 0.0
			member.hurt_flash = 0.0
			member.dialogue_bubble = ""
			member.dialogue_offset = Vector2.ZERO
			member.bubble = null
			member.reset_for_turn()
	_set_default_arena()
	_set_dr_arena()
	if _battle.soul != null:
		_battle.soul.inv = 0
		_battle.soul.position = Vector2(100.0, 100.0)
	_battle.turn_time = 3.0
	_battle.set_state(BattleState.Menu)
	_ui.shown = true
	_ui.animate_out = false
	_ui.animation_done = true
	_ui.animation_timer = 13.0
	_ui.animation_y = 155.0
	_ui.animation_y_lag = 0.0
	_ui.position = Vector2(0.0, DrBattleUiTheme.UI_SHOWN_Y)


func _check_enemy_layout_and_hurt() -> void:
	_reset_scenario()
	var enemy : BattleEnemy = _enemy(1)
	_check(enemy != null and enemy.get_actor_id() == "dummy", "battle should have the dummy enemy")
	if enemy == null:
		return
	_check(enemy.position == Vector2(550.0, 200.0) and enemy.center_pos == Vector2(550.0, 155.0),
		"single dummy should stand at (550,200) with center (550,155)")
	_check(enemy.get_actor_source_size() == Vector2(27.0, 45.0)
		and enemy.get_center_offset() == Vector2(0.0, -45.0),
		"dummy actor size/center offset should match Kristal")
	var sprite : DrBattleEnemySprite = enemy.dr_sprite
	_check(sprite != null and sprite.battle == _battle and sprite.enemy == enemy
		and sprite.scale == Vector2(2.0, 2.0) and sprite.z_index == 0 and enemy.z_index == 200,
		"dummy sprite should use the Kristal 2x battler transform and enemy depth")
	var hp_before : float = enemy.hp
	enemy.damage(5.0)
	_check(_approx(enemy.hp, hp_before - 5.0) and enemy.hurt_timer == 15.0
		and sprite != null and sprite.is_shaking(),
		"enemy damage should lower HP, start the hurt timer and shake the sprite")


func _advance_one_tick() -> void:
	if _boot.anim != null:
		_boot.anim.step(TICK)
	_battle.board.step_arena(TICK)
	_battle._update_state(0.0)


func _advance_until_turn_preparation_ends() -> void:
	for _i : int in range(120):
		_advance_one_tick()
		if _battle.state != BattleState.TurnPreparation:
			break


func _advance_until_board_idle() -> void:
	for _i : int in range(120):
		if not _battle.is_board_transforming:
			break
		_advance_one_tick()


func _check_preparation_events_and_transforms() -> void:
	_reset_scenario()
	_set_default_arena()
	var enemy : BattleEnemy = _enemy(1)
	if enemy == null:
		_check(false, "preparation check needs the dummy")
		return
	_battle.set_state(BattleState.TurnPreparation)
	_check(_battle.state == BattleState.TurnPreparation and _battle.next_state == BattleState.InTurn,
		"TurnPreparation should prepare InTurn")
	_check(_approx(_battle.turn_time, 3.0), "dummy TURN_PREPARATION_START should set a 3 second turn")
	_check(_approx(_battle.get_turn_info(BattleTurnIndex.BoardX, 0.0), 320.0)
		and _approx(_battle.get_turn_info(BattleTurnIndex.BoardY, 0.0), 172.5)
		and _approx(_battle.get_turn_info(BattleTurnIndex.BoardLeft, 0.0), 71.0)
		and _approx(_battle.get_turn_info(BattleTurnIndex.BoardDown, 0.0), 71.0),
		"dummy turn info should configure the centered 142x142 arena")
	_check(_approx(_battle.soul.position.x, 320.0) and _approx(_battle.soul.position.y, 172.5),
		"TurnPreparation should place the soul against the configured target board center")
	_check(_battle.board.board_rect == Rect2(249.0, 101.5, 142.0, 142.0),
		"Kristal arena geometry should snap to the configured 142x142 rect before opening")
	_check(_battle.board.arena_mode and _battle.board.is_arena_animating()
		and _battle.is_board_transforming and not _boot.anim.exists(_battle.board),
		"TurnPreparation should start only the Kristal arena open animation, not a board tween")
	_check(_battle.turn != null and _battle.turn.turn_preparation_start.get_connections().size() >= 0,
		"TurnPreparation should ensure a BattleTurn node exists")

	# Advance half of the arena opening: the soul must stay on the arena centre and not be
	# clamped by the old pre-arena board rectangle while the spin-in plays.
	for _i : int in range(7):
		_boot.anim.step(TICK)
		_battle.board.step_arena(TICK)
		_battle._update_state(0.0)
	_check(_battle.board.board_rect == Rect2(249.0, 101.5, 142.0, 142.0)
		and _approx(_battle.soul.position.x, 320.0)
		and _approx(_battle.soul.position.y, 172.5),
		"during the arena open animation the soul should stay centered without drifting or clamping")

	var order : Array[String] = []
	var on_enemy_start : Callable = func() -> void: order.append("enemy")
	var on_turn_start : Callable = func() -> void: order.append("turn")
	enemy.on_turn_start.connect(on_enemy_start)
	if _battle.turn != null:
		_battle.turn.turn_start.connect(on_turn_start)
	_advance_until_turn_preparation_ends()
	_check(_battle.state == BattleState.InTurn, "finished preparation should enter InTurn")
	_check(order == ["enemy", "turn"], "InTurn should fire enemy TURN_START before BattleTurn TURN_START")
	_check(_battle.board.arena_mode and _battle.board.is_arena_open()
		and not _battle.board.is_arena_animating(),
		"the arena presentation should finish open before InTurn begins")
	_check(_battle.board.board_rect == Rect2(249.0, 101.5, 142.0, 142.0),
		"the arena should remain on the configured 142x142 rect in InTurn")
	_check(_approx(_battle.soul.position.x, 320.0) and _approx(_battle.soul.position.y, 172.5),
		"the soul should be centered in the arena when the enemy turn starts")
	_check(enemy.active_attack != null and enemy.active_attack.pattern == "basic",
		"enemy TURN_START content should create and own the attack controller")
	if enemy.active_attack != null:
		enemy.active_attack.auto_update = false
		enemy.active_attack.step(TICK)
		_check(enemy.active_attack.get_parent() == enemy,
			"the attack controller should be a child of its enemy, not a Battle wave")
	enemy.on_turn_start.disconnect(on_enemy_start)
	if _battle.turn != null:
		_battle.turn.turn_start.disconnect(on_turn_start)


func _check_preparation_waits_for_speech_bubble() -> void:
	_reset_scenario()
	_battle.set_state(BattleState.TurnPreparation)
	var bubble : DrBattleSpeechBubble = _battle.party_members[0].spawn_speech_bubble(
		_battle, "Wait for me!&ok?", {"style": "round"})
	_check(bubble != null and bubble.right, "party TurnPreparation bubble should spawn to the right")
	await _ticks(1)
	_advance_until_board_idle()
	_check(_battle.state == BattleState.TurnPreparation,
		"TURN_PREPARATION should not end while a party/enemy speech bubble is active")
	if bubble != null:
		bubble.finish()
	_battle._update_state(0.0)
	_check(_battle.state == BattleState.InTurn,
		"removing the speech bubble should let TURN_PREPARATION advance to InTurn")
	var enemy : BattleEnemy = _enemy(1)
	if enemy != null and enemy.active_attack != null:
		enemy.active_attack.auto_update = false


func _check_timer_and_explicit_turn_end() -> void:
	_reset_scenario()
	var enemy : BattleEnemy = _enemy(1)
	var turn_before : int = _battle.turn_number
	var ended_before : int = _turn_ended_count
	_battle.set_state(BattleState.InTurn)
	if enemy != null and enemy.active_attack != null:
		enemy.active_attack.auto_update = false
	_battle.turn_time = 0.1
	_battle._update_state(0.2)
	_battle._update_state(0.0)
	_check(_battle.state == BattleState.BoardResetting and _battle.turn_number == turn_before + 1,
		"the UT turn timer reaching zero should call end_turn into BoardResetting")
	_check(_turn_ended_count == ended_before + 1, "timer end_turn should emit turn_ended once")
	_check(_battle.turn == null, "BattleTurn TURN_END should destroy the per-turn node")
	_battle._update_state(0.0)
	_check(_battle.state == BattleState.BoardResetting,
		"BoardResetting should wait while the UT board tween or arena close runs")
	_advance_until_board_idle()
	_check(_battle.state == BattleState.Menu, "finished BoardResetting should return to Menu")
	_check(_battle.turn_time == 0.0, "the turn timer should remain clamped at zero")

	_reset_scenario()
	enemy = _enemy(1)
	if enemy == null:
		_check(false, "explicit turn end check needs the dummy")
		return
	_battle.set_state(BattleState.InTurn)
	if enemy.active_attack != null:
		enemy.active_attack.auto_update = false
	_battle.turn_time = 99.0
	var bullet : BattleBulletTest = BattleBulletTest.new()
	bullet.velocity = Vector2.ZERO
	bullet.damage = 1
	_battle.spawn_bullet(bullet, Vector2(100.0, 100.0))
	var order : Array[String] = []
	var on_enemy_end : Callable = func() -> void: order.append("enemy")
	var on_turn_end : Callable = func() -> void: order.append("turn")
	enemy.on_turn_end.connect(on_enemy_end)
	_battle._ensure_turn()
	var turn_node : BattleTurn = _battle.turn
	if turn_node != null:
		turn_node.turn_end.connect(on_turn_end)
	ended_before = _turn_ended_count
	var ended : bool = _battle.end_turn()
	_check(ended and _battle.state == BattleState.BoardResetting,
		"explicit end_turn should end an active InTurn immediately")
	_check(order == ["enemy", "turn"], "TURN_END should dispatch enemy then BattleTurn events")
	_check(turn_node != null and turn_node.is_queued_for_deletion(),
		"BattleTurn TURN_END should destroy the per-turn node")
	_check(bullet.destroyed and _battle.bullets.is_empty(),
		"TURN_END should destroy bullets through their UT bullet TURN_END event")
	_check(_turn_ended_count == ended_before + 1 and not _battle.end_turn(),
		"end_turn should emit once and refuse to end while already resetting")
	enemy.on_turn_end.disconnect(on_enemy_end)


func _prepare_in_turn(attack_override : String = "") -> BattleEnemy:
	_reset_scenario(attack_override)
	var enemy : BattleEnemy = _enemy(1)
	_battle.soul.position = Vector2(100.0, 100.0)
	_battle.soul.inv = 0
	_battle.set_state(BattleState.InTurn)
	if enemy != null and enemy.active_attack != null:
		enemy.active_attack.auto_update = false
	return enemy


func _check_basic_attack_and_collision() -> void:
	var enemy : BattleEnemy = _prepare_in_turn()
	if enemy == null or enemy.active_attack == null:
		_check(false, "basic attack check needs the dummy's content attack")
		return
	var attack : BattleDummyAttack = enemy.active_attack
	_check(attack.pattern == "basic" and attack.interval == 1.0 / 3.0,
		"dummy should choose its first content attack pattern (basic)")
	for _i : int in range(11):
		attack.step(TICK)
	_check(_battle.bullets.size() == 1,
		"basic content attack should spawn one bullet after 11 ticks (got %d)" % _battle.bullets.size())
	if _battle.bullets.is_empty():
		return
	var bullet : BattleBullet = _battle.bullets[0]
	_check(bullet is BattleBulletSmall and bullet.name == "BasicBullet"
		and bullet.get_parent() == _battle.board.board_canvas,
		"basic attack should spawn a BattleBulletSmall on the board canvas")
	_check(bullet.source_enemy_slot == 1 and bullet.target_mode == "ANY"
		and bullet.get_bullet_damage() == 20,
		"bullet should carry its enemy slot, ANY targeting and ATK*5 damage")
	_check(_approx(bullet.position.x, 411.0) and bullet.position.y >= 105.5
		and bullet.position.y <= 239.5,
		"basic bullet should spawn just outside the arena's right edge")
	if bullet is BattleBulletSmall:
		_check((bullet as BattleBulletSmall).velocity == Vector2(-240.0, 0.0),
			"basic bullet should travel left at 240 px/s")
	var susie : BattlePartyMember = _battle.party_members[1]
	var susie_before : int = susie.hp
	var expected : int = susie.calculate_incoming_damage(20, false, false)
	bullet.target_party_index = 1
	_battle.soul.position = bullet.position
	_battle.soul.inv = 0
	bullet.step(0.0)
	_check(susie.hp == susie_before - expected,
		"content attack bullet should damage the targeted party member through soul collision")
	_check(_battle.soul.inv > 0 and bullet.destroyed and _battle.bullets.is_empty(),
		"bullet collision should grant invulnerability and consume the bullet")
	for _i : int in range(10):
		attack.step(TICK)
	_check(_battle.bullets.size() == 1,
		"content attack should continue spawning on its content-side interval")
	_battle.turn_time = 10.0
	_battle.end_turn()
	_check(_battle.bullets.is_empty(), "end_turn should clear remaining content-attack bullets")


func _check_runtime_arena_adjustment() -> void:
	var enemy : BattleEnemy = _prepare_in_turn("basic")
	if enemy == null or enemy.active_attack == null:
		_check(false, "runtime arena adjustment check needs an active enemy attack")
		return
	_check(_battle.board.board_rect == Rect2(249.0, 101.5, 142.0, 142.0),
		"runtime arena check should start from the centered 142x142 arena")

	# Size-only change: centre stays put, dimensions become the requested width/height.
	_battle.set_arena_size(240.0, 100.0)
	_check(_battle.board.x == 320.0 and _battle.board.y == 172.5
		and _approx(_battle.board.left, 120.0) and _approx(_battle.board.right, 120.0)
		and _approx(_battle.board.up, 50.0) and _approx(_battle.board.down, 50.0),
		"set_arena_size should preserve the arena centre and change both half extents")
	_check(_battle.board.board_rect == Rect2(200.0, 122.5, 240.0, 100.0),
		"set_arena_size should produce the expected arena rectangle")

	# Position-only change: size stays put, centre moves to the requested coordinates.
	_battle.set_arena_position(280.0, 150.0)
	_check(_battle.board.x == 280.0 and _battle.board.y == 150.0
		and _approx(_battle.board.left, 120.0) and _approx(_battle.board.right, 120.0)
		and _approx(_battle.board.up, 50.0) and _approx(_battle.board.down, 50.0),
		"set_arena_position should preserve the arena size and change only its centre")
	_check(_battle.board.board_rect == Rect2(160.0, 100.0, 240.0, 100.0),
		"set_arena_position should produce the expected arena rectangle")

	# Omitted height gives a square arena, still preserving the centre.
	_battle.set_arena_size(80.0)
	_check(_approx(_battle.board.left, 40.0) and _approx(_battle.board.right, 40.0)
		and _approx(_battle.board.up, 40.0) and _approx(_battle.board.down, 40.0),
		"set_arena_size(width) should create a square arena while preserving the centre")
	_check(_battle.board.board_rect == Rect2(240.0, 110.0, 80.0, 80.0),
		"the adjusted arena rect should reflect the current position and square size")
	_check(_battle.state == BattleState.InTurn and enemy.active_attack != null
		and enemy.active_attack.get_parent() == enemy,
		"runtime arena changes should not disturb the active enemy attack or state")

	# The content attack reads Battle.board.board_rect, so it immediately spawns from the new arena.
	_battle.soul.position = Vector2(100.0, 100.0)
	for _i : int in range(11):
		enemy.active_attack.step(TICK)
	_check(_battle.bullets.size() == 1,
		"the active attack should still spawn bullets after runtime arena changes")
	if not _battle.bullets.is_empty():
		var bullet : BattleBullet = _battle.bullets[0]
		_check(_approx(bullet.position.x, 340.0) and bullet.position.y >= 114.0
			and bullet.position.y <= 186.0,
			"an attack should observe the resized/repositioned arena through Battle.board.board_rect")

	# Animated position: speed 80 px/s over the 80 px X distance lasts one second, and the
	# template's static Cubic-Out curve gives 87.5% progress at the halfway point.
	enemy = _prepare_in_turn("basic")
	if enemy == null or enemy.active_attack == null:
		_check(false, "animated arena check needs a fresh active enemy attack")
		return
	_battle.turn_time = 10.0
	_battle.set_arena_position(400.0, 172.5, 80.0, AnimTween.Cubic, AnimEase.Out)
	_battle._update_state(0.5)
	var eased_half : float = Easing.tween_float(320.0, 400.0, 0.5, AnimTween.Cubic, AnimEase.Out)
	_check(_approx(_battle.board.x, eased_half)
		and _approx(_battle.board.y, 172.5)
		and _battle.board.board_rect == Rect2(eased_half - 71.0, 101.5, 142.0, 142.0),
		"set_arena_position speed/easing should use the template's static Cubic-Out curve")
	_battle._update_state(0.5)
	_check(_approx(_battle.board.x, 400.0) and _approx(_battle.board.y, 172.5),
		"position animation should reach the target after distance/speed seconds")

	# Animated size: 100 px width change at speed 100 lasts one second; Quad-InOut gives 50%
	# progress at t=0.5, so 142 -> 192 while preserving the centre and height.
	_battle.set_arena_size(242.0, 142.0, 100.0, AnimTween.Quad, AnimEase.InOut)
	_battle._update_state(0.5)
	var expected_half_width : float = Easing.tween_float(142.0, 242.0, 0.5,
		AnimTween.Quad, AnimEase.InOut) * 0.5
	_check(_approx(_battle.board.left, expected_half_width)
		and _approx(_battle.board.right, expected_half_width)
		and _approx(_battle.board.up, 71.0) and _approx(_battle.board.down, 71.0),
		"set_arena_size speed/easing should use the template's static Quad-InOut curve")
	_check(_approx(_battle.board.x, 400.0) and _approx(_battle.board.y, 172.5),
		"size animation should preserve the current arena centre")
	_battle.soul.position = Vector2(100.0, 100.0)
	for _i : int in range(11):
		enemy.active_attack.step(TICK)
	_check(_battle.bullets.size() == 1,
		"the active attack should spawn during an animated arena size change")
	if not _battle.bullets.is_empty():
		_check(_approx(_battle.bullets[0].position.x, _battle.board.board_rect.end.x + 20.0),
			"attack bullets should spawn from the currently interpolated arena bounds")
	_battle._update_state(0.5)
	_check(_approx(_battle.board.left, 121.0) and _approx(_battle.board.right, 121.0)
		and _approx(_battle.board.up, 71.0) and _approx(_battle.board.down, 71.0),
		"size animation should reach the target after max dimension change/speed seconds")
	_check(_approx(_battle.board.x, 400.0) and _approx(_battle.board.y, 172.5),
		"the animated size should remain centered after completion")


func _check_aiming_sparks_rain() -> void:
	var enemy : BattleEnemy = _prepare_in_turn("aiming")
	if enemy == null or enemy.active_attack == null:
		_check(false, "aiming check needs the dummy")
		return
	var center : Vector2 = Vector2(DrBattleUiTheme.ARENA_CENTER_X, DrBattleUiTheme.ARENA_CENTER_Y)
	_battle.soul.position = center
	var aim_attack : BattleDummyAttack = enemy.active_attack
	_check(aim_attack.pattern == "aiming", "attack override should select the aiming pattern once")
	for _i : int in range(16):
		aim_attack.step(TICK)
	_check(_battle.bullets.size() == 1, "aiming content attack should spawn after 0.5s")
	if not _battle.bullets.is_empty() and _battle.bullets[0] is BattleBulletSmall:
		var aimed : BattleBulletSmall = _battle.bullets[0] as BattleBulletSmall
		var direction : Vector2 = (center - enemy.center_pos).normalized()
		_check(aimed.position == enemy.center_pos and aimed.source_enemy_slot == 1
			and aimed.velocity.length() > 239.0 and aimed.velocity.normalized().dot(direction) > 0.999,
			"aiming bullet should start at its enemy center and travel toward the soul")

	enemy = _prepare_in_turn("sparks")
	if enemy == null or enemy.active_attack == null:
		_check(false, "sparks check needs the dummy")
		return
	var spark_attack : BattleDummyAttack = enemy.active_attack
	spark_attack.step(0.6)
	_check(_battle.bullets.size() == 1, "sparks content attack should spawn after 0.6s")
	if not _battle.bullets.is_empty() and _battle.bullets[0] is BattleBulletSmall:
		var first_spark : BattleBulletSmall = _battle.bullets[0] as BattleBulletSmall
		_check(_approx(first_spark.position.x, 237.0) and first_spark.velocity == Vector2(105.0, 0.0),
			"first spark should enter from the left at 105 px/s")
	spark_attack.step(0.6)
	_check(_battle.bullets.size() == 2, "sparks content attack should spawn a second spark")
	if _battle.bullets.size() >= 2 and _battle.bullets[1] is BattleBulletSmall:
		var second_spark : BattleBulletSmall = _battle.bullets[1] as BattleBulletSmall
		_check(_approx(second_spark.position.x, 403.0) and second_spark.velocity == Vector2(-105.0, 0.0),
			"second spark should enter from the right at -105 px/s")

	enemy = _prepare_in_turn("rain")
	if enemy == null or enemy.active_attack == null:
		_check(false, "rain check needs the dummy")
		return
	var rain_attack : BattleDummyAttack = enemy.active_attack
	rain_attack.step(0.45)
	_check(_battle.bullets.size() == 1, "rain content attack should spawn after 0.45s")
	if not _battle.bullets.is_empty() and _battle.bullets[0] is BattleBulletSmall:
		var drop : BattleBulletSmall = _battle.bullets[0] as BattleBulletSmall
		_check(_approx(drop.position.y, 89.5) and drop.velocity == Vector2(0.0, 90.0),
			"rain drop should fall from the arena top at 90 px/s")


func _check_multi_enemy_content_attacks() -> void:
	_reset_scenario("aiming")
	_check(_battle.set_enemy("battle_enemy", 0), "multi-enemy check should add a second dummy")
	var enemy0 : BattleEnemy = _enemy(0)
	var enemy1 : BattleEnemy = _enemy(1)
	_disable_enemy_sprite_auto(enemy0)
	if enemy0 == null or enemy1 == null:
		_check(false, "multi-enemy check needs both enemies")
		return
	enemy0.attack_override = "aiming"
	enemy1.attack_override = "aiming"
	_battle.soul.position = Vector2(320.0, 172.5)
	_battle.set_state(BattleState.InTurn)
	_check(enemy0.active_attack != null and enemy1.active_attack != null
		and enemy0.active_attack != enemy1.active_attack,
		"each enemy should create its own content attack controller in TurnStart")
	_check(not _object_has_property(_battle, "waves"), "Battle should no longer own a wave list")
	if enemy0.active_attack == null or enemy1.active_attack == null:
		return
	enemy0.active_attack.auto_update = false
	enemy1.active_attack.auto_update = false
	for _i : int in range(16):
		enemy0.active_attack.step(TICK)
		enemy1.active_attack.step(TICK)
	_check(_battle.bullets.size() == 2,
		"two enemies should independently spawn one aimed bullet each after 0.5s")
	if _battle.bullets.size() == 2:
		var slots : Array[int] = [_battle.bullets[0].source_enemy_slot,
			_battle.bullets[1].source_enemy_slot]
		slots.sort()
		var origins : Array[Vector2] = [_battle.bullets[0].position, _battle.bullets[1].position]
		_check(slots == [0, 1], "independent attacks should credit each enemy slot")
		_check(origins.has(enemy0.center_pos) and origins.has(enemy1.center_pos),
			"each aimed bullet should originate at its own attacker center")


func _check_graze_without_turn_extension() -> void:
	var enemy : BattleEnemy = _prepare_in_turn()
	if enemy != null and enemy.active_attack != null:
		enemy.active_attack.stop()
	var soul : BattleSoul = _battle.soul
	soul.position = Vector2(320.0, 172.5)
	soul.inv = 0
	_battle.turn_time = 2.5
	_battle.set_tension(0.0)
	var graze_bullet : BattleBulletTest = BattleBulletTest.new()
	graze_bullet.name = "GrazeBullet"
	graze_bullet.velocity = Vector2.ZERO
	graze_bullet.damage = 20
	graze_bullet.source_enemy_slot = 1
	_battle.spawn_bullet(graze_bullet, Vector2(340.0, 172.5))
	graze_bullet.step(1.0 / 60.0)
	_check(graze_bullet.grazed and not graze_bullet.destroyed and _approx(_battle.tension, 1.6),
		"graze should still grant the default 1.6 TP")
	_check(_approx(_battle.turn_time, 2.5),
		"grazing must not extend the UT turn timer (wave clock removed)")
	_check(soul._graze_timer > 0.0, "graze should still show the graze burst visual")
	var tp_after : float = _battle.tension
	graze_bullet.step(1.0 / 60.0)
	_check(_approx(_battle.tension, tp_after + 1.6 / 60.0, 0.0001),
		"continued graze should keep granting small TP amounts")
	var no_graze : BattleBulletTest = BattleBulletTest.new()
	no_graze.velocity = Vector2.ZERO
	no_graze.can_graze = false
	no_graze.source_enemy_slot = 1
	_battle.spawn_bullet(no_graze, Vector2(340.0, 172.5))
	tp_after = _battle.tension
	no_graze.step(1.0 / 60.0)
	_check(not no_graze.grazed and _approx(_battle.tension, tp_after),
		"can_graze=false bullets should not grant TP")


func _check_result_cleanup() -> void:
	var enemy : BattleEnemy = _prepare_in_turn()
	if enemy != null and enemy.active_attack != null:
		enemy.active_attack.step(0.4)
	_check(not _battle.bullets.is_empty(), "result cleanup should start with active bullets")
	_battle._win_result()
	_check(_battle.state == BattleState.Result, "_win_result should enter Result")
	_check(_battle.bullets.is_empty(), "winning should clear turn bullets")
	_prepare_in_turn()
	enemy = _enemy(1)
	if enemy != null and enemy.active_attack != null:
		enemy.active_attack.step(0.5)
	_battle._start_flee()
	_check(_battle.state == BattleState.Result, "fleeing should enter Result")
	_check(_battle.bullets.is_empty(), "fleeing should clear turn bullets")


func _check_speech_bubbles_on_enemy_and_party() -> void:
	_reset_scenario()
	var enemy : BattleEnemy = _enemy(1)
	if enemy == null:
		_check(false, "bubble check needs the dummy")
		return
	enemy.dialogue_bubble = "cyber"
	var enemy_bubble : DrBattleSpeechBubble = enemy.spawn_speech_bubble("Hello&world")
	_check(enemy_bubble != null and enemy_bubble.style_name == "cyber"
		and enemy_bubble.get_parent() == _battle and enemy.bubble == enemy_bubble,
		"enemies should spawn a Kristal speech bubble using their dialogue_bubble style")
	_check(enemy_bubble != null and not enemy_bubble.right
		and enemy_bubble.position == enemy.get_speech_bubble_anchor(false),
		"enemy bubble should default to the left side at the battler's left-center anchor")
	if enemy_bubble != null:
		_check(_approx(enemy_bubble._padding.x, 5.0) and _approx(enemy_bubble._padding.z, 6.0)
			and enemy_bubble._style_sprite("left") != null
			and enemy_bubble._style_sprite("tail") != null
			and enemy_bubble._style_sprite("top_left") == null,
			"cyber style should use Kristal's cyber sides/tail, padding and null corners")
		_check(enemy_bubble._text_typer != null
			and enemy_bubble._text_typer.font_override != null
			and enemy_bubble.is_typing() and _battle.has_active_speech_bubbles(),
			"bubble should own a typing TextTyper and count as active")
		enemy_bubble.advance()
		_check(not enemy_bubble.is_typing() and not enemy_bubble.is_finished()
			and enemy_bubble.is_active_for_battle(),
			"first advance should only complete the reveal when auto is off")
		enemy_bubble.advance()
		_check(enemy_bubble.is_finished() and enemy.bubble == null and not _battle.has_active_speech_bubbles(),
			"second advance should finish and remove the enemy bubble")

	var kris : BattlePartyMember = _battle.party_members[0]
	var party_bubble : DrBattleSpeechBubble = kris.spawn_speech_bubble(_battle, "Kris speaks!", {})
	_check(party_bubble != null and party_bubble.style_name == "round"
		and party_bubble.right and party_bubble.get_parent() == _battle and kris.bubble == party_bubble,
		"party members should spawn a Kristal bubble, defaulting to the right side and round style")
	if party_bubble != null:
		_check(party_bubble.position == pending_party_anchor(kris, true),
			"party bubble should anchor at the member's right-center battler position")
		_check(party_bubble._style_sprite("top_left") != null
			and party_bubble._style_sprite("bottom_right") != null
			and party_bubble._style_sprite("fill") != null
			and party_bubble.text_offset.x > 0.0,
			"round style should use the Kristal corner/fill sprites and right-side text inset")

	var long_bubble : DrBattleSpeechBubble = kris.spawn_speech_bubble(_battle, "Fixed",
		{"style": "long_right"})
	_check(long_bubble != null and not long_bubble.is_auto_size()
		and _approx(long_bubble.bubble_width, 150.0) and _approx(long_bubble.bubble_height, 86.0),
		"long_right style should use the fixed 150x86 Kristal bubble")
	_check(party_bubble != null and party_bubble.is_finished(),
		"spawning a replacement bubble for the same member should finish the old one")
	if long_bubble != null:
		long_bubble.finish()

	# Party bubbles can be addressed directly through Battle by member index.
	var susie_bubble : DrBattleSpeechBubble = _battle.spawn_party_speech_bubble(1, "Hey!", {})
	_check(susie_bubble != null and _battle.party_members[1].bubble == susie_bubble,
		"Battle.spawn_party_speech_bubble should attach the bubble to that member")
	_check(susie_bubble != null and susie_bubble._text_typer != null
		and susie_bubble._text_typer.voice == 0
		and susie_bubble._text_typer.voice_sound == "res://assets/dr/audio/voice_susie.wav",
		"Susie battle speech bubbles should use the Susie typing voice")
	_check(party_bubble != null and party_bubble._text_typer != null
		and party_bubble._text_typer.voice == -1,
		"Kris battle speech bubbles should remain voiceless")
	if susie_bubble != null:
		susie_bubble.finish()
	_battle.clear_speech_bubbles()
	_check(_battle.speech_bubbles.is_empty() and not _battle.has_active_speech_bubbles(),
		"clear_speech_bubbles should remove every active bubble")
	_check(not _object_has_property(_battle, "waves")
		and not _object_has_property(_battle, "wave_timer")
		and not _object_has_property(_battle, "wave_length"),
		"Battle should not expose the removed wave system fields")


func pending_party_anchor(member : BattlePartyMember, right : bool) -> Vector2:
	var index : int = _battle.party_members.find(member)
	if index < 0:
		return Vector2.ZERO
	var source_size : Vector2 = DrBattlePartySprite.actor_source_size_for(member)
	var sprite_position : Vector2 = _battle.party_sprites[index].position
	return sprite_position + Vector2(source_size.x if right else -source_size.x,
		-source_size.y) + member.dialogue_offset


func _object_has_property(object : Object, property_name : String) -> bool:
	if object == null:
		return false
	for entry : Dictionary in object.get_property_list():
		if String(entry.get("name", "")) == property_name:
			return true
	return false


func _cleanup() -> void:
	_clear_inputs()
	if _battle != null:
		_battle.clear_speech_bubbles()
		_battle._clear_turn_bullets()
		_battle.queue_free()
	await _ticks(2)
