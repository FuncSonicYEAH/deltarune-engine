extends SceneTree
## Headless acceptance checks for Deltarune battle dialogue portrait faces.
##
## Run: godot --headless --path . --script res://tools/verify_battle_faces.gd
##
## Verifies Kristal battle Textbox geometry (face_x/y=-4/2, 2x scale, 116 px text shift/494 px
## wrap), speaker metadata resolution through actor definitions, [face:...] / [facec:...] markup
## during the typewriter, instant reveal, battle text metadata plumbing, encounter menu-dialog
## speaker metadata and the Susie/Ralsei X-Action dialogue pages.

const TICK : float = 1.0 / 30.0
const VOICE_SUSIE : String = "res://assets/dr/audio/voice_susie.wav"
const VOICE_RALSEI : String = "res://assets/dr/audio/voice_ralsei.wav"

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null
var _battle : Battle = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_faces] GameBootstrap not initialised")
		quit(1)
		return
	DrBattleAssets.reset()
	DrFaceLibrary.clear_cache()

	_check_parser_and_geometry()
	await _create_battle()
	await _check_actor_speaker_face()
	_check_character_voices()
	await _check_face_markup_sequence()
	await _check_face_hide_and_instant()
	await _check_encounter_speaker_plumbing()
	await _check_x_action_dialogue_faces()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_battle_faces] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_faces] FAIL: " + failure)
	print("[verify_battle_faces] %d of %d checks failed" % [_failures.size(), _checks])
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


func _step_shell(frames : int = 1, delta : float = TICK) -> void:
	for _i : int in frames:
		var ui : BattleUi = _battle.ui
		if ui == null:
			return
		ui.step(delta)
		if ui.tension_bar != null:
			ui.tension_bar.step(delta)


func _encounter() -> DrBattleEncounterText:
	return _battle.ui.encounter_text if _battle != null and _battle.ui != null else null


func _create_battle() -> void:
	_boot.party.reset()
	_battle = Battle.new()
	_battle.name = "VerifyBattleFaces"
	root.add_child(_battle)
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
		if _boot.encounters != null:
			_boot.encounters.reset()
	await _ticks(1)


# ---------------------------------------------------------------------------------------
# Parser and Kristal battle Textbox geometry
# ---------------------------------------------------------------------------------------

func _check_parser_and_geometry() -> void:
	_check(DrBattleUiTheme.ENCOUNTER_FACE_ANCHOR == Vector2(-4.0, 2.0),
		"battle Textbox face anchor should be (-4, 2) like Kristal battle_box=true")
	_check(DrBattleUiTheme.ENCOUNTER_FACE_SCALE == Vector2(2.0, 2.0),
		"battle portrait should use Kristal's 2x face scale")
	_check(DrBattleUiTheme.ENCOUNTER_FACE_TEXT_SHIFT == 116.0
		and DrBattleUiTheme.ENCOUNTER_TEXT_FACE_WIDTH == 494.0,
		"battle portrait should reserve the 116 px column and wrap to 494 px")
	_check(DrBattleEncounterText.FACE_ANCHOR == Vector2(-4.0, 2.0)
		and DrBattleEncounterText.FACE_SCALE == Vector2(2.0, 2.0)
		and DrBattleEncounterText.FACE_TEXT_SHIFT == 116.0,
		"DrBattleEncounterText face constants should mirror the theme")

	var parsed : Dictionary = DrBattleUiDraw.parse_battle_markup(
		"* Hi[face:smile] there[facec:ralsei/angry,4,-2]!")
	var plain : String = String(parsed.get("text", ""))
	var colors : Array = parsed.get("colors", []) as Array
	var events : Array = parsed.get("face_events", []) as Array
	_check(plain == "* Hi there!", "face commands should be stripped from plain text (got '%s')" % plain)
	_check(colors.size() == plain.length(),
		"per-character colors should stay aligned after stripping face commands")
	_check(events.size() == 2, "parser should record both face events")
	if events.size() >= 2:
		var first : Dictionary = events[0] as Dictionary
		var second : Dictionary = events[1] as Dictionary
		_check(int(first.get("at", -1)) == 4 and String(first.get("command", "")) == "face"
			and (first.get("arguments", PackedStringArray()) as PackedStringArray).size() == 1
			and String((first.get("arguments", PackedStringArray()) as PackedStringArray)[0]) == "smile",
			"first face event should be [face:smile] after plain offset 4")
		_check(int(second.get("at", -1)) == 10 and String(second.get("command", "")) == "facec",
			"second face event should be [facec:ralsei/angry,4,-2] after '* Hi there'")
		if second.get("arguments", PackedStringArray()) is PackedStringArray:
			var args : PackedStringArray = second.get("arguments", PackedStringArray()) as PackedStringArray
			_check(args.size() == 3 and args[0] == "ralsei/angry"
				and _approx(args[1].to_float(), 4.0) and _approx(args[2].to_float(), -2.0),
				"[facec] arguments should preserve the expression path and numeric offsets")
	_check(_approx(DrBattleEncounterText.typing_duration_for(
		"{speed 2}* Hi[face:smile] there!"), float("* Hi there!".length()) / 30.0),
		"typewriter duration should exclude face command markup")
	var literal : Dictionary = DrBattleUiDraw.parse_battle_markup("* [unknown:value]")
	_check(String(literal.get("text", "")) == "* [unknown:value]"
		and (literal.get("face_events", []) as Array).is_empty(),
		"unknown square-bracket commands should stay literal text")


