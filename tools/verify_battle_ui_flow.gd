extends SceneTree
## Phase 3 acceptance checks for the DR battle action flow:
## 3-member action selection, ENEMYSELECT/PARTYSELECT/MENUSELECT submenus, ACT spells/items,
## DEFEND tension, TP costs/previews/refunds, action queue resolution, MERCY/SPARE/Pacify and
## the FIGHT attack-timing minigame.
##
## Run: godot --headless --path . --script res://tools/verify_battle_ui_flow.gd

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
		printerr("[verify_battle_ui_flow] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()

	_check_member_and_enemy_extensions()
	await _create_battle()
	_check_wiring_and_defaults()
	await _check_action_selection_and_act_smile()
	await _check_party_x_actions()
	await _check_defend_commit_and_cancel()
	await _check_message_paging_and_confirm()
	await _check_item_party_select_and_use()
	await _check_heal_prayer_and_reduced_defend()
	_check_spell_visual_effects()
	await _check_attack_timing()
	await _check_fight_kill_waits_for_attack_end()
	await _check_pacify_failure_and_success()
	await _check_smile_spare_victory()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_ui_flow] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_ui_flow] FAIL: " + failure)
	print("[verify_battle_ui_flow] %d of %d checks failed" % [_failures.size(), _checks])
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


func _step_flow(frames : int, delta : float = TICK) -> void:
	for _i : int in frames:
		_flow.tick(delta)


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _enemy() -> BattleEnemy:
	return _battle.enemy_for_menu_choice(0) if _battle != null else null


func _fx_count(prefix : String) -> int:
	if _flow == null or _flow.spell_fx == null or not is_instance_valid(_flow.spell_fx):
		return 0
	var count : int = 0
	for child : Node in _flow.spell_fx.get_children():
		if String(child.name).begins_with(prefix):
			count += 1
	return count


func _fx_first(prefix : String) -> Node:
	if _flow == null or _flow.spell_fx == null or not is_instance_valid(_flow.spell_fx):
		return null
	for child : Node in _flow.spell_fx.get_children():
		if String(child.name).begins_with(prefix):
			return child
	return null


# ---------------------------------------------------------------------------------------
# Pure member/enemy/helper checks
# ---------------------------------------------------------------------------------------

func _check_member_and_enemy_extensions() -> void:
	var boot : GameBootstrap = _boot
	var susie : BattlePartyMember = BattlePartyMember.create("susie_dark", false, boot)
	var ralsei : BattlePartyMember = BattlePartyMember.create("ralsei_dark_ch1", false, boot)
	var noelle : BattlePartyMember = BattlePartyMember.create("noelle_light", true, boot)
	var kris : BattlePartyMember = BattlePartyMember.create("kris_dark", false, boot)

	_check(kris.spells.is_empty(), "Kris should have no spells")
	_check(susie.spells.size() == 1, "Susie should know one spell")
	var rude : Dictionary = susie.get_spell("rude_buster")
	_check(String(rude.get("name", "")) == "Rude Buster", "Susie's spell should be Rude Buster")
	_check(_approx(float(rude.get("cost", 0.0)), 50.0) and String(rude.get("target", "")) == "enemy",
		"Rude Buster should cost 50 TP and target an enemy")
	_check((rude.get("tags", []) as Array).has("rude"), "Rude Buster should carry the rude tag")
	_check(ralsei.spells.size() == 2, "Ralsei should know Pacify and Heal Prayer")
	var pacify : Dictionary = ralsei.get_spell("pacify")
	var heal_prayer : Dictionary = ralsei.get_spell("heal_prayer")
	_check(String(pacify.get("name", "")) == "Pacify" and _approx(float(pacify.get("cost", 0.0)), 16.0)
		and String(pacify.get("target", "")) == "enemy", "Pacify should cost 16 TP and target an enemy")
	_check((pacify.get("tags", []) as Array).has("spare_tired"), "Pacify should carry spare_tired")
	_check(String(heal_prayer.get("name", "")) == "Heal Prayer"
		and _approx(float(heal_prayer.get("cost", 0.0)), 32.0)
		and String(heal_prayer.get("target", "")) == "ally",
		"Heal Prayer should cost 32 TP and target an ally")
	_check(noelle.spells.size() == 1 and String(noelle.spells[0].get("id", "")) == "ice_shock",
		"Noelle should know Ice Shock")
	_check(kris.attack_box_color == Color(0.0, 0.0, 1.0, 1.0)
		and susie.attack_box_color == Color(0.5, 0.0, 0.5, 1.0)
		and ralsei.attack_box_color == Color(0.0, 0.5, 0.0, 1.0),
		"attack box colors should match Kristal party data")

	_check(BattlePartyMember.icon_for_action("fight") == "attack"
		and BattlePartyMember.icon_for_action("act") == "act"
		and BattlePartyMember.icon_for_action("magic") == "spell"
		and BattlePartyMember.icon_for_action("item") == "item"
		and BattlePartyMember.icon_for_action("spare") == "spare"
		and BattlePartyMember.icon_for_action("defend") == "defend",
		"action icons should map to imported party icon names")

	# Healing/damage helpers and Kris -> PlayerService mirroring.
	ralsei.hp = 10
	_check(ralsei.heal(25) == 25 and ralsei.hp == 35, "heal should restore and report HP")
	ralsei.hp = ralsei.hp_max
	_check(ralsei.heal(10) == 0, "heal at full HP should restore 0")
	ralsei.hp = 20
	_check(ralsei.take_damage(30) == 20 and ralsei.hp == 0, "take_damage should clamp at 0")
	_check(not ralsei.is_active(), "0 HP member should be inactive")

	var saved_player_hp : int = boot.player.hp
	var kris_max : int = maxi(10, kris.hp_max)
	boot.player.hp_max = kris_max
	boot.player.hp = 5
	kris.sync_from_services(boot)
	_check(kris.hp == 5, "Kris HP should mirror PlayerService")
	var heal_restored : int = kris.heal(kris_max + 10)
	_check(heal_restored == kris_max - 5 and kris.hp == kris_max and boot.player.hp == kris_max,
		"healing Kris should update PlayerService and clamp to max HP")
	_check(kris.take_damage(kris_max + 5) == kris_max and kris.hp == 0 and boot.player.hp == 0,
		"damaging Kris should update PlayerService")
	boot.player.hp_max = 20
	boot.player.hp = mini(saved_player_hp, boot.player.hp_max)
	kris.sync_from_services(boot)

	# Attack timing points / enemy formulas.
	_check(DrBattleAttackLayer.points_for_close(0) == 150, "close 0 should be a critical 150")
	_check(DrBattleAttackLayer.points_for_close(1) == 120
		and DrBattleAttackLayer.points_for_close(2) == 110
		and DrBattleAttackLayer.points_for_close(3) == 94
		and DrBattleAttackLayer.points_for_close(14) == 72
		and DrBattleAttackLayer.points_for_close(15) == 0,
		"attack timing points table should match Kristal")
	_check(DrBattleAttackLayer.points_for_close(1, 2) == 150,
		"larger crit boxes should widen the 150 window")

	var dummy : BattleEnemy = BattleEnemyDummy.new()
	dummy.enemy_name = "Dummy"
	dummy.atk = 4.0
	dummy.def = 0.0
	dummy.hp_max = 30.0
	dummy.hp = 30.0
	var acts : Array[Dictionary] = dummy.get_act_list()
	_check(acts.size() == 3 and String(acts[0].get("name", "")) == "Check"
		and String(acts[1].get("name", "")) == "Smile"
		and String(acts[2].get("name", "")) == "Tell Story",
		"DR dummy should expose Check / Smile / Tell Story acts")
	_check(str(acts[1].get("description", "")).contains("Dummy"), "Smile should have a description")
	var desc_font : Font = DrBattleAssets.font(&"main")
	var desc_max_width : float = float(DrBattleUiTheme.SCREEN_WIDTH) - DrBattleUiTheme.MENU_DESC_X
	var desc_fit : bool = true
	for act : Dictionary in acts:
		var desc_text : String = String(act.get("description", ""))
		if not desc_text.contains("&"):
			desc_fit = false
		for desc_line : String in desc_text.replace("&", "\n").split("\n", true):
			if DrBattleUiDraw.text_width(desc_font, desc_line, DrBattleUiTheme.FONT_MAIN_SIZE) > desc_max_width:
				desc_fit = false
	_check(desc_fit, "Dummy act descriptions should use & line breaks that fit the right-hand menu column")
	_check(dummy.get_attack_damage(kris, 150) == int(roundf(kris.attack * 150.0 / 20.0)),
		"attack damage formula should match Kristal")
	_check(dummy.get_attack_tension(150, false) == 6 and dummy.get_attack_tension(150, true) == 2,
		"attack TP should be 150/25 or 150/65 rounded")
	_check(dummy.can_spare() == false, "dummy should start without full MERCY")
	dummy.add_mercy(60.0)
	_check(_approx(dummy.mercy, 60.0), "add_mercy should raise MERCY")
	dummy.add_mercy(60.0)
	_check(_approx(dummy.mercy, 100.0) and dummy.can_spare(), "MERCY should clamp at 100 and allow sparing")
	dummy.set_tired(true)
	_check(dummy.is_tired(), "set_tired should toggle the TIRED state")
	dummy.free()

	# Action description sanity.
	_check(BattleAction.new().action_type == ""
		and not BattleAction.new().is_attack(), "empty BattleAction defaults")


# ---------------------------------------------------------------------------------------
# Battle setup / wiring
# ---------------------------------------------------------------------------------------

func _create_battle() -> void:
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.player.hp = _boot.player.hp_max
	_battle = Battle.new()
	_battle.name = "VerifyBattleP3"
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
	if _ui.tension_bar != null:
		_ui.tension_bar.show_bar()
	for box : DrBattleActionBox in _ui.action_boxes:
		box.data_offset = 0.0
		box.box_y = 0.0
		box.selection_siner = 0.0


func _reset_scenario(enemy_hp : float = 500.0, tension : float = 0.0, reduced : bool = false) -> void:
	_clear_inputs()
	if _boot.dialog != null:
		_boot.dialog.clear()
	if _boot.player != null:
		_boot.player.hp = _boot.player.hp_max
	for member : BattlePartyMember in _battle.party_members:
		if member == null:
			continue
		member.hp = member.hp_max
		member.sync_from_services(_boot)
		member.reset_for_turn()
	# Recreate the dummy if an earlier scenario removed it.
	if _battle.enemy_number == 0:
		_battle.set_enemy("battle_enemy", 1)
	var enemy : BattleEnemy = _enemy()
	if enemy != null:
		enemy.hp_max = enemy_hp
		enemy.hp = enemy_hp
		enemy.mercy = 0.0
		enemy.tired = false
		enemy.spareable = false
		enemy.comment = ""
		enemy.disable_mercy = false
		enemy.selectable = true
		enemy.def = 0.0
		enemy.atk = 4.0
	_battle.set_tension(tension)
	_battle.reduced_tension = reduced
	_battle.tension_preview = 0.0
	_battle.set_state(BattleState.Menu)
	_force_ui_shown()
	_step_shell(30)


