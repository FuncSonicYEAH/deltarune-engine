extends SceneTree
## Phase 5 acceptance checks for the animated DR party battle sprites:
## animation frame loading for every party member, Kristal party layout positions, ready/action/
## defend/hurt/down/victory state-driven animation, darkener tint and sprite-anchored popups.
##
## Run: godot --headless --path . --script res://tools/verify_battle_ui_party_sprites.gd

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
		printerr("[verify_battle_ui_party_sprites] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()
	DrBattlePartySprite.clear_cache()

	_check_animation_tables_and_loading()
	await _create_battle()
	_check_sprite_layout()
	_check_animation_offsets_and_draw_rects()
	_check_frame_stepping_and_fallback()
	_check_ready_poses_and_popup_positions()
	await _check_action_presentation()
	await _check_hurt_down_and_victory_animation()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_ui_party_sprites] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_ui_party_sprites] FAIL: " + failure)
	print("[verify_battle_ui_party_sprites] %d of %d checks failed" % [_failures.size(), _checks])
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


func _step_sprites(delta : float = TICK) -> void:
	for sprite : DrBattlePartySprite in _battle.party_sprites:
		if sprite != null and not sprite.auto_update:
			sprite.step(delta)


func _sync_sprites() -> void:
	for sprite : DrBattlePartySprite in _battle.party_sprites:
		if sprite != null:
			sprite.step(0.0)


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


# ---------------------------------------------------------------------------------------
# Animation tables and frame loading
# ---------------------------------------------------------------------------------------

