extends SceneTree
## Phase 2 acceptance checks for the live DR battle UI shell:
## BattlePartyMember/BattleUiModel data, DrBattleBackground/Darkener animation, BattleUi slide
## transition, ActionBox layout/raised selection/buttons/specials, TensionBar, menu layer modes
## and encounter text integration on a real Battle instance.
##
## Run: godot --headless --path . --script res://tools/verify_battle_ui_shell.gd

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null
var _battle : Battle = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_ui_shell] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()

	_check_party_members()
	await _create_battle()
	_check_shell_layout()
	_step_shell(20)
	_check_transition_in_and_action_boxes()
	_check_buttons_and_specials()
	_check_menu_modes()
	_check_encounter_text()
	_check_tension_bar()
	_check_transition_out_and_backdrop()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_ui_shell] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_ui_shell] FAIL: " + failure)
	print("[verify_battle_ui_shell] %d of %d checks failed" % [_failures.size(), _checks])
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


func _step_shell(frames : int, delta : float = TICK) -> void:
	if _battle == null:
		return
	var ui : BattleUi = _battle.ui
	if ui == null:
		return
	for _i : int in frames:
		ui.step(delta)
		for box : DrBattleActionBox in ui.action_boxes:
			box.step(delta)
		if ui.tension_bar != null:
			ui.tension_bar.step(delta)
		if ui.menu_layer != null:
			ui.menu_layer.step(delta)


# ---------------------------------------------------------------------------------------
# Party members / model
# ---------------------------------------------------------------------------------------

func _check_party_members() -> void:
	var kris : BattlePartyMember = BattlePartyMember.create("kris_dark", false, _boot)
	_check(kris.base_id == "kris" and kris.display_name == "Kris", "Kris member metadata mismatch")
	_check(kris.color == Color(0.0, 1.0, 1.0, 1.0), "Kris color should be cyan")
	_check(kris.head_icon != null and kris.name_sprite != null, "Kris icon/name sprite should load")
	_check(kris.available_action_ids() == ["fight", "act", "item", "spare", "defend"],
		"Kris should have 5 buttons without MAGIC (got %s)" % str(kris.available_action_ids()))
	_check(kris.hp == _boot.player.hp and kris.hp_max == _boot.player.hp_max,
		"Kris HP should mirror PlayerService")
	_check(kris.health_text_color() == BattlePalette.ACTION_HEALTH_TEXT, "full HP text should be white")
	kris.hp = 1
	_check(kris.health_text_color() == BattlePalette.ACTION_HEALTH_TEXT_LOW, "low HP text should be yellow")
	kris.hp = 0
	_check(kris.health_text_color() == BattlePalette.ACTION_HEALTH_TEXT_DOWN, "down HP text should be red")

	var susie : BattlePartyMember = BattlePartyMember.create("susie_dark", false, _boot)
	_check(susie.display_name == "Susie" and susie.color == Color(1.0, 0.0, 1.0, 1.0),
		"Susie metadata should be purple")
	_check(susie.available_action_ids() == ["fight", "magic", "item", "spare", "defend"],
		"Susie should have 5 buttons with MAGIC and without ACT")
	_check(susie.head_icon != null and susie.name_sprite != null, "Susie icon/name sprite should load")
	_check(not kris.has_xact and kris.xact_name == "K-Action",
		"Kris should not have an X-Action despite the fallback name")
	_check(susie.has_xact and susie.xact_name == "S-Action"
		and susie.xact_color == Color(1.0, 0.5, 1.0, 1.0),
		"Susie should expose S-Action metadata (Kristal X-Action)")

	var ralsei : BattlePartyMember = BattlePartyMember.create("ralsei_dark_ch1", false, _boot)
	_check(ralsei.display_name == "Ralsei" and ralsei.color == Color(0.0, 1.0, 0.0, 1.0),
		"Ralsei metadata should be green")
	_check(ralsei.available_action_ids() == ["fight", "magic", "item", "spare", "defend"],
		"Ralsei should have 5 buttons with MAGIC and without ACT")
	_check(ralsei.head_icon != null and ralsei.name_sprite != null, "Ralsei icon/name sprite should load")
	_check(ralsei.has_xact and ralsei.xact_name == "R-Action"
		and ralsei.xact_color == Color(0.5, 1.0, 0.5, 1.0),
		"Ralsei should expose R-Action metadata (Kristal X-Action)")

	var noelle : BattlePartyMember = BattlePartyMember.create("noelle_light", true, _boot)
	_check(noelle.display_name == "Noelle" and noelle.color == Color(1.0, 1.0, 0.0, 1.0),
		"Noelle metadata should be yellow")
	_check(noelle.light_world and noelle.head_icon != null and noelle.name_sprite != null,
		"Noelle light-world assets should load")
	_check(noelle.has_xact and noelle.xact_name == "N-Action"
		and noelle.xact_color == Color(1.0, 1.0, 0.5, 1.0),
		"Noelle should expose N-Action metadata (Kristal X-Action)")

	# Pure model checks (no battle): party override, mode override, cursor/selection helpers.
	var model : BattleUiModel = BattleUiModel.new(null)
	model.party = [kris, susie, ralsei]
	model.selected_party_index = 2
	model.mode_override = BattleUiModel.Mode.PARTY_SELECT
	_check(model.party_count() == 3 and model.selected_party() == ralsei, "model should expose party selection")
	var layer : DrBattleMenuLayer = DrBattleMenuLayer.new()
	layer.model = model
	_check(layer.heart_position() == Vector2(55.0, 120.0),
		"PARTY_SELECT heart should sit on row 3 at y=120 (got %s)" % str(layer.heart_position()))
	layer.free()

	model.mode_override = BattleUiModel.Mode.MENU_SELECT
	var rows : Array[Dictionary] = []
	for i : int in range(7):
		rows.append({"name": "Row%d" % i, "tp": 0.0})
	model.menu_items = rows
	model.set_menu_selection(1, 4)
	_check(model.menu_page() == 1 and model.menu_heart_position() == Vector2(5.0, 60.0),
		"page 2 row 1 heart should be at (5,60) (got %s)" % str(model.menu_heart_position()))
	_check(model.current_menu_item_index() == 6 and str(model.current_menu_item().get("name", "")) == "Row6",
		"current MENUSELECT item should be row 7 (index 6)")
	model.set_menu_selection(2, 2)
	_check(model.menu_heart_position() == Vector2(230.0, 90.0),
		"column 2 row 2 heart should be at (230,90)")
	_check(model.current_menu_item_index() == 3, "column 2 row 2 should address item index 3")