func _check_wiring_and_defaults() -> void:
	_check(_flow != null and _flow.enabled, "Battle should create an enabled DrBattleFlow")
	_check(_flow.attack_layer != null and _flow.attack_layer.get_parent() == _ui,
		"attack timing layer should be a child of BattleUi")
	_check(not _flow.attack_layer.visible, "attack layer should start hidden")
	_check(_battle.party_members.size() == 3, "Battle should build a 3-member party state")
	_check(_ui.model.party.size() == 3 and _ui.model.party[0] == _battle.party_members[0],
		"UI model and Battle should share the same party member objects")
	_check(_flow.mode == DrBattleFlow.Mode.ACTION_SELECT and _flow.selecting_index == 0
		and _flow.selected_action_id == "fight", "fresh turn should start at Kris with FIGHT selected")
	_check(_flow.owns_menu() and _flow.should_show_encounter_text()
		and _flow.selection_enabled(), "action select should own the menu and show encounter text")
	_check(_battle.menu == BattleMenu.ButtonSlot and _battle.current_selecting == 0,
		"action select should sync legacy menu/current_selecting fields")
	_check(_ui.model.get_mode() == BattleUiModel.Mode.NONE
		and _ui.model.hovered_action_id == "fight" and _ui.model.allow_party_selection,
		"action select should present no menu overlay and highlight FIGHT")
	_check(_ui.action_boxes[0].active and not _ui.action_boxes[1].active,
		"only the selecting member's action box should be raised")
	_check(_ui.encounter_text.get_plain_text() == "* You encountered nothing!",
		"action select should show the encounter dialog text")

	# Legacy menu_choice_button compatibility sync (P2 tests / external setters).
	_battle.menu_choice_button = BattleMenuChoiceButton.Act
	_step_shell(1)
	_check(_flow.get_hovered_action_id() == "act" and _ui.model.hovered_action_id == "act",
		"legacy menu_choice_button writes should sync into the DR button selection")
	_battle.menu_choice_button = BattleMenuChoiceButton.Fight
	_step_shell(1)
	_check(_flow.get_hovered_action_id() == "fight", "legacy sync should be able to select FIGHT again")

	# Battle._update_state(Menu) must route input into the DR flow.
	_boot.input.set_state_override(UtInput.Right, UtInputState.Pressed)
	_battle._update_state(TICK)
	_boot.input.remove_state_override(UtInput.Right)
	_check(_flow.selected_action_id == "act", "Battle state Menu should route input to DrBattleFlow")
	# Reset for the real scenarios.
	_battle.set_state(BattleState.Menu)
	_force_ui_shown()
	_step_shell(30)
	_check(_flow.mode == DrBattleFlow.Mode.ACTION_SELECT and _flow.selected_action_id == "fight",
		"set_state(Menu) should reset the DR flow for the next turn")


# ---------------------------------------------------------------------------------------
# Scenario 1: action strip navigation + ACT Smile + Rude Buster + Defend resolution
# ---------------------------------------------------------------------------------------