# ---------------------------------------------------------------------------------------
# Actor speaker metadata
# ---------------------------------------------------------------------------------------

func _speaker_rect_checks(et : DrBattleEncounterText, actor_offset : Vector2, texture_size : Vector2,
		label : String) -> void:
	var expected_local : Vector2 = DrBattleEncounterText.FACE_ANCHOR + actor_offset
	var sprite : Sprite2D = et.face_sprite()
	_check(sprite != null and not sprite.centered and sprite.scale == Vector2(2.0, 2.0),
		"%s face sprite should be top-left anchored at 2x" % label)
	_check(sprite != null and sprite.position.is_equal_approx(expected_local),
		"%s face local position should be anchor + offset %s (got %s)"
			% [label, str(expected_local), str(sprite.position) if sprite != null else "null"])
	var expected_rect : Rect2 = Rect2(DrBattleEncounterText.SCREEN_POSITION + expected_local,
		texture_size * 2.0)
	_check(et.face_rect().is_equal_approx(expected_rect),
		"%s face screen rect should be %s (got %s)" % [label, str(expected_rect), str(et.face_rect())])
	_check(et.text_position().is_equal_approx(Vector2(146.0, 378.0))
		and _approx(et.text_wrap_width(), 494.0),
		"%s should shift text to (146,378) and wrap at 494 px (got %s / %.1f)"
			% [label, str(et.text_position()), et.text_wrap_width()])


