extends SceneTree
## Phase 4 acceptance checks for the DR enemy phase:
## party defense/defending damage formulas, bullet collisions hurting targeted party members,
## down/revive state, whole-party wipe detection, skipped downed members in action select,
## Heal Prayer revival, item healing/target restrictions and floating DR party popups.
##
## Run: godot --headless --path . --script res://tools/verify_battle_ui_enemy_phase.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null
var _battle : Battle = null
var _flow : DrBattleFlow = null
var _ui : BattleUi = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_ui_enemy_phase] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()

	_check_damage_formulas()
	await _create_battle()
	_check_party_damage_and_down_state()
	_check_bullet_collisions()
	_check_popups()
	await _check_downed_member_skipped_and_revived()
	_check_item_targeting()
	_check_party_wipe_and_victory_revive()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_ui_enemy_phase] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_ui_enemy_phase] FAIL: " + failure)
	print("[verify_battle_ui_enemy_phase] %d of %d checks failed" % [_failures.size(), _checks])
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


func _press(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	_flow.handle_input()
	_boot.input.remove_state_override(input_id)


func _step_shell(frames : int = 1, delta : float = TICK) -> void:
	for _i : int in frames:
		_ui.step(delta)
		for box : DrBattleActionBox in _ui.action_boxes:
			box.step(delta)
		if _ui.tension_bar != null:
			_ui.tension_bar.step(delta)
		if _ui.menu_layer != null:
			_ui.menu_layer.step(delta)


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _enemy() -> BattleEnemy:
	return _battle.enemy_for_menu_choice(0) if _battle != null else null


# ---------------------------------------------------------------------------------------
# Pure formulas
# ---------------------------------------------------------------------------------------

func _check_damage_formulas() -> void:
	var susie : BattlePartyMember = BattlePartyMember.create("susie_dark", false, _boot)
	var ralsei : BattlePartyMember = BattlePartyMember.create("ralsei_dark_ch1", false, _boot)
	var kris : BattlePartyMember = BattlePartyMember.create("kris_dark", false, _boot)
	_check(susie.hp_max == 110 and susie.defense == 2, "Susie should have 110 max HP and 2 DEF")
	_check(kris.hp_max == 90 and kris.hp == 90 and kris.attack == 10 and kris.defense == 2,
		"Kris should use Deltarune Chapter 1 base stats (90 HP / ATK 10 / DEF 2)")
	_check(_boot.player.hp_max == 90 and _boot.player.hp == 90,
		"legacy 20 HP PlayerService record should be widened to the Deltarune 90 HP max")

	# Equipment bonuses and active battle temporary stats feed Kris' battle ATK/DEF.
	_boot.player.atk_item = 3
	_boot.player.def_item = 3
	_boot.player.set_battle_active(true)
	_boot.player.battle_temp_atk = 2
	_boot.player.battle_temp_def = 1
	kris.sync_from_services(_boot)
	_check(kris.attack == 10 + 3 + 2 and kris.defense == 2 + 3 + 1,
		"Kris ATK/DEF should add equipment and active battle temp stats")
	_boot.player.atk_item = 0
	_boot.player.def_item = 0
	_boot.player.clear_battle_temps()
	_boot.player.set_battle_active(false)
	kris.sync_from_services(_boot)
	_check(kris.attack == 10 and kris.defense == 2,
		"Kris ATK/DEF should return to the base stats without equipment/temps")

	# Kristal calculateDamage: 30 -> 27 -> 24 with DEF 2 (thresholds 22 / 13.75).
	_check(susie.calculate_incoming_damage(30) == 24,
		"DEF 2 should reduce 30 by 3 twice to 24 (got %d)" % susie.calculate_incoming_damage(30))
	_check(susie.calculate_incoming_damage(5) == 3,
		"DEF 2 should reduce 5 to 3 (got %d)" % susie.calculate_incoming_damage(5))
	_check(susie.calculate_incoming_damage(1) == 1, "damage should never drop below 1")
	_check(susie.calculate_incoming_damage(0) == 0, "zero incoming damage should stay 0")

	susie.defending = true
	_check(susie.calculate_incoming_damage(30, false, false) == 16,
		"single-target Defend should reduce 24 with ceil(2*24/3)=16")
	_check(susie.calculate_incoming_damage(30, true, false) == 18,
		"all-target Defend should reduce 24 with ceil(3*24/4)=18")
	_check(susie.calculate_incoming_damage(30, false, true) == 30
		and susie.calculate_incoming_damage(30, true, true) == 30,
		"exact damage should bypass defense and Defend")
	_check(susie.calculate_incoming_damage(5, false, false) == 2,
		"DEF 2 + Defend should reduce 5 -> 3 -> ceil(2)=2")
	_check(susie.calculate_incoming_damage(5, true, false) == 3,
		"DEF 2 + all-target Defend should reduce 5 -> 3 -> ceil(9/4)=3")
	susie.defending = false

	# Defense thresholds use max HP/5 and max HP/8 (Ralsei 70 HP: 14 / 8.75).
	_check(ralsei.calculate_incoming_damage(12) == 8,
		"Ralsei DEF 2 should reduce 12 by 2 twice to 8 (got %d)" % ralsei.calculate_incoming_damage(12))

	# apply_incoming_damage clamps to remaining HP and downs at 0.
	susie.hp = 110
	susie.defense = 0
	_check(susie.apply_incoming_damage(7) == 7 and susie.hp == 103 and not susie.down,
		"apply_incoming_damage should lower HP without downing above 0")
	susie.hp = 5
	susie.selected_action = "fight"
	susie.defending = true
	var lost : int = susie.apply_incoming_damage(10)
	_check(lost == 5 and susie.hp == 0, "lethal damage should clamp HP at 0 and report actual loss")
	_check(susie.down and not susie.is_active(), "0 HP should down the member")
	_check(susie.defending == false and susie.selected_action == "",
		"downing should clear Defend/selected action state")
	_check(susie.head_icon_name == "head_hurt", "downed member should use the head_hurt icon")
	var restored : int = susie.heal(20)
	_check(restored == 20 and susie.hp == 20 and not susie.down and susie.is_active(),
		"healing a downed member should revive them")
	_check(susie.head_icon_name == "head", "revived member should return to the head icon")
	susie.hp = 0
	susie.down = true
	var zero_heal : int = susie.heal(0)
	_check(zero_heal == 0 and susie.down, "zero heal should not revive a downed member")

	# Kris damage/heal mirrors PlayerService and down state.
	var kris_max : int = kris.hp_max
	kris.defense = 0
	kris.hp = 5
	kris.hp_max = maxi(kris_max, 20)
	kris.hp = 5
	var kris_lost : int = kris.apply_incoming_damage(99)
	_check(kris_lost == 5 and kris.hp == 0 and _boot.player.hp == 0 and kris.down,
		"lethal damage to Kris should sync PlayerService HP and down state")
	var kris_heal : int = kris.heal(4)
	_check(kris_heal == 4 and kris.hp == 4 and _boot.player.hp == 4 and not kris.down,
		"healing Kris should clear down and sync PlayerService")
	kris.hp_max = 90
	_boot.player.hp_max = 90
	_boot.player.hp = _boot.player.hp_max
	kris.sync_from_services(_boot)
	kris.reset_head_icon()


# ---------------------------------------------------------------------------------------
# Battle setup
# ---------------------------------------------------------------------------------------

func _create_battle() -> void:
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.player.hp = _boot.player.hp_max
	_battle = Battle.new()
	_battle.name = "VerifyBattleP4"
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
	_flow = _battle.dr_flow
	await _ticks(1)
	_force_ui_shown()
	_step_shell(30)


func _force_ui_shown() -> void:
	_ui.shown = true
	_ui.animate_out = false
	_ui.animation_done = true
	_ui.animation_timer = 13.0
	_ui.animation_y = 155.0
	_ui.animation_y_lag = 0.0
	_ui.position = Vector2(0.0, DrBattleUiTheme.UI_SHOWN_Y)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.data_offset = 0.0
		box.box_y = 0.0
		box.selection_siner = 0.0


func _reset_party() -> void:
	_clear_inputs()
	if _boot.dialog != null:
		_boot.dialog.clear()
	if _boot.player != null:
		_boot.player.hp = _boot.player.hp_max
	for member : BattlePartyMember in _battle.party_members:
		if member == null:
			continue
		member.hp = member.hp_max
		member.hp_max = maxi(member.hp_max, 1)
		member.down = false
		member.sleeping = false
		member.defending = false
		member.selected_action = ""
		member.reset_for_turn()
	_battle.set_tension(0.0)
	_battle.reduced_tension = false
	_battle.set_tension_preview(0.0)
	_battle.reward_exp = 0
	_battle.reward_gold = 0
	if _battle.enemy_number == 0:
		_battle.set_enemy("battle_enemy", 1)
	var enemy : BattleEnemy = _enemy()
	if enemy != null:
		enemy.hp_max = 500.0
		enemy.hp = 500.0
		enemy.mercy = 0.0
		enemy.tired = false
		enemy.spareable = false
		enemy.def = 0.0
		enemy.atk = 4.0
		enemy.selectable = true
	_battle.set_state(BattleState.Menu)
	_force_ui_shown()
	_step_shell(30)


func _count_children_named(node : Node, prefix : String) -> int:
	var count : int = 0
	for child : Node in node.get_children():
		if child.name.begins_with(prefix):
			count += 1
	return count


# ---------------------------------------------------------------------------------------
# Battle.hurt_party / down state
# ---------------------------------------------------------------------------------------

func _check_party_damage_and_down_state() -> void:
	_reset_party()
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]

	# Single explicit target: only Susie is hit and Defend reduces single-target damage.
	var susie_expected : int = susie.calculate_incoming_damage(10, false, false)
	var before : Array[int] = [kris.hp, susie.hp, ralsei.hp]
	var hit : Array[BattlePartyMember] = _battle.hurt_party(10, "INDEX", 1)
	_check(hit.size() == 1 and hit[0] == susie, "INDEX hit should damage only Susie")
	_check(susie.hp == before[1] - susie_expected, "Susie should take the calculated damage")
	_check(kris.hp == before[0] and ralsei.hp == before[2],
		"INDEX hit should leave other party members untouched")
	_check(_count_children_named(_battle, "PartyDamagePopup") >= 1,
		"party damage should spawn a floating damage popup")

	susie.defending = true
	var defend_expected : int = susie.calculate_incoming_damage(10, false, false)
	_check(defend_expected < susie_expected, "defending should reduce incoming damage")
	var hp_before_defend : int = susie.hp
	_battle.hurt_party(10, "INDEX", 1)
	_check(susie.hp == hp_before_defend - defend_expected,
		"defending Susie should take the reduced single-target damage")
	susie.defending = false

	# Exact damage bypasses reduction.
	var hp_before_exact : int = susie.hp
	_battle.hurt_party(10, "INDEX", 1, true)
	_check(susie.hp == hp_before_exact - 10, "exact damage should subtract the raw amount")

	# ALL hits every active member with the 3/4 defending multiplier for defenders.
	_reset_party()
	susie.defending = true
	ralsei.defending = true
	var expected_all : Array[int] = [
		kris.calculate_incoming_damage(12, true, false),
		susie.calculate_incoming_damage(12, true, false),
		ralsei.calculate_incoming_damage(12, true, false),
	]
	var before_all : Array[int] = [kris.hp, susie.hp, ralsei.hp]
	var hit_all : Array[BattlePartyMember] = _battle.hurt_party(12, "ALL")
	_check(hit_all.size() == 3, "ALL should hit all three active members")
	_check(kris.hp == before_all[0] - expected_all[0]
		and susie.hp == before_all[1] - expected_all[1]
		and ralsei.hp == before_all[2] - expected_all[2],
		"ALL damage should match each member's all-target formula (%s vs %s)" % [str(expected_all), str(before_all)])

	# Zero damage / empty party guards.
	var counts_before : int = kris.hp + susie.hp + ralsei.hp
	_check(_battle.hurt_party(0, "ALL").is_empty() and kris.hp + susie.hp + ralsei.hp == counts_before,
		"zero damage should not hurt anyone")

	# ANY targets the only active member when the others are down.
	_reset_party()
	_reset_party()
	kris = _battle.party_members[0]
	susie = _battle.party_members[1]
	ralsei = _battle.party_members[2]
	kris.hp = 0
	kris.down = true
	ralsei.hp = 0
	ralsei.down = true
	susie.defending = false
	var susie_before : int = susie.hp
	var hit_any : Array[BattlePartyMember] = _battle.hurt_party(5, "ANY")
	_check(hit_any.size() == 1 and hit_any[0] == susie and susie.hp < susie_before,
		"ANY should hit the sole remaining active member (Susie)")

	# Explicit index pointing at a downed member retargets an active one instead.
	_reset_party()
	kris = _battle.party_members[0]
	susie = _battle.party_members[1]
	ralsei = _battle.party_members[2]
	ralsei.hp = 0
	ralsei.down = true
	var kris_before : int = kris.hp
	var susie_before2 : int = susie.hp
	var hit_retarget : Array[BattlePartyMember] = _battle.hurt_party(5, "INDEX", 2)
	_check(hit_retarget.size() == 1 and hit_retarget[0] != ralsei,
		"targeting a downed member should fall back to an active member")
	_check(ralsei.hp == 0 and (kris.hp < kris_before or susie.hp < susie_before2),
		"downed target should stay at 0 while an active member takes the hit")

	# Downing and healing back up.
	_reset_party()
	susie = _battle.party_members[1]
	susie.defense = 0
	susie.hp = 3
	var hit_down : Array[BattlePartyMember] = _battle.hurt_party(20, "INDEX", 1)
	_check(hit_down.size() == 1 and susie.hp == 0 and susie.down and not susie.is_active(),
		"lethal hit should down Susie")
	_check(not _battle.is_party_down() and not _battle._player_died,
		"one downed member should not count as a party wipe")
	_check(DrBattlePartyPopup.spawn_damage(_battle, 1, 0, false) != null,
		"damage popup factory should work for a 0-value hit")
	# Heal Prayer uses member.heal through the flow; direct heal check first.
	_check(susie.heal(23) == 23 and susie.hp == 23 and not susie.down and susie.is_active(),
		"healing downed Susie should revive her")
	susie.defense = 2