func _check_action_selection_and_act_smile() -> void:
	_reset_scenario(500.0, 0.0, false)
	var enemy : BattleEnemy = _enemy()
	_check(enemy != null and enemy.hp_max == 500.0, "scenario enemy should be ready")

	# Cycle through Kris' five buttons: fight -> act -> item -> spare -> defend -> fight.
	_press(UtInput.Right)
	_step_shell(1)
	_check(_flow.selected_action_id == "act" and _ui.model.hovered_action_id == "act",
		"Right should move FIGHT -> ACT")
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "item", "Right should move ACT -> ITEM")
	_step_shell(1)
	_check(_ui.action_boxes[0].get_button("item").get_texture_state() == "hover",
		"hovered ITEM button should use the hover texture")
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "spare", "Right should move ITEM -> SPARE")
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "defend", "Right should move SPARE -> DEFEND")
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "fight", "Right should wrap DEFEND -> FIGHT")
	_press(UtInput.Left)
	_check(_flow.selected_action_id == "defend", "Left should wrap FIGHT -> DEFEND")
	_press(UtInput.Right)
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "act", "should be back on ACT")

	# ACT -> ENEMYSELECT -> MENUSELECT (Check / Smile / Tell Story).
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "act",
		"ACT should open ENEMYSELECT with reason act")
	_step_shell(1)
	_check(_ui.model.get_mode() == BattleUiModel.Mode.ENEMY_SELECT
		and _ui.menu_layer.get_mode() == BattleUiModel.Mode.ENEMY_SELECT,
		"ACT target selection should present ENEMYSELECT")
	_check(not _battle.board.visible, "board should stay hidden during ACT target selection")
	_check(_ui.model.hovered_action_id == "act", "the originating ACT button should stay highlighted")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "act",
		"confirming the enemy should open the ACT list")
	_step_shell(1)
	_check(_ui.model.menu_items.size() == 3, "ACT menu should contain 3 dummy acts")
	_check(str(_ui.model.menu_items[0].get("name", "")) == "Check"
		and str(_ui.model.menu_items[1].get("name", "")) == "Smile"
		and str(_ui.model.menu_items[2].get("name", "")) == "Tell Story",
		"ACT menu items should be Check / Smile / Tell Story")
	_check(_ui.model.get_mode() == BattleUiModel.Mode.MENU_SELECT
		and _ui.menu_layer.heart_position() == Vector2(5.0, 60.0),
		"ACT menu should use MENUSELECT with the heart on Check")
	_check(_ui.model.menu_items.size() == _flow.menu_items.size(), "model should expose flow menu items")
	_press(UtInput.Right)
	_step_shell(1)
	_check(_flow.menu_selection == 1 and _ui.menu_layer.heart_position() == Vector2(230.0, 60.0),
		"Right in ACT menu should select Smile (column 2 heart at x=230)")
	_check(str(_ui.model.current_menu_item().get("name", "")) == "Smile",
		"model current menu item should be Smile")
	_press(UtInput.Down)
	_step_shell(1)
	_check(_flow.menu_selection == 1 and _ui.menu_layer.heart_position() == Vector2(230.0, 60.0),
		"Down from Smile (last item) should stay on Smile")
	_press(UtInput.Left)
	_step_shell(1)
	_check(_flow.menu_selection == 0 and _ui.menu_layer.heart_position() == Vector2(5.0, 60.0),
		"Left should move Smile back to Check")
	_press(UtInput.Right)

	# Confirm Smile -> queues Kris' action and advances to Susie.
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 1 and _battle.current_selecting == 1,
		"confirming Smile should advance selection to Susie")
	_check(_flow.mode == DrBattleFlow.Mode.ACTION_SELECT and _battle.menu == BattleMenu.ButtonSlot,
		"after queuing an action the next member should be in action select")
	_check(_flow.pending_actions[0] != null
		and (_flow.pending_actions[0] as BattleAction).action_type == "act"
		and (_flow.pending_actions[0] as BattleAction).act_name == "Smile",
		"Kris' pending action should be ACT Smile")
	var kris : BattlePartyMember = _battle.party_members[0]
	_check(kris.selected_action == "act" and kris.head_icon_name == "act",
		"Kris should show the act icon after choosing ACT")
	_step_shell(1)
	_check(_ui.action_boxes[1].active and not _ui.action_boxes[0].active,
		"Susie's action box should now be raised")
	_check(_ui.model.hovered_action_id == "fight" and _ui.encounter_text.get_plain_text() == "* You encountered nothing!",
		"next member should default to FIGHT and show the encounter text again")
	_check(not _ui.encounter_text.is_typing()
		and _ui.encounter_text.revealed_char_count == _ui.encounter_text.get_plain_text().length(),
		"switching to the next party member should show the encounter text instantly without retyping")

	# Cancel from Susie returns to Kris, clears the pending ACT and restores the ACT button.
	_press(UtInput.Cancel)
	_check(_flow.selecting_index == 0 and _flow.pending_actions[0] == null,
		"Cancel on Susie should return to Kris and clear his pending action")
	_check(_flow.selected_action_id == "act" and kris.selected_action == ""
		and kris.head_icon_name == "head",
		"undo should restore Kris' ACT button and reset his head icon")
	_step_shell(1)
	_check(_ui.action_boxes[0].active and _ui.action_boxes[1].active == false,
		"returning to Kris should raise his box again")
	_check(not _ui.encounter_text.is_typing()
		and _ui.encounter_text.revealed_char_count == _ui.encounter_text.get_plain_text().length(),
		"returning to the previous party member should show the encounter text instantly")

	# Re-queue Smile for Kris.
	_press(UtInput.Confirm)   # ENEMYSELECT
	_press(UtInput.Confirm)   # ACT MENUSELECT (Check)
	_press(UtInput.Right)     # Smile
	_press(UtInput.Confirm)   # queue -> Susie
	_check(_flow.selecting_index == 1, "Smile should be queued again")

	# Susie MAGIC menu: S-Action first, then Rude Buster (greyed out at 0 TP).
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "magic", "Susie's Right should select MAGIC")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "magic",
		"Susie's MAGIC should open the spell menu")
	_step_shell(1)
	_check(_ui.model.menu_items.size() == 2
		and str(_ui.model.menu_items[0].get("kind", "")) == "xact"
		and str(_ui.model.menu_items[0].get("name", "")) == "S-Action"
		and str(_ui.model.menu_items[1].get("spell_id", "")) == "rude_buster",
		"Susie's MAGIC menu should list S-Action then Rude Buster")
	_check(_flow.selected_xact_id == 0 and _flow.selected_spell_id == "",
		"Susie's default X-Action should be selected first")
	_check(not bool(_ui.model.menu_items[1].get("selectable", true)),
		"Rude Buster should be unselectable at 0 TP")
	_check(_approx(_battle.get_tension_preview(), 0.0),
		"the free default X-Action should preview 0 TP")
	_press(UtInput.Right)
	_step_shell(1)
	_check(_flow.menu_selection == 1 and _flow.selected_spell_id == "rude_buster",
		"Right should select Rude Buster")
	_check(_approx(_battle.get_tension_preview(), 50.0) and _approx(_ui.model.preview_internal, 50.0),
		"spell menu should preview the 50 TP cost")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT,
		"confirming an unselectable spell should stay in the menu")
	_press(UtInput.Cancel)
	_check(_flow.mode == DrBattleFlow.Mode.ACTION_SELECT and _flow.selected_action_id == "magic",
		"cancelling spell menu should return to Susie's action buttons with MAGIC selected")
	_check(_approx(_battle.get_tension_preview(), 0.0), "leaving the spell menu should clear the preview")
	_step_shell(1)
	_check(_ui.model.get_mode() == BattleUiModel.Mode.NONE, "menu layer should hide after cancel")

	# Give Susie 50 TP, select Rude Buster -> ENEMYSELECT -> queue (deducts 50 TP).
	_battle.set_tension(50.0)
	_press(UtInput.Confirm)
	_press(UtInput.Right)
	_step_shell(1)
	_check(bool(_ui.model.menu_items[1].get("selectable", false)),
		"Rude Buster should become selectable with 50 TP")
	_check(_approx(_battle.get_tension_preview(), 50.0), "Rude Buster preview should show 50 TP")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "magic",
		"selecting an enemy-target spell should open ENEMYSELECT")
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 2, "queuing Rude Buster should advance to Ralsei")
	_check(_approx(_battle.tension, 0.0), "queuing Rude Buster should spend its 50 TP immediately")
	var susie : BattlePartyMember = _battle.party_members[1]
	var susie_action : BattleAction = _flow.pending_actions[1] as BattleAction
	_check(susie_action != null and susie_action.action_type == "magic"
		and susie_action.spell_id == "rude_buster" and susie_action.tp_spent
		and _approx(susie_action.tp_cost, 50.0), "Susie's pending action should be a paid Rude Buster")
	_check(susie.selected_action == "magic" and susie.head_icon_name == "spell",
		"Susie should show the spell icon")

	# Cancel from Ralsei undoes Susie and refunds the 50 TP.
	_press(UtInput.Cancel)
	_check(_flow.selecting_index == 1 and _flow.pending_actions[1] == null,
		"Cancel on Ralsei should undo Susie's spell")
	_check(_approx(_battle.tension, 50.0), "undoing Rude Buster should refund 50 TP")
	_check(_flow.selected_action_id == "magic" and susie.head_icon_name == "head",
		"undo should restore Susie's MAGIC button and head icon")
	# Re-queue Rude Buster: magic menu -> right to Rude Buster -> enemy select -> target.
	_press(UtInput.Confirm)
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 2 and _approx(_battle.tension, 0.0),
		"Rude Buster should be queued again and spend 50 TP")

	# Ralsei chooses DEFEND -> all actions chosen -> resolution starts immediately.
	_press(UtInput.Left)
	_check(_flow.selected_action_id == "defend", "Left from FIGHT should wrap to DEFEND for Ralsei")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.BUSY, "confirming the last member's action should start resolution")
	_check(_approx(_battle.tension, 16.0),
		"Ralsei's DEFEND should grant 16 TP immediately when committed")
	_check(_battle.menu == null, "action resolution should clear the legacy menu")
	_check(_flow.pending_actions[2] != null
		and (_flow.pending_actions[2] as BattleAction).action_type == "defend",
		"Ralsei's pending action should be DEFEND")
	_check(_flow.last_message.contains("smiled") and _flow.message_timer > 0.0,
		"resolution should begin with Kris' Smile act text")
	_check(_approx(enemy.mercy, 100.0), "ACT Smile should immediately add 100% MERCY")
	_step_shell(1)
	_check(_ui.model.get_mode() == BattleUiModel.Mode.NONE and not _ui.model.allow_party_selection,
		"action resolution should deactivate the action boxes and hide the menu overlay")
	_check(_ui.shown and _approx(_ui.position.y, 325.0),
		"action UI should remain on screen during action resolution")
	_check(_ui.encounter_text.get_plain_text().contains("smiled"),
		"BUSY action text should be displayed in the DR encounter textbox")
	_check(_ui.encounter_text.is_typing() and _ui.encounter_text.revealed_char_count > 0
		and _ui.encounter_text.revealed_char_count < _ui.encounter_text.get_plain_text().length(),
		"BUSY action text should begin typing progressively")
	var revealed_before : int = _ui.encounter_text.revealed_char_count
	_step_shell(3)
	_check(_ui.encounter_text.revealed_char_count > revealed_before
		and _ui.encounter_text.is_typing(),
		"BUSY action typewriter should keep revealing characters over time")
	_check(_ui.action_boxes[0].active == false and _ui.action_boxes[1].active == false
		and _ui.action_boxes[2].active == false,
		"all action boxes should collapse during resolution")

	# First Confirm completes the typing reveal; the next Confirm advances to Rude Buster.
	_press(UtInput.Confirm)
	_check(_flow.last_message.contains("smiled") and not _ui.encounter_text.is_typing()
		and not _ui.encounter_text.is_empty(),
		"Confirm while typing should finish the reveal without advancing the message")
	_press(UtInput.Confirm)
	var expected_buster : int = maxi(1, int(ceil(float(susie.magic) * 5.0 + float(susie.attack) * 11.0 - enemy.def * 3.0)))
	_check(_flow.last_message.contains("RUDE BUSTER"), "next action should be Susie's Rude Buster")
	var buster_action : BattleAction = _flow.pending_actions[1] as BattleAction
	_check(_approx(enemy.hp, 500.0),
		"Rude Buster should not deduct enemy HP before the beam animation reaches the target")
	_check(buster_action.damage == expected_buster and not buster_action.finished,
		"Rude Buster should record its damage but stay unfinished until impact")
	_step_shell(1)
	_check(_ui.encounter_text.get_plain_text().contains("RUDE BUSTER"),
		"Rude Buster text should replace the previous action text")
	_check(_fx_count("RudeBusterBeam") == 1,
		"Rude Buster should spawn its beam effect on the VFX layer")
	_check(_flow._pending_impact_count == 1,
		"Rude Buster should block action resolution while the beam impact is pending")

	# Advance only the VFX/battle tick until the beam reaches the target: damage, hurt/defeat and
	# popups happen at impact, not at cast time.
	var impact_steps : int = 0
	while _flow._pending_impact_count > 0 and impact_steps < 120:
		_step_flow(1)
		impact_steps += 1
	_check(_flow._pending_impact_count == 0 and impact_steps > 0,
		"Rude Buster beam impact should resolve its pending damage callback")
	_check(_approx(enemy.hp, 500.0 - float(expected_buster)),
		"Rude Buster should deal its formula damage at beam impact (expected %d, hp %.1f)"
			% [expected_buster, enemy.hp])
	_check(buster_action.finished, "Rude Buster action should finish when the beam hits")
	_check(_battle.get_child_count() > 0, "damage popup should be spawned under Battle at impact")

	# Finish the Rude Buster reveal, then confirm again to advance -> Dialog; DEFEND enters the
	# defending pose at DIALOGUEEND (Kristal onDialogueEndState), not during the action queue.
	_press(UtInput.Confirm)
	_check(_flow.last_message.contains("RUDE BUSTER") and not _ui.encounter_text.is_typing(),
		"Confirm should first complete the Rude Buster typewriter")
	_press(UtInput.Confirm)
	var ralsei : BattlePartyMember = _battle.party_members[2]
	_check(not ralsei.defending and ralsei.selected_action == "defend",
		"DEFEND pose state should wait for DIALOGUEEND while the action is committed")
	_check(_approx(_battle.tension, 16.0), "DEFEND should grant 16 TP in normal battles")
	_check(_flow.mode == DrBattleFlow.Mode.DONE, "resolution should finish with mode DONE")
	_check(_battle.state == BattleState.Dialog, "finishing the queue should enter the Dialog/enemy phase")
	_check(_ui.shown and _battle.board.visible == false and _ui.darkener.darken,
		"enemy phase should keep the UI on screen, darken and hide the board")
	_step_shell(12)
	var all_boxes_lowered : bool = true
	var all_buttons_hidden : bool = true
	for box : DrBattleActionBox in _ui.action_boxes:
		if box.active or box.buttons_visible or not _approx(box.box_y, 0.0):
			all_boxes_lowered = false
		for button : DrBattleActionButton in box.buttons:
			if button.visible:
				all_buttons_hidden = false
	_check(all_boxes_lowered and all_buttons_hidden,
		"enemy phase should hide option buttons and lower the HP boxes to rest at y=0")
	_check(_approx(_ui.position.y, 325.0) and _ui.tension_bar.shown,
		"battle UI and TensionBar should stay on screen during the enemy phase")
	_check(_battle.get_dialog().is_empty(), "flow should clear its action text before the enemy phase")
	_check(_battle.end_dialog() and ralsei.defending,
		"Battle.end_dialog (DIALOGUEEND) should apply DEFEND's defending state")
	_check(kris.head_icon_name == "head" and susie.head_icon_name == "head"
		and ralsei.head_icon_name == "head",
		"entering the enemy phase should reset party action head icons to the default")


# ---------------------------------------------------------------------------------------
# Party member X-Actions (S-Action / R-Action / N-Action; Kris has none)
# ---------------------------------------------------------------------------------------