func _check_animation_tables_and_loading() -> void:
	_check(DrBattlePartySprite.animation_fps("idle") == 6.0, "idle should play at 6 fps")
	_check(DrBattlePartySprite.animation_fps("attack") == 15.0, "attack should play at 15 fps")
	_check(DrBattlePartySprite.animation_fps("victory") == 10.0, "victory should play at 10 fps")
	_check(DrBattlePartySprite.animation_fps("attack_ready") == 5.0, "ready poses should play at 5 fps")
	_check(DrBattlePartySprite.animation_fps("item") == 12.0, "item animation should play at 12 fps")
	_check(DrBattlePartySprite.animation_loops("idle")
		and DrBattlePartySprite.animation_loops("attack_ready")
		and DrBattlePartySprite.animation_loops("act_ready")
		and DrBattlePartySprite.animation_loops("spell_ready")
		and DrBattlePartySprite.animation_loops("item_ready"),
		"idle and ready poses should loop")
	_check(not DrBattlePartySprite.animation_loops("attack")
		and not DrBattlePartySprite.animation_loops("defend")
		and not DrBattlePartySprite.animation_loops("defeat")
		and not DrBattlePartySprite.animation_loops("hurt")
		and not DrBattlePartySprite.animation_loops("victory"),
		"attack/defend/defeat/hurt/victory should play once and hold")
	# Kristal entry animation timing: kris transition 0.2s/frame loop; susie intro loops.
	_check(DrBattlePartySprite.animation_fps("transition", "kris_dark") == 5.0
		and DrBattlePartySprite.animation_fps("transition", "kris_light") == 5.0
		and DrBattlePartySprite.animation_fps("transition", "susie_dark") == 15.0
		and DrBattlePartySprite.animation_fps("intro", "kris_dark") == 15.0,
		"battle intro/transition FPS should match Kristal actor data")
	_check(DrBattlePartySprite.animation_loops("transition", "kris_dark")
		and not DrBattlePartySprite.animation_loops("transition", "susie_dark")
		and DrBattlePartySprite.animation_loops("intro", "susie_dark")
		and not DrBattlePartySprite.animation_loops("intro", "kris_dark")
		and not DrBattlePartySprite.animation_loops("intro", "ralsei_dark")
		and not DrBattlePartySprite.animation_loops("intro", "ralsei_dark_ch1"),
		"Kris transition and Susie intro should loop; other entry clips should hold")

	_check(DrBattlePartySprite.ready_animation_for("fight") == "attack_ready"
		and DrBattlePartySprite.ready_animation_for("act") == "act_ready"
		and DrBattlePartySprite.ready_animation_for("magic") == "spell_ready"
		and DrBattlePartySprite.ready_animation_for("item") == "item_ready"
		and DrBattlePartySprite.ready_animation_for("spare") == "act_ready"
		and DrBattlePartySprite.ready_animation_for("defend") == "defend",
		"ready pose mapping should match the button action")

	var susie : BattlePartyMember = BattlePartyMember.create("susie_dark", false, _boot)
	var ralsei : BattlePartyMember = BattlePartyMember.create("ralsei_dark_ch1", false, _boot)
	var kris : BattlePartyMember = BattlePartyMember.create("kris_dark", false, _boot)
	var dummy_sprite : DrBattlePartySprite = DrBattlePartySprite.new()
	dummy_sprite.member = susie
	_check(dummy_sprite.action_animation_for("magic", "rude_buster") == "rude_buster",
		"Susie's Rude Buster should use the rude_buster animation")
	dummy_sprite.member = ralsei
	_check(dummy_sprite.action_animation_for("magic", "heal_prayer") == "spell",
		"Ralsei's spells should use the spell animation")
	_check(dummy_sprite.action_animation_for("spare", "") == "spell",
		"Ralsei's SPARE should use the spell animation")
	dummy_sprite.member = kris
	_check(dummy_sprite.action_animation_for("spare", "") == "act",
		"Kris' SPARE should use the act animation")
	_check(dummy_sprite.action_animation_for("fight", "") == "attack"
		and dummy_sprite.action_animation_for("act", "") == "act"
		and dummy_sprite.action_animation_for("item", "") == "item"
		and dummy_sprite.action_animation_for("defend", "") == "defend",
		"action animation mapping should cover all button types")
	dummy_sprite.free()

	# Frame counts (source PNG sequences).
	var expected : Dictionary = {
		"kris_dark": {
			"idle": 6, "defend": 6, "defeat": 1, "hurt": 1, "attack": 7, "attack_ready": 1,
			"act": 7, "act_ready": 2, "spell": 0, "item": 6, "item_ready": 1, "victory": 9,
			"intro": 7, "transition": 3,
		},
		"kris_light": {
			"intro": 7, "transition": 3,
		},
		"susie_dark": {
			"idle": 4, "defend": 6, "defeat": 1, "hurt": 1, "attack": 6, "attack_ready": 1,
			"act": 7, "act_ready": 1, "spell": 8, "spell_ready": 4, "item": 6, "item_ready": 2,
			"victory": 21, "rude_buster": 15, "intro": 6, "transition": 1,
		},
		"ralsei_dark": {
			"idle": 5, "defend": 8, "defeat": 1, "hurt": 1, "attack": 7, "attack_ready": 1,
			"act": 9, "act_ready": 1, "spell": 8, "spell_ready": 4, "item": 6, "item_ready": 1,
			"victory": 21, "rude_buster": 0, "intro": 11, "transition": 1,
		},
		"ralsei_dark_ch1": {
			"idle": 5, "defend": 8, "defeat": 1, "hurt": 1, "attack": 6, "attack_ready": 1,
			"act": 7, "act_ready": 1, "spell": 10, "spell_ready": 4, "item": 8, "item_ready": 1,
			"victory": 17, "rude_buster": 0, "intro": 9, "transition": 1,
		},
		"noelle_light": {
			"idle": 5, "defend": 1, "defeat": 1, "hurt": 1, "attack": 5, "attack_ready": 1,
			"act": 8, "act_ready": 2, "spell": 8, "spell_ready": 1, "item": 6, "item_ready": 2,
			"victory": 8, "rude_buster": 0, "intro": 15, "transition": 15,
		},
		"frisk_light": {
			"idle": 4, "defend": 3, "defeat": 1, "hurt": 1, "attack": 3, "attack_ready": 3,
			"act": 11, "act_ready": 1, "spell": 0, "item": 5, "item_ready": 2, "victory": 9,
			"intro": 3, "transition": 1,
		},
		"frisk_dark": {
			"intro": 5, "transition": 1,
		},
	}
	for actor_id : String in expected:
		var actor_expected : Dictionary = expected[actor_id] as Dictionary
		for anim_key : String in actor_expected:
			var light : bool = actor_id.ends_with("_light")
			var frames : Array[Texture2D] = DrBattlePartySprite.load_animation_frames(actor_id, light, anim_key)
			var count : int = int(actor_expected[anim_key])
			_check(frames.size() == count,
				"%s %s should have %d frames (got %d)" % [actor_id, anim_key, count, frames.size()])
			if count > 0 and not frames.is_empty():
				_check(frames[0] != null and frames[frames.size() - 1] != null,
					"%s %s frames should load as textures" % [actor_id, anim_key])
	# All cached lookups should stay populated and non-empty for core animations.
	_check(DrBattlePartySprite.load_animation_frames("kris_dark", false, "idle").size() == 6,
		"cached idle frames should remain available")
	var fallback_frames : Array[Texture2D] = DrBattlePartySprite.load_animation_frames("ralsei_light", true, "idle")
	_check(not fallback_frames.is_empty(),
		"light-world Ralsei should fall back to an available dark-world battle sprite set")
	DrBattlePartySprite.clear_cache()
	_check(DrBattlePartySprite.load_animation_frames("kris_dark", false, "idle").size() == 6,
		"clearing cache should allow reloading frames")


# ---------------------------------------------------------------------------------------
# Battle creation / layout
# ---------------------------------------------------------------------------------------

func _create_battle() -> void:
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.player.hp = _boot.player.hp_max
	_battle = Battle.new()
	_battle.name = "VerifyBattleP5"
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
	for sprite : DrBattlePartySprite in _battle.party_sprites:
		sprite.auto_update = false
	await _ticks(1)
	_force_ui_shown()
	_step_shell(30)
	_sync_sprites()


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