func _check_actor_speaker_face() -> void:
	_battle.set_dialog("* Hello there.", false, false, true,
		{"actor_id": "susie_dark", "face": "neutral"})
	_step_shell(1)
	var et : DrBattleEncounterText = _encounter()
	_check(et != null and et.face_visible(), "Susie dialogue should display a portrait")
	if et == null:
		return
	_check(not et.is_typing() and et.get_plain_text() == "* Hello there.",
		"instant speaker dialog should reveal without typewriter")
	_check(et.face_path() == "face/susie" and et.face_source_portrait_path() == "face/susie"
		and et.face_expression() == "neutral",
		"actor_id susie_dark should resolve face/susie neutral metadata")
	_check(et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/susie/neutral.png",
		"Susie neutral face should load face/susie/neutral.png")
	_check(et.face_texture() != null and et.face_texture().get_size() == Vector2(45.0, 51.0),
		"Susie neutral face texture should be 45x51")
	_check(et.face_offset() == Vector2(-5.0, 0.0),
		"Susie actor portrait_offset (-5,0) should come from Kristal actor metadata")
	_check(et.speaker_voice() == "susie" and _battle._dialog_meta[0].get("actor_id", "") == "susie_dark",
		"Susie battle speaker metadata should resolve voice susie")
	_speaker_rect_checks(et, Vector2(-5.0, 0.0), Vector2(45.0, 51.0), "Susie")

	# Explicit speaker metadata (portrait_path / portrait_offset / face) works without actor_id.
	_battle.set_dialog("* Explicit portrait.", false, false, true, {
		"portrait_path": "face/noelle",
		"portrait_offset": Vector2(-19.0, -20.0),
		"face": "smile",
	})
	_step_shell(1)
	_check(et.face_visible() and et.face_path() == "face/noelle"
		and et.face_expression() == "smile"
		and et.face_offset() == Vector2(-19.0, -20.0),
		"explicit portrait metadata should configure the face directly")
	_check(et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/noelle/smile.png",
		"explicit face/smile should resolve face/noelle/smile.png")
	_speaker_rect_checks(et, Vector2(-19.0, -20.0), Vector2(54.0, 62.0), "Noelle")

	# Kristal-style aliases: portrait expression + x/y command offset added to the actor offset.
	_battle.set_dialog("* Offset portrait.", false, false, true,
		{"actor_id": "noelle_light", "portrait": "smile", "x": 4.0, "y": -3.0})
	_step_shell(1)
	_check(et.face_visible() and et.face_expression() == "smile"
		and et.face_offset().is_equal_approx(Vector2(-15.0, -23.0)),
		"portrait alias and x/y offset should add to Noelle's (-19,-20) actor offset (got %s)"
			% str(et.face_offset()))

	# A member with no portrait (Kris) hides the face and keeps the full 610 px text column.
	_battle.set_dialog("* Kris has no portrait.", false, false, true, {"actor_id": "kris_dark"})
	_step_shell(1)
	_check(not et.face_visible() and et.face_texture() == null
		and et.face_rect() == Rect2(),
		"Kris should have no battle dialogue portrait")
	_check(et.text_position().is_equal_approx(Vector2(30.0, 378.0))
		and _approx(et.text_wrap_width(), 610.0),
		"without a portrait text should stay at x=30 and wrap at 610 px")
	var metrics : BattlePartyMember = BattlePartyMember.create("noelle_light", true, _boot)
	var noelle_speaker : Dictionary = metrics.get_speaker_meta("afraid")
	_check(noelle_speaker.get("portrait_path", "") == "face/noelle"
		and noelle_speaker.get("face", "") == "afraid"
		and noelle_speaker.get("portrait_offset", Vector2.ZERO) == Vector2(-19.0, -20.0),
		"BattlePartyMember.get_speaker_meta should expose portrait path/offset/face for commands")
	var susie_speaker : Dictionary = BattlePartyMember.create("susie_dark", false, _boot).get_speaker_meta("nervous_side")
	_check(susie_speaker.get("portrait_path", "") == "face/susie"
		and susie_speaker.get("face", "") == "nervous_side"
		and susie_speaker.get("portrait_offset", Vector2.ZERO) == Vector2(-5.0, 0.0)
		and susie_speaker.get("voice", "") == "susie",
		"Susie speaker metadata should support expression overrides and voice susie")
	var ralsei_speaker : Dictionary = BattlePartyMember.create("ralsei_dark", false, _boot).get_speaker_meta("blush_pleased")
	_check(ralsei_speaker.get("portrait_path", "") == "face/ralsei"
		and ralsei_speaker.get("face", "") == "blush_pleased"
		and ralsei_speaker.get("portrait_offset", Vector2.ZERO) == Vector2(-15.0, -10.0)
		and ralsei_speaker.get("voice", "") == "ralsei",
		"default Ralsei speaker metadata should use face/ralsei and voice ralsei")
	var ralsei_ch1_speaker : Dictionary = BattlePartyMember.create("ralsei_dark_ch1", false, _boot).get_speaker_meta()
	_check(ralsei_ch1_speaker.get("portrait_path", "") == "face/ralsei_hat"
		and ralsei_ch1_speaker.get("voice", "") == "ralsei",
		"explicit chapter 1 Ralsei should keep face/ralsei_hat and voice ralsei")
	var kris_speaker : Dictionary = BattlePartyMember.create("kris_dark", false, _boot).get_speaker_meta()
	_check(kris_speaker.is_empty(), "Kris speaker metadata should be empty")


# ---------------------------------------------------------------------------------------
# Character typing voices and instant party-switch silence
# ---------------------------------------------------------------------------------------