# ---------------------------------------------------------------------------------------
# Battle creation
# ---------------------------------------------------------------------------------------

func _create_battle() -> void:
	_boot.party.reset()
	_battle = Battle.new()
	_battle.name = "VerifyBattle"
	root.add_child(_battle)
	# Freeze automatic stepping so every animation below is deterministic.
	var ui : BattleUi = _battle.ui
	ui.auto_update = false
	ui.background.auto_update = false
	ui.darkener.auto_update = false
	ui.tension_bar.auto_update = false
	ui.menu_layer.auto_update = false
	for box : DrBattleActionBox in ui.action_boxes:
		box.auto_update = false
		for button : DrBattleActionButton in box.buttons:
			button.auto_update = false
	await _ticks(1)


func _cleanup() -> void:
	if _battle != null and is_instance_valid(_battle):
		_battle.queue_free()
	_battle = null
	await _ticks(1)
	if _boot != null:
		if _boot.audio != null:
			_boot.audio.release()
		if _boot.party != null:
			_boot.party.reset()
	await _ticks(1)


# ---------------------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------------------

func _check_shell_layout() -> void:
	var ui : BattleUi = _battle.ui
	_check(ui != null and ui is BattleUi, "battle should create a BattleUi shell")
	_check(_battle.background == ui.background and _battle.darkener == ui.darkener
		and _battle.tension_bar == ui.tension_bar, "battle should expose the shell's background/darkener/tension bar")
	_check(ui.background != null and ui.background.z_index == 100,
		"battle background should sit at z=100 behind enemies")
	_check(ui.darkener != null and ui.darkener.z_index == 150,
		"battle darkener should sit at z=150 between background and enemies")
	_check(ui.tension_bar != null and ui.tension_bar.z_index == 350,
		"TensionBar should sit above the UI at z=350")
	_check(ui.z_index == 300, "BattleUi should use the UI depth (z=300)")
	_check(ui.position == Vector2(0.0, 480.0), "BattleUi should start hidden at y=480")
	_check(_battle.buttons == [null, null, null, null], "legacy UT button nodes should not be created")
	var legacy_buttons : int = 0
	for child : Node in _battle.get_children():
		if child is BattleButton:
			legacy_buttons += 1
	_check(legacy_buttons == 0, "battle should not have any legacy BattleButton children")

	var model : BattleUiModel = ui.model
	_check(model != null and model.party_count() == 3, "model should load the 3-member party roster")
	_check(ui.action_boxes.size() == 3, "BattleUi should create one ActionBox per party member")
	_check(ui.action_boxes[0].position.x == 0.0 and ui.action_boxes[1].position.x == 213.0
		and ui.action_boxes[2].position.x == 426.0, "3-party action boxes should sit at x=0/213/426")
	_check(ui.action_boxes[0].member.base_id == "kris" and ui.action_boxes[1].member.base_id == "susie"
		and ui.action_boxes[2].member.base_id == "ralsei", "action boxes should follow party order")
	for box : DrBattleActionBox in ui.action_boxes:
		_check(box.buttons.size() == 5, "%s should have 5 action buttons" % box.member.display_name)
		var expected_ids : Array[String] = box.member.available_action_ids()
		for i : int in range(box.buttons.size()):
			var button : DrBattleActionButton = box.buttons[i]
			_check(button.button_id == expected_ids[i], "button %d should be %s" % [i, expected_ids[i]])
			_check(_approx(button.position.x, DrBattleUiTheme.action_button_x(i, box.buttons.size()))
				and _approx(button.position.y, DrBattleUiTheme.ACTION_BUTTON_Y),
				"button %d should be at (%s, 21) (got %s)" % [i,
					str(DrBattleUiTheme.action_button_x(i, box.buttons.size())), str(button.position)])
	_check(ui.menu_layer != null and ui.menu_layer.model == model, "menu layer should share the model")
	_check(ui.encounter_text != null and ui.encounter_text.position == Vector2(30.0, 378.0)
		and ui.encounter_text.z_index == 700,
		"encounter text should live on the screen-space text layer at (30, 378)")
	_check(_battle.encounter_text == ui.encounter_text
		and ui.encounter_text.get_parent() == _battle,
		"encounter text should stay outside BattleUi so it remains visible while the UI hides")