func _reset_battle() -> void:
	_clear_inputs()
	if _boot.dialog != null:
		_boot.dialog.clear()
	if _boot.player != null:
		_boot.player.hp = _boot.player.hp_max
	for member : BattlePartyMember in _battle.party_members:
		if member == null:
			continue
		member.hp = member.hp_max
		member.down = false
		member.sleeping = false
		member.hurt_timer = 0.0
		member.hurt_flash = 0.0
		member.reset_for_turn()
	if _battle.enemy_number == 0:
		_battle.set_enemy("battle_enemy", 1)
	var enemy : BattleEnemy = _battle.enemy_for_menu_choice(0)
	if enemy != null:
		enemy.hp_max = 500.0
		enemy.hp = 500.0
		enemy.mercy = 0.0
		enemy.tired = false
		enemy.spareable = false
		enemy.def = 0.0
		enemy.atk = 4.0
	_battle.set_tension(0.0)
	_battle.reduced_tension = false
	_battle.set_tension_preview(0.0)
	_battle.reward_exp = 0
	_battle.reward_gold = 0
	_battle.darkener.dark_amount = 0.0
	_battle.set_state(BattleState.Menu)
	_force_ui_shown()
	_step_shell(30)
	for sprite : DrBattlePartySprite in _battle.party_sprites:
		sprite.play_animation("idle", true)
		sprite.step(0.0)


func _check_sprite_layout() -> void:
	_check(_battle.party_sprites.size() == 3, "Battle should create one party sprite per member")
	_check(_battle.party_sprites[0].get_parent() == _battle, "party sprites should be children of Battle")
	_check(_battle.party_sprites[0].member == _battle.party_members[0]
		and _battle.party_sprites[1].member == _battle.party_members[1]
		and _battle.party_sprites[2].member == _battle.party_members[2],
		"party sprites should reference the shared party members")
	_check(_battle.party_sprites[0].name == "PartySprite1"
		and _battle.party_sprites[1].name == "PartySprite2"
		and _battle.party_sprites[2].name == "PartySprite3",
		"party sprites should be named PartySprite1..3")

	var kris_pos : Vector2 = DrBattlePartySprite.battle_position_for(_battle.party_members[0], 0, 3)
	var susie_pos : Vector2 = DrBattlePartySprite.battle_position_for(_battle.party_members[1], 1, 3)
	var ralsei_pos : Vector2 = DrBattlePartySprite.battle_position_for(_battle.party_members[2], 2, 3)
	_check(kris_pos == Vector2(103.0, 126.0), "Kris 3-party position should be (103,126) got %s" % str(kris_pos))
	_check(susie_pos == Vector2(111.0, 218.0), "Susie 3-party position should be (111,218) got %s" % str(susie_pos))
	_check(ralsei_pos == Vector2(105.0, 302.0), "default Ralsei 3-party position should be (105,302) got %s" % str(ralsei_pos))
	_check(DrBattlePartySprite.actor_source_size_for(_battle.party_members[2]) == Vector2(21.0, 40.0),
		"default non-chapter-1 Ralsei should use Kristal chapter 2 actor size 21x40")
	_check(_battle.party_sprites[0].position == kris_pos
		and _battle.party_sprites[1].position == susie_pos
		and _battle.party_sprites[2].position == ralsei_pos,
		"battle sprites should use the Kristal layout positions")
	_check(DrBattlePartySprite.battle_position_for(_battle.party_members[0], 0, 1) == Vector2(103.0, 216.0),
		"1-party Kris should sit at (103,216)")
	_check(DrBattlePartySprite.battle_position_for(_battle.party_members[0], 0, 2) == Vector2(103.0, 176.0)
		and DrBattlePartySprite.battle_position_for(_battle.party_members[1], 1, 2) == Vector2(111.0, 268.0),
		"2-party positions should use y=100+80*index + actor height*2")

	for i : int in range(3):
		var sprite : DrBattlePartySprite = _battle.party_sprites[i]
		_check(sprite.z_index == 220, "party sprite %d should sit at z=220" % i)
		_check(sprite.scale == Vector2(2.0, 2.0), "party sprite %d should draw at 2x" % i)
		_check(sprite.anim_name == "idle",
			"party sprite %d should idle before any action is committed (got %s)" % [i, sprite.anim_name])
		_check(sprite.current_texture != null, "party sprite %d should have a visible texture" % i)