# ---------------------------------------------------------------------------------------
# Bullet collisions -> party damage
# ---------------------------------------------------------------------------------------

func _check_bullet_collisions() -> void:
	_reset_party()
	var enemy : BattleEnemy = _enemy()
	enemy.atk = 4.0
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]
	_battle.soul.inv = 0
	_battle.soul.position = Vector2(320.0, 320.0)

	var bullet : BattleBulletTest = BattleBulletTest.new()
	bullet.name = "TestBulletSingle"
	bullet.velocity = Vector2.ZERO
	bullet.source_enemy_slot = 1
	bullet.target_mode = "ANY"
	bullet.target_party_index = 2
	bullet.damage = -1
	_battle.spawn_bullet(bullet, _battle.soul.position)
	_check(bullet.get_bullet_damage() == 20,
		"bullet should derive damage 20 from enemy ATK 4 (Kristal ATK * 5)")
	_check(bullet.get_target_mode() == "INDEX", "explicit target_party_index should force INDEX mode")
	var ralsei_expected : int = ralsei.calculate_incoming_damage(20, false, false)
	var hp_before : Array[int] = [kris.hp, susie.hp, ralsei.hp]
	bullet.step(0.0)
	_check(ralsei.hp == hp_before[2] - ralsei_expected,
		"bullet collision should damage the targeted party member (got %d, expected %d)"
			% [ralsei.hp, hp_before[2] - ralsei_expected])
	_check(kris.hp == hp_before[0] and susie.hp == hp_before[1],
		"single-target bullet should not hurt other members")
	_check(_battle.soul.inv > 0, "soul hurt should grant invulnerability frames")
	_check(bullet.destroyed, "a bullet should be consumed on its first soul contact")
	var ralsei_after_hit : int = ralsei.hp
	bullet.step(0.0)
	_check(ralsei.hp == ralsei_after_hit, "destroyed bullet should not hit again")

	# A bullet touching the soul during invulnerability frames is still consumed, without damage.
	_battle.soul.position = Vector2(320.0, 320.0)
	var inv_bullet : BattleBulletTest = BattleBulletTest.new()
	inv_bullet.damage = 20
	inv_bullet.target_party_index = 2
	_battle.spawn_bullet(inv_bullet, _battle.soul.position)
	inv_bullet.step(0.0)
	_check(inv_bullet.destroyed and ralsei.hp == ralsei_after_hit,
		"invulnerability contact should consume the bullet without damaging the party")

	# Clear invulnerability and let an ALL-target bullet hit everyone with 3/4 defend reduction.
	_reset_party()
	kris = _battle.party_members[0]
	susie = _battle.party_members[1]
	ralsei = _battle.party_members[2]
	susie.defending = true
	_battle.soul.inv = 0
	_battle.soul.position = Vector2(300.0, 320.0)
	var expected_all : Array[int] = [
		kris.calculate_incoming_damage(5, true, false),
		susie.calculate_incoming_damage(5, true, false),
		ralsei.calculate_incoming_damage(5, true, false),
	]
	var before_all : Array[int] = [kris.hp, susie.hp, ralsei.hp]
	var all_bullet : BattleBulletTest = BattleBulletTest.new()
	all_bullet.name = "TestBulletAll"
	all_bullet.velocity = Vector2.ZERO
	all_bullet.damage = 5
	all_bullet.target_mode = "ALL"
	_check(all_bullet.get_bullet_damage() == 5 and all_bullet.get_target_mode() == "ALL",
		"explicit bullet damage/target should be preserved")
	_battle.spawn_bullet(all_bullet, Vector2(300.0, 320.0))
	all_bullet.step(0.0)
	_check(kris.hp == before_all[0] - expected_all[0]
		and susie.hp == before_all[1] - expected_all[1]
		and ralsei.hp == before_all[2] - expected_all[2],
		"ALL bullet should apply the all-target formula to every member")

	# Explicit damage and default fallback.
	var direct_bullet : BattleBulletTest = BattleBulletTest.new()
	direct_bullet.damage = 9
	direct_bullet.target_mode = "INDEX"
	direct_bullet.target_party_index = 1
	_check(direct_bullet.get_bullet_damage() == 9, "explicit bullet damage should win over ATK")
	var fallback_bullet : BattleBulletTest = BattleBulletTest.new()
	_check(fallback_bullet.get_bullet_damage() == 0,
		"unconfigured bullet without an attacker should default to 0 damage")
	_battle.soul.inv = 0
	susie.defending = false
	var susie_before : int = susie.hp
	var susie_expected : int = susie.calculate_incoming_damage(9, false, false)
	direct_bullet.position = _battle.soul.position
	_battle.spawn_bullet(direct_bullet, _battle.soul.position)
	_battle.call_soul_event_bullet_collision(direct_bullet)
	_check(susie.hp == susie_before - susie_expected,
		"hurt_party_from_bullet should use explicit damage/target index")
	direct_bullet.free()
	fallback_bullet.free()