# ---------------------------------------------------------------------------------------
# Transition / ActionBox animation
# ---------------------------------------------------------------------------------------

func _check_transition_in_and_action_boxes() -> void:
	var ui : BattleUi = _battle.ui
	_check(ui.shown and ui.animation_done, "battle menu start should finish the slide-in transition")
	_check(_approx(ui.position.y, 325.0), "BattleUi should settle at y=325 (got %.2f)" % ui.position.y)
	_check(ui.get_transition_bounds() == [480.0, 325.0], "transition bounds should be [480, 325]")

	var box0 : DrBattleActionBox = ui.action_boxes[0]
	var box1 : DrBattleActionBox = ui.action_boxes[1]
	_check(box0.active and not box1.active, "only the selecting party member's box should be active")
	_check(_approx(box0.data_offset, 0.0), "data_offset should settle at 0 (got %.2f)" % box0.data_offset)
	_check(_approx(box0.box_y, -32.0), "selected box should be raised to -32 (got %.2f)" % box0.box_y)
	_check(_approx(box1.box_y, 0.0), "unselected box should rest at 0 (got %.2f)" % box1.box_y)
	_check(box0.selection_siner > 0.0, "selection sine animation should advance")

	# Helper curve check: selected box advances to -32 and unselected returns to 0.
	_check(_approx(DrBattleActionBox.advance_box_y(-32.0, false, 1.0), -17.0),
		"unselected box should step -32 -> -17")
	_check(_approx(DrBattleActionBox.advance_box_y(-17.0, false, 1.0), -2.0),
		"unselected box should step -17 -> -2")
	_check(_approx(DrBattleActionBox.advance_box_y(-2.0, false, 1.0), 0.0),
		"unselected box should snap to 0 from -2")
	_check(_approx(DrBattleActionBox.advance_box_y(0.0, true, 1.0), -12.0),
		"selected box should step 0 -> -12 on the first tick")


# ---------------------------------------------------------------------------------------
# Buttons / hover / special / disabled
# ---------------------------------------------------------------------------------------