func _check_character_voices() -> void:
	_boot.audio.stop_all_sfx()
	_battle.set_dialog("* Susie speaks to you.", false, false, false, {"actor_id": "susie_dark"})
	var susie_typer : TextTyper = _battle._dialog_typers[0] as TextTyper
	_check(susie_typer != null and susie_typer.voice_sound == VOICE_SUSIE,
		"Susie battle dialogue should configure the Susie typing voice")
	if susie_typer != null:
		for _i : int in 30:
			susie_typer.update_immediately()
	_check(_boot.audio.sfx_count(VOICE_SUSIE) > 0,
		"Susie battle dialogue typing should play voice_susie.wav")
	_step_shell(1)
	_check(_encounter().speaker_voice() == "susie",
		"battle encounter text metadata should expose speaker voice susie")

	_boot.audio.stop_all_sfx()
	_battle.set_dialog("* Ralsei speaks to you.", false, false, false, {"actor_id": "ralsei_dark"})
	var ralsei_typer : TextTyper = _battle._dialog_typers[0] as TextTyper
	_check(ralsei_typer != null and ralsei_typer.voice_sound == VOICE_RALSEI,
		"Ralsei battle dialogue should configure the Ralsei typing voice")
	if ralsei_typer != null:
		for _i : int in 30:
			ralsei_typer.update_immediately()
	_check(_boot.audio.sfx_count(VOICE_RALSEI) > 0,
		"Ralsei battle dialogue typing should play voice_ralsei.wav")
	_step_shell(1)
	_check(_encounter().speaker_voice() == "ralsei",
		"battle encounter text metadata should expose speaker voice ralsei")

	# Switching party members in ACTIONSELECT uses set_dialog(..., instant=true); it must not
	# replay the legacy hidden typer's voice blip.
	_boot.audio.stop_all_sfx()
	_battle.set_dialog("* Switching selected party member.", false, false, true,
		{"actor_id": "susie_dark"})
	var instant_typer : TextTyper = _battle._dialog_typers[0] as TextTyper
	_check(instant_typer != null, "instant party-switch dialog should create the hidden state typer")
	if instant_typer != null:
		for _i : int in 60:
			instant_typer.update_immediately()
		_check(instant_typer.is_done, "instant party-switch dialog should reveal immediately")
	_check(_boot.audio.sfx_count("snd_text_voice_typer") == 0
		and _boot.audio.sfx_count(VOICE_SUSIE) == 0
		and _boot.audio.sfx_count(VOICE_RALSEI) == 0,
		"instant party-switch dialog must not play any typing voice sound")

	# Unvoiced speakers keep the legacy generic battle typer voice.
	_boot.audio.stop_all_sfx()
	_battle.set_dialog("* Generic battle voice.", false, false, false, {})
	var generic_typer : TextTyper = _battle._dialog_typers[0] as TextTyper
	_check(generic_typer != null and generic_typer.voice_sound.is_empty(),
		"unvoiced battle dialog should keep the generic typer voice")
	if generic_typer != null:
		generic_typer.update_immediately()
	_check(_boot.audio.sfx_count("snd_text_voice_typer") > 0,
		"unvoiced battle dialog should play the generic typer blip")
	_boot.audio.stop_all_sfx()
	_battle.set_dialog("")
	_step_shell(1)


# ---------------------------------------------------------------------------------------
# Sequential [face:...] / [facec:...] markup
# ---------------------------------------------------------------------------------------

func _advance_encounter_chars(et : DrBattleEncounterText, count : int) -> void:
	for _i : int in range(count):
		et.step(TICK)