# ---------------------------------------------------------------------------------------
# Floating popups
# ---------------------------------------------------------------------------------------

func _check_popups() -> void:
	_reset_party()
	var enemy : BattleEnemy = _enemy()
	if enemy != null:
		enemy.hit_count = 0

	# Kristal DamageNumber fonts/strips.
	_check(DrBattleAssets.texture(DrBattleAssets.FONT_BIGNUMBERS_PATH) != null
		and DrBattleAssets.texture(DrBattleAssets.FONT_BIGNUMBERS_PATH).get_size() == Vector2(421.0, 20.0),
		"bignumbers.png should import as the 421x20 20px glyph strip")
	_check(DrBattleAssets.texture(DrBattleAssets.FONT_GOLDNUMBERS_PATH) != null
		and DrBattleAssets.texture(DrBattleAssets.FONT_GOLDNUMBERS_PATH).get_size() == Vector2(442.0, 20.0),
		"goldnumbers.png should import as the 442x20 20px glyph strip")
	_check(DrBattleNumberFont.texture(DrBattleNumberFont.BIGNUMBERS) != null
		and DrBattleNumberFont.texture(DrBattleNumberFont.GOLDNUMBERS) != null,
		"DrBattleNumberFont should resolve both number strips")
	_check(DrBattleNumberFont.glyph_index("bignumbers", "2") == 3
		and DrBattleNumberFont.glyph_index("bignumbers", "+") == 11
		and DrBattleNumberFont.glyph_index("goldnumbers", "$") == 20,
		"glyph lookup should follow Kristal's glyph strings")
	_check(DrBattleNumberFont.glyph_source_rect("bignumbers", "0") == Rect2(22.0, 0.0, 20.0, 20.0)
		and DrBattleNumberFont.glyph_source_rect("goldnumbers", "$") == Rect2(421.0, 0.0, 20.0, 20.0),
		"glyph source cells should start at x=1 and stride 21 px")
	_check(_approx(DrBattleNumberFont.text_width("bignumbers", "27"), 40.0),
		"each number glyph should advance 20 px")

	# Non-fatal party damage: white bignumbers DamageNumber.
	var popup : DrBattlePartyPopup = DrBattlePartyPopup.spawn_damage(_battle, 1, 27, false)
	_check(popup != null and popup.type == "damage" and popup.text == "27"
		and popup._font_name == DrBattleNumberFont.BIGNUMBERS and popup._texture == null,
		"party damage should use the bignumbers font with text 27")
	_check(popup.member_index == 1 and popup.color == Color.WHITE,
		"party damage should be white and remember the member index")
	_check(_approx(popup.width, 40.0) and _approx(popup.height, 20.0)
		and popup.z_index == DrBattleDamageNumber.LAYER_Z,
		"damage number should measure 40x20 and sit on the damage_numbers layer")
	_check(popup.kill_others and popup.delay == 2.0 and popup.position == Vector2(90.0, 191.0),
		"party damage should spawn at Susie's Kristal status point with kill_others/delay 2")
	popup.auto_update = false
	var x0 : float = popup.position.x
	var y0 : float = popup.position.y
	popup.step(TICK)
	popup.step(TICK)
	_check(popup.timer == 2.0 and popup.do_once and _approx(popup.stretch, 0.6)
		and popup.position == Vector2(x0, y0),
		"delay tick should start the pop (stretch 0.6) before moving")
	_check(_approx(popup.speed_x, 9.0) and popup.speed_y < 0.0
		and _approx(popup.current_scale().x, 1.4) and _approx(popup.current_scale().y, 0.6),
		"after the pop trigger the number flies right/up and squashes")
	popup.step(TICK)
	_check(popup.position.x > x0 and popup.position.y < y0,
		"physics should move the number right and upward after its delay")
	_check(_approx(popup.stretch, 1.0) and popup.current_scale() == Vector2(1.0, 1.0),
		"pop stretch should settle to 1.0")
	popup.step(TICK)
	_check(popup.stretch_done and _approx(popup.stretch, 1.0),
		"stretch past 1.2 should snap back to 1 and stay done")
	for _i : int in range(20):
		popup.step(TICK)
	_check(popup.bounces >= 1, "number should bounce off its start height")
	for _i : int in range(80):
		popup.step(TICK)
	_check(popup.is_queued_for_deletion() and popup.kill > 1.0,
		"DamageNumber should rise/fade out and free itself after its 35-tick hold")

	# Fatal party damage shows the red DOWN message instead of a number.
	var down_popup : DrBattlePartyPopup = DrBattlePartyPopup.spawn_damage(_battle, 1, 27, true)
	_check(down_popup != null and down_popup.type == "msg"
		and down_popup.texture_name == "msg/down" and down_popup._texture != null
		and down_popup.text.is_empty(), "fatal damage should spawn the msg/down sprite")
	_check(down_popup.color == DrBattlePartyPopup.OPPONENT_DOWN_COLOR and down_popup.kill_others,
		"DOWN message should be red and kill other numbers")
	_check(down_popup.name.begins_with("PartyStatusPopup"),
		"fatal damage popup should be a readable status node")

	# Heal number uses lime bignumbers; revived adds the UP status.
	var heal_popup : DrBattlePartyPopup = DrBattlePartyPopup.spawn_heal(_battle, 2, 15, true)
	_check(heal_popup != null and heal_popup.type == "heal" and heal_popup.text == "15"
		and heal_popup._font_name == DrBattleNumberFont.BIGNUMBERS and heal_popup._texture == null
		and heal_popup.color == DrBattlePartyPopup.HEAL_COLOR and heal_popup.delay == 8.0,
		"heal popup should show lime bignumbers 15 with delay 8")
	_check(not heal_popup.kill_others and heal_popup.member_index == 2,
		"heal number should stack without killing others")
	var status_popups : int = _count_children_named(_battle, "PartyStatusPopup")
	_check(status_popups >= 2, "revive should add an UP status popup (plus the DOWN one)")

	var up_popup : DrBattlePartyPopup = DrBattlePartyPopup.spawn_status(
		_battle, 0, "msg/up", DrBattlePartyPopup.HEAL_COLOR, false, 1.0)
	_check(up_popup != null and up_popup.type == "msg" and up_popup._texture != null
		and up_popup.texture_name == "msg/up" and up_popup.delay == 1.0,
		"spawn_status should load the msg/up sprite with the requested delay")

	# Enemy damage uses bignumbers and the attacker's damage colour, stacking by hit_count.
	var attacker_color : Color = Color(0.8, 0.6, 0.8, 1.0)
	if enemy != null:
		enemy.hit_count = 0
		var enemy_popup : DrBattleDamageNumber = DrBattleDamageNumber.spawn_enemy_status(
			_battle, enemy, "damage", 42, attacker_color, false, 2.0)
		_check(enemy_popup != null and enemy_popup.type == "damage" and enemy_popup.text == "42"
			and enemy_popup._font_name == DrBattleNumberFont.BIGNUMBERS
			and enemy_popup._texture == null,
			"enemy damage should use bignumbers text 42")
		_check(enemy_popup.color == attacker_color and not enemy_popup.kill_others
			and enemy.hit_count == 1,
			"enemy damage should be tinted by the attacker and increment hit_count")
		_check(enemy_popup.position == enemy.center_pos + Vector2(4.0, 20.0),
			"first enemy number should spawn at center + (4,20)")
		var second_enemy_popup : DrBattleDamageNumber = DrBattleDamageNumber.spawn_enemy_status(
			_battle, enemy, "damage", 7, attacker_color, false, 2.0)
		_check(second_enemy_popup.position == enemy.center_pos + Vector2(4.0, 0.0)
			and enemy.hit_count == 2,
			"second hit should stack 20 px upward via hit_count")
		var kill_popup : DrBattleDamageNumber = DrBattleDamageNumber.spawn_enemy_status(
			_battle, enemy, "msg", "miss", attacker_color, true, 2.0)
		_check(kill_popup.position == enemy.center_pos + Vector2(4.0, 20.0)
			and enemy.hit_count == 2 and kill_popup.kill_others
			and kill_popup.texture_name == "msg/miss" and kill_popup._texture != null,
			"kill=true status should not stack/increment and should load msg/miss")

	# EnemyBattler:addMercy() emits the floating +/-X% status and mercyadd feedback.
	if enemy != null:
		enemy.mercy = 0.0
		enemy.hit_count = 0
		enemy.add_mercy(20.0)
		var mercy_added : DrBattleDamageNumber = null
		for child : Node in _battle.get_children():
			if child is DrBattleDamageNumber and (child as DrBattleDamageNumber).type == "mercy":
				mercy_added = child as DrBattleDamageNumber
		_check(_approx(enemy.mercy, 20.0) and mercy_added != null
			and mercy_added.text == "+20%" and mercy_added.color == Color.WHITE
			and mercy_added.position == enemy.center_pos + Vector2(4.0, 20.0)
			and enemy.hit_count == 1,
			"addMercy(20) should raise MERCY and show +20% at the enemy center (+4,+20)")
		enemy.add_mercy(100.0)
		var full_mercy_popup : DrBattleDamageNumber = null
		for child : Node in _battle.get_children():
			if child is DrBattleDamageNumber and (child as DrBattleDamageNumber).texture_name == "msg/mercy":
				full_mercy_popup = child as DrBattleDamageNumber
		_check(_approx(enemy.mercy, 100.0) and full_mercy_popup != null
			and full_mercy_popup.color == Color(0.0, 1.0, 0.0, 1.0)
			and full_mercy_popup.position == enemy.center_pos + Vector2(4.0, 0.0)
			and enemy.hit_count == 2,
			"addMercy(100) should clamp at 100 and show lime msg/mercy stacked 20px upward")
		enemy.add_mercy(0.0)
		var zero_mercy_popup : DrBattleDamageNumber = null
		for child : Node in _battle.get_children():
			if child is DrBattleDamageNumber and (child as DrBattleDamageNumber).texture_name == "msg/miss":
				zero_mercy_popup = child as DrBattleDamageNumber
		_check(zero_mercy_popup != null and enemy.hit_count == 3,
			"addMercy(0) should emit a MISS status at the enemy")

	# Gold numbers for MERCY percentages, darkening negative values.
	var mercy_popup : DrBattleDamageNumber = DrBattleDamageNumber.new()
	mercy_popup.setup("mercy", 50, Color.WHITE)
	_check(mercy_popup.type == "mercy" and mercy_popup.text == "+50%"
		and mercy_popup._font_name == DrBattleNumberFont.GOLDNUMBERS
		and not mercy_popup.darken, "positive MERCY should use goldnumbers with a + prefix")
	mercy_popup.setup("mercy", -10, Color.WHITE)
	_check(mercy_popup.text == "-10%" and mercy_popup.darken,
		"negative MERCY should render -10% darkened")
	mercy_popup.setup("mercy", 100, Color.WHITE)
	_check(mercy_popup.type == "msg" and mercy_popup.texture_name == "msg/mercy"
		and mercy_popup._texture != null, "100% MERCY should use the msg/mercy sprite")
	mercy_popup.free()

	# kill_others marks older visible numbers as killing.
	_reset_party()
	var old_popup : DrBattlePartyPopup = DrBattlePartyPopup.spawn_status(
		_battle, 0, "msg/up", DrBattlePartyPopup.HEAL_COLOR, false, 1.0)
	old_popup.auto_update = false
	old_popup.step(TICK)
	old_popup.step(TICK)
	_check(old_popup.timer >= 1.0 and not old_popup.killing, "first status should stay alive")
	var killer : DrBattlePartyPopup = DrBattlePartyPopup.spawn_damage(_battle, 1, 27, false)
	_check(killer.kill_others and old_popup.killing,
		"a kill_others number should kill older visible siblings")

	# Spawn names/counts used by the battle and tests.
	_check(_count_children_named(_battle, "PartyDamagePopup") >= 1
		and _count_children_named(_battle, "PartyHealPopup") >= 1
		and _count_children_named(_battle, "PartyStatusPopup") >= 1,
		"popup factories should add named popup nodes under Battle")