func _check_buttons_and_specials() -> void:
	var ui : BattleUi = _battle.ui
	var box0 : DrBattleActionBox = ui.action_boxes[0]
	var box1 : DrBattleActionBox = ui.action_boxes[1]

	_battle.menu_choice_button = BattleMenuChoiceButton.Fight
	_step_shell(1)
	_check(ui.model.hovered_action_id == "fight", "Fight slot should map to the fight button")
	_check(box0.get_button("fight").get_texture_state() == "hover",
		"selected member's hovered button should use the hover texture")
	_check(box0.get_button("fight").get_texture_name() == "btn/fight_h.png", "hover texture name should match")
	_check(box1.get_button("fight").get_texture_state() == "normal",
		"non-selecting member buttons should stay normal even on the same action")

	_battle.menu_choice_button = BattleMenuChoiceButton.Act
	_step_shell(1)
	_check(ui.model.hovered_action_id == "act", "Act slot should map to the act button")
	_check(box0.get_button("act").get_texture_state() == "hover"
		and box0.get_button("fight").get_texture_state() == "normal", "hover should move to ACT")
	_check(box1.get_button("magic").get_texture_name() == "btn/magic.png", "inactive MAGIC button should use normal texture")

	_battle.menu_choice_button = BattleMenuChoiceButton.Item
	_step_shell(1)
	_check(ui.model.hovered_action_id == "item" and box0.get_button("item").get_texture_state() == "hover",
		"Item slot should map to the item button")

	_battle.menu_choice_button = BattleMenuChoiceButton.Mercy
	_step_shell(1)
	_check(ui.model.hovered_action_id == "spare" and box0.get_button("spare").get_texture_state() == "hover",
		"Mercy slot should map to the spare button")

	# Texture state / special overlay / disabled behavior.
	var fight : DrBattleActionButton = box0.get_button("fight")
	fight.disabled = true
	_check(fight.get_texture_state() == "disabled" and fight.get_texture_name() == "btn/fight_d.png",
		"disabled buttons should use the _d texture")
	fight.disabled = false

	var spare : DrBattleActionButton = box0.get_button("spare")
	_check(not spare.special, "SPARE should not glow without a full-MERCY enemy")
	var enemy : BattleEnemy = _battle.enemy_for_menu_choice(0)
	_check(enemy != null, "battle should have the default dummy enemy")
	_battle.menu_choice_button = BattleMenuChoiceButton.Fight
	enemy.mercy = 100.0
	_step_shell(1)
	_check(ui.model.has_full_mercy_enemy(), "model should detect full MERCY")
	_check(spare.special and spare.should_draw_special(), "SPARE should glow at 100% MERCY")
	_check(spare.get_special_texture() != null, "SPARE special texture should load")
	spare.pulse_time = 0.0
	var alpha_low : float = spare.special_alpha()
	spare.pulse_time = PI / 10.0  # sin(pi/2) = 1 -> maximum pulse 0.8
	var alpha_high : float = spare.special_alpha()
	_check(alpha_high > alpha_low and _approx(alpha_high, 0.8, 0.001),
		"special pulse should oscillate between 0 and 0.8 (got %.2f -> %.2f)" % [alpha_low, alpha_high])

	# Hovering the glowing button suppresses the overlay.
	_battle.menu_choice_button = BattleMenuChoiceButton.Mercy
	_step_shell(1)
	_check(spare.hovered and not spare.should_draw_special(),
		"hovered buttons should draw the hover texture instead of the special overlay")

	# Magic glows for members with spells when an enemy is TIRED; Kris has no MAGIC button.
	enemy.mercy = 0.0
	enemy.tired = true
	_battle.menu_choice_button = BattleMenuChoiceButton.Fight
	_step_shell(1)
	_check(box0.get_button("magic") == null, "Kris should not have a MAGIC button")
	var susie_magic : DrBattleActionButton = box1.get_button("magic")
	var ralsei_magic : DrBattleActionButton = ui.action_boxes[2].get_button("magic")
	_check(susie_magic != null and ralsei_magic != null, "Susie and Ralsei should have MAGIC buttons")
	_check(susie_magic.special and ralsei_magic.special, "MAGIC should glow for spellcasters on a TIRED enemy")
	_check(susie_magic.get_special_texture() != null, "MAGIC special texture should load")
	enemy.tired = false
	_step_shell(1)
	_check(not susie_magic.special, "MAGIC glow should stop without a TIRED enemy")
	_battle.menu_choice_button = BattleMenuChoiceButton.Fight
	_step_shell(1)


# ---------------------------------------------------------------------------------------
# Menu layer modes driven by the legacy state
# ---------------------------------------------------------------------------------------