func _check_face_markup_sequence() -> void:
	_battle.set_dialog("* First[face:smile] second[facec:ralsei/angry,4,5] third", false, false, false,
		{"actor_id": "susie_dark", "face": "neutral"})
	_step_shell(1)
	var et : DrBattleEncounterText = _encounter()
	_check(et.get_plain_text() == "* First second third",
		"face commands should not appear in the battle plain text (got '%s')" % et.get_plain_text())
	_check(et.face_visible() and et.face_expression() == "neutral" and et.typing,
		"initial speaker expression (neutral) should be visible while typing starts")
	_check(et.revealed_char_count == 1 and et.get_revealed_text() == "*",
		"typewriter should reveal only the first plain character after one tick")

	# Reveal through "* First" (7 plain chars): [face:smile] should switch the expression.
	_advance_encounter_chars(et, 6)
	_check(et.revealed_char_count == 7 and et.face_expression() == "smile",
		"[face:smile] should apply once '* First' is revealed (got expr '%s', chars %d)"
			% [et.face_expression(), et.revealed_char_count])
	_check(et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/susie/smile.png",
		"[face:smile] should keep the actor's face/susie base path")
	_check(et.face_offset() == Vector2(-5.0, 0.0),
		"bare [face:smile] should keep Susie's actor offset")

	# Reveal through "* First second" (14 plain chars): [facec:ralsei/angry,4,5] switches base to
	# "face" and uses absolute (4,5) offsets from the battle face anchor.
	_advance_encounter_chars(et, 7)
	_check(et.revealed_char_count == 14 and et.face_path() == "face"
		and et.face_expression() == "ralsei/angry",
		"[facec:ralsei/angry,4,5] should set base path 'face' and expression 'ralsei/angry' (got %s / %s)"
			% [et.face_path(), et.face_expression()])
	_check(et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/ralsei/angry.png",
		"[facec] should load face/ralsei/angry.png")
	_check(et.face_offset().is_equal_approx(Vector2(4.0, 5.0)),
		"[facec] offset should be absolute from the anchor (got %s)" % str(et.face_offset()))
	_check(et.face_sprite() != null
		and et.face_sprite().position.is_equal_approx(Vector2(0.0, 7.0)),
		"[facec] local face position should be anchor + (4,5) = (0,7)")

	# Finishing typing applies remaining commands and reveals the full wrapped text.
	et.finish_typing()
	_check(not et.is_typing() and et.get_revealed_text() == "* First second third",
		"finishing the typewriter should reveal the full plain text")
	_check(et.face_expression() == "ralsei/angry" and et.face_visible(),
		"face expression should remain after finishing typing")


# ---------------------------------------------------------------------------------------
# Hiding the face and instant reveal
# ---------------------------------------------------------------------------------------

func _check_face_hide_and_instant() -> void:
	var et : DrBattleEncounterText = _encounter()
	_battle.set_dialog("* Hide[face:] after.", false, false, false, {"actor_id": "susie_dark"})
	_step_shell(1)
	_check(et.face_visible() and et.text_position().x == 146.0,
		"portrait should start visible before [face:]")
	_advance_encounter_chars(et, 6)
	_check(not et.face_visible() and et.face_texture() == null,
		"[face:] with an empty expression should hide the portrait")
	_check(et.text_position().is_equal_approx(Vector2(30.0, 378.0))
		and _approx(et.text_wrap_width(), 610.0),
		"hiding the portrait mid-text should reflow back to the 610 px text column")
	et.finish_typing()
	_check(et.get_revealed_text() == "* Hide after.", "plain text should omit [face:]")

	# Instant reveal applies all face face-state commands at once.
	_battle.set_dialog("* Instant[face:smile] portrait", false, false, true, {"actor_id": "susie_dark"})
	_step_shell(1)
	_check(not et.is_typing() and et.get_revealed_text() == "* Instant portrait",
		"instant dialog should reveal text with face markup stripped")
	_check(et.face_visible() and et.face_expression() == "smile"
		and et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/susie/smile.png",
		"instant reveal should apply [face:smile] immediately")

	# Empty expression on the speaker hides the portrait.
	_battle.set_dialog("* No face.", false, false, true,
		{"portrait_path": "face/susie", "face": ""})
	_step_shell(1)
	_check(not et.face_visible() and et.text_position().x == 30.0,
		"empty speaker face expression should keep the portrait hidden")

	# Clearing the dialog removes both text and portrait.
	_battle.set_dialog("")
	_step_shell(1)
	_check(et.is_empty() and not et.face_visible() and et.face_texture() == null,
		"clearing the battle dialog should hide the portrait and clear the text")


# ---------------------------------------------------------------------------------------
# EncounterDefinition menu dialog speaker plumbing
# ---------------------------------------------------------------------------------------