func _check_party_x_actions() -> void:
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]
	var noelle : BattlePartyMember = BattlePartyMember.create("noelle_light", true, _boot)
	_check(not kris.has_xact and kris.available_action_ids() == ["fight", "act", "item", "spare", "defend"],
		"Kris should not have an X-Action and keeps his 5-button strip")
	_check(susie.has_xact and susie.xact_name == "S-Action"
		and susie.xact_color == Color(1.0, 0.5, 1.0, 1.0),
		"Susie should have S-Action with the Kristal pink X-Action color")
	_check(ralsei.has_xact and ralsei.xact_name == "R-Action"
		and ralsei.xact_color == Color(0.5, 1.0, 0.5, 1.0),
		"Ralsei should have R-Action with the Kristal green X-Action color")
	_check(noelle.has_xact and noelle.xact_name == "N-Action"
		and noelle.xact_color == Color(1.0, 1.0, 0.5, 1.0),
		"Noelle should have N-Action with the Kristal yellow X-Action color")
	_check(_battle.default_xactions and _battle.xactions.is_empty(),
		"default X-Actions should be enabled and no custom X-Actions registered initially")

	# Default S-Action against the dummy: 50 MERCY + Susie punch cutscene pages + 1 damage.
	_reset_scenario(500.0, 0.0, false)
	var enemy : BattleEnemy = _enemy()
	_press(UtInput.Left)
	_press(UtInput.Confirm)  # Kris defend -> Susie
	_check(_flow.selecting_index == 1, "Kris' Defend should advance to Susie")
	_press(UtInput.Right)
	_press(UtInput.Confirm)  # open Susie's MAGIC menu
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "magic",
		"Susie's MAGIC should open her spell/X-Action menu")
	_step_shell(1)
	_check(_ui.model.menu_items.size() == 2
		and str(_ui.model.menu_items[0].get("kind", "")) == "xact"
		and str(_ui.model.menu_items[0].get("name", "")) == "S-Action"
		and _ui.model.menu_items[0].get("color") == susie.xact_color
		and _flow.selected_xact_id == 0 and _flow.selected_spell_id == "",
		"Susie's MAGIC menu should start on S-Action with its X-Action color")
	_press(UtInput.Confirm)  # S-Action -> ENEMYSELECT (XACT)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "xact",
		"S-Action should open ENEMYSELECT with reason xact")
	_step_shell(1)
	_check(_ui.model.enemy_select_xact and _ui.model.xact_color == susie.xact_color
		and _ui.model.xact_enemy_names.size() == 1
		and _ui.model.enemy_x_action_name(0) == "Standard",
		"X-Action target selection should expose the Standard name in the member's color")
	_check(_ui.menu_layer.heart_position() == Vector2(55.0, 60.0),
		"X-Action enemy select should keep the enemy cursor at row 1")
	_press(UtInput.Cancel)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "magic"
		and _flow.selected_xact_id == 0 and _flow.menu_selection == 0,
		"cancelling X-Action target select should restore the selected X-Action in MAGIC")
	_press(UtInput.Confirm)  # S-Action -> ENEMYSELECT again
	_press(UtInput.Confirm)  # target -> queue X-Action, advance to Ralsei
	_check(_flow.selecting_index == 2, "queuing S-Action should advance to Ralsei")
	var xact_action : BattleAction = _flow.pending_actions[1] as BattleAction
	_check(xact_action != null and xact_action.action_type == "act"
		and xact_action.is_x_action and xact_action.xact_id == 0
		and xact_action.act_name == "Standard" and not xact_action.tp_spent
		and _approx(xact_action.tp_cost, 0.0),
		"S-Action should queue an ACT/X-Action action with xact_id 0 and no TP cost")
	_check(susie.selected_action == "act" and susie.head_icon_name == "act",
		"X-Action should use the ACT icon/pose like Kristal XACT -> ACT")
	_press(UtInput.Left)
	_press(UtInput.Confirm)  # Ralsei defend -> resolution
	_check(_flow.mode == DrBattleFlow.Mode.BUSY and _flow.presentation_member_index == 1
		and _flow.presentation_action_type == "act",
		"resolution should present Susie's X-Action with the act animation")
	_step_shell(1)
	_check(_flow.last_message.contains("threw a punch"),
		"Susie's Standard X-Action should start the punch cutscene text")
	_check(_approx(enemy.mercy, 50.0) and _approx(enemy.hp, 499.0),
		"Susie's Standard X-Action should add 50 MERCY and deal 1 damage (got %.0f / %.1f)"
			% [enemy.mercy, enemy.hp])
	_press(UtInput.Confirm)  # complete typing
	_press(UtInput.Confirm)  # page 2
	_step_shell(1)
	_check(_flow.last_message.contains("weenie"), "Susie's X-Action should show the second page")
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)  # page 3 (Ralsei present)
	_step_shell(1)
	_check(_flow.last_message == "* Aww, Susie!",
		"Susie's X-Action should include Ralsei saying 'Aww, Susie!' when Ralsei is in the party")
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)  # finish page 3 -> Dialog
	_check(_battle.state == BattleState.Dialog, "X-Action resolution should finish into Dialog")

	# Ralsei / Noelle Standard reactions.
	_reset_scenario(500.0, 0.0, false)
	enemy = _enemy()
	var ralsei_pages : Variant = enemy.perform_x_action(ralsei, enemy.get_x_action(ralsei), _battle)
	_check(ralsei_pages is String and String(ralsei_pages).contains("bowed politely")
		and _approx(enemy.mercy, 50.0),
		"Ralsei's R-Action should bow and give 50 MERCY")
	var noelle_pages : Variant = enemy.perform_x_action(noelle, "Standard", _battle)
	_check(noelle_pages is String and String(noelle_pages).contains("straightened")
		and _approx(enemy.mercy, 100.0),
		"Noelle's N-Action should use the other-character Standard reaction")

	# Custom X-Action registration (Battle:registerXAction): appears after S-Action, costs TP,
	# is refunded on undo, and restores the MAGIC button selection.
	_reset_scenario(500.0, 10.0, false)
	var initial_xactions : int = _battle.xactions.size()
	_battle.register_x_action("susie", "Test Action", "A test X-Action.", 10.0)
	_check(_battle.xactions.size() == initial_xactions + 1,
		"register_x_action should add a Battle.xactions entry")
	var registered : Dictionary = _battle.xactions[_battle.xactions.size() - 1]
	_check(String(registered.get("party", "")) == "susie"
		and String(registered.get("name", "")) == "Test Action"
		and _approx(float(registered.get("tp", 0.0)), 10.0)
		and registered.get("color") == susie.xact_color,
		"registered X-Action should copy Susie's color and the given TP cost")
	_press(UtInput.Left)
	_press(UtInput.Confirm)  # Kris defend -> Susie
	_press(UtInput.Right)
	_press(UtInput.Confirm)  # open Susie MAGIC
	_step_shell(1)
	_check(_ui.model.menu_items.size() == 3
		and str(_ui.model.menu_items[0].get("name", "")) == "S-Action"
		and str(_ui.model.menu_items[1].get("name", "")) == "Test Action"
		and str(_ui.model.menu_items[2].get("spell_id", "")) == "rude_buster",
		"custom X-Action should appear after S-Action and before spells")
	_press(UtInput.Right)
	_check(_flow.menu_selection == 1 and _flow.selected_xact_id == 1
		and _approx(_battle.get_tension_preview(), 10.0),
		"custom X-Action should be selectable at 10 TP and preview its cost")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "xact",
		"custom X-Action should open ENEMYSELECT")
	_step_shell(1)
	_check(_ui.model.enemy_x_action_name(0) == "Test Action",
		"custom X-Action target select should display the registered name")
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 2 and _approx(_battle.tension, 16.0),
		"queuing custom X-Action should spend its 10 TP (10 + 16 defend - 10)")
	var custom_action : BattleAction = _flow.pending_actions[1] as BattleAction
	_check(custom_action != null and custom_action.is_x_action and custom_action.xact_id == 1
		and custom_action.tp_spent and custom_action.act_name == "Test Action",
		"custom X-Action should record xact_id 1, its name and paid TP")
	_press(UtInput.Cancel)
	_check(_flow.selecting_index == 1 and _approx(_battle.tension, 26.0)
		and _flow.selected_action_id == "magic" and susie.selected_action == "",
		"undoing a custom X-Action should refund TP and restore Susie's MAGIC button")
	if _battle.xactions.size() > initial_xactions:
		_battle.xactions.resize(initial_xactions)


# ---------------------------------------------------------------------------------------
# Defend commit / cancel refund
# ---------------------------------------------------------------------------------------

func _check_defend_commit_and_cancel() -> void:
	_reset_scenario(500.0, 0.0, false)
	var kris : BattlePartyMember = _battle.party_members[0]
	_press(UtInput.Left)  # defend
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 1, "Kris' DEFEND should advance to Susie")
	_check(_approx(_battle.tension, 16.0),
		"DEFEND should add 16 TP at commit, before later members choose actions")
	var defend_action : BattleAction = _flow.pending_actions[0] as BattleAction
	_check(defend_action != null and defend_action.tp_granted
		and _approx(defend_action.tp_gain, 16.0) and not defend_action.finished,
		"committed DEFEND should record the granted TP and remain unfinished until DIALOGUEEND")
	_check(not kris.defending, "committed DEFEND should not enter defending state during selection")
	_press(UtInput.Cancel)
	_check(_flow.selecting_index == 0 and _flow.pending_actions[0] == null,
		"Cancel on Susie should undo Kris' DEFEND")
	_check(_approx(_battle.tension, 0.0), "undoing DEFEND should refund its granted TP")
	_check(not defend_action.tp_granted and not kris.defending,
		"undone DEFEND should clear its commitment")

	# At the Tension cap the actual granted amount is 0 and cancelling must not subtract TP.
	_reset_scenario(500.0, 100.0, false)
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	var capped : BattleAction = _flow.pending_actions[0] as BattleAction
	_check(_approx(_battle.tension, 100.0) and capped != null and not capped.tp_granted
		and _approx(capped.tp_gain, 0.0),
		"DEFEND at max Tension should record the actual 0 TP gain")
	_press(UtInput.Cancel)
	_check(_approx(_battle.tension, 100.0),
		"cancelling a capped DEFEND should leave Tension at 100")


# ---------------------------------------------------------------------------------------
# Battle text: no auto-advance, Confirm reveal/advance, multi-page support
# ---------------------------------------------------------------------------------------

func _check_message_paging_and_confirm() -> void:
	_reset_scenario(500.0, 0.0, false)
	_flow.mode = DrBattleFlow.Mode.BUSY
	_flow._nonfight_queue.clear()
	_flow._defend_actions.clear()
	_flow._message_active = false
	var pages : Array[String] = ["* First page", "* Second page"]
	_flow._show_message_pages(pages)
	_check(_flow._message_active and _flow.last_message == "* First page"
		and _battle.get_dialog().contains("* First page"),
		"show_message_pages should start on the first page")
	_step_shell(1)
	_check(_ui.encounter_text.is_typing() and _flow.last_message == "* First page",
		"the first page should start typing")
	# Waiting a long time must not auto-advance action text.
	_step_flow(200, TICK)
	_step_shell(100)
	_check(_flow.mode == DrBattleFlow.Mode.BUSY and _flow._message_active
		and _flow.last_message == "* First page" and not _ui.encounter_text.is_typing(),
		"action text should wait for Confirm instead of auto-advancing")
	_press(UtInput.Confirm)
	_check(_flow.last_message == "* Second page" and _battle.get_dialog().contains("* Second page")
		and _flow._message_active,
		"Confirm after the first page should advance to the second page")
	_step_shell(1)
	_check(_ui.encounter_text.is_typing(), "the second page should start typing")
	_press(UtInput.Confirm)
	_check(_flow.last_message == "* Second page" and not _ui.encounter_text.is_typing()
		and _flow._message_active,
		"Confirm while the second page is typing should only finish the reveal")
	_press(UtInput.Confirm)
	_check(not _flow._message_active and _flow.mode == DrBattleFlow.Mode.DONE
		and _battle.state == BattleState.Dialog,
		"Confirm after the final page should dismiss the text and resume resolution")