func _check_menu_modes() -> void:
	var ui : BattleUi = _battle.ui
	var enemy : BattleEnemy = _battle.enemy_for_menu_choice(0)
	_check(enemy != null, "battle should have an enemy for the menu checks")
	if enemy == null:
		return
	enemy.comment = "(Tired)"
	enemy.mercy = 50.0
	enemy.tired = true
	_check(_approx(enemy.hp_max, 450.0) and _approx(enemy.hp, 450.0),
		"default dummy should use the Kristal 450 max HP")
	_check(enemy.get_health_display() == "100%", "full HP should display 100%")
	_check(enemy.get_mercy_display() == "50%", "50 MERCY should display 50%")
	enemy.hp = enemy.hp_max * 0.5
	_check(enemy.get_health_display() == "50%", "half HP should display 50%")
	_check(enemy.get_mercy_color() == BattlePalette.BATTLE_MERCY_TEXT, "MERCY text color should match palette")

	# ENEMYSELECT (FightTarget / ActTarget)
	_battle.set_menu(BattleMenu.FightTarget)
	_step_shell(1)
	_check(ui.model.get_mode() == BattleUiModel.Mode.ENEMY_SELECT, "FightTarget should map to ENEMYSELECT")
	_check(ui.menu_layer.get_mode() == BattleUiModel.Mode.ENEMY_SELECT, "menu layer should draw ENEMYSELECT")
	_check(ui.encounter_text.is_empty(), "target list should hide the encounter textbox")
	_check(ui.menu_layer.heart_position() == Vector2(55.0, 60.0),
		"first enemy row heart should be at (55,60)")
	_check(not _battle.board.visible, "board should stay hidden in target selection")
	_check(_battle.buttons == [null, null, null, null], "buttons remain legacy null entries")

	# A second enemy gives a second selectable row (slot 0 is empty in the default encounter).
	_battle.set_enemy("battle_enemy", 0)
	_battle.set_menu_choice_enemy(1, false)
	_step_shell(1)
	_check(ui.model.selected_enemy_index == 1 and ui.model.enemies.size() == 2,
		"second enemy should enter the model")
	_check(ui.menu_layer.heart_position() == Vector2(55.0, 90.0),
		"second enemy row heart should be at (55,90)")
	_battle.set_menu_choice_enemy(0, false)

	# ACT action list -> MENUSELECT with the enemy's actions as items.
	_battle.set_menu(BattleMenu.ActAction)
	_step_shell(1)
	_check(ui.model.get_mode() == BattleUiModel.Mode.MENU_SELECT, "ActAction should map to MENUSELECT")
	_check(ui.model.menu_items.size() == 1 and str(ui.model.menu_items[0].get("name", "")) == "Check",
		"ActAction list should contain the dummy's Check action")
	_check(ui.menu_layer.heart_position() == Vector2(5.0, 60.0), "first ACT action heart should be at (5,60)")

	# MERCY list -> MENUSELECT with Spare / Flee.
	_battle.set_menu(BattleMenu.Mercy)
	_step_shell(1)
	_check(ui.model.get_mode() == BattleUiModel.Mode.MENU_SELECT, "Mercy should map to MENUSELECT")
	_check(ui.model.menu_items.size() == 2, "MERCY list should contain Spare and Flee")
	_check(str(ui.model.menu_items[0].get("name", "")).contains("Spare"),
		"first MERCY entry should be Spare")
	_battle.set_menu_choice_mercy(1, false)
	_step_shell(1)
	_check(ui.menu_layer.heart_position() == Vector2(230.0, 60.0),
		"second MERCY item (column 2, row 1) heart should be at (230,60) (got %s)"
			% str(ui.menu_layer.heart_position()))
	_check(ui.model.current_menu_item_index() == 1, "second MERCY item should select item 1")

	# ITEM list is MENUSELECT as well.
	_battle.set_menu(BattleMenu.Item)
	_step_shell(1)
	_check(ui.model.get_mode() == BattleUiModel.Mode.MENU_SELECT, "Item should map to MENUSELECT")

	# ATTACKING mode shows on FightAim and makes the board visible again.
	_battle.set_menu(BattleMenu.FightAim)
	_step_shell(1)
	_check(ui.model.get_mode() == BattleUiModel.Mode.ATTACKING, "FightAim should map to ATTACKING")
	_check(ui.menu_layer.get_mode() == BattleUiModel.Mode.ATTACKING, "menu layer should enter ATTACKING")
	_check(_battle.board.visible, "board should be visible for the fight aiming flow")
	_check(ui.encounter_text.is_empty(), "fight aiming should hide the encounter textbox")

	# Back to the action strip (board hidden again).
	_battle.set_menu(BattleMenu.ButtonSlot)
	_step_shell(1)
	_check(ui.model.get_mode() == BattleUiModel.Mode.NONE, "ButtonSlot should have no menu overlay")
	_check(not _battle.board.visible, "board should be hidden on the action buttons screen")


