extends SceneTree
## Acceptance checks for the Kristal-style enemy spare effect (EnemyBattler:spare):
## a 5-tick ColorMaskFX white flash with SpareSparkle stars, followed by two white AfterImage
## silhouettes (speed_x 4/8, fade over 25/30 ticks); no ordinary alpha fade-out.
##
## Run: godot --headless --path . --script res://tools/verify_battle_spare_effect.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_spare_effect] GameBootstrap not initialised")
		quit(1)
		return
	await _check_spare_effect(false)
	await _check_spare_effect(true)
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_spare_effect] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_spare_effect] FAIL: " + failure)
	print("[verify_battle_spare_effect] %d of %d checks failed" % [_failures.size(), _checks])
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
	battle.name = "VerifySpareEffect"
	root.add_child(battle)
	battle.set_process(false)
	var ui : BattleUi = battle.ui
	ui.auto_update = false
	ui.background.auto_update = false
	ui.darkener.auto_update = false
	ui.tension_bar.auto_update = false
	ui.menu_layer.auto_update = false
	return battle


func _children_named(parent : Node, prefix : String) -> Array[Node]:
	var result : Array[Node] = []
	if parent == null or not is_instance_valid(parent):
		return result
	for child : Node in parent.get_children():
		if String(child.name).begins_with(prefix):
			result.append(child)
	return result


func _sparkles(battle : Battle) -> Array[Node]:
	return _children_named(battle, "SpareSparkle")


func _afterimages(battle : Battle) -> Array[Node]:
	return _children_named(battle, "SpareAfterImage")


func _shader_amount(item : CanvasItem) -> float:
	if item == null or item.material == null:
		return -1.0
	var material : ShaderMaterial = item.material as ShaderMaterial
	if material == null:
		return -1.0
	return float(material.get_shader_parameter("mask_amount"))