func _check_animation_offsets_and_draw_rects() -> void:
	var kris : BattlePartyMember = _battle.party_members[0]
	var susie : BattlePartyMember = _battle.party_members[1]
	var ralsei : BattlePartyMember = _battle.party_members[2]
	var noelle : BattlePartyMember = BattlePartyMember.create("noelle_light", true, _boot)
	var frisk_light : BattlePartyMember = BattlePartyMember.create("frisk_light", true, _boot)
	var frisk_dark : BattlePartyMember = BattlePartyMember.create("frisk_dark", false, _boot)

	# Kristal actor offsets["battle/<state>"] in source pixels.
	_check(DrBattlePartySprite.battle_anim_offset_for(kris, "idle") == Vector2(-5.0, -1.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "attack") == Vector2(-8.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "attack_ready") == Vector2(-8.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "defend") == Vector2(-5.0, -3.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "hurt") == Vector2(-5.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "victory") == Vector2(-3.0, 0.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "intro") == Vector2(-8.0, -9.0)
		and DrBattlePartySprite.battle_anim_offset_for(kris, "transition") == Vector2(-19.0, -5.0),
		"Kris battle animation offsets should match Kristal actor data")
	_check(DrBattlePartySprite.battle_anim_offset_for(susie, "idle") == Vector2(-22.0, -1.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "attack") == Vector2(-26.0, -25.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "spell") == Vector2(-22.0, -30.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "spell_ready") == Vector2(-22.0, -15.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "defend") == Vector2(-20.0, -23.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "victory") == Vector2(-28.0, -7.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "rude_buster") == Vector2(-44.0, -33.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "intro") == Vector2(-26.0, -25.0)
		and DrBattlePartySprite.battle_anim_offset_for(susie, "transition") == Vector2.ZERO,
		"Susie battle animation offsets should match Kristal actor data")
	_check(DrBattlePartySprite.battle_anim_offset_for(ralsei, "idle") == Vector2(-2.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "attack") == Vector2(-10.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "spell") == Vector2(-11.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "item") == Vector2(-7.0, -14.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "hurt") == Vector2(-13.0, -2.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "victory") == Vector2(0.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "intro") == Vector2(-2.0, -6.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei, "transition") == Vector2.ZERO,
		"default non-chapter-1 Ralsei battle animation offsets should match Kristal initChapter2")
	var ralsei_ch1 : BattlePartyMember = BattlePartyMember.create("ralsei_dark_ch1", false, _boot)
	_check(DrBattlePartySprite.battle_anim_offset_for(ralsei_ch1, "idle") == Vector2(-7.0, -2.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei_ch1, "attack") == Vector2(-11.0, -3.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei_ch1, "spell") == Vector2(-12.0, -2.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei_ch1, "item") == Vector2(-8.0, -10.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei_ch1, "victory") == Vector2(-3.0, -2.0)
		and DrBattlePartySprite.battle_anim_offset_for(ralsei_ch1, "intro") == Vector2(-3.0, -2.0)
		and DrBattlePartySprite.actor_source_size_for(ralsei_ch1) == Vector2(23.0, 43.0),
		"chapter 1 Ralsei battle animation offsets/layout should match Kristal initChapter1")
	_check(DrBattlePartySprite.battle_anim_offset_for(noelle, "idle") == Vector2(-3.0, 0.0)
		and DrBattlePartySprite.battle_anim_offset_for(noelle, "attack") == Vector2(-6.0, 0.0)
		and DrBattlePartySprite.battle_anim_offset_for(noelle, "spell") == Vector2(-2.0, 0.0)
		and DrBattlePartySprite.battle_anim_offset_for(noelle, "defend") == Vector2(-7.0, 0.0)
		and DrBattlePartySprite.battle_anim_offset_for(noelle, "intro") == Vector2(-11.0, -7.0)
		and DrBattlePartySprite.battle_anim_offset_for(noelle, "transition") == Vector2(-11.0, -7.0),
		"Noelle battle animation offsets should match Kristal actor data")
	_check(DrBattlePartySprite.battle_anim_offset_for(frisk_light, "idle") == Vector2.ZERO
		and DrBattlePartySprite.battle_anim_offset_for(frisk_light, "attack") == Vector2.ZERO
		and DrBattlePartySprite.battle_anim_offset_for(frisk_dark, "idle") == Vector2(-9.0, -12.0)
		and DrBattlePartySprite.battle_anim_offset_for(frisk_dark, "attack") == Vector2(-7.0, -12.0),
		"Frisk offsets should distinguish light-world zero offsets from dark-world mod shifts")

	# The draw rect is actor-offset relative (not centred on each PNG's own dimensions).
	var kris_sprite : DrBattlePartySprite = _battle.party_sprites[0]
	kris_sprite.play_animation("idle", true)
	_check(kris_sprite.get_frame_draw_rect() == Rect2(Vector2(-14.5, -38.0), Vector2(36.0, 38.0)),
		"Kris idle frame should draw at Kristal offset-relative rect (got %s)" % str(kris_sprite.get_frame_draw_rect()))
	kris_sprite.play_animation("attack", true)
	_check(kris_sprite.anim_frames.size() == 7
		and kris_sprite.get_frame_draw_rect() == Rect2(Vector2(-17.5, -43.0), Vector2(63.0, 50.0)),
		"Kris attack frame should keep its Kristal anchor instead of centering the 63x50 PNG")
	kris_sprite.play_animation("defend", true)
	_check(kris_sprite.get_frame_draw_rect() == Rect2(Vector2(-14.5, -40.0), Vector2(35.0, 40.0)),
		"Kris defend frame should use the defend offset")
	kris_sprite.play_animation("victory", true)
	_check(kris_sprite.get_frame_draw_rect() == Rect2(Vector2(-12.5, -37.0), Vector2(34.0, 37.0)),
		"Kris victory frame should use the victory offset")
	kris_sprite.play_animation("idle", true)

	var susie_sprite : DrBattlePartySprite = _battle.party_sprites[1]
	susie_sprite.play_animation("idle", true)
	_check(susie_sprite.get_frame_draw_rect() == Rect2(Vector2(-34.5, -44.0), Vector2(54.0, 45.0)),
		"Susie idle frame should use her actor offset")
	susie_sprite.play_animation("rude_buster", true)
	_check(susie_sprite.get_frame_draw_rect() == Rect2(Vector2(-56.5, -76.0), Vector2(123.0, 79.0)),
		"Susie rude_buster frame should use the rudebuster offset")
	susie_sprite.play_animation("idle", true)

	var ralsei_sprite : DrBattlePartySprite = _battle.party_sprites[2]
	ralsei_sprite.play_animation("idle", true)
	_check(ralsei_sprite.get_frame_draw_rect() == Rect2(Vector2(-12.5, -46.0), Vector2(69.0, 47.0)),
		"default Ralsei idle frame should use his chapter 2 actor size/offset")
	ralsei_sprite.play_animation("item", true)
	_check(ralsei_sprite.get_frame_draw_rect() == Rect2(Vector2(-17.5, -54.0), Vector2(74.0, 55.0)),
		"default Ralsei item frame should use the chapter 2 item offset")
	ralsei_sprite.play_animation("idle", true)


