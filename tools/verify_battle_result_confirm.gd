extends SceneTree
## Regression checks for ending a won battle from the Result "You WON!" prompt.
##
## Run: godot --headless --path . --script res://tools/verify_battle_result_confirm.gd
##
## Covers the real 30 FPS case where the hidden legacy dialog TextTyper is still typing when the
## DR Result UI is already fully revealed: one Confirm must slide the UI out and end the battle
## once the slide-out completes, without requiring a second Confirm to unpause that hidden typer.

const TICK : float = 1.0 / 30.0

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_battle_result_confirm] GameBootstrap not initialised")
		quit(1)
		return
	await _check_single_confirm_when_hidden_typer_still_typing()
	await _check_result_markup_survives_hidden_typer_end()
	await _check_confirm_finishes_result_typewriter()
	await _check_result_entry_confirm_does_not_skip_typewriter()
	if _boot.party != null:
		_boot.party.reset()
	if _boot.audio != null:
		_boot.audio.release()

	if _failures.is_empty():
		print("[verify_battle_result_confirm] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_result_confirm] FAIL: " + failure)
	print("[verify_battle_result_confirm] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _make_result_battle() -> Battle:
	_boot.party.reset()
	if _boot.dialog != null:
		_boot.dialog.clear()
	var battle : Battle = Battle.new()
	battle.name = "VerifyResultConfirm"
	root.add_child(battle)
	battle.set_process(false)
	var ui : BattleUi = battle.ui
	ui.auto_update = false
	ui.background.auto_update = false
	ui.darkener.auto_update = false
	ui.tension_bar.auto_update = false
	ui.menu_layer.auto_update = false
	for box : DrBattleActionBox in ui.action_boxes:
		box.auto_update = false
		for button : DrBattleActionButton in box.buttons:
			button.auto_update = false
	# Force the UI on screen as after a normal turn, then enter Result synchronously.
	ui.shown = true
	ui.animate_out = false
	ui.animation_done = true
	ui.animation_timer = 13.0
	ui.animation_y = 155.0
	ui.animation_y_lag = 0.0
	ui.position = Vector2(0.0, DrBattleUiTheme.UI_SHOWN_Y)
	if ui.tension_bar != null:
		ui.tension_bar.show_bar()
	battle._win_result()
	return battle


func _step_ui(battle : Battle, frames : int = 1) -> void:
	var ui : BattleUi = battle.ui
	for _i : int in range(frames):
		ui.step(TICK)


func _reveal_result_text(battle : Battle) -> int:
	var frames : int = 0
	while frames < 240:
		_step_ui(battle, 1)
		frames += 1
		if not battle.ui.encounter_text.is_empty() and not battle.ui.encounter_text.is_typing():
			break
	return frames


func _press_confirm_for_ui(battle : Battle) -> void:
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	_step_ui(battle, 1)
	_boot.input.remove_state_override(UtInput.Confirm)


func _step_exit_to_end(battle : Battle) -> void:
	# Result completion starts BattleState.TransitionOut (reverse INTRO 13 + reverse TRANSITION 10).
	for _i : int in range(40):
		if battle._ended:
			break
		battle._process(TICK)


func _free_battle(battle : Battle) -> void:
	if battle != null and is_instance_valid(battle):
		battle.queue_free()
	await _ticks(2)


## Same-frame Confirm from dismissing the final action message must not complete/skip the new
## Result typewriter before it gets to play.
func _check_result_entry_confirm_does_not_skip_typewriter() -> void:
	var battle : Battle = _make_result_battle()
	var hidden_typer : Variant = battle._dialog_typers[0]
	if hidden_typer is Node:
		(hidden_typer as Node).process_mode = Node.PROCESS_MODE_DISABLED
	var et : DrBattleEncounterText = battle.ui.encounter_text
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	_step_ui(battle, 1)
	_boot.input.remove_state_override(UtInput.Confirm)
	_check(et.is_typing() and et.revealed_char_count < et.get_plain_text().length()
		and battle.ui.shown,
		"Confirm that opened Result must not instantly finish the fresh You WON typewriter (typing=%s chars=%d/%d)"
			% [str(et.is_typing()), et.revealed_char_count, et.get_plain_text().length()])
	var before : int = et.revealed_char_count
	_step_ui(battle, 3)
	_check(et.is_typing() and et.revealed_char_count > before,
		"Result typewriter should keep revealing characters over subsequent frames")
	_reveal_result_text(battle)
	_check(not et.is_typing() and et.revealed_char_count == et.get_plain_text().length(),
		"result text should eventually finish typing normally")
	await _free_battle(battle)


# ---------------------------------------------------------------------------------------
# 1. Hidden typer still running/paused after UI exit must not block battle end.
# ---------------------------------------------------------------------------------------

func _check_single_confirm_when_hidden_typer_still_typing() -> void:
	var battle : Battle = _make_result_battle()
	# Simulate the 30 FPS timing: the hidden legacy typer advances slower than the DR result
	# typewriter and is still alive (not yet paused at {pause}) when the player confirms.
	var hidden_typer : Variant = battle._dialog_typers[0]
	if hidden_typer is Node:
		(hidden_typer as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_check(battle.state == BattleState.Result and battle._result_wait_for_ui_exit,
		"win_result should enter Result with the UI-exit wait enabled")
	var reveal_frames : int = _reveal_result_text(battle)
	_check(reveal_frames > 0 and not battle.ui.encounter_text.is_typing(),
		"DR result typewriter should finish revealing You WON")
	_check(battle.has_dialog(0), "hidden legacy typer should still be alive for the 30 FPS regression case")
	_check(battle.ui.shown and battle.ui.encounter_text.get_plain_text().contains("You WON"),
		"Result UI and You WON text should remain visible before Confirm")

	_press_confirm_for_ui(battle)
	_check(not battle.ui.shown and battle.ui.is_animating_out(),
		"one Confirm after the prompt is revealed should start the Result UI slide-out")
	_step_ui(battle, 20)
	_check(battle.ui.animation_done and not battle._result_ui_exit_pending(),
		"Result UI slide-out should complete after the single Confirm")
	_check(battle.has_dialog(0),
		"hidden legacy typer should still be alive before Battle processes the completed exit")
	_check(not battle._ended, "battle should not end while the Result UI is still on screen")
	battle._process(TICK)
	_check(battle.state == BattleState.TransitionOut and not battle._ended,
		"completed Result UI exit should start the reverse TransitionOut animation")
	_step_exit_to_end(battle)
	_check(battle._ended, "reverse exit should finish without requiring a second Confirm")
	_check(not battle.has_dialog(0), "ending the battle should clear the hidden dialog typer")
	await _free_battle(battle)


# ---------------------------------------------------------------------------------------
# 2. Even if the hidden typer ended early, the Result prompt stays visible until Confirm.
# ---------------------------------------------------------------------------------------

func _check_result_markup_survives_hidden_typer_end() -> void:
	var battle : Battle = _make_result_battle()
	var hidden_typer : Variant = battle._dialog_typers[0]
	if hidden_typer is Node:
		(hidden_typer as Node).queue_free()
	await _ticks(2)
	_check(not battle.has_dialog(0), "hidden typer should be gone for the early-end regression case")
	_step_ui(battle, 1)
	_check(battle.get_dialog().contains("You WON")
		and battle.ui.encounter_text.get_plain_text().contains("You WON"),
		"result markup/UI should survive the hidden typer ending early while the Result UI is shown")
	_reveal_result_text(battle)
	_check(not battle.ui.encounter_text.is_typing()
		and battle.ui.encounter_text.get_plain_text().contains("You WON"),
		"early-ended hidden typer should not erase or stall the DR result typewriter")
	_press_confirm_for_ui(battle)
	_check(not battle.ui.shown and battle.ui.is_animating_out(),
		"Result UI should still slide out on one Confirm after early hidden typer end")
	_step_ui(battle, 20)
	_check(battle.ui.animation_done and not battle._result_ui_exit_pending(),
		"Result UI slide-out should complete with no hidden typer alive")
	_check(battle.get_dialog() == "",
		"result markup fallback should release once the Result UI exit finishes")
	battle._process(TICK)
	_check(battle.state == BattleState.TransitionOut and not battle._ended,
		"completed Result UI exit should start the reverse TransitionOut animation")
	_step_exit_to_end(battle)
	_check(battle._ended, "battle should end after the reverse exit animation finishes")
	await _free_battle(battle)


# ---------------------------------------------------------------------------------------
# 3. Confirm during the result typewriter reveals all text; a later Confirm slides out.
# ---------------------------------------------------------------------------------------

func _check_confirm_finishes_result_typewriter() -> void:
	var battle : Battle = _make_result_battle()
	var hidden_typer : Variant = battle._dialog_typers[0]
	if hidden_typer is Node:
		(hidden_typer as Node).process_mode = Node.PROCESS_MODE_DISABLED
	_step_ui(battle, 1)
	_check(battle.ui.encounter_text.is_typing(),
		"result text should start typing after entering Result")
	_press_confirm_for_ui(battle)
	_check(battle.ui.shown and not battle.ui.encounter_text.is_typing()
		and battle.ui.encounter_text.revealed_char_count == battle.ui.encounter_text.get_plain_text().length(),
		"Confirm while result text is typing should complete the reveal, not clip/clear it")
	_press_confirm_for_ui(battle)
	_check(not battle.ui.shown and battle.ui.is_animating_out(),
		"Confirm after completing the reveal should slide the Result UI out")
	_step_ui(battle, 20)
	battle._process(TICK)
	_check(battle.state == BattleState.TransitionOut and not battle._ended,
		"completed Result UI exit should start the reverse TransitionOut animation")
	_step_exit_to_end(battle)
	_check(battle._ended, "battle should end after the reverse exit animation completes")
	await _free_battle(battle)