# ---------------------------------------------------------------------------------------
# Downed member skipped in action select + Heal Prayer revival
# ---------------------------------------------------------------------------------------

func _check_downed_member_skipped_and_revived() -> void:
	# Scenario A: Susie down -> action select jumps from Kris to Ralsei.
	_reset_party()
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]
	susie.hp = 0
	susie.down = true
	susie.selected_action = ""
	susie.set_head_icon("head_hurt")
	_check(not susie.is_active(), "Susie should be inactive while downed")

	_press(UtInput.Left)   # Kris defend
	_check(_flow.selected_action_id == "defend", "Kris should still be able to select DEFEND")
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 2 and _flow.pending_actions[1] == null,
		"action select should skip downed Susie and go straight to Ralsei")
	_press(UtInput.Left)   # Ralsei defend
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.DONE and _battle.state == BattleState.Dialog,
		"two active Defends should resolve without Susie")
	_check(_approx(_battle.tension, 32.0), "only Kris and Ralsei should grant defend TP (32 total)")
	_check(susie.hp == 0 and susie.down, "downed Susie should remain down after the turn")
	_check(_battle.end_dialog() and _battle.state == BattleState.TurnPreparation,
		"enemy dialogue end should enter the enemy phase with Defend applied")
	_check(susie.head_icon_name == "head_hurt"
		and _battle.party_members[0].head_icon_name == "head"
		and _battle.party_members[2].head_icon_name == "head",
		"enemy phase reset should restore living heads and keep downed head_hurt")

	# Scenario B: Ralsei revives Susie with Heal Prayer.
	_reset_party()
	_battle.set_tension(100.0)
	susie = _battle.party_members[1]
	susie.hp = 0
	susie.down = true
	susie.set_head_icon("head_hurt")
	# Kris defend -> skips Susie -> Ralsei.
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 2, "Kris' Defend should advance to Ralsei")
	# Ralsei MAGIC -> Heal Prayer -> target Susie.
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "magic",
		"Ralsei should open his spell menu")
	_press(UtInput.Down)   # Heal Prayer (after R-Action / Pacify)
	_check(_flow.selected_spell_id == "heal_prayer", "Down should select Heal Prayer")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.PARTY_SELECT, "Heal Prayer should open PARTYSELECT")
	# PARTYSELECT starts on Ralsei (index 2); Up -> Susie (index 1).
	_press(UtInput.Up)
	_check(_flow.target_party_index == 1, "Up should target downed Susie")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.BUSY and _flow.last_message.contains("HEAL PRAYER"),
		"Heal Prayer should cast on downed Susie")
	var expected_heal : int = int(roundf(float(ralsei.magic) * 5.0))
	_check(susie.hp == expected_heal and not susie.down and susie.is_active(),
		"Heal Prayer should revive Susie with %d HP (got %d, down=%s)"
			% [expected_heal, susie.hp, str(susie.down)])
	_check(_flow.last_message.contains("Susie") and _flow.last_message.contains("recovered"),
		"Heal Prayer text should mention the revived ally")
	_check(_count_children_named(_battle, "PartyHealPopup") >= 1,
		"Heal Prayer should spawn a heal popup")
	_press(UtInput.Confirm)
	_check(_battle.state == BattleState.Dialog, "Heal Prayer revival should finish the action queue")