# ---------------------------------------------------------------------------------------
# Scenario 2: ITEM + PARTYSELECT navigation and item effect delegation
# ---------------------------------------------------------------------------------------

func _check_item_party_select_and_use() -> void:
	_reset_scenario(500.0, 0.0, false)
	var dark : DarkInventoryService = _boot.dark_inventory
	dark.reset()
	var storage : DarkInventoryStorage = dark.get_storage(DarkInventoryService.StorageItems)
	_check(storage != null and storage.get_count() >= 2, "dark inventory should have starting items")
	var original_count : int = storage.get_count()
	var item_names : Array[String] = []
	var item_ids : Array[String] = []
	for i : int in range(original_count):
		item_ids.append(storage.get_at(i))
		item_names.append(dark.get_item_name(storage.get_at(i)))

	_press(UtInput.Right)  # act
	_press(UtInput.Right)  # item
	_check(_flow.selected_action_id == "item", "Kris should be able to select ITEM")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "item",
		"ITEM should open the item menu")
	_step_shell(1)
	_check(_ui.model.menu_items.size() == original_count,
		"item menu should list every dark inventory item")
	_check(str(_ui.model.menu_items[0].get("name", "")) == item_names[0],
		"first item menu entry should match the dark inventory name")
	_check(_approx(_battle.get_tension_preview(), 0.0), "item menu should not preview a TP cost")
	_press(UtInput.Right)
	_check(_flow.menu_selection == 1, "Right should select the second dark item")
	_check(str(_flow.get_current_menu_item().get("item_id", "")) == item_ids[1],
		"item menu row should carry the dark item id")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.PARTY_SELECT and _flow.reason == "item",
		"choosing Darkburger should open PARTYSELECT")
	_step_shell(1)
	_check(_ui.model.get_mode() == BattleUiModel.Mode.PARTY_SELECT
		and _ui.menu_layer.heart_position() == Vector2(55.0, 60.0),
		"PARTYSELECT should open on the acting member (row 1)")
	_press(UtInput.Down)
	_step_shell(1)
	_check(_flow.target_party_index == 1 and _ui.menu_layer.heart_position() == Vector2(55.0, 90.0),
		"Down should move the PARTYSELECT heart to row 2")
	_press(UtInput.Up)
	_step_shell(1)
	_check(_flow.target_party_index == 0 and _ui.menu_layer.heart_position() == Vector2(55.0, 60.0),
		"Up should move the PARTYSELECT heart back to row 1")

	# Cancel from PARTYSELECT returns to the item menu with the same item selected.
	_press(UtInput.Cancel)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "item"
		and _flow.menu_selection == 1, "cancelling PARTYSELECT should return to the item menu selection")
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 1, "confirming the item target should queue the item for Kris")
	var item_action : BattleAction = _flow.pending_actions[0] as BattleAction
	_check(item_action != null and item_action.action_type == "item"
		and item_action.item_index == 1 and item_action.item_id == item_ids[1]
		and item_action.target_party_index == 0 and item_action.item_consumed,
		"queued item action should record slot/id/target and consume the item at commit")
	_check(storage.get_count() == original_count - 1
		and storage.get_at(1) == item_ids[2],
		"committing an item should remove it from the dark inventory immediately")
	_check(_battle.party_members[0].head_icon_name == "item", "Kris should show the item icon")

	# Cancel on Susie clears the queued item and restores it at the recorded slot.
	_press(UtInput.Cancel)
	_check(_flow.selecting_index == 0 and _flow.pending_actions[0] == null,
		"Cancel on Susie should undo Kris' item action")
	_check(storage.get_count() == original_count and storage.get_at(1) == item_ids[1]
		and not item_action.item_consumed,
		"cancelling the item action should restore the item at its original slot")
	_check(_flow.selected_action_id == "item", "undo should restore the ITEM button")

	# Give Kris missing HP so the Darkburger heal actually restores HP during resolution.
	var kris : BattlePartyMember = _battle.party_members[0]
	kris.hp = 10
	_boot.player.hp = 10

	# Queue the second item again, then DEFEND with Susie and Ralsei, and resolve it.
	_press(UtInput.Confirm)  # item menu
	_press(UtInput.Right)    # second item (Darkburger)
	_press(UtInput.Confirm)  # party select
	_press(UtInput.Confirm)  # target Kris
	_press(UtInput.Left)     # Susie defend
	_press(UtInput.Confirm)  # -> Ralsei
	_press(UtInput.Left)     # Ralsei defend
	var chosen_item_id : String = (_flow.pending_actions[0] as BattleAction).item_id
	_check(chosen_item_id == "darkburger", "the queued dark item should be Darkburger")
	_check(storage.get_count() == original_count - 1,
		"re-committed item should already be consumed before resolution starts")
	_press(UtInput.Confirm)  # start resolution
	_check(_flow.mode == DrBattleFlow.Mode.BUSY
		and _flow.last_message.contains("used"), "dark item action should show its use message")
	_check(kris.hp == 80 and _boot.player.hp == 80,
		"Darkburger in battle should heal Kris 10 -> 80 (got %d / %d)" % [kris.hp, _boot.player.hp])
	_check(storage.get_count() == original_count - 1,
		"Darkburger should stay consumed after battle use")
	_check(_battle.menu_item_used_last == chosen_item_id,
		"Battle.menu_item_used_last should expose the used dark item id")
	_check(_flow.last_message.contains("recovered 70 HP"),
		"Darkburger use message should mention the 70 HP heal")
	_press(UtInput.Confirm)  # dismiss item message -> resolution finishes into Dialog
	_check(_battle.state == BattleState.Dialog, "item scenario should finish into Dialog")
	_check(_flow.mode == DrBattleFlow.Mode.DONE, "item scenario flow should be DONE")
	_check(not _battle.party_members[1].defending and not _battle.party_members[2].defending,
		"DEFEND should wait for DIALOGUEEND while enemy dialogue is active")
	_battle.end_dialog()
	_check(_battle.party_members[1].defending and _battle.party_members[2].defending,
		"DIALOGUEEND should apply the committed Defend states")
	_check(_battle.party_members[0].defending == false, "Kris used an item and did not defend in this scenario")

	# Committed dark healing item on a full-HP target is refunded at execution.
	dark.add_item("darkburger")
	var full_index : int = storage.get_count() - 1
	var full_action : BattleAction = BattleAction.new()
	full_action.action_type = "item"
	full_action.item_index = full_index
	full_action.item_id = "darkburger"
	full_action.target_party_index = 0
	full_action.character_index = 0
	kris.hp = kris.hp_max
	_boot.player.hp = kris.hp_max
	_check(_flow._commit_item_action(full_action) and full_action.item_consumed
		and storage.get_count() == full_index,
		"committing Darkburger should remove it from the dark inventory")
	var full_text : String = _flow._execute_item(full_action, kris)
	_check(full_text.contains("already full") and not full_action.item_consumed
		and storage.get_count() == full_index + 1
		and storage.get_at(full_index) == "darkburger",
		"a committed Darkburger with no effect should be refunded at its dark slot")


# ---------------------------------------------------------------------------------------
# Scenario 3: Heal Prayer on an ally + reduced-tension defend value
# ---------------------------------------------------------------------------------------

func _check_heal_prayer_and_reduced_defend() -> void:
	_reset_scenario(500.0, 100.0, false)
	var kris : BattlePartyMember = _battle.party_members[0]
	var original_hp_max : int = _boot.player.hp_max
	_boot.player.hp_max = 90
	_boot.player.hp = 20
	kris.sync_from_services(_boot)
	_check(kris.hp == 20 and kris.hp_max == 90 and _boot.player.hp == 20,
		"Kris should start damaged for Heal Prayer")

	# Kris: Defend.
	_press(UtInput.Left)
	_check(_flow.selected_action_id == "defend", "Kris should select DEFEND")
	_press(UtInput.Confirm)
	# Susie: Defend.
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 2, "Kris and Susie defending should bring up Ralsei")

	# Ralsei: MAGIC -> Heal Prayer -> PARTYSELECT -> target Kris.
	_press(UtInput.Right)
	_check(_flow.selected_action_id == "magic", "Ralsei should select MAGIC")
	_press(UtInput.Confirm)
	_step_shell(1)
	_check(_ui.model.menu_items.size() == 3
		and str(_ui.model.menu_items[0].get("name", "")) == "R-Action"
		and str(_ui.model.menu_items[1].get("spell_id", "")) == "pacify"
		and str(_ui.model.menu_items[2].get("spell_id", "")) == "heal_prayer",
		"Ralsei's MAGIC menu should be R-Action, Pacify, Heal Prayer")
	_press(UtInput.Down)
	_check(_flow.menu_selection == 2 and _flow.selected_spell_id == "heal_prayer",
		"Down should select Heal Prayer")
	_check(_approx(_battle.get_tension_preview(), 32.0), "Heal Prayer should preview its 32 TP cost")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.PARTY_SELECT and _flow.reason == "magic",
		"Heal Prayer should open PARTYSELECT")
	_step_shell(1)
	_check(_ui.model.party_cursor_index() == 2 and _ui.menu_layer.heart_position() == Vector2(55.0, 120.0),
		"PARTYSELECT should start on the caster (row 3)")
	_press(UtInput.Up)
	_press(UtInput.Up)
	_step_shell(1)
	_check(_flow.target_party_index == 0 and _ui.model.party_cursor_index() == 0
		and _ui.menu_layer.heart_position() == Vector2(55.0, 60.0),
		"Up twice should target Kris (row 1 heart at y=60)")
	# Preview cleared on leaving MENUSELECT; target confirmation spends 32 TP and starts queue.
	_press(UtInput.Confirm)
	_check(_approxt(_battle.tension, 68.0),
		"Defends cap at 100 when committed, then Heal Prayer spends 32 (68 left)")
	_check(_flow.mode == DrBattleFlow.Mode.BUSY and _flow.last_message.contains("HEAL PRAYER"),
		"Heal Prayer should produce its cast message after the silent Defend actions")
	var expected_heal : int = int(roundf(float(_battle.party_members[2].magic) * 5.0))
	_check(kris.hp == 20 + expected_heal and _boot.player.hp == 20 + expected_heal,
		"Heal Prayer should restore %d HP to Kris and PlayerService (got %d/%d)"
			% [expected_heal, kris.hp, _boot.player.hp])
	_check(_fx_count("HealSparkle") == 8,
		"Heal Prayer should spawn 8 green heal sparkles around the target")
	_check(_battle.party_sprites[0].flash_timer > 0.0
		and _battle.party_sprites[0].material != null,
		"Heal Prayer should flash the healed party sprite")
	_check(not _battle.party_members[0].defending and not _battle.party_members[1].defending,
		"committed Defend states should wait for DIALOGUEEND")
	_press(UtInput.Confirm)  # finish resolution
	_check(_battle.state == BattleState.Dialog, "Heal Prayer scenario should finish into Dialog")
	_check(_approx(_battle.tension, 68.0), "final tension should stay at 68")
	_boot.player.hp_max = original_hp_max
	_boot.player.hp = original_hp_max
	kris.sync_from_services(_boot)

	# Reduced-tension battles grant 2 TP for Defend instead of 16.
	_check(_approx(_battle.get_defend_tension(), 16.0), "normal defend tension should be 16")
	_battle.reduced_tension = true
	_check(_approx(_battle.get_defend_tension(), 2.0), "reduced defend tension should be 2")
	_battle.reduced_tension = false

	# Reduced Defend resolution check.
	_reset_scenario(500.0, 0.0, true)
	_press(UtInput.Left)      # Kris defend
	_press(UtInput.Confirm)
	_press(UtInput.Left)      # Susie defend
	_press(UtInput.Confirm)
	_press(UtInput.Left)      # Ralsei defend
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.DONE and _battle.state == BattleState.Dialog,
		"all-Defend reduced-tension turn should resolve immediately")
	_check(_approx(_battle.tension, 6.0), "three reduced Defends should grant 6 TP total")