func _check_frame_stepping_and_fallback() -> void:
	# Use Susie (idle 4 frames at 6 fps) while she is not selecting.
	var susie_sprite : DrBattlePartySprite = _battle.party_sprites[1]
	susie_sprite.play_animation("idle", true)
	_check(susie_sprite.anim_frames.size() == 4, "Susie idle should have 4 frames")
	_check(susie_sprite.frame_index == 0 and susie_sprite.current_texture == susie_sprite.anim_frames[0],
		"playing idle should start at frame 0")
	# Step with 0.0 delta to keep the flow-driven state from switching animation, then advance frames.
	var fps : float = DrBattlePartySprite.animation_fps("idle")
	susie_sprite._advance_frames(1.0 / fps)
	_check(susie_sprite.frame_index == 1 and susie_sprite.current_texture == susie_sprite.anim_frames[1],
		"advancing one idle frame duration should move to frame 1")
	for _i : int in range(4):
		susie_sprite._advance_frames(1.0 / fps)
	_check(susie_sprite.frame_index == 1, "looping idle should wrap around to frame 1 again")

	# Non-looping victory holds the last frame.
	var kris_sprite : DrBattlePartySprite = _battle.party_sprites[0]
	kris_sprite.play_animation("victory", true)
	_check(kris_sprite.anim_frames.size() == 9, "Kris victory should have 9 frames")
	kris_sprite._advance_frames(10.0)
	_check(kris_sprite.frame_index == 8 and kris_sprite.anim_finished,
		"non-looping victory should stop on its last frame")
	_check(kris_sprite.current_texture == kris_sprite.anim_frames[8],
		"held victory frame should display the final texture")

	# Missing animation falls back to idle via play_animation.
	kris_sprite.play_animation("spell", true)
	_check(kris_sprite.anim_name == "idle", "missing Kris spell animation should fall back to idle")
	# Frisk light-world defeat frames fall back to the dark-world set; a missing spell animation
	# still falls back to idle.
	var frisk : BattlePartyMember = BattlePartyMember.create("frisk_light", true, _boot)
	kris_sprite.member = frisk
	kris_sprite.play_animation("defeat", true)
	_check(kris_sprite.anim_name == "defeat" and kris_sprite.anim_frames.size() == 1,
		"Frisk light-world defeat should fall back to the dark-world defeat frame")
	kris_sprite.play_animation("spell", true)
	_check(kris_sprite.anim_name == "idle", "missing Frisk spell art should fall back to idle")
	kris_sprite.member = _battle.party_members[0]
	kris_sprite.play_animation("idle", true)