# ---------------------------------------------------------------------------------------
# Item healing / equipment target restrictions
# ---------------------------------------------------------------------------------------

func _check_item_targeting() -> void:
	_reset_party()
	var dark : DarkInventoryService = _boot.dark_inventory
	dark.reset()
	var storage : DarkInventoryStorage = dark.get_storage(DarkInventoryService.StorageItems)
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var burger_index : int = -1
	for i : int in range(storage.get_count()):
		if storage.get_at(i) == "darkburger":
			burger_index = i
			break
	_check(burger_index >= 0, "dark inventory should contain a Darkburger")
	var count_with_burger : int = storage.get_count()

	susie.hp = 10
	var kris_hp_before : int = kris.hp
	var action : BattleAction = BattleAction.new()
	action.action_type = "item"
	action.item_index = burger_index
	action.item_id = "darkburger"
	action.target_party_index = 1
	action.character_index = 0
	var text_value : String = _flow._execute_item(action, kris)
	_check(susie.hp == 80, "Darkburger used on Susie via ITEM should heal 70 HP (got %d)" % susie.hp)
	_check(kris.hp == kris_hp_before, "Darkburger on Susie should not heal Kris instead")
	_check(text_value.contains("Susie") and text_value.contains("70 HP"),
		"Darkburger text should name Susie and the healed amount")
	_check(storage.get_count() == count_with_burger - 1,
		"Darkburger should be consumed after battle use")
	_check(_battle.menu_item_used_last == "darkburger",
		"menu_item_used_last should record the darkburger")
	_check(_count_children_named(_battle, "PartyHealPopup") >= 1,
		"Darkburger on Susie should spawn a heal popup")

	# Dark ReviveBrite revives the downed party member at full HP and heals living allies 50.
	var ralsei : BattlePartyMember = _battle.party_members[2]
	susie.hp = 0
	susie.down = true
	susie.set_head_icon("head_hurt")
	ralsei.hp = 10
	_check(dark.add_item("revivebrite"), "setup: ReviveBrite should be added to dark items")
	var revive_index : int = -1
	for i : int in range(storage.get_count()):
		if storage.get_at(i) == "revivebrite":
			revive_index = i
	var revive_count_before : int = storage.get_count()
	var revive_action : BattleAction = BattleAction.new()
	revive_action.action_type = "item"
	revive_action.item_index = revive_index
	revive_action.item_id = "revivebrite"
	revive_action.target_party_index = 0
	revive_action.character_index = 0
	var revive_text : String = _flow._execute_item(revive_action, kris)
	_check(susie.hp == susie.hp_max and not susie.down,
		"ReviveBrite should revive Susie to full HP (got %d, down=%s)" % [susie.hp, str(susie.down)])
	_check(ralsei.hp == 60, "ReviveBrite should heal living Ralsei 10 -> 60 (got %d)" % ralsei.hp)
	_check(revive_text.contains("revived") and storage.get_count() == revive_count_before - 1,
		"ReviveBrite should report revival and consume the dark item")

	# TensionBit restores 32 TP and is consumed; Glowshard does nothing and remains.
	_battle.set_tension(0.0)
	_check(dark.add_item("tensionbit"), "setup: TensionBit should be added to dark items")
	var tension_index : int = -1
	for i : int in range(storage.get_count()):
		if storage.get_at(i) == "tensionbit":
			tension_index = i
	var tension_count_before : int = storage.get_count()
	var tension_action : BattleAction = BattleAction.new()
	tension_action.action_type = "item"
	tension_action.item_index = tension_index
	tension_action.item_id = "tensionbit"
	tension_action.target_party_index = 0
	tension_action.character_index = 0
	var tension_text : String = _flow._execute_item(tension_action, kris)
	_check(_approx(_battle.get_tension(), 32.0) and tension_text.contains("TP")
		and storage.get_count() == tension_count_before - 1,
		"TensionBit should add 32 TP, report it and be consumed")
	var glow_count_before : int = storage.get_count()
	var glow_action : BattleAction = BattleAction.new()
	glow_action.action_type = "item"
	glow_action.item_index = 0
	glow_action.item_id = "glowshard"
	glow_action.target_party_index = 0
	glow_action.character_index = 0
	var glow_text : String = _flow._execute_item(glow_action, kris)
	_check(glow_text.contains("nothing happened") and storage.get_count() == glow_count_before
		and storage.get_at(0) == "glowshard",
		"Glowshard in battle should do nothing and stay in the dark inventory")

	# Legacy light-world battles still use the light ItemService inventory and its equipment
	# target restriction (Toy Knife only equips Kris).
	_battle.light_world = true
	var inventory : ItemInventory = _boot.items.get_inventory_items()
	var toy_index : int = -1
	for i : int in range(inventory.get_count()):
		if inventory.get_at(i) == ItemService.ItemToyKnife:
			toy_index = i
			break
	_check(toy_index >= 0, "light starting inventory should contain Toy Knife")
	var weapon_before : String = _boot.player.item_weapon
	var atk_item_before : int = _boot.player.atk_item
	var item_count_before : int = inventory.get_count()
	var equip_action : BattleAction = BattleAction.new()
	equip_action.action_type = "item"
	equip_action.item_index = toy_index
	equip_action.item_id = ItemService.ItemToyKnife
	equip_action.target_party_index = 1
	equip_action.character_index = 0
	var equip_text : String = _flow._execute_item(equip_action, kris)
	_check(equip_text.contains("Susie") and equip_text.contains("couldn't"),
		"Toy Knife aimed at Susie should be rejected with a message in a light battle")
	_check(inventory.get_count() == item_count_before,
		"rejected equipment item should not be consumed")
	_check(_boot.player.item_weapon == weapon_before and _boot.player.atk_item == atk_item_before,
		"rejected equipment item should not equip Kris")
	_check(_boot.player.item_armor != "", "starting armor should still be equipped")
	_battle.light_world = false


