extends SceneTree
## Acceptance checks for the Kristal EnemyBattler:onDefeatRun / ActorSprite:run_away HP=0 effect:
## 15 reference ticks of DefeatSweat, then 15 ticks of the 81-copy rightward ghost trail; no
## ordinary alpha fade-out.
##
## Run: godot --headless --path . --script res://tools/verify_battle_defeat_effect.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_defeat_effect] GameBootstrap not initialised")
		quit(1)
		return
	await _check_defeat_effect()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_defeat_effect] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_defeat_effect] FAIL: " + failure)
	print("[verify_battle_defeat_effect] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.001) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _new_battle() -> Battle:
	_boot.party.reset()
	if _boot.dialog != null:
		_boot.dialog.clear()
	_boot.encounters.pending_encounter_id = 0
	var battle : Battle = Battle.new()
	battle.name = "VerifyDefeatEffect"
	root.add_child(battle)
	battle.set_process(false)
	var ui : BattleUi = battle.ui
	ui.auto_update = false
	ui.background.auto_update = false
	ui.darkener.auto_update = false
	ui.tension_bar.auto_update = false
	ui.menu_layer.auto_update = false
	return battle


func _check_defeat_effect() -> void:
	var battle : Battle = _new_battle()
	await _ticks(1)
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(0)
	_check(enemy != null and enemy.dr_sprite != null,
		"defeat-effect setup should have a DR dummy sprite")
	if enemy == null or enemy.dr_sprite == null:
		battle.queue_free()
		await _ticks(1)
		return
	var sprite : DrBattleEnemySprite = enemy.dr_sprite
	sprite.auto_update = false
	var source_size : Vector2 = DrBattleEnemySprite.actor_source_size("dummy")
	var idle_texture : Texture2D = DrBattleEnemySprite.load_animation_frames("dummy", "idle")[0]

	enemy.damage(9999.0)
	_check(battle.enemy_number == 0 and enemy.slot == -1 and is_instance_valid(enemy),
		"lethal damage should clear the enemy slot while keeping the node for its run-away effect")
	_check(sprite.defeat_started and not sprite.defeat_completed and sprite.defeat_ticks == 0.0
		and not sprite.run_away and sprite.run_away_timer == 0.0,
		"HP=0 should start the 15+15 tick Kristal run-away sequence")
	_check(_approx(sprite.modulate.a, 1.0) and sprite.anim_name == "defeat",
		"defeat should stay fully opaque in its defeat state (no alpha fade)")
	var sweat_node : DrBattleFxSprite = sprite.get_node_or_null("DefeatSweat") as DrBattleFxSprite
	_check(sweat_node != null and sweat_node.frames.size() == 2
		and sweat_node.frames[0] != null and sweat_node.frames[0].get_size() == Vector2(32.0, 32.0)
		and sweat_node.frames[1] != null and sweat_node.frames[1].get_size() == Vector2(32.0, 32.0),
		"DefeatSweat should use the two imported 32x32 effects/defeat/sweat frames")
	if sweat_node != null:
		_check(_approx(sweat_node.frame_duration, 5.0 / 30.0) and sweat_node.loop_frames
			and sweat_node.frame_index == 0 and sweat_node.frames[0] != sweat_node.frames[1],
			"DefeatSweat should loop at 5/30s per frame starting on frame 1")
		_check(sweat_node.position == Vector2(-source_size.x * 0.5, -source_size.y)
			and sweat_node.scale == Vector2.ONE and sweat_node.auto_update == false,
			"DefeatSweat should sit at the battler top-left under the 2x parent transform")
	var sound_path : String = DrBattleAssets.sound_path("defeatrun")
	_check(not sound_path.is_empty() and ResourceLoader.exists(sound_path),
		"defeatrun.wav should be imported for the HP=0 run-away sound")

	# Ticks 1..4 keep the visible sweat frame; tick 5 switches to the blank second frame.
	for _i : int in range(4):
		sprite.step(TICK)
	_check(sprite.defeat_ticks == 4.0 and sweat_node != null
		and sweat_node.frame_index == 0 and _approx(sprite.modulate.a, 1.0),
		"ticks 1..4 should hold DefeatSweat on its visible first frame")
	sprite.step(TICK)
	_check(sprite.defeat_ticks == 5.0 and sweat_node != null and sweat_node.frame_index == 1,
		"tick 5 should advance DefeatSweat to its blank second frame")
	for _i : int in range(5):
		sprite.step(TICK)
	_check(sprite.defeat_ticks == 10.0 and sweat_node != null and sweat_node.frame_index == 0
		and _approx(sprite.modulate.a, 1.0),
		"tick 10 should loop DefeatSweat back to its first frame")
	for _i : int in range(4):
		sprite.step(TICK)
	_check(sprite.defeat_ticks == 14.0 and not sprite.run_away
		and sprite.get_node_or_null("DefeatSweat") != null
		and not enemy.is_queued_for_deletion() and _approx(sprite.modulate.a, 1.0),
		"tick 14 should still be fully opaque with sweat attached")
	sprite.step(TICK)
	_check(sprite.defeat_ticks == 15.0 and sprite.run_away and sprite.run_away_timer == 0.0
		and sprite.get_node_or_null("DefeatSweat") == null
		and not enemy.is_queued_for_deletion() and _approx(sprite.modulate.a, 1.0),
		"tick 15 should remove DefeatSweat and enable the run-away ghost draw mode")
	_check(sprite.current_texture == idle_texture,
		"run-away trail should copy the enemy's current defeat/idle frame texture")

	# ActorSprite:run_away alpha/offset formula: i=0..80, alpha = a*0.4 - timer/8 + i/200.
	_check(_approx(sprite.run_away_copy_alpha(0), 0.4)
		and _approx(sprite.run_away_copy_alpha(80), 0.8)
		and _approx(sprite.run_away_copy_alpha(80, 0.5), 0.6),
		"run-away ghost copy alpha should match ActorSprite's 0.4 + i/200 formula")
	_check(DrBattleEnemySprite.RUN_AWAY_COPY_COUNT == 81
		and _approx(DrBattleEnemySprite.RUN_AWAY_COPY_STEP_X, 2.0),
		"run-away mode should draw 81 copies offset by i*2 local pixels")

	sprite.step(TICK)
	_check(sprite.defeat_ticks == 16.0 and _approx(sprite.run_away_timer, 1.0)
		and _approx(sprite.run_away_copy_alpha(80), 0.8 - 1.0 / 8.0)
		and _approx(sprite.modulate.a, 1.0),
		"tick 16 should increment run_away_timer and fade the trail by 1/8 alpha")
	for _i : int in range(9):
		sprite.step(TICK)
	# tick 25: timer 10, every copy alpha is 0.8 - 10/8 < 0 (trail fully faded).
	_check(sprite.defeat_ticks == 25.0 and _approx(sprite.run_away_timer, 10.0)
		and sprite.run_away_copy_alpha(80) < 0.0 and _approx(sprite.modulate.a, 1.0)
		and not enemy.is_queued_for_deletion(),
		"the 81-copy trail should fade out well before the 15-tick removal timer")
	for _i : int in range(5):
		sprite.step(TICK)
	_check(sprite.defeat_completed and sprite.defeat_ticks == 30.0
		and _approx(sprite.run_away_timer, 15.0)
		and enemy.is_queued_for_deletion() and _approx(sprite.modulate.a, 1.0),
		"tick 30 should free the enemy after the 15-tick run-away trail without alpha fade")
	await _ticks(1)
	_check(not is_instance_valid(enemy), "defeated enemy should be freed on the tick-30 frame")

	battle.queue_free()
	await _ticks(2)


func _cleanup() -> void:
	for child : Node in root.get_children():
		if child is Battle:
			child.queue_free()
	await _ticks(2)
	if _boot != null:
		_boot.encounters.pending_encounter_id = 0
		if _boot.audio != null:
			_boot.audio.release()
		if _boot.party != null:
			_boot.party.reset()
		if _boot.dialog != null:
			_boot.dialog.clear()