func _check_ready_poses_and_popup_positions() -> void:
	_reset_battle()
	var kris_sprite : DrBattlePartySprite = _battle.party_sprites[0]
	var susie_sprite : DrBattlePartySprite = _battle.party_sprites[1]
	var kris_box : DrBattleActionBox = _ui.action_boxes[0]
	var susie_box : DrBattleActionBox = _ui.action_boxes[1]
	_check(kris_sprite.anim_name == "idle" and susie_sprite.anim_name == "idle",
		"all members should idle at the start of action selection")
	_check(kris_box.buttons_visible and not susie_box.buttons_visible
		and not _ui.action_boxes[2].buttons_visible,
		"only the currently selecting member should show action buttons")
	_check(kris_box.get_button("fight").visible and not susie_box.get_button("fight").visible,
		"inactive members should hide their option buttons")

	# Hovering across buttons / opening submenus must not change any sprite pose.
	var hover_steps : Array[Dictionary] = [
		{"direction": UtInput.Right, "action_id": "act"},
		{"direction": UtInput.Right, "action_id": "item"},
		{"direction": UtInput.Right, "action_id": "spare"},
		{"direction": UtInput.Right, "action_id": "defend"},
		{"direction": UtInput.Right, "action_id": "fight"},
	]
	for step : Dictionary in hover_steps:
		_press(step["direction"] as int)
		_sync_sprites()
		_check(_flow.selected_action_id == String(step["action_id"])
			and kris_sprite.anim_name == "idle"
			and kris_box.buttons_visible,
			"highlighting %s should not switch Kris' pose or hide buttons" % String(step["action_id"]))

	# Left back to DEFEND, then confirm to commit: only now does the ready pose appear and the
	# member's action buttons hide.
	_press(UtInput.Left)
	_sync_sprites()
	_check(_flow.selected_action_id == "defend" and kris_sprite.anim_name == "idle",
		"Kris should remain idle while DEFEND is merely highlighted")
	_press(UtInput.Confirm)
	_check(_flow.selecting_index == 1 and _battle.party_members[0].selected_action == "defend",
		"confirming DEFEND should commit Kris' action and advance to Susie")
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_sync_sprites()
	_check(kris_sprite.anim_name == "defend", "committed Kris should now show the DEFEND pose")
	_check(not kris_box.buttons_visible, "Kris' action box should hide buttons after committing")
	_check(not kris_box.get_button("fight").visible and not kris_box.get_button("act").visible
		and not kris_box.get_button("item").visible and not kris_box.get_button("spare").visible
		and not kris_box.get_button("defend").visible,
		"every one of Kris' option buttons should be hidden")
	_check(susie_box.buttons_visible and susie_box.get_button("fight").visible
		and susie_sprite.anim_name == "idle",
		"the next member should still show their buttons and stay idle")

	# Cancelling back to Kris undoes the commit: pose returns to idle and buttons reappear.
	_press(UtInput.Cancel)
	_check(_flow.selecting_index == 0 and _battle.party_members[0].selected_action == "",
		"cancelling on Susie should undo Kris' committed action")
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_sync_sprites()
	_check(kris_sprite.anim_name == "idle", "undoing Kris' action should restore his idle pose")
	_check(kris_box.buttons_visible and kris_box.get_button("defend").visible,
		"undoing Kris' action should show his option buttons again")
	_check(_flow.selected_action_id == "defend", "undo should restore the DEFEND button selection")

	# FlashFade-style additive target flash (used by Heal Prayer).
	kris_sprite.flash()
	_check(kris_sprite.flash_timer > 0.0 and kris_sprite.material != null,
		"flash() should enable the additive flash material")
	_step_sprites(0.05)
	var flash_sample : Color = kris_sprite._modulate_color()
	_check(flash_sample.r == 1.0 and flash_sample.g == 1.0 and flash_sample.b == 1.0
		and flash_sample.a > 0.0,
		"flash should draw a white additive pulse while active")
	_step_sprites(0.5)
	_check(kris_sprite.flash_timer == 0.0 and kris_sprite.material == null
		and kris_sprite._modulate_color() == Color.WHITE,
		"flash should clear its material after the FlashFade duration")

	# Popups use Kristal PartyBattler:statusMessage left-centre anchors (+4, +16).
	var expected_popup : Vector2 = Vector2(90.0, 191.0)
	_check(_battle.party_popup_position(1) == expected_popup,
		"Susie popup position should be left-centre anchor + (4,16) = (90,191)")
	_check(_battle.party_popup_position(1).y < susie_sprite.position.y,
		"party popup should start above the battler's feet")
	_check(_battle.party_popup_position(0) == Vector2(88.0, 105.0)
		and _battle.party_popup_position(2) == Vector2(88.0, 278.0),
		"Kris/default-Ralsei popup positions should use their actor sizes (88,105)/(88,278)")

	# Darkener tint.
	_battle.darkener.dark_amount = 15.0
	var dark_tint : Color = kris_sprite._modulate_color()
	_check(dark_tint != Color.WHITE and dark_tint.r < 1.0,
		"darkener should tint party sprites darker")
	_battle.darkener.dark_amount = 0.0
	_check(kris_sprite._modulate_color() == Color.WHITE,
		"party sprites should return to white when not darkened")


# ---------------------------------------------------------------------------------------
# Action presentation
# ---------------------------------------------------------------------------------------