# ---------------------------------------------------------------------------------------
# Party wipe detection / victory revive
# ---------------------------------------------------------------------------------------

func _check_party_wipe_and_victory_revive() -> void:
	_reset_party()
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]

	# Kris down but others active -> no wipe.
	kris.hp = 0
	kris.down = true
	_boot.player.hp = 0
	_check(not _battle.is_party_down(), "Kris down with Susie/Ralsei active should not be a party wipe")
	_check(not _battle.check_party_defeat() and not _battle._player_died,
		"check_party_defeat should not trigger game over while teammates are active")
	_check(_battle.hurt_party(5, "INDEX", 0).size() >= 1,
		"targeting downed Kris should retarget to an active teammate")

	# All down -> is_party_down true.
	kris.hp = 0
	susie.hp = 0
	ralsei.hp = 0
	kris.down = true
	susie.down = true
	ralsei.down = true
	_check(_battle.is_party_down(), "all party members down should be a party wipe")
	# Do not call check_party_defeat here (it would start the game-over room transition); restore.
	_reset_party()

	# Victory revive: downed members return with ceil(max HP / 8); Kris syncs PlayerService.
	kris = _battle.party_members[0]
	susie = _battle.party_members[1]
	ralsei = _battle.party_members[2]
	kris.hp = 0
	kris.down = true
	_boot.player.hp = 0
	susie.hp = 0
	susie.down = true
	susie.set_head_icon("head_hurt")
	ralsei.hp = 25
	var kris_expected : int = maxi(1, int(ceil(float(kris.hp_max) / 8.0)))
	var susie_expected : int = maxi(1, int(ceil(float(susie.hp_max) / 8.0)))
	_battle.revive_downed_party()
	_check(kris.hp == kris_expected and not kris.down and _boot.player.hp == kris_expected,
		"victory revive should restore Kris to ceil(max HP/8) and sync PlayerService")
	_check(susie.hp == susie_expected and not susie.down and susie.is_active(),
		"victory revive should restore Susie to ceil(110/8)=14")
	_check(susie.head_icon_name == "head", "victory revive should reset the downed head icon")
	_check(ralsei.hp == 25 and not ralsei.down, "victory revive should leave standing members untouched")

	# _win_result should invoke the revive path and show the result text.
	susie.hp = 0
	susie.down = true
	susie.set_head_icon("head_hurt")
	_battle._win_result()
	_check(_battle.state == BattleState.Result, "_win_result should enter Result")
	_check(susie.hp > 0 and not susie.down, "_win_result should revive downed party members")
	_check(_battle.get_dialog().contains("WON") or _battle.get_dialog().contains("You WON"),
		"victory dialog text should be set after revive")
	# Reset state for a clean teardown.
	_battle.set_state(BattleState.Menu)
	_force_ui_shown()
	_step_shell(5)


func _cleanup() -> void:
	_clear_inputs()
	if _battle != null and is_instance_valid(_battle):
		_battle.queue_free()
	_battle = null
	await _ticks(1)
	if _boot != null:
		if _boot.audio != null:
			_boot.audio.release()
		if _boot.party != null:
			_boot.party.reset()
		if _boot.dialog != null:
			_boot.dialog.clear()
		if _boot.player != null:
			_boot.player.hp = _boot.player.hp_max
	await _ticks(1)