func _approxt(actual : float, expected : float) -> bool:
	return _approx(actual, expected)


# ---------------------------------------------------------------------------------------
# Spell / skill VFX lifecycle (Kristal RudeBusterBeam / HealSparkle / SpareZ / IceSpell)
# ---------------------------------------------------------------------------------------

func _check_spell_visual_effects() -> void:
	_reset_scenario(500.0, 0.0, false)
	var fx : DrBattleSpellFx = _flow.spell_fx
	_check(fx != null and fx.get_parent() == _battle and _battle.spell_fx == fx,
		"Battle should own the DrBattleSpellFx layer created by DrBattleFlow")
	_check(DrBattleSpellFx.LAYER_ABOVE_BATTLERS == 230 and DrBattleSpellFx.LAYER_ABOVE_UI == 310,
		"spell VFX layers should match the above-battlers / above-UI ordering")
	_check(fx.auto_update == false, "DrBattleFlow.tick should step the VFX layer manually")

	var enemy : BattleEnemy = _enemy()
	var target : Vector2 = enemy.center_pos
	var origin : Vector2 = DrBattleSpellFx.party_cast_origin(_battle, 1)
	_check(origin == Vector2(136.0, 155.0),
		"Susie cast origin should use getRelativePos(width, height/2-10) = (136,155) (got %s)" % str(origin))

	# Rude Buster: 15-frame delay, steering beam with afterimages, 8 bursts on impact.
	fx.clear()
	var beam : DrBattleRudeBusterBeam = fx.spawn_rude_buster(origin, target)
	_check(beam != null and String(beam.name) == "RudeBusterBeam"
		and _approx(beam.delay, 0.5) and not beam.started and beam.alpha == 0.0,
		"Rude Buster beam should start with the 15-frame windup delay")
	_step_flow(10)
	_check(is_instance_valid(beam) and not beam.started and beam.alpha == 0.0,
		"Rude Buster beam should stay hidden during the windup")
	_step_flow(6)
	_check(is_instance_valid(beam) and beam.started and beam.alpha > 0.0
		and _fx_count("RudeBusterAfterimage") >= 1,
		"Rude Buster beam should launch after 0.5s and leave afterimages")
	var steps_to_hit : int = 0
	while _fx_count("RudeBusterBurst") == 0 and steps_to_hit < 120:
		_step_flow(1)
		steps_to_hit += 1
	_check(_fx_count("RudeBusterBurst") == 8,
		"Rude Buster impact should spawn 8 burst rays (got %d)" % _fx_count("RudeBusterBurst"))
	var burst : Node = _fx_first("RudeBusterBurst1")
	_check(burst != null and burst is DrBattleFxSprite
		and (burst as DrBattleFxSprite).frames.size() == 7,
		"Rude Buster bursts should use the 7-frame beam animation")
	_step_flow(90)
	_check(fx.active_effect_count() == 0 and not fx.has_active_effects(),
		"Rude Buster afterimages and bursts should fade out and clean themselves up")

	# Heal Prayer: green HealSparkle stars over 4 ticks + target sprite flash.
	fx.clear()
	var kris_sprite : DrBattlePartySprite = _battle.party_sprites[0]
	kris_sprite.flash_timer = 0.0
	kris_sprite.material = null
	fx.spawn_heal(0)
	_check(_fx_count("HealSparkle") == 8,
		"Heal Prayer should spawn 8 HealSparkle stars (got %d)" % _fx_count("HealSparkle"))
	var sparkle : DrBattleFxSprite = _fx_first("HealSparkle1") as DrBattleFxSprite
	_check(sparkle != null and sparkle.frames.size() == 6 and sparkle.tint == Color(0.0, 1.0, 0.0, 1.0)
		and _approx(sparkle.alpha, 2.0) and sparkle.scale == Vector2(2.0, 2.0)
		and _approx(sparkle.fade_speed, 0.1) and _approx(sparkle.rotation_speed, deg_to_rad(-10.0)),
		"HealSparkle should use the green 6-frame star with Kristal physics/fade")
	_check(_approx(sparkle.delay, 1.0 / 30.0) if sparkle != null else false,
		"first HealSparkle pair should start after one reference tick")
	_check(kris_sprite.flash_timer > 0.0 and kris_sprite.material != null,
		"Heal Prayer should start the target's additive flash")
	_step_flow(90)
	_check(fx.active_effect_count() == 0, "Heal sparkles should fade out and clean themselves up")
	kris_sprite.step(0.5)
	_check(kris_sprite.flash_timer == 0.0 and kris_sprite.material == null,
		"party sprite flash should end after its FlashFade duration")

	# Pacify: 8 rising Zs spaced 1/15s apart.
	fx.clear()
	fx.spawn_pacify(target)
	_check(_fx_count("SpareZ") == 8, "Pacify should spawn 8 SpareZ particles")
	var z_sprite : DrBattleFxSprite = _fx_first("SpareZ1") as DrBattleFxSprite
	_check(z_sprite != null and z_sprite.frames.size() == 1
		and z_sprite.frames[0] != null and z_sprite.frames[0].get_size() == Vector2(22.0, 21.0)
		and _approx(z_sprite.delay, 1.0 / 15.0) and _approx(z_sprite.polar_speed, 12.0)
		and _approx(z_sprite.polar_direction, deg_to_rad(-40.0)) and _approx(z_sprite.fade_speed, 0.1),
		"Pacify Z particles should match SpareZ (z texture, -40deg, speed 12, grow/fade)")
	_step_flow(90)
	_check(fx.active_effect_count() == 0 and not fx.has_active_effects(),
		"Pacify Z particles should fade out and clean themselves up")

	# Ice Shock: 1/30 sound+diamond, two more at 4/30 and 7/30, burst+6 rays each at 10/30.
	fx.clear()
	fx.spawn_ice_shock(target)
	_check(fx.scheduled_count() == 4 and fx.active_effect_count() == 0,
		"Ice Shock should schedule its 4 staged particle/burst events")
	_step_flow(1)
	_check(_fx_count("IceShockSnowflake") == 1, "Ice Shock should spawn its first snowflake after 1/30s")
	_step_flow(3)
	_check(_fx_count("IceShockSnowflake") == 2, "Ice Shock should spawn its second snowflake after 4/30s")
	_step_flow(3)
	_check(_fx_count("IceShockSnowflake") == 3, "Ice Shock should spawn its third snowflake after 7/30s")
	_step_flow(3)
	_check(_fx_count("IceShockBurst") == 1 and _fx_count("IceShockEffect") == 18
		and _fx_count("IceShockSnowflake") == 3,
		"Ice Shock should burst at 10/30s into 18 snowflake effects before the seeds expire")
	var ice_effect : DrBattleFxSprite = _fx_first("IceShockEffect") as DrBattleFxSprite
	_check(ice_effect != null and ice_effect.scale == Vector2(0.75, 0.75)
		and _approx(ice_effect.polar_speed, 8.0) and _approx(ice_effect.polar_friction, 0.2)
		and _approx(ice_effect.polar_direction_spin, deg_to_rad(12.0))
		and _approx(ice_effect.fade_after_ticks, 10.0) and _approx(ice_effect.fade_speed, 0.1),
		"Ice Spell effects should match Kristal rotation/direction/speed/fade")
	_step_flow(1)
	_check(_fx_count("IceShockSnowflake") == 0,
		"Ice Shock seed snowflakes should be removed one tick after the burst")
	_step_flow(90)
	_check(fx.active_effect_count() == 0 and not fx.has_active_effects(),
		"Ice Shock particles and ring should finish and clean themselves up")

	# clear() drops both active nodes and pending staged spawns.
	fx.spawn_ice_shock(target)
	fx.spawn_pacify(target)
	_check(fx.has_active_effects(), "sanity: effects should be active before clear()")
	fx.clear()
	_check(fx.active_effect_count() == 0 and fx.scheduled_count() == 0 and not fx.has_active_effects(),
		"clear() should remove active VFX nodes and pending spawn timers")


# ---------------------------------------------------------------------------------------
# Scenario 4: attack timing minigame
# ---------------------------------------------------------------------------------------

func _arm_attack() -> void:
	_clear_inputs()
	# Simulates a released-Confirm frame: tick() is what re-arms attack timing.
	_flow._attack_armed = true
	_flow.handle_input()