func _check_action_presentation() -> void:
	_reset_battle()
	var kris_sprite : DrBattlePartySprite = _battle.party_sprites[0]
	var susie_sprite : DrBattlePartySprite = _battle.party_sprites[1]
	var ralsei_sprite : DrBattlePartySprite = _battle.party_sprites[2]
	var kris_box : DrBattleActionBox = _ui.action_boxes[0]
	var susie_box : DrBattleActionBox = _ui.action_boxes[1]
	var ralsei_box : DrBattleActionBox = _ui.action_boxes[2]

	# Kris: ACT Smile (Right -> ACT, Confirm enemy, Confirm menu, Right -> Smile, Confirm).
	_press(UtInput.Right)
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "act",
		"Kris should enter ENEMYSELECT for ACT")
	_sync_sprites()
	_check(kris_sprite.anim_name == "idle" and kris_box.buttons_visible,
		"Kris should stay idle with buttons visible while ACT targeting is incomplete")
	_press(UtInput.Confirm)
	_sync_sprites()
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT
		and kris_sprite.anim_name == "idle" and kris_box.buttons_visible,
		"Kris should stay idle with buttons visible in the ACT list")
	_press(UtInput.Right)   # Check -> Smile
	_press(UtInput.Confirm) # queue Smile
	_check(_flow.selecting_index == 1 and _battle.party_members[0].selected_action == "act",
		"Smile should commit Kris' action and advance to Susie")
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_sync_sprites()
	_check(kris_sprite.anim_name == "act_ready" and not kris_box.buttons_visible,
		"committed Kris should show act_ready and hide his buttons")
	_check(susie_sprite.anim_name == "idle" and ralsei_sprite.anim_name == "idle"
		and susie_box.buttons_visible,
		"Susie and Ralsei should stay idle with buttons visible until they commit")

	# Susie highlights MAGIC and browses/cancels its menu: still idle until committed.
	_press(UtInput.Right)
	_sync_sprites()
	_check(_flow.selected_action_id == "magic" and susie_sprite.anim_name == "idle"
		and susie_box.buttons_visible,
		"Susie should stay idle while MAGIC is only highlighted")
	_press(UtInput.Confirm)
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT and _flow.reason == "magic",
		"Susie should open the magic menu")
	_sync_sprites()
	_check(susie_sprite.anim_name == "idle" and susie_box.buttons_visible,
		"Susie should stay idle with buttons visible inside the spell menu")
	_press(UtInput.Cancel)
	_check(_flow.mode == DrBattleFlow.Mode.ACTION_SELECT and susie_sprite.anim_name == "idle",
		"cancelling the menu should leave Susie idle")
	_check(kris_sprite.anim_name == "act_ready", "Kris should keep his committed act_ready pose")

	# Fresh scenario for full action resolution:
	# Kris DEFEND -> Susie RUDE BUSTER -> Ralsei DEFEND.
	_reset_battle()
	_battle.set_tension(50.0)
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	kris_sprite = _battle.party_sprites[0]
	susie_sprite = _battle.party_sprites[1]
	ralsei_sprite = _battle.party_sprites[2]
	kris_box = _ui.action_boxes[0]
	susie_box = _ui.action_boxes[1]
	ralsei_box = _ui.action_boxes[2]
	_press(UtInput.Left)   # Kris defend
	_sync_sprites()
	_check(_flow.selected_action_id == "defend" and kris_sprite.anim_name == "idle"
		and kris_box.buttons_visible,
		"Kris should stay idle while DEFEND is only highlighted")
	_press(UtInput.Confirm)  # commit Kris defend -> Susie
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_sync_sprites()
	_check(kris_sprite.anim_name == "defend" and not kris_box.buttons_visible,
		"committed Kris should show the defend pose and hide his buttons")
	_press(UtInput.Right)    # Susie magic (highlight only)
	_press(UtInput.Confirm)  # spell menu
	_check(_flow.mode == DrBattleFlow.Mode.MENU_SELECT, "Susie should open MAGIC menu")
	_sync_sprites()
	_check(susie_sprite.anim_name == "idle" and susie_box.buttons_visible,
		"Susie should stay idle with buttons visible while choosing a spell")
	_press(UtInput.Right)    # select Rude Buster after S-Action
	_press(UtInput.Confirm)  # Rude Buster -> enemy select
	_check(_flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and _flow.reason == "magic",
		"Rude Buster should open ENEMYSELECT")
	_sync_sprites()
	_check(susie_sprite.anim_name == "idle" and susie_box.buttons_visible,
		"Susie should stay idle with buttons visible while choosing a target")
	_press(UtInput.Confirm)  # target -> queue magic, advance to Ralsei
	_check(_flow.selecting_index == 2 and _battle.party_members[1].selected_action == "magic",
		"confirming Rude Buster target should commit Susie's action and advance to Ralsei")
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_sync_sprites()
	_check(susie_sprite.anim_name == "spell_ready" and not susie_box.buttons_visible,
		"committed Susie should show spell_ready and hide her buttons")
	_check(ralsei_sprite.anim_name == "idle" and ralsei_box.buttons_visible,
		"Ralsei should still idle with buttons visible before committing")
	_press(UtInput.Left)     # Ralsei defend (highlight only)
	_sync_sprites()
	_check(ralsei_sprite.anim_name == "idle", "Ralsei should stay idle while DEFEND is highlighted")
	_press(UtInput.Confirm)  # commit Ralsei -> resolution (Kris defend silent -> Susie Rude Buster)
	_check(_flow.mode == DrBattleFlow.Mode.BUSY
		and _flow.presentation_member_index == 1
		and _flow.presentation_action_type == "magic"
		and _flow.presentation_spell_id == "rude_buster",
		"resolution should mark Susie as the presenting member for Rude Buster")
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_check(_battle.party_members[2].selected_action == "defend" and not ralsei_box.buttons_visible,
		"committed Ralsei should hide his buttons as resolution begins")
	_sync_sprites()
	_check(kris_sprite.anim_name == "defend", "Kris should hold the defend pose after his silent DEFEND action")
	_check(susie_sprite.anim_name == "rude_buster", "Susie should play the rude_buster action animation")
	_check(susie_sprite.anim_frames.size() == 15, "rude_buster animation should use all 15 frames")
	_check(ralsei_sprite.anim_name == "defend",
		"committed Ralsei should keep his Defend ready pose while other actions resolve")
	var buster_enemy : BattleEnemy = _battle.enemy_for_menu_choice(0)
	var buster_hp_before : float = buster_enemy.hp if buster_enemy != null else 0.0
	_check(_flow._pending_impact_count == 1 and buster_enemy != null
		and _approx(buster_enemy.hp, buster_hp_before),
		"Rude Buster should defer enemy damage while the beam VFX is pending")
	var impact_frames : int = 0
	while _flow._pending_impact_count > 0 and impact_frames < 120:
		_flow.tick(TICK)
		impact_frames += 1
	_check(_flow._pending_impact_count == 0 and impact_frames > 0
		and buster_enemy != null and buster_enemy.hp < buster_hp_before,
		"Rude Buster damage should apply after the beam impact animation")
	_press(UtInput.Confirm)  # finish Rude Buster typing reveal
	_press(UtInput.Confirm)  # advance message -> Dialog
	_check(_battle.state == BattleState.Dialog, "resolution should finish into Dialog")
	_check(_flow.presentation_member_index == -1 and _flow.presentation_action_type == "",
		"finishing resolution should clear presentation state")
	_sync_sprites()
	_check(kris_sprite.anim_name == "defend" and ralsei_sprite.anim_name == "defend",
		"defending members should keep the defend pose during the enemy phase")
	_check(susie_sprite.anim_name == "idle", "non-defending Susie should return to idle during the enemy phase")

	# Next turn resets committed state/poses and shows all buttons again.
	_reset_battle()
	_ui.step(TICK)
	for box : DrBattleActionBox in _ui.action_boxes:
		box.update_from_model(_ui.model, _ui.shown and _ui.model.allow_party_selection)
	_check(kris_sprite.anim_name == "idle"
		and susie_sprite.anim_name == "idle"
		and ralsei_sprite.anim_name == "idle",
		"next turn should clear defending/committed poses so everyone idles")
	_check(kris_box.buttons_visible and not susie_box.buttons_visible
		and not ralsei_box.buttons_visible,
		"next turn should show only the newly selecting Kris' action buttons")
	_check(kris_box.get_button("fight").visible and not susie_box.get_button("fight").visible,
		"other members' buttons should stay hidden until their own selection state")