# ---------------------------------------------------------------------------------------
# Encounter text
# ---------------------------------------------------------------------------------------

func _check_encounter_text() -> void:
	var ui : BattleUi = _battle.ui
	_check(_approx(DrBattleEncounterText.markup_speed_frames("{speed 2}* hi"), 2.0)
		and _approx(DrBattleEncounterText.markup_speed_frames("{speed 0}"), 0.0)
		and _approx(DrBattleEncounterText.chars_per_second_for("{speed 2}"), 30.0)
		and _approx(DrBattleEncounterText.chars_per_second_for("{speed 1}"), 60.0)
		and _approx(DrBattleEncounterText.chars_per_second_for("{speed 0}"), 60.0),
		"encounter typewriter speed should follow the {speed N} markup at 60 Hz")
	_check(DrBattleEncounterText.markup_is_instant("{instant true}")
		and DrBattleEncounterText.markup_is_instant("{instant 1}")
		and not DrBattleEncounterText.markup_is_instant("* hi")
		and _approx(DrBattleEncounterText.typing_duration_for("{speed 2}* abc"), 5.0 / 30.0),
		"instant detection and typing duration should match the markup text")

	_battle.set_dialog("* You encountered typing!")
	_step_shell(1)
	_check(not ui.encounter_text.is_empty(), "ButtonSlot should show the encounter/menu dialog")
	_check(ui.encounter_text.get_plain_text() == "* You encountered typing!",
		"encounter text should strip markup (got '%s')" % ui.encounter_text.get_plain_text())
	_check(ui.encounter_text.is_typing() and ui.encounter_text.revealed_char_count == 1
		and ui.encounter_text.get_revealed_text() == "*",
		"encounter text should start with one revealed character after one tick")
	_step_shell(4)
	_check(ui.encounter_text.is_typing() and ui.encounter_text.revealed_char_count == 5
		and ui.encounter_text.get_revealed_text() == "* You",
		"encounter typewriter should reveal one character per 1/30 s tick")
	_step_shell(100)
	_check(not ui.encounter_text.is_typing()
		and ui.encounter_text.revealed_char_count == ui.encounter_text.get_plain_text().length()
		and ui.encounter_text.get_revealed_text() == "* You encountered typing!",
		"encounter typewriter should finish and reveal the full wrapped text")
	_check(ui.encounter_text.get_lines() == ["* You encountered typing!"],
		"full wrapped lines should stay available while typing")

	# `{instant true}` (legacy choice dialogs) reveals immediately.
	_battle.set_dialog("* Instant", true)
	_step_shell(1)
	_check(not ui.encounter_text.is_typing()
		and ui.encounter_text.get_revealed_text() == "* Instant"
		and ui.encounter_text.get_plain_text() == "* Instant",
		"instant markup should reveal the whole encounter text in one step")
	# Port-only instant flag (Kristal setEncounterText(..., true)) without changing markup text.
	_battle.set_dialog("* Instant flag", false, false, true)
	_step_shell(1)
	_check(not ui.encounter_text.is_typing()
		and ui.encounter_text.get_revealed_text() == "* Instant flag"
		and ui.encounter_text.revealed_char_count == ui.encounter_text.get_plain_text().length(),
		"set_dialog instant flag should reveal the whole encounter text immediately")
	# A later normal set_dialog keeps the typewriter behaviour.
	_battle.set_dialog("* Normal again")
	_step_shell(1)
	_check(ui.encounter_text.is_typing() and ui.encounter_text.revealed_char_count == 1,
		"normal set_dialog after an instant text should type from the first character again")

	var hidden_typers : int = 0
	for child : Node in _battle.get_children():
		if child is TextTyper:
			if (child as TextTyper).visible:
				hidden_typers += 1
	_check(hidden_typers == 0, "legacy board-space TextTypers should be hidden by the DR shell")

	# `&` line breaks and markup stripping, plus word wrapping at 610 px.
	_battle.set_dialog("* Hello&World")
	_step_shell(1)
	_check(ui.encounter_text.get_lines() == ["* Hello", "World"],
		"`&` should produce a second line (got %s)" % str(ui.encounter_text.get_lines()))
	_check(DrBattleUiDraw.plain_text("* A{color yellow}BC\\{x}") == "* ABC{x}",
		"markup/escape stripping should match the TextTyper conventions")
	var result_markup : String = "{define `EXP` 10}{define `GOLD` 5}* You WON!&* You earned {insert EXP} EXP and {insert GOLD} GOLD."
	var parsed_result : Dictionary = DrBattleUiDraw.parse_battle_markup(result_markup)
	_check(String(parsed_result.get("text", "")) == "* You WON!\n* You earned 10 EXP and 5 GOLD.",
		"define/insert markup should resolve reward values into plain battle text")
	var parsed_colors : Dictionary = DrBattleUiDraw.parse_battle_markup(
		"* A{color yellow}B{color reset}C[color:red]D[/color]")
	var color_list : Array = parsed_colors.get("colors", []) as Array
	_check(String(parsed_colors.get("text", "")) == "* ABCD"
		and color_list.size() == 6
		and color_list[3] == Color(1.0, 1.0, 0.0)
		and color_list[4] == Color.WHITE
		and color_list[5] == Color(1.0, 0.0, 0.0),
		"color markup should map per-character colours and reset correctly")
	_battle.set_dialog(result_markup)
	_step_shell(1)
	_check(ui.encounter_text.get_plain_text().contains("10 EXP")
		and ui.encounter_text.get_plain_text().contains("5 GOLD"),
		"encounter textbox should display resolved insert values")
	var long_line : String = "* " + "word ".repeat(40)
	var wrapped : Array[String] = DrBattleUiDraw.wrap_plain_text(
		DrBattleAssets.font(&"main_mono"), long_line.strip_edges(false, true), 610.0, 32)
	_check(wrapped.size() > 1, "long encounter text should wrap past one line")

	# Clearing the typer empties the shell textbox.
	_battle.set_dialog("")
	_step_shell(1)
	_check(ui.encounter_text.is_empty(), "empty dialog should clear the encounter textbox")