func _check_attack_timing() -> void:
	_reset_scenario(500.0, 0.0, false)
	var enemy : BattleEnemy = _enemy()
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]

	# Queue Kris FIGHT, Susie FIGHT, Ralsei DEFEND.
	_press(UtInput.Confirm)  # Kris fight -> enemy select
	_press(UtInput.Confirm)  # target -> queue fight, next Susie
	_press(UtInput.Confirm)  # Susie fight -> enemy select
	_press(UtInput.Confirm)  # target -> queue fight, next Ralsei
	_press(UtInput.Left)     # Ralsei defend
	_press(UtInput.Confirm)  # start resolution: defend applies, all FIGHT boxes appear

	_check(_flow.mode == DrBattleFlow.Mode.ATTACKING, "fight resolution should enter ATTACKING mode")
	_check(_flow.attack_layer != null and _flow.attack_layer.visible and _flow.attack_layer.active,
		"attack layer should be visible during the timing minigame")
	_check(_flow.attack_layer.boxes.size() == 2,
		"both FIGHT members should be shown at once (not one by one)")
	var kris_box : DrBattleAttackBox = _flow.attack_layer.boxes[0]
	var susie_box : DrBattleAttackBox = _flow.attack_layer.boxes[1]
	_check(kris_box.char_index == 0 and kris_box.member == kris and not kris_box.attacked
		and _approx(kris_box.row_y, DrBattleUiTheme.ATTACK_BOX_ORIGIN.y)
		and kris_box.get_close() == 29,
		"Kris' box should be on row 0 (y=40), start at close 29, and be visible immediately")
	_check(susie_box.char_index == 1 and susie_box.member == susie and not susie_box.attacked
		and _approx(susie_box.row_y, 78.0)
		and [29, 39, 44].has(susie_box.get_close()),
		"Susie's box should be visible on row 1 (y=78) with a staggered Kristal offset")
	_check(_approx(_battle.tension, 16.0), "Ralsei's Defend should have granted 16 TP before attacks")
	_step_shell(1)
	_check(_ui.model.get_mode() == BattleUiModel.Mode.ATTACKING
		and _ui.menu_layer.get_mode() == BattleUiModel.Mode.ATTACKING,
		"UI model should present ATTACKING during the timing minigame")
	_check(not _ui.model.allow_party_selection and _ui.shown,
		"action boxes should be inactive while the attack UI stays visible")
	_check(_ui.encounter_text.is_empty(), "attack timing should clear the encounter textbox")

	# A too-early confirm (bolts far right, close >= 15) is ignored.
	_arm_attack()
	_press(UtInput.Confirm)
	_check(not kris_box.attacked and not susie_box.attacked and kris_box.get_close() >= 15,
		"pressing confirm before a bolt enters the timing window should be ignored")
	_check(kris_box.flash > 0.0 and susie_box.flash > 0.0 and not _flow._attack_armed,
		"any Confirm press should flash all boxes once and consume the press")

	# Move the bolts to the target: 29 reference ticks at 1/30 s for Kris' close-29 box.
	_step_flow(29, TICK)
	_check(kris_box.get_close() == 0, "after 29 ticks Kris' bolt should be centered (close=0)")
	# Put Susie's box outside the tie window so this confirm resolves only Kris.
	susie_box.bolt_x = susie_box.target_x + 10.0 * susie_box.bolt_speed
	_check(_battle.enemy_number == 1 and _approx(enemy.hp, 500.0), "no damage before the hit")
	_press(UtInput.Confirm)
	_check(kris_box.attacked and not susie_box.attacked,
		"confirm at close=0 should hit only Kris' box")
	_check(kris_box.points == 150 and kris_box.action.points == 150,
		"a centered hit should score 150 critical points")
	_check(kris_box.afterimages.size() > 0
		and kris_box.afterimage_alphas.size() == kris_box.afterimages.size()
		and kris_box.afterimage_alphas[0] > 0.0
		and kris_box.afterimage_alphas[0] <= 0.4,
		"afterimages should track fading alpha values starting from 0.4")
	var expected_damage : int = enemy.get_attack_damage(kris, 150)
	_check(kris_box.action.damage == expected_damage,
		"critical hit damage should use the attack formula (expected %d)" % expected_damage)
	_check(_approx(enemy.hp, 500.0 - float(expected_damage)), "critical hit should damage the enemy")
	_check(_approx(_battle.tension, 16.0 + float(enemy.get_attack_tension(150, false))),
		"critical hit should award TP (150/25 = 6)")
	_check(_flow.mode == DrBattleFlow.Mode.ATTACKING and not _flow._attack_result_pending,
		"the attack minigame should stay open while Susie's box is still pending")

	# Susie's box passes the target -> automatic miss for that box only.
	var tension_before_miss : float = _battle.tension
	susie_box.bolt_x = susie_box.target_x + susie_box.bolt_speed
	_step_flow(4, TICK)
	_check(susie_box.attacked and susie_box.points == 0
		and susie_box.action.points == 0 and susie_box.action.damage == 0,
		"passing close <= -2 should auto-miss Susie's box with 0 points/damage")
	_check(_approx(enemy.hp, 500.0 - float(expected_damage))
		and _approx(_battle.tension, tension_before_miss),
		"missed attack should deal no damage and award no TP")
	_check(_flow._attack_result_pending, "once every box is resolved the flow holds the result delay")
	_check(_flow._attack_result_timer > 1.0
		and _flow._attack_result_timer <= DrBattleFlow.ATTACK_RESULT_DELAY,
		"a FIGHT sequence containing a hit should use the ~1.2s ACTIONSDONE wait")

	# Afterimages and burst must fade out during the hold; nothing should linger behind.
	_step_flow(12, TICK)
	_check(kris_box.afterimages.is_empty() and susie_box.afterimages.is_empty()
		and not kris_box.bursting and not susie_box.bursting,
		"hit afterimages/burst should fully fade during the post-attack hold")

	# A short step still stays in the FIGHT timing state; the full ACTIONSDONE wait must pass.
	_step_flow(1, 0.5)
	_check(_flow.mode == DrBattleFlow.Mode.ATTACKING and _battle.state == BattleState.Menu,
		"attack timing should hold before entering the enemy phase")
	_step_flow(1, 0.8)
	_check(_flow.mode == DrBattleFlow.Mode.DONE and _battle.state == BattleState.Dialog,
		"after the full ACTIONSDONE wait the flow should finish into Dialog")
	_check(not _flow.attack_layer.visible and _flow.attack_layer.boxes.is_empty(),
		"attack layer should hide and clear all boxes after the last attacker")
	_check(not _battle.party_members[2].defending,
		"Ralsei's Defend state should still wait for DIALOGUEEND in Dialog")
	_check(_battle.end_dialog() and _battle.party_members[2].defending,
		"end_dialog should apply Ralsei's committed Defend state")
	_check(_flow.pending_actions[0].finished and _flow.pending_actions[1].finished,
		"both fight actions should be marked finished")


# ---------------------------------------------------------------------------------------
# Killing the last enemy in FIGHT keeps the timing state until every box resolves
# ---------------------------------------------------------------------------------------

func _check_fight_kill_waits_for_attack_end() -> void:
	_reset_scenario(10.0, 0.0, false)
	var enemy : BattleEnemy = _enemy()
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	# Kris FIGHT, Susie FIGHT, Ralsei DEFEND.
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ATTACKING and _battle.state == BattleState.Menu
		and _flow.attack_layer.boxes.size() == 2,
		"two FIGHT boxes should appear before the first hit")
	var kris_box : DrBattleAttackBox = _flow.attack_layer.boxes[0]
	var susie_box : DrBattleAttackBox = _flow.attack_layer.boxes[1]
	# Holding Confirm from the target-confirm press must neither arm nor hit the boxes.
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Held)
	_flow.tick(TICK)
	_flow.handle_input()
	_check(not kris_box.attacked and not susie_box.attacked and not _flow._attack_armed,
		"holding Confirm from target selection must not arm or hit during FIGHT timing")
	_boot.input.remove_state_override(UtInput.Confirm)
	_arm_attack()
	# One tick already elapsed while holding Confirm, so 28 more reach close=0.
	_step_flow(28, TICK)
	# Move Susie's box out of the tie window so this Confirm only resolves Kris' box.
	susie_box.bolt_x = susie_box.target_x + 10.0 * susie_box.bolt_speed
	_press(UtInput.Confirm)
	_check(kris_box.bursting and _approx(kris_box.burst_scale, 1.0)
		and _approx(kris_box.burst_alpha, 1.0),
		"a hit should start the Kristal bolt burst (scale/alpha animation)")
	_check(enemy.hp <= 0.0 and _battle.enemy_number == 0,
		"Kris' centered hit should defeat the low-HP enemy")
	_check(_battle.state == BattleState.Menu and _flow.mode == DrBattleFlow.Mode.ATTACKING,
		"defeating the last enemy must not end the battle while FIGHT boxes remain")
	_check(not susie_box.attacked and not susie_box.cancelled,
		"the remaining FIGHT box should stay active instead of being cancelled")
	_check(not _flow._attack_result_pending,
		"the result hold must wait until every FIGHT box resolves")

	# Holding Confirm after the hit must not auto-hit Susie's remaining box; release first.
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Held)
	for _i : int in range(2):
		_flow.tick(TICK)
		_flow.handle_input()
	_check(not susie_box.attacked and not _flow._attack_armed,
		"holding Confirm after a hit must not arm or hit the next FIGHT box")
	_boot.input.remove_state_override(UtInput.Confirm)
	susie_box.bolt_x = susie_box.target_x + susie_box.bolt_speed
	# Release arms the next press; one tick moves the bolt from close=1 to close=0.
	_step_flow(1, TICK)
	_check(_flow._attack_armed and susie_box.get_close() == 0,
		"releasing Confirm should re-arm attack timing for the next box")
	# Susie finishes her own timing box; with no enemy left it resolves without damage/TP noise.
	_press(UtInput.Confirm)
	_check(susie_box.attacked and susie_box.points == 150
		and (susie_box.action as BattleAction).damage == 0
		and (susie_box.action as BattleAction).finished,
		"remaining boxes should still resolve their timing after the target is gone")
	_check(_flow._attack_result_pending and _flow.mode == DrBattleFlow.Mode.ATTACKING
		and _battle.state == BattleState.Menu,
		"all resolved boxes should start the post-attack hold, still in ATTACKING")
	_check(_approx(_flow._attack_result_timer, DrBattleFlow.VICTORY_AFTER_ATTACK_DELAY),
		"the post-kill hold should use the longer victory delay")

	_step_flow(1, 0.5)
	_check(_flow.mode == DrBattleFlow.Mode.ATTACKING and _battle.state == BattleState.Menu,
		"battle should not settle before the attack state hold completes")
	_step_flow(1, 0.8)
	_check(_flow.mode == DrBattleFlow.Mode.DONE and _battle.state == BattleState.Result,
		"victory should start only after the FIGHT attack state fully ends")


# ---------------------------------------------------------------------------------------
# Scenario 5: Pacify fails on a non-tired enemy, succeeds on a TIRED enemy and ends battle
# ---------------------------------------------------------------------------------------

func _queue_all_defend_then_ralsei_pacify(tension_start : float) -> void:
	# Kris: Defend.
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	# Susie: Defend.
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	# Ralsei: Magic -> Pacify (second item after R-Action) -> enemy target.
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "magic",
		"Ralsei's magic menu should open")
	_press(UtInput.Right)
	_check(_flow.menu_selection == 1 and _flow.selected_spell_id == "pacify",
		"Right should select Pacify")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "magic",
		"Pacify should open ENEMYSELECT")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.BUSY,
		"queuing Pacify as the last action should start resolution")