func _check_encounter_speaker_plumbing() -> void:
	var meta : Dictionary = {
		"actor_id": "susie_dark",
		"face": "smile",
	}
	var ok : bool = _boot.encounters.set_encounter(77, "", EncounterService.DefaultEnemyId, "",
		"* Custom encounter face.", "", true, true, false, EncounterService.DefaultSoulX,
		EncounterService.DefaultSoulY, meta)
	_check(ok, "set_encounter with speaker metadata should succeed")
	_check(_boot.encounters.get_menu_dialog(77) == "* Custom encounter face."
		and _boot.encounters.get_menu_dialog_speaker(77).get("actor_id", "") == "susie_dark"
		and _boot.encounters.get_menu_dialog_speaker(77).get("face", "") == "smile",
		"EncounterService should store and return menu dialog speaker metadata")

	# Battle set_menu(ButtonSlot) forwards menu_dialog_speaker to set_dialog/encounter_text.
	_battle.menu_dialog = "* Menu face."
	_battle.menu_dialog_speaker = {"actor_id": "susie_dark", "face": "smile"}
	_battle.set_menu(BattleMenu.ButtonSlot)
	_step_shell(1)
	var et : DrBattleEncounterText = _encounter()
	_check(et.face_visible() and et.face_expression() == "smile"
		and et.get_plain_text() == "* Menu face.",
		"menu_dialog_speaker should display the portrait on the encounter textbox")
	_battle.menu_dialog = EncounterService.default_menu_dialog()
	_battle.menu_dialog_speaker = {}


# ---------------------------------------------------------------------------------------
# X-Action dialogue pages use per-page portraits
# ---------------------------------------------------------------------------------------

func _check_x_action_dialogue_faces() -> void:
	var et : DrBattleEncounterText = _encounter()
	var flow : DrBattleFlow = _battle.dr_flow
	_check(flow != null, "battle should own the DR flow")
	if flow == null:
		return
	_battle.set_dialog("")
	flow.mode = DrBattleFlow.Mode.BUSY
	flow._nonfight_queue.clear()
	flow._defend_actions.clear()
	flow._message_active = false
	var enemy : BattleEnemy = _battle.enemy_for_menu_choice(0)
	var susie : BattlePartyMember = _battle.party_members[1]
	_check(enemy != null and susie != null and susie.base_id == "susie",
		"test battle should have the default enemy and Susie")
	if enemy == null or susie == null:
		return
	var pages : Variant = enemy.perform_x_action(susie, enemy.get_x_action(susie), _battle)
	_check(pages is Array and (pages as Array).size() == 3,
		"Susie's X-Action with Ralsei present should yield three dialogue pages")
	flow._show_message_pages(pages if pages is Array else [pages])
	_step_shell(1)
	_check(flow.last_message.contains("threw a punch")
		and not et.face_visible() and et.face_texture() == null,
		"narrator page 1 should not show a portrait")
	# Complete typing then advance to page 2 (Susie speaking).
	flow._confirm_message()
	flow._confirm_message()
	_step_shell(1)
	_check(flow.last_message.contains("weenie"), "page 2 should be Susie's line")
	_check(et.face_visible() and et.face_path() == "face/susie"
		and et.face_expression() == "nervous_side",
		"Susie's spoken line should show face/susie/nervous_side (got %s/%s)"
			% [et.face_path(), et.face_expression()])
	_check(et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/susie/nervous_side.png",
		"Susie X-Action face texture should be nervous_side.png")
	_check(et.face_offset() == Vector2(-5.0, 0.0)
		and et.text_position().is_equal_approx(Vector2(146.0, 378.0)),
		"Susie X-Action line should use her actor offset and shift the text column")
	# Complete page 2 then advance to page 3 (Ralsei speaking).
	flow._confirm_message()
	flow._confirm_message()
	_step_shell(1)
	_check(flow.last_message == "* Aww, Susie!",
		"page 3 should be Ralsei's line addressing Susie, not himself (got '%s')" % flow.last_message)
	_check(et.face_visible() and et.face_path() == "face/ralsei"
		and et.face_expression() == "blush_pleased",
		"Ralsei's spoken line should show his default non-chapter-1 portrait with blush_pleased (got %s/%s)"
			% [et.face_path(), et.face_expression()])
	_check(et.face_texture() != null and et.face_texture().resource_path
		== "res://assets/dr/sprites/face/ralsei/blush_pleased.png",
		"Ralsei X-Action face texture should be face/ralsei/blush_pleased.png")
	_check(et.face_offset() == Vector2(-15.0, -10.0),
		"Ralsei X-Action line should use his (-15,-10) actor portrait offset")
	# Complete page 3 and dismiss the message; text and face clear.
	flow._confirm_message()
	flow._confirm_message()
	_step_shell(1)
	_check(et.is_empty() and not et.face_visible() and not flow._message_active,
		"dismissing the final X-Action dialogue page should clear the text and portrait")