# ---------------------------------------------------------------------------------------
# Tension bar
# ---------------------------------------------------------------------------------------

func _check_tension_bar() -> void:
	var ui : BattleUi = _battle.ui
	var bar : DrBattleTensionBar = ui.tension_bar
	_check(bar.shown, "TensionBar should be shown with the action UI")
	_check(_approx(bar.position.x, 38.0), "TensionBar should slide in to x=38 (got %.2f)" % bar.position.x)
	_check(_approx(bar.position.y, 40.0), "TensionBar should stay at y=40")
	_check(_battle.tension == 0.0 and bar.get_display_tension() == 0, "fresh battle should start at 0 TP")

	# Fill 50% internal (125/250) and let apparent/current converge.
	_battle.tension = 50.0
	_step_shell(60)
	_check(_approx(bar.get_tension_250(), 125.0), "50 internal tension should be 125/250")
	_check(_approx(bar.apparent, 125.0, 0.01), "apparent tension should approach 125 (got %.2f)" % bar.apparent)
	_check(_approx(bar.current, 125.0, 0.01), "current tension should catch up to 125 (got %.2f)" % bar.current)
	_check(bar.get_display_tension() == 50 and not bar.maxed, "displayed TP should be 50% without MAX")

	# Preview segment timer.
	_battle.tension_preview = 20.0
	_step_shell(10)
	_check(_approx(bar.preview_internal, 20.0), "TensionBar should read tension_preview from battle")
	_check(bar.tension_preview_timer > 0.0, "tension preview timer should advance")
	_battle.tension_preview = 0.0
	_step_shell(1)

	# Reduced-tension palette swap.
	_battle.reduced_tension = true
	_step_shell(1)
	_check(bar.get_fill_color() == BattlePalette.TENSION_FILL_REDUCED
		and bar.get_back_color() == BattlePalette.TENSION_BACK_REDUCED,
		"reduced tension should use the blue palette")
	_battle.reduced_tension = false
	_step_shell(1)

	# Full tension -> MAX text/state and max fill color.
	_battle.tension = 100.0
	_step_shell(80)
	_check(_approx(bar.apparent, 250.0) and _approx(bar.current, 250.0), "full tension should reach 250/250")
	_check(bar.get_display_tension() == 100 and bar.maxed, "full tension should display MAX")
	_check(bar.get_fill_max_color() == BattlePalette.TENSION_MAX, "max fill color should match palette")

	# Decrease and catch-up flash paths execute without errors.
	_battle.tension = 0.0
	_step_shell(40)
	_check(bar.apparent < 250.0 and bar.current <= bar.apparent + 0.01,
		"tension decrease should track apparent toward 0")
	bar.flash()
	_check(bar.flash_alpha > 0.0, "flash() should arm the glow")
	_step_shell(20)
	_check(bar.flash_alpha <= 0.0, "flash glow should fade out")