func _check_spare_effect(pacified : bool) -> void:
	var battle : Battle = _new_battle()
	await _ticks(1)
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(0)
	_check(enemy != null and enemy.dr_sprite != null,
		"spare %.0f setup should have a DR dummy sprite" % float(pacified))
	if enemy == null or enemy.dr_sprite == null:
		battle.queue_free()
		await _ticks(1)
		return
	var sprite : DrBattleEnemySprite = enemy.dr_sprite
	sprite.auto_update = false
	var enemy_position : Vector2 = enemy.position
	var enemy_sprite_texture : Texture2D = sprite.current_texture
	var source_size : Vector2 = DrBattleEnemySprite.actor_source_size("dummy")
	_check(battle.spare_enemy(enemy, pacified),
		"spare_enemy should accept the dummy (pacified=%s)" % str(pacified))
	_check(battle.enemy_number == 0 and enemy.slot == -1
		and enemy.done_state == ("PACIFIED" if pacified else "SPARED"),
		"spared enemy should leave its slot immediately with SPARED/PACIFIED done_state")
	_check(sprite.spare_started and not sprite.spare_completed
		and sprite.spare_pacified == pacified and sprite.spare_ticks == 0.0
		and sprite.spare_flash_amount == 0.0,
		"spare should start the 5-tick flash timer instead of fading immediately")
	_check(_approx(sprite.modulate.a, 1.0) and sprite.spare_flash_amount == 0.0
		and _shader_amount(sprite) == 0.0,
		"spare should stay fully opaque with an inactive ColorMaskFX (no alpha fade)")
	_check(sprite.material is ShaderMaterial,
		"spare should attach the white ColorMask shader material to the enemy sprite")
	_check(_sparkles(battle).is_empty() and _afterimages(battle).is_empty(),
		"spare should not spawn sparkles/afterimages before its first tick")

	# First tick: +0.2 flash and the first SpareSparkle star inside the actor bounds.
	sprite.step(TICK)
	var sparkles : Array[Node] = _sparkles(battle)
	_check(sprite.spare_ticks == 1.0 and _approx(sprite.spare_flash_amount, 0.2)
		and _approx(_shader_amount(sprite), 0.2),
		"tick 1 should raise the spare flash ColorMaskFX to 0.2")
	_check(_approx(sprite.modulate.a, 1.0) and not enemy.is_queued_for_deletion(),
		"tick 1 should keep the enemy opaque and alive")
	_check(sparkles.size() == 1 and _afterimages(battle).is_empty(),
		"tick 1 should spawn one SpareSparkle and no afterimage yet")
	if sparkles.size() == 1:
		var sparkle : DrBattleFxSprite = sparkles[0] as DrBattleFxSprite
		_check(sparkle.auto_update == false,
			"spare effects should inherit the sprite's manual-step test mode")
		_check(sparkle.frames.size() == 6
			and sparkle.frames[0] != null and sparkle.frames[0].get_size() == Vector2(13.0, 13.0),
			"SpareSparkle should use the 6-frame spare/star animation")
		_check(_approx(sparkle.frame_duration, 0.25) and sparkle.loop_frames,
			"SpareSparkle should play at 0.25s per frame, looping (Kristal play(0.25, true))")
		_check(sparkle.tint == Color.WHITE and sparkle.scale == Vector2(2.0, 2.0)
			and _approx(sparkle.alpha, 2.0),
			"SpareSparkle should be white, 2x scale, starting alpha 2")
		_check(_approx(sparkle.velocity.x, -3.0) and _approx(sparkle.velocity.y, 0.0)
			and _approx(sparkle.velocity_friction, 0.05)
			and _approx(sparkle.rotation_speed, deg_to_rad(10.0))
			and _approx(sparkle.fade_speed, 0.1),
			"SpareSparkle should match Kristal physics (speed_x -3, friction 0.05, spin 10deg, fade 0.1)")
		_check(sparkle.position.x >= enemy_position.x - source_size.x * 2.0 * 0.5 - 0.001
			and sparkle.position.x <= enemy_position.x + source_size.x * 2.0 * 0.5 + 0.001
			and sparkle.position.y >= enemy_position.y - source_size.y * 2.0 - 0.001
			and sparkle.position.y <= enemy_position.y + 0.001,
			"SpareSparkle should spawn within the 2x enemy bounds (got %s around %s)"
				% [str(sparkle.position), str(enemy_position)])
		var start_sparkle_pos : Vector2 = sparkle.position
		var start_sparkle_angle : float = sparkle.rotation
		sparkle.step(TICK)
		_check(sparkle.position.x < start_sparkle_pos.x
			and sparkle.rotation > start_sparkle_angle
			and _approx(sparkle.alpha, 1.9),
			"SpareSparkle should drift left, spin and fade independently")
		_check(sparkle.velocity.x > -3.0 and sparkle.velocity.x < 0.0,
			"SpareSparkle horizontal speed should decay by friction (got %.3f)" % sparkle.velocity.x)

	# Ticks 2..4 keep spawning one sparkle per reference tick with no afterimage yet.
	for expected_tick : int in range(2, 5):
		sprite.step(TICK)
		_check(sprite.spare_ticks == float(expected_tick)
			and _approx(sprite.spare_flash_amount, 0.2 * float(expected_tick)),
			"tick %d should advance the flash to %.1f" % [expected_tick, 0.2 * float(expected_tick)])
		_check(_sparkles(battle).size() == expected_tick,
			"tick %d should have spawned %d SpareSparkle stars" % [expected_tick, expected_tick])
		_check(_afterimages(battle).is_empty() and not enemy.is_queued_for_deletion()
			and _approx(sprite.modulate.a, 1.0),
			"ticks 1..4 should keep the enemy opaque and alive with no afterimages")

	# Tick 5: flash reaches 1, two white moving afterimages spawn and the enemy is removed.
	sprite.step(TICK)
	var afterimages : Array[Node] = _afterimages(battle)
	_check(sprite.spare_completed and sprite.spare_ticks == 5.0
		and _approx(sprite.spare_flash_amount, 1.0) and _approx(_shader_amount(sprite), 1.0),
		"tick 5 should complete the spare flash at ColorMask amount 1")
	_check(enemy.is_queued_for_deletion(),
		"the enemy should be removed on the 5th spare tick (no fade-out period)")
	_check(_sparkles(battle).size() == 5,
		"the 5-tick spare flash should emit 5 SpareSparkle stars (got %d)" % _sparkles(battle).size())
	_check(afterimages.size() == 2,
		"the spare completion should spawn two AfterImage silhouettes (got %d)" % afterimages.size())
	if afterimages.size() == 2:
		var first : DrBattleAfterImage = afterimages[0] as DrBattleAfterImage
		var second : DrBattleAfterImage = afterimages[1] as DrBattleAfterImage
		_check(String(first.name) == "SpareAfterImage1" and String(second.name) == "SpareAfterImage2",
			"spare afterimages should be named SpareAfterImage1/2")
		_check(first.texture == enemy_sprite_texture and second.texture == enemy_sprite_texture,
			"spare afterimages should copy the enemy's current idle frame")
		_check(first.position == enemy_position and second.position == enemy_position
			and first.scale == Vector2(2.0, 2.0) and second.scale == Vector2(2.0, 2.0),
			"spare afterimages should start at the 2x enemy bottom-centre position")
		_check(first.z_index == DrBattleEnemySprite.SPARE_AFTERIMAGE_Z
			and second.z_index == DrBattleEnemySprite.SPARE_AFTERIMAGE_Z,
			"spare afterimages should sit just behind the enemy battler layer (z=199)")
		_check(_approx(first.alpha, 0.7) and _approx(second.alpha, 0.4),
			"spare afterimage start alphas should be 0.7 and 0.4")
		_check(_approx(first.fade_speed, (1.0 / 25.0) * 0.7, 0.00001)
			and _approx(second.fade_speed, (1.0 / 30.0) * 0.4, 0.00001),
			"spare afterimage fade speeds should be (1/25)*0.7 and (1/30)*0.4 per tick")
		_check(_approx(first.velocity.x, 4.0) and _approx(first.velocity.y, 0.0)
			and _approx(second.velocity.x, 8.0) and _approx(second.velocity.y, 0.0),
			"spare afterimages should move right at speed_x 4 and 8 px/tick")
		_check(first.color_mask_amount == 1.0 and second.color_mask_amount == 1.0
			and _shader_amount(first) == 1.0 and _shader_amount(second) == 1.0,
			"spare afterimages should use full white ColorMaskFX silhouettes")
		_check(first.auto_update == false and second.auto_update == false,
			"spare afterimages should inherit the sprite's manual-step test mode")
		first.step(TICK)
		second.step(TICK)
		_check(_approx(first.position.x, enemy_position.x + 4.0)
			and _approx(second.position.x, enemy_position.x + 8.0)
			and _approx(first.alpha, 0.7 - (1.0 / 25.0) * 0.7)
			and _approx(second.alpha, 0.4 - (1.0 / 30.0) * 0.4),
			"spare afterimages should move and fade by their per-tick speeds")
		for _i : int in range(24):
			first.step(TICK)
		_check(first.alpha == 0.0 and first.is_queued_for_deletion(),
			"spare afterimage 1 should disappear after its 25-tick fade")
		for _i : int in range(29):
			second.step(TICK)
		_check(second.alpha == 0.0 and second.is_queued_for_deletion(),
			"spare afterimage 2 should disappear after its 30-tick fade")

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
