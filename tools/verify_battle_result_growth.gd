extends SceneTree
## Acceptance checks for battle Result growth text (Kristal Battle:onVictory / shouldGrowStronger):
## dark-world "You became stronger." only on violent victories with growth enabled; non-violent
## spare/pacify wins and disabled encounters don't level up/use it; light battles keep LOVE text.
##
## Run: godot --headless --path . --script res://tools/verify_battle_result_growth.gd

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_result_growth] GameBootstrap not initialised")
		quit(1)
		return
	_check_locale()
	await _check_dark_violent_growth()
	await _check_dark_nonviolent_no_growth_text()
	await _check_dark_grow_stronger_disabled()
	await _check_encounter_grow_stronger_metadata()
	await _check_light_love_text()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_result_growth] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_result_growth] FAIL: " + failure)
	print("[verify_battle_result_growth] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _reset_player(light : bool) -> void:
	_boot.party.reset()
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT if light \
		else OverworldRules.WorldMode.DARK)
	_boot.encounters.pending_encounter_id = 0
	_boot.player.lv = 1
	_boot.player.exp_points = 0
	_boot.player.gold = 0
	_boot.player.hp_max = 20
	_boot.player.hp = 20
	_boot.player.atk = 10
	_boot.player.def = 10


func _new_result_battle(light : bool) -> Battle:
	_reset_player(light)
	var battle : Battle = Battle.new()
	battle.name = "VerifyResultGrowth"
	battle.set_process(false)
	root.add_child(battle)
	var ui : BattleUi = battle.ui
	ui.auto_update = false
	ui.background.auto_update = false
	ui.darkener.auto_update = false
	ui.tension_bar.auto_update = false
	ui.menu_layer.auto_update = false
	return battle


func _result_text(battle : Battle) -> String:
	return battle.get_dialog()


func _free_battle(battle : Battle) -> void:
	if battle != null and is_instance_valid(battle):
		battle.queue_free()
	await _ticks(2)


func _check_locale() -> void:
	_check(LangService.translate("battle.result.lv_up") == "* You became stronger.",
		"battle.result.lv_up should be '* You became stronger.' (got '%s')"
			% LangService.translate("battle.result.lv_up"))
	_check(LangService.translate("battle.result.love_increased", "* Your LOVE increased.") == "* Your LOVE increased.",
		"light-world LOVE increased fallback text should stay available")


func _check_dark_violent_growth() -> void:
	var battle : Battle = _new_result_battle(false)
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(0)
	_check(enemy != null, "default battle should have a Dummy enemy")
	if enemy == null:
		await _free_battle(battle)
		return
	enemy.damage(9999.0)
	_check(battle.used_violence, "violent enemy defeat (FIGHT/spell damage) should set used_violence")
	_check(battle.reward_exp == 10 and battle.reward_gold == 5,
		"violent Dummy defeat should still collect EXP/GOLD rewards")
	battle._win_result()
	var text : String = _result_text(battle)
	_check(text.contains("* You became stronger."),
		"dark violent victory with growth should append '* You became stronger.' (got '%s')" % text)
	_check(not text.contains("* Your LOVE increased."),
		"dark world should not use the old LOVE increased wording")
	_check(_boot.player.lv == 2 and _boot.player.exp_points == 10,
		"dark violent victory should level the player via update_lv (lv=%d exp=%d)"
			% [_boot.player.lv, _boot.player.exp_points])
	await _free_battle(battle)


func _check_dark_nonviolent_no_growth_text() -> void:
	var battle : Battle = _new_result_battle(false)
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(0)
	_check(enemy != null, "non-violent scenario should have a Dummy enemy")
	if enemy == null:
		await _free_battle(battle)
		return
	_check(battle.spare_enemy(enemy, false), "spare_enemy should succeed for the Dummy")
	_check(not battle.used_violence, "SPARE should not set used_violence")
	_check(battle.reward_exp == 10 and battle.reward_gold == 5,
		"SPARE should still collect the encounter EXP/GOLD reward")
	battle._win_result()
	var text : String = _result_text(battle)
	_check(not text.contains("* You became stronger.") and not text.contains("* Your LOVE increased."),
		"non-violent dark victory should not use any level-up growth line (got '%s')" % text)
	_check(_boot.player.lv == 1 and _boot.player.exp_points == 10,
		"non-violent dark victory should not trigger update_lv (lv=%d exp=%d)"
			% [_boot.player.lv, _boot.player.exp_points])
	await _free_battle(battle)


func _check_dark_grow_stronger_disabled() -> void:
	var battle : Battle = _new_result_battle(false)
	battle.encounter_grow_stronger = false
	_check(not battle.should_grow_stronger(),
		"encounter_grow_stronger=false should disable should_grow_stronger()")
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(0)
	if enemy == null:
		await _free_battle(battle)
		return
	enemy.damage(9999.0)
	_check(battle.used_violence, "disabled-growth scenario should still record violent defeat")
	battle._win_result()
	var text : String = _result_text(battle)
	_check(not text.contains("* You became stronger.") and not text.contains("* Your LOVE increased."),
		"grow-stronger-disabled encounter should not use the growth line (got '%s')" % text)
	_check(_boot.player.lv == 1,
		"grow-stronger-disabled encounter should not level up the player")
	await _free_battle(battle)


func _check_encounter_grow_stronger_metadata() -> void:
	var ok : bool = _boot.encounters.set_encounter(78, "", EncounterService.DefaultEnemyId, "",
		"* Growth disabled.", "", true, true, false, EncounterService.DefaultSoulX,
		EncounterService.DefaultSoulY, {}, false)
	_check(ok and not _boot.encounters.get_grow_stronger(78),
		"EncounterService.set_encounter should store grow_stronger=false")
	_check(_boot.encounters.get_grow_stronger(0),
		"default encounters should keep grow_stronger=true")
	_boot.encounters.set_encounter(78, "", EncounterService.DefaultEnemyId, "",
		"* Growth disabled.", "", true, true, false, EncounterService.DefaultSoulX,
		EncounterService.DefaultSoulY, {}, true)
	_check(_boot.encounters.get_grow_stronger(78),
		"EncounterService.set_encounter should store grow_stronger=true")


func _check_light_love_text() -> void:
	var battle : Battle = _new_result_battle(true)
	_check(battle.light_world, "LIGHT party world mode should create a light battle")
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(0)
	if enemy == null:
		await _free_battle(battle)
		return
	battle.spare_enemy(enemy, false)
	_check(not battle.used_violence, "light non-violent spare should not set used_violence")
	battle._win_result()
	var text : String = _result_text(battle)
	_check(text.contains("* Your LOVE increased."),
		"light battle level-up should use LOVE increased (got '%s')" % text)
	_check(not text.contains("* You became stronger."),
		"light battle should not use the dark-world 'became stronger' growth text")
	_check(_boot.player.lv == 2,
		"light battle should still update_lv from EXP (lv=%d)" % _boot.player.lv)
	await _free_battle(battle)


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