# ---------------------------------------------------------------------------------------
# Transition out and backdrop/darkener animation
# ---------------------------------------------------------------------------------------

func _check_transition_out_and_backdrop() -> void:
	var ui : BattleUi = _battle.ui
	ui.transition_out()
	_check(not ui.shown and not ui.animation_done and ui.is_animating_out(),
		"transition_out should start the slide-out animation")
	_check(not ui.tension_bar.shown, "TensionBar should hide with the action UI")
	_step_shell(2)
	_check(ui.animation_y_lag < ui.position.y or ui.position.y > 325.0,
		"data_offset slide-out lag should evolve")
	_step_shell(12)
	_check(_approx(ui.position.y, 480.0), "BattleUi should slide out to y=480 (got %.2f)" % ui.position.y)
	_check(ui.animation_done, "slide-out should finish within the 6-tick animation")
	_check(_approx(ui.tension_bar.position.x, -25.0), "TensionBar should slide out to x=-25 (got %.2f)" % ui.tension_bar.position.x)

	ui.transition_in()
	_step_shell(20)
	_check(ui.shown and _approx(ui.position.y, 325.0), "transition_in should slide back to y=325")

	# Battle state wiring: enemy phases keep BattleUI on screen (only option buttons hide and
	# the active HP box descends), darken the field, hide the board and keep encounter text.
	_battle.set_process(false)
	_battle.set_state(BattleState.Dialog)
	_battle.set_dialog("* Dialog while the UI stays")
	_step_shell(1)
	_check(ui.shown and not ui.is_animating_out(),
		"Dialog state should keep the action UI on screen")
	_check(ui.darkener.darken and _battle.board.visible == false,
		"Dialog state should darken the background and hide the board")
	_check(ui.encounter_text.get_plain_text() == "* Dialog while the UI stays",
		"Dialog text should render in the DR encounter textbox")
	_step_shell(20)
	_check(ui.shown and _approx(ui.position.y, 325.0), "UI should remain at y=325 during Dialog")
	_check(ui.tension_bar.shown, "TensionBar should stay visible during enemy phases")
	_check(ui.encounter_text.visible and not ui.encounter_text.is_empty()
		and ui.encounter_text.position == Vector2(30.0, 378.0),
		"encounter text should stay visible at y=378 during Dialog")
	_battle.set_state(BattleState.Menu)
	_step_shell(1)
	_check(ui.shown and not ui.darkener.darken and not _battle.board.visible,
		"Menu state should show the UI, undarken and hide the board")
	_step_shell(20)
	_check(_approx(ui.position.y, 325.0), "UI should stay at y=325 for the next Menu state")

	# Background scrolls and wraps at 100 px; alpha approaches 1 at 0.1/tick.
	var bg : DrBattleBackground = ui.background
	bg.alpha = 0.0
	bg.scroll_x = 99.5
	bg.scroll_y = 99.0
	bg.step(TICK)
	_check(_approx(bg.alpha, 0.1), "background alpha should fade in at 0.1/tick")
	_check(_approx(bg.scroll_x, 0.0, 0.001) and _approx(bg.scroll_y, 0.0, 0.001),
		"background scroll positions should wrap at 100 (got %.2f/%.2f)" % [bg.scroll_x, bg.scroll_y])

	# Darkener approaches 15 (alpha 0.75) and fades back to 0.
	var dark : DrBattleDarkener = ui.darkener
	dark.set_darkened(true)
	_step_darkener(dark, 20)
	_check(_approx(dark.dark_amount, 15.0) and _approx(dark.overlay_alpha(), 0.75),
		"darkener should reach 15 amount / 0.75 alpha")
	dark.undarken()
	_step_darkener(dark, 20)
	_check(_approx(dark.dark_amount, 0.0) and dark.finished,
		"undarken should fade the darkener back to 0")
	dark.set_darkened(false)
	_step_darkener(dark, 1)


func _step_darkener(dark : DrBattleDarkener, frames : int) -> void:
	for _i : int in frames:
		dark.step(TICK)