func _check_pacify_failure_and_success() -> void:
	_reset_scenario(500.0, 20.0, false)
	var enemy : BattleEnemy = _enemy()
	_check(_approx(_battle.tension, 20.0) and not enemy.is_tired(), "Pacify failure scenario setup")
	_queue_all_defend_then_ralsei_pacify(20.0)
	_check(_flow.last_message.contains("PACIFY") and _flow.last_message.contains("TIRED"),
		"Pacify on a non-tired enemy should say it wasn't TIRED")
	_check(_approx(enemy.mercy, 0.0), "failed Pacify should not add MERCY")
	_check(_approx(_battle.tension, 36.0),
		"Pacify cost 16 + two Defends 32 should leave 36 TP (got %.1f)" % _battle.tension)
	_press(UtInput.Confirm)
	_check(_battle.state == BattleState.Dialog and _battle.enemy_number == 1,
		"failed Pacify should leave the enemy alive and continue the turn")
	_check(_approx(_battle.tension, 36.0), "failed Pacify turn should end with 36 TP")

	# Now with a TIRED enemy: Tell Story from Kris first, then Ralsei's Pacify.
	_reset_scenario(500.0, 16.0, false)
	enemy = _enemy()
	enemy.set_tired(true)
	_check(enemy.is_tired() and _approx(_battle.tension, 16.0), "Pacify success scenario setup")

	# Kris: ACT -> Tell Story (index 2: row 1 col 2; from Check press Right then Down? flat index 2)
	_press(UtInput.Right)  # act
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)  # enemy -> act menu (Check selected)
	# Move to Tell Story (index 2 = row 2 col 1): Down from Check.
	_press(UtInput.Down)
	_check(_flow.menu_selection == 2 and _flow.get_current_menu_item().get("name") == "Tell Story",
		"Down from Check should select Tell Story")
	_press(UtInput.Confirm)  # queue Tell Story -> Susie
	# Susie: Defend.
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	# Ralsei: Magic -> Pacify -> enemy.
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	# Non-fight queue: ACT Tell Story (message) -> Pacify (message + immediate spare).
	_check(_flow.mode == DrBattleFlow.Mode.BUSY
		and _flow.last_message.contains("TIRED"), "Tell Story should be the first message")
	_check(_battle.enemy_number == 1,
		"Pacify should not resolve before the earlier Tell Story message is dismissed")
	_check(_approx(_battle.tension, 16.0),
		"Susie's Defend grants 16 TP at commit, then Pacify spends 16")
	_press(UtInput.Confirm)  # skip Tell Story -> Pacify message + immediate spare
	_check(_flow.last_message.contains("PACIFY") and _flow.last_message.contains("put to sleep"),
		"Pacify success message should say the enemy was put to sleep")
	_check(_battle.enemy_number == 0 and enemy.done_state == "PACIFIED",
		"Pacify on a TIRED enemy should spare it immediately when its action resolves")
	_check(is_instance_valid(enemy) and enemy.done_state == "PACIFIED",
		"spared enemy should still exist for its 5-tick spare flash/afterimage presentation")
	_check(_fx_count("SpareZ") == 8,
		"Pacify success should spawn 8 rising sleep Z particles")
	_press(UtInput.Confirm)  # skip Pacify -> victory
	_check(_battle.state == BattleState.Result, "sparing the last enemy should trigger Result")
	_check(_battle.state == BattleState.Result, "sparing the last enemy should trigger the Result state")
	_check(_flow.mode == DrBattleFlow.Mode.DONE, "victory should end the flow")
	_step_shell(1)
	_check(_ui.encounter_text.get_plain_text().contains("WON"),
		"victory result text should show in the DR encounter textbox")
	_check(_ui.shown and _ui.encounter_text.is_typing(),
		"Result state should keep the UI visible while the typewriter is still running")
	_step_shell(100)
	_check(not _ui.encounter_text.is_typing() and _ui.shown,
		"victory typewriter should finish while keeping the UI visible until Confirm")
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	_step_shell(1)
	_boot.input.remove_state_override(UtInput.Confirm)
	_check(not _ui.shown and _ui.is_animating_out(),
		"Confirm after the result typewriter should start the UI slide-out")
	_step_shell(10)
	_check(_ui.animation_done and _approx(_ui.position.y, 480.0),
		"Result UI should finish sliding out after the Confirm press")


# ---------------------------------------------------------------------------------------
# Scenario 6: Smile + Spare action path ends battle
# ---------------------------------------------------------------------------------------

func _check_smile_spare_victory() -> void:
	_reset_scenario(500.0, 0.0, false)
	var enemy : BattleEnemy = _enemy()
	_check(enemy != null and not enemy.can_spare(), "Spare scenario enemy starts below 100% MERCY")

	# Kris: ACT Smile.
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_press(UtInput.Confirm)
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	# Susie: SPARE (ids: fight magic item spare defend -> Left, Left from fight).
	_press(UtInput.Left)
	_press(UtInput.Left)
	_check(_flow.selected_action_id == "spare", "Susie should select SPARE")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "spare",
		"SPARE should open ENEMYSELECT")
	_press(UtInput.Confirm)
	# Ralsei: Defend.
	_press(UtInput.Left)
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.BUSY and _flow.last_message.contains("smiled"),
		"Smile should be the first action message")
	_check(_approx(enemy.mercy, 100.0), "Smile should fill MERCY before Susie's SPARE resolves")
	_check(_approx(_battle.tension, 16.0),
		"Ralsei's Defend action after SPARE already granted 16 TP at commit")
	_press(UtInput.Confirm)  # skip Smile -> Susie spare succeeds immediately
	_check(_flow.last_message.contains("spared") and _battle.enemy_number == 0
		and enemy.done_state == "SPARED",
		"SPARE at 100 MERCY should remove the enemy immediately when its action resolves")
	_check(_flow.mode == DrBattleFlow.Mode.BUSY
		and _battle.state == BattleState.Menu,
		"the successful SPARE message should remain visible before victory")
	var reward_gold_before_win : int = _battle.reward_gold
	var reward_exp_before_win : int = _battle.reward_exp
	_press(UtInput.Confirm)  # dismiss spare message -> victory
	_check(_battle.state == BattleState.Result and _flow.mode == DrBattleFlow.Mode.DONE,
		"successful SPARE should trigger victory/Result after its message")
	_check(_approx(_battle.tension, 16.0), "the committed Defend should keep its 16 TP")
	_check(_battle.reward_gold == reward_gold_before_win + 4,
		"victory should convert Tension 16 into 4 money (floor(16*2.5/10)*1)")
	_check(not _ui.tension_bar.shown,
		"entering victory should hide the TensionBar immediately")
	_check(_battle._result_ui_exit_pending(),
		"victory should wait for the Result UI exit transition")
	_check(_battle.party_members[2].selected_action == ""
		and not _battle.party_members[2].defending,
		"victory should clear committed/defending party state")
	_step_shell(1)
	var result_plain : String = _ui.encounter_text.get_plain_text()
	_check(result_plain.count("You WON") == 1,
		"victory result text should contain You WON exactly once (got '%s')" % result_plain)
	_check(result_plain.contains("%d EXP" % reward_exp_before_win)
		and result_plain.contains("%d GOLD" % _battle.reward_gold),
		"result text should resolve {insert EXP}/{insert GOLD} markup to reward values (got '%s')" % result_plain)
	_check(_ui.shown and _ui.encounter_text.is_typing(),
		"spare victory should keep the UI visible while the result typewriter runs")

	# Regression: the hidden legacy TextTyper rewrites its own text when it processes
	# {insert EXP}/{insert GOLD}. The DR encounter textbox must keep reading the original source
	# markup so the result line does not restart typing "You WON!" once per macro.
	var result_markup : String = _battle.get_dialog()
	var result_typer : TextTyper = _battle._dialog_typers[0]
	_check(result_typer != null and result_markup.contains("{insert EXP}")
		and result_markup.contains("{insert GOLD}"),
		"victory result dialog should keep its source insert markup")
	var typer_text_before : String = result_typer.text_value if result_typer != null else ""
	var restarts : int = 0
	var markup_changed : bool = false
	var last_revealed : int = 0
	for _i : int in range(240):
		if result_typer != null and is_instance_valid(result_typer):
			result_typer.update_immediately()
		_ui.step(TICK)
		if _ui.encounter_text.get_markup() != result_markup:
			markup_changed = true
		var revealed : int = _ui.encounter_text.revealed_char_count
		if revealed < last_revealed:
			restarts += 1
		last_revealed = revealed
	_check(result_typer != null and result_typer.text_value != typer_text_before,
		"hidden dialog typer should process inserts during the regression window")
	_check(not markup_changed and _battle.get_dialog() == result_markup,
		"result encounter text markup must stay stable while the hidden typer processes inserts")
	_check(restarts == 0 and _ui.encounter_text.get_plain_text().count("You WON") == 1,
		"result typewriter must not restart and repeat You WON while inserts resolve")
	_step_shell(100)
	_check(not _ui.encounter_text.is_typing() and _ui.shown,
		"spare victory should keep the UI visible after typing until Confirm")
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	_step_shell(1)
	_boot.input.remove_state_override(UtInput.Confirm)
	_check(not _ui.shown and _ui.is_animating_out(),
		"spare victory should hide the UI only after Confirm")
	_check(_battle._result_ui_exit_pending(),
		"battle should still wait while the Result UI is sliding out")
	_step_shell(10)
	_check(_ui.animation_done, "spare victory UI slide-out should complete")
	_check(not _battle._result_ui_exit_pending(),
		"after the Result UI finishes sliding out the battle may end")

	# Regression: the hidden dialog TextTyper frees itself on {end}, leaving a stale freed
	# reference in Battle._dialog_typers. get_dialog()/set_dialog() must tolerate it while the
	# Result UI is leaving instead of raising "Trying to assign invalid previously freed instance".
	if result_typer != null and is_instance_valid(result_typer):
		result_typer.queue_free()
	await _ticks(2)
	_check(not is_instance_valid(result_typer),
		"the hidden dialog typer should be gone after it processes {end}")
	_check(_battle.get_dialog() == "",
		"get_dialog should treat a freed typer as an empty dialog without raising")
	_battle.set_dialog("")
	_check(_battle._dialog_typers[0] == null,
		"set_dialog should clear a stale freed typer reference cleanly")


# ---------------------------------------------------------------------------------------
# Cleanup
# ---------------------------------------------------------------------------------------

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
	await _ticks(1)