# ---------------------------------------------------------------------------------------
# Hurt / down / revive / victory animations
# ---------------------------------------------------------------------------------------

func _check_hurt_down_and_victory_animation() -> void:
	_reset_battle()
	var kris_sprite : DrBattlePartySprite = _battle.party_sprites[0]
	var susie_sprite : DrBattlePartySprite = _battle.party_sprites[1]
	var ralsei_sprite : DrBattlePartySprite = _battle.party_sprites[2]
	var susie : BattlePartyMember = _battle.party_members[1]

	# Hurt overlay.
	_battle.hurt_party(5, "INDEX", 1)
	_check(susie.hurt_timer > 0.0 and susie.hurt_flash > 0.0, "taking damage should start the hurt timer")
	_sync_sprites()
	_check(susie_sprite.anim_name == "hurt", "hurt member should show the hurt animation")
	_check(susie_sprite.anim_frames.size() == 1, "Susie hurt should use the single hurt frame")
	_step_sprites(0.2)
	_check(susie_sprite.anim_name == "hurt", "hurt pose should persist while hurt_timer is active")
	_step_sprites(0.5)
	_check(susie.hurt_timer == 0.0 and susie.hurt_flash == 0.0, "hurt timer should drain to zero")
	_check(susie_sprite.anim_name == "idle", "Susie should return to idle after the hurt animation")

	# Down / defeat then heal revive.
	susie.defense = 0
	susie.hp = 2
	_battle.hurt_party(10, "INDEX", 1)
	_check(susie.down and susie.hp == 0, "lethal hit should down Susie")
	_sync_sprites()
	_check(susie_sprite.anim_name == "defeat", "downed Susie should show the defeat frame")
	_check(susie_sprite.anim_frames.size() == 1, "Susie defeat should be a single frame")
	_check(susie_sprite.current_texture == susie_sprite.anim_frames[0], "defeat frame should be displayed")
	_check(kris_sprite.anim_name == "idle" and ralsei_sprite.anim_name == "idle",
		"other members should keep their normal idle poses while Susie is down")
	susie.heal(20)
	_check(not susie.down and susie.hp == 20, "healing should revive Susie")
	_sync_sprites()
	_check(susie_sprite.anim_name == "idle", "revived Susie should return to idle")
	susie.defense = 2

	# Defend pose during the enemy turn and hurt overriding it.
	_reset_battle()
	susie = _battle.party_members[1]
	susie.defending = true
	_battle.state = BattleState.InTurn
	_sync_sprites()
	_check(susie_sprite.anim_name == "defend", "defending member should hold the defend pose in the enemy turn")
	susie.hurt_timer = 30.0
	_sync_sprites()
	_check(susie_sprite.anim_name == "hurt", "hurt should override the defend pose while active")
	_step_sprites(0.6)
	_check(susie_sprite.anim_name == "defend", "after hurt ends a defending member should return to defend")
	susie.defending = false
	_battle.state = BattleState.Menu
	_sync_sprites()

	# Victory animation and held last frame after win_result.
	_reset_battle()
	susie = _battle.party_members[1]
	susie.hp = 0
	susie.down = true
	susie.set_head_icon("head_hurt")
	_battle._win_result()
	_check(_battle.state == BattleState.Result, "win_result should enter Result")
	_check(not susie.down and susie.hp > 0, "win_result should revive downed Susie before victory poses")
	_sync_sprites()
	_check(kris_sprite.anim_name == "victory" and susie_sprite.anim_name == "victory"
		and ralsei_sprite.anim_name == "victory",
		"all party sprites should play their victory animation in Result")
	_check(kris_sprite.anim_frames.size() == 9 and susie_sprite.anim_frames.size() == 21
		and ralsei_sprite.anim_frames.size() == 21,
		"victory animations should use the member-specific frame counts (default Ralsei 21)")
	kris_sprite._advance_frames(10.0)
	_check(kris_sprite.anim_finished and kris_sprite.frame_index == kris_sprite.anim_frames.size() - 1,
		"victory animation should hold its final frame")
	# reset for cleanup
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
