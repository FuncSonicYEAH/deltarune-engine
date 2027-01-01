extends SceneTree
## Headless acceptance checks for the Deltarune Game Over room (Kristal GameOver port).
##
## Run: godot --headless --path . --script res://tools/verify_gameover.gd
##
## Covers the room SceneTree wiring, frozen battle screenshot, the full dark-world timeline
## (screenshot -> heart -> break1 -> shards -> black fade -> AUDIO_DEFEAT + GAME OVER sprite ->
## party message typewriter pages -> CONTINUE / GIVE UP GonerChoice -> dtrans_lw white fade ->
## quick load), the light-world differences, Give Up GONER text + AUDIO_DARKNESS + return to
## title, the four-Confirm skip, locale/asset availability and real Quick Load via a save slot.

const TICK : float = 1.0 / 30.0
const ROOM_GAMEOVER : String = "res://src/game/rooms/room_gameover.tscn"
const ROOM_FIXTURE : String = "res://tools/fixtures/m4_room_a.tscn"
const TEST_SAVE_DIR : String = "gameover_verify_saves"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _quick_load_calls : int = 0
var _return_to_title_calls : int = 0
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.save == null or _boot.party == null:
		printerr("[verify_gameover] GameBootstrap not initialised")
		quit(1)
		return
	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	_clear_inputs()

	_check_static_contract()
	await _check_dark_sequence()
	await _check_light_sequence()
	await _check_light_message_sequence()
	await _check_skip_sequence()
	await _check_give_up_sequence()
	await _check_room_scene()
	await _check_battle_trigger()
	await _check_real_quick_load()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_gameover] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_gameover] FAIL: " + failure)
	print("[verify_gameover] %d of %d checks failed" % [_failures.size(), _checks])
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


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _steps(gameover : DrGameover, count : int) -> void:
	for _i : int in count:
		gameover.step(TICK)


func _press_step(gameover : DrGameover, input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	gameover.step(TICK)
	_boot.input.remove_state_override(input_id)


func _screenshot_texture() -> Texture2D:
	var image : Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.4, 0.6, 1.0))
	return ImageTexture.create_from_image(image)


func _open_manual(is_light : bool = false, screenshot : Texture2D = null,
		soul : Vector2 = Vector2(321.0, 234.0)) -> DrGameover:
	_boot.world.game_over_light = is_light
	_boot.world.game_over_snapshot = screenshot
	_boot.save.temp_general.set_value(Flags.TempGameoverSoulX, soul.x)
	_boot.save.temp_general.set_value(Flags.TempGameoverSoulY, soul.y)
	var gameover : DrGameover = DrGameover.open(_boot)
	if gameover != null:
		gameover.auto_update = false
	return gameover


func _close_manual(gameover) -> void:
	if gameover != null and is_instance_valid(gameover):
		gameover.close()
	await _ticks(2)


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in range(180):
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(2)
			return scene as MapRoom
	return null


func _check_static_contract() -> void:
	for asset_path : String in [
		"res://assets/dr/sprites/ui/gameover.png",
		"res://assets/dr/sprites/ui/gameover_ut.png",
		"res://assets/dr/sprites/player/heart.png",
		"res://assets/dr/sprites/player/heart_break.png",
		"res://assets/dr/sprites/player/heart_blur.png",
		"res://assets/dr/sprites/player/heart_shard_1.png",
		"res://assets/dr/sprites/player/heart_shard_2.png",
		"res://assets/dr/sprites/player/heart_shard_3.png",
		"res://assets/dr/sprites/player/heart_shard_4.png",
		"res://assets/dr/audio/break1.wav", "res://assets/dr/audio/break2.wav",
		"res://assets/dr/audio/dtrans_lw.ogg", "res://assets/dr/audio/AUDIO_DEFEAT.ogg",
		"res://assets/dr/audio/AUDIO_DARKNESS.ogg", "res://assets/dr/audio/determination.ogg",
		"res://assets/dr/audio/voice_susie.wav", "res://assets/dr/audio/voice_ralsei.wav",
	]:
		_check(ResourceLoader.exists(asset_path), "missing game over asset " + asset_path)
	_check(ResourceLoader.exists(ROOM_GAMEOVER), "room_gameover scene should exist")
	_check(_approx(DrGameover.STAGE_SCREENSHOT_END, 30.0)
		and _approx(DrGameover.STAGE_BREAK_1, 50.0)
		and _approx(DrGameover.STAGE_BREAK_2, 90.0)
		and _approx(DrGameover.STAGE_FADE_START, 140.0)
		and _approx(DrGameover.STAGE_TEXT_START, 150.0)
		and _approx(DrGameover.STAGE_CHOICES_DARK, 180.0)
		and _approx(DrGameover.STAGE_CHOICES_LIGHT, 230.0)
		and _approx(DrGameover.STAGE_FADE_LIMIT_DARK, 120.0)
		and _approx(DrGameover.STAGE_FADE_LIMIT_LIGHT, 80.0)
		and DrGameover.SKIP_CONFIRM_COUNT == 4,
		"game over tick thresholds should match Kristal GameOver")
	_check(LangService.translate("ui.gameover.continue") == "CONTINUE"
		and LangService.translate("ui.gameover.give_up") == "GIVE UP"
		and LangService.translate("ui.gameover.ralsei.0").contains("This is not")
		and LangService.translate("ui.gameover.ralsei.1").contains("don't give up")
		and LangService.translate("ui.gameover.susie.0").contains("Come on")
		and LangService.translate("ui.gameover.world_ended").contains("THEN THE WORLD"),
		"game over locale texts should be loaded")


func _check_dark_sequence() -> void:
	_boot.party.reset()
	var screenshot : Texture2D = _screenshot_texture()
	var gameover : DrGameover = _open_manual(false, screenshot, Vector2(123.0, 234.0))
	_check(gameover != null and gameover.is_open, "DrGameover.open should create the screen")
	if gameover == null:
		return
	_check(not gameover.is_light and gameover.current_stage == 0
		and _approx(gameover.timer, 0.0) and gameover.screenshot == screenshot
		and gameover.soul_position == Vector2(123.0, 234.0) and gameover.soul_visible
		and not gameover.soul_broken and gameover.shards.is_empty()
		and not gameover.choice_active and not gameover.gameover_text_visible,
		"dark game over stage 0 should start with the screenshot and death soul position")
	_check(_boot.world.game_over_snapshot == null,
		"game over should consume World.game_over_snapshot when initialised")
	var shards_loaded : bool = gameover._shard_textures.size() == 4
	for shard_texture : Texture2D in gameover._shard_textures:
		if shard_texture == null:
			shards_loaded = false
	_check(gameover._heart_texture != null
		and gameover._heart_texture.resource_path.ends_with("player/heart.png")
		and gameover._heart_break_texture != null
		and gameover._heart_blur_texture != null and shards_loaded,
		"dark game over should load the player heart, heart_break, heart_blur and heart_shard textures")
	var fade_rect : ColorRect = _boot.world.ui_layer.get_node_or_null("GameOverFade") as ColorRect
	_check(fade_rect != null and fade_rect.z_index == 4096 and not fade_rect.visible,
		"game over should create a hidden top fade overlay")
	var previous_name : String = _boot.player.get_player_name()
	_boot.player.set_player_name("ALEX")
	var susie_lines : Array[String] = gameover._build_gameover_lines("susie")
	_check(susie_lines == [
			"  Come on,{sleep 10}&  that all you got!?",
			"  ALEX,{sleep 10}&  get up...!",
		],
		"Susie's lines should match Kristal's two pages and interpolate the custom player name")
	_boot.player.set_player_name(previous_name)

	_steps(gameover, 29)
	_check(gameover.current_stage == 0 and gameover.screenshot != null,
		"the battle screenshot should stay visible before tick 30")
	_steps(gameover, 1)
	_check(gameover.current_stage == 1 and gameover.screenshot == null
		and gameover.soul_visible and not gameover.soul_broken,
		"tick 30 should clear the screenshot and keep the soul")
	_steps(gameover, 19)
	_check(gameover.current_stage == 1, "tick 49 should still wait before break1")
	_steps(gameover, 1)
	_check(gameover.current_stage == 2 and gameover.soul_broken and gameover.soul_visible,
		"tick 50 should crack the soul with break1")
	_steps(gameover, 39)
	_check(gameover.current_stage == 2 and gameover.shards.is_empty(),
		"tick 89 should not shatter the soul yet")
	_steps(gameover, 1)
	_check(gameover.current_stage == 3 and not gameover.soul_visible
		and gameover.shards.size() == 6,
		"tick 90 should shatter the soul into six heart shards")
	if gameover.shards.size() == 6:
		_check((gameover.shards[0]["position"] as Vector2).is_equal_approx(
				Vector2(123.0 - 2.0, 234.0 + 0.0))
			and (gameover.shards[1]["position"] as Vector2).is_equal_approx(
				Vector2(123.0 + 0.0, 234.0 + 3.0))
			and (gameover.shards[2]["position"] as Vector2).is_equal_approx(
				Vector2(123.0 + 2.0, 234.0 + 6.0))
			and (gameover.shards[5]["position"] as Vector2).is_equal_approx(
				Vector2(123.0 + 12.0, 234.0 + 6.0)),
			"shard spawn offsets should match Kristal's x/y tables")
		var first : Dictionary = gameover.shards[0]
		_check(_approx(float(first["speed"]), 7.0, 0.001)
			and _approx(float(first["gravity"]), 0.2, 0.001)
			and _approx(float(first["gravity_direction"]), PI * 0.5, 0.001),
			"shard physics should spawn with speed 7, gravity 0.2 and downward gravity")
		var old_pos : Vector2 = first["position"] as Vector2
		var old_direction : float = float(first["direction"])
		var old_speed : float = float(first["speed"])
		var expected_vx : float = cos(old_direction) * old_speed
		var expected_vy : float = sin(old_direction) * old_speed + 0.2
		var expected_speed : float = sqrt(expected_vx * expected_vx + expected_vy * expected_vy)
		var expected_direction : float = atan2(expected_vy, expected_vx)
		_steps(gameover, 1)
		var new_pos : Vector2 = first["position"] as Vector2
		var expected_pos : Vector2 = old_pos + Vector2(cos(old_direction), sin(old_direction)) * expected_speed
		_check(absf(angle_difference(expected_direction, float(first["direction"]))) < 0.0001
			and _approx(float(first["speed"]), expected_speed, 0.0001)
			and new_pos.is_equal_approx(expected_pos),
			"shard physics should follow Kristal's direction/speed gravity integration")
	else:
		_steps(gameover, 1)

	_steps(gameover, 48)  # timer 139
	_check(gameover.current_stage == 3 and _approx(gameover.fader_alpha, 0.0),
		"dark black fade should not start before tick 140")
	_steps(gameover, 1)   # timer 140
	_check(gameover.current_stage == 3 and _approx(gameover.fader_alpha, 0.0)
		and gameover.shards.size() == 6,
		"tick 140 should start the 10-tick black shard fade at alpha 0")
	_steps(gameover, 5)   # timer 145
	_check(gameover.current_stage == 3 and _approx(gameover.fader_alpha, 0.5)
		and gameover.shards.size() == 6,
		"tick 145 should be halfway through the black fade with shards still present")
	_steps(gameover, 5)   # timer 150
	_check(gameover.current_stage == 5 and gameover.shards.is_empty()
		and _approx(gameover.fader_alpha, 0.0) and gameover.gameover_text_visible
		and gameover.gameover_text_texture != null
		and gameover.gameover_text_texture.resource_path.ends_with("ui/gameover.png")
		and _approx(gameover.gameover_text_scale, 2.0)
		and gameover.gameover_text_position == Vector2(0.0, 40.0),
		"tick 150 should clear shards and show the 2x GAME OVER sprite at (0,40)")
	_check(_boot.audio.get_bgm(0) == DrGameover.AUDIO_DEFEAT
		and _boot.audio.is_bgm_playing(0),
		"dark tick 150 should start looping AUDIO_DEFEAT")

	gameover.message_member_override = "ralsei"
	_steps(gameover, 29)  # timer 179
	_check(gameover.current_stage == 5, "tick 179 should still wait for the message")
	_steps(gameover, 1)   # timer 180
	_check(gameover.current_stage == 6 and gameover.selected_message_member == "ralsei"
		and gameover._dialogue_typer != null and is_instance_valid(gameover._dialogue_typer),
		"tick 180 should start Ralsei's game over message")
	if gameover._dialogue_typer != null and is_instance_valid(gameover._dialogue_typer):
		var typer : TextTyper = gameover._dialogue_typer
		_check(typer.text_value == "  This is not&  your fate...!"
			and not typer.goner_style and typer.position == Vector2(100.0, 300.0)
			and _approx(typer.line_height_override, 42.0)
			and _approx(typer.space_x, 8.0) and _approx(typer.speed_frames, 4.0)
			and typer.skippable and typer.voice_sound == DrGameover.VOICE_RALSEI
			and gameover._dialogue_remaining == ["  Please,{sleep 10}&  don't give up!"],
			"dark party message should use main_mono 32, 42 px line height, spacing 8, Ralsei voice and {sleep/&} markup")
		_press_step(gameover, UtInput.Confirm)
		_check(gameover.current_stage == 6
			and typer.text_value == "  This is not&  your fate...!",
			"Confirm while the page is still typing should not advance it")
		typer.finish()
		_press_step(gameover, UtInput.Confirm)
		_check(gameover.current_stage == 6
			and typer.text_value == "  Please,{sleep 10}&  don't give up!"
			and gameover._dialogue_remaining.is_empty(),
			"Confirm after the first page should show the second Ralsei page")
		typer.finish()
		_press_step(gameover, UtInput.Confirm)
		_check(gameover.current_stage == 8 and gameover.choice_active
			and gameover.choice_phase == 1 and _approx(gameover.choice_alpha, 0.0)
			and gameover.selected_x == 2 and gameover.choice_heart_position == Vector2(300.0, 360.0),
			"finishing the message should create the hidden-center CONTINUE / GIVE UP choice")

	_steps(gameover, 10)
	_check(gameover.choice_phase == 2 and _approx(gameover.choice_alpha, 1.0),
		"choice should fade in over 10 ticks before accepting input")
	_press_step(gameover, UtInput.Left)
	_check(gameover.selected_x == 1, "Left from the hidden center should select CONTINUE")
	_steps(gameover, 20)
	_check(gameover.choice_heart_position.distance_to(gameover._choice_heart_target()) <= 2.0,
		"choice heart should ease onto CONTINUE")
	_press_step(gameover, UtInput.Right)
	_check(gameover.selected_x == 4, "Right from CONTINUE should skip hidden cells to GIVE UP")
	_press_step(gameover, UtInput.Left)
	_check(gameover.selected_x == 1, "Left from GIVE UP should return to CONTINUE")

	_quick_load_calls = 0
	gameover.quick_load_action = func() -> void: _quick_load_calls += 1
	_press_step(gameover, UtInput.Confirm)
	_check(gameover.choice == "CONTINUE" and gameover.choice_x == 1
		and gameover.choice_phase == 3,
		"Confirm on CONTINUE should record the GonerChoice result")
	_check(gameover.current_stage == 9 and _approx(gameover.timer, 0.0)
		and not gameover.fade_white and _approx(gameover.fader_alpha, 0.0)
		and not _boot.audio.is_bgm_playing(0),
		"CONTINUE should stop music and wait 30 ticks on stage 9 before fading")
	_steps(gameover, 29)
	_check(gameover.current_stage == 9 and _approx(gameover.timer, 29.0)
		and _boot.audio.sfx_count(DrGameover.SOUND_DTRANS_LW) == 0,
		"stage 9 should not play dtrans_lw before 30 ticks")
	_steps(gameover, 1)
	_check(gameover.current_stage == 10 and _approx(gameover.timer, 0.0)
		and gameover.fade_white and _approx(gameover.fader_alpha, 0.01)
		and _boot.audio.sfx_count(DrGameover.SOUND_DTRANS_LW) == 1,
		"stage 9 at 30 ticks should play dtrans_lw, enable white fade and reach stage 10")
	_steps(gameover, 119)
	_check(gameover.current_stage == 10 and _quick_load_calls == 0,
		"stage 10 should not quick-load before 120 ticks")
	_steps(gameover, 1)
	_check(gameover.current_stage == 11 and _quick_load_calls == 1
		and gameover._load_started and _approx(gameover.fader_alpha, 1.21, 0.02)
		and fade_rect != null and fade_rect.visible and fade_rect.color == Color(1.0, 1.0, 1.0, 1.0),
		"tick 120 of stage 10 should quick-load and show the white fade")
	await _close_manual(gameover)


func _check_light_sequence() -> void:
	_boot.party.reset()
	_boot.party.set_party([OverworldActors.KRIS_DARK])
	var gameover : DrGameover = _open_manual(true, _screenshot_texture(), Vector2(400.0, 120.0))
	_check(gameover != null and gameover.is_light and _approx(gameover.timer, 28.0)
		and gameover.screenshot == null,
		"light game over should start at timer 28 without a screenshot")
	if gameover == null:
		_boot.party.reset()
		return
	_steps(gameover, 1)
	_check(gameover.current_stage == 0 and _approx(gameover.timer, 29.0),
		"light game over should stay on stage 0 at timer 29")
	_steps(gameover, 1)
	_check(gameover.current_stage == 1, "light game over should enter stage 1 at timer 30")
	_steps(gameover, 120)  # timer 150
	_check(gameover.current_stage == 5 and gameover.gameover_text_visible
		and gameover.gameover_text_texture != null
		and gameover.gameover_text_texture.resource_path.ends_with("ui/gameover_ut.png")
		and _approx(gameover.gameover_text_scale, 1.0)
		and gameover.gameover_text_position == Vector2(111.0, 32.0)
		and _boot.audio.get_bgm(0) == DrGameover.AUDIO_DETERMINATION,
		"light tick 150 should show gameover_ut at (111,32) and play determination")
	_steps(gameover, 80)  # timer 230
	_check(gameover.current_stage == 5, "light stage 5 should wait until tick 230")
	_press_step(gameover, UtInput.Confirm)
	_check(gameover.current_stage == 10 and _approx(gameover.timer, 0.0)
		and not gameover.fade_white
		and _boot.audio.get_bgm(0) == DrGameover.AUDIO_DETERMINATION,
		"light game over with no message options should fade music and enter stage 10")
	await _close_manual(gameover)
	_boot.party.reset()


func _check_light_message_sequence() -> void:
	_boot.party.reset()
	_boot.audio.stop_all_sounds()
	var previous_name : String = _boot.player.get_player_name()
	_boot.player.set_player_name("ALEX")
	var gameover : DrGameover = _open_manual(true, null, Vector2(320.0, 240.0))
	_check(gameover != null, "setup: light message game over should open")
	if gameover == null:
		_boot.player.set_player_name(previous_name)
		_boot.party.reset()
		return
	gameover.message_member_override = "susie"
	_steps(gameover, 122)  # timer 150 -> stage 5
	_steps(gameover, 80)   # timer 230 -> message
	_check(gameover.current_stage == 6 and gameover.selected_message_member == "susie"
		and gameover._dialogue_typer != null and is_instance_valid(gameover._dialogue_typer),
		"light tick 230 should start the party game over message")
	if gameover._dialogue_typer != null and is_instance_valid(gameover._dialogue_typer):
		var typer : TextTyper = gameover._dialogue_typer
		_check(typer.position == Vector2(114.0, 320.0)
			and _approx(typer.line_height_override, 36.0)
			and _approx(typer.space_x, 6.0) and _approx(typer.speed_frames, 4.0)
			and not typer.skippable and typer.voice_sound == DrGameover.VOICE_SUSIE
			and typer.text_value == "  Come on,{sleep 10}&  that all you got!?"
			and gameover._dialogue_remaining == ["  ALEX,{sleep 10}&  get up...!", ""],
			"light party message should use main_mono 32, 36 px line height, spacing 6, Susie voice and a trailing blank page")
		typer.finish()
		_press_step(gameover, UtInput.Confirm)
		_check(gameover.current_stage == 6
			and typer.text_value == "  ALEX,{sleep 10}&  get up...!"
			and gameover._dialogue_remaining == [""],
			"light message second page should interpolate the custom name")
		typer.finish()
		_press_step(gameover, UtInput.Confirm)
		_check(gameover.current_stage == 6 and typer.text_value == ""
			and gameover._dialogue_remaining.is_empty(),
			"light message should show the trailing blank page")
		_press_step(gameover, UtInput.Confirm)
		_check(gameover.current_stage == 10 and _approx(gameover.timer, 0.0)
			and not gameover.fade_white and _approx(gameover.fader_alpha, 0.02)
			and _boot.audio.get_bgm(0) == DrGameover.AUDIO_DETERMINATION,
			"finishing the light message should fade music and start the black fade directly in stage 10")
		var calls : Array[int] = [0]
		gameover.quick_load_action = func() -> void: calls[0] += 1
		_steps(gameover, 79)
		_check(gameover.current_stage == 10 and calls[0] == 0,
			"light stage 10 should not quick-load before 80 ticks")
		_steps(gameover, 1)
		_check(gameover.current_stage == 11 and calls[0] == 1,
			"light stage 10 should quick-load at 80 ticks")
	await _close_manual(gameover)
	_boot.player.set_player_name(previous_name)
	_boot.party.reset()


func _check_skip_sequence() -> void:
	_boot.party.reset()
	_boot.audio.stop_all_sounds()
	var gameover : DrGameover = _open_manual(false, null, Vector2(320.0, 240.0))
	_check(gameover != null, "setup: skip game over should open")
	if gameover == null:
		_boot.party.reset()
		return
	var calls : Array[int] = [0]
	gameover.quick_load_action = func() -> void: calls[0] += 1
	_steps(gameover, 78)
	_press_step(gameover, UtInput.Confirm)  # timer 79
	_check(gameover.skip_count == 0 and calls[0] == 0,
		"Confirm presses before tick 80 should not count toward the skip")
	_press_step(gameover, UtInput.Confirm)  # timer 80
	_press_step(gameover, UtInput.Confirm)  # timer 81
	_press_step(gameover, UtInput.Confirm)  # timer 82
	_check(gameover.skip_count == 3 and calls[0] == 0,
		"three Confirm presses in ticks 80..149 should not skip yet")
	_press_step(gameover, UtInput.Confirm)  # timer 83
	_check(gameover.skip_count == 4 and calls[0] == 1 and gameover._load_started,
		"the fourth Confirm press in ticks 80..149 should quick-load immediately")
	await _close_manual(gameover)
	_boot.party.reset()


func _check_give_up_sequence() -> void:
	_boot.party.reset()
	_boot.party.set_party([OverworldActors.KRIS_DARK])
	_boot.audio.stop_all_sounds()
	var gameover : DrGameover = _open_manual(false, null, Vector2(320.0, 240.0))
	_check(gameover != null, "setup: Give Up game over should open")
	if gameover == null:
		_boot.party.reset()
		return
	_steps(gameover, 180)  # timer 180 -> stage 8 choices created
	_check(gameover.current_stage == 8 and gameover.choice_active,
		"dark game over with no message options should show CONTINUE / GIVE UP at tick 180")
	_steps(gameover, 10)
	_press_step(gameover, UtInput.Right)
	_check(gameover.selected_x == 4, "Right should select GIVE UP")
	_return_to_title_calls = 0
	gameover.return_to_title_action = func() -> void: _return_to_title_calls += 1
	_press_step(gameover, UtInput.Confirm)
	_check(gameover.choice == "GIVE UP" and gameover.choice_x == 4
		and gameover.current_stage == 20 and not gameover.gameover_text_visible
		and gameover._dialogue_typer != null and is_instance_valid(gameover._dialogue_typer),
		"Confirm on GIVE UP should remove GAME OVER and start the GONER world-ended text")
	if gameover._dialogue_typer != null and is_instance_valid(gameover._dialogue_typer):
		var goner : TextTyper = gameover._dialogue_typer
		_check(goner.goner_style and goner.voice == -1 and goner.voice_sound.is_empty()
			and goner.position == Vector2(120.0, 160.0)
			and _approx(goner.line_height_override, 40.0)
			and _approx(goner.space_x, 8.0) and _approx(goner.speed_frames, 4.0)
			and not goner.skippable
			and goner.text_value == " THEN THE WORLD{sleep 60} & WAS COVERED{sleep 60} & IN DARKNESS.",
			"Give Up text should use silent GONER style, main_mono 32, line offset 12 and template tags")
		goner.finish()
		_press_step(gameover, UtInput.Confirm)
	_check(gameover.current_stage == 21
		and _boot.audio.get_bgm(0) == DrGameover.AUDIO_DARKNESS
		and _boot.audio.is_bgm_playing(0),
		"Confirm after world-ended text should play non-looping AUDIO_DARKNESS at stage 21")
	_check(_return_to_title_calls == 0, "stage 21 should wait for AUDIO_DARKNESS to finish")
	_boot.audio.stop_bgm(0)
	_steps(gameover, 1)
	_check(_return_to_title_calls == 1 and gameover.current_stage == 0,
		"stage 21 should return to title once AUDIO_DARKNESS finishes")
	_steps(gameover, 1)
	_check(_return_to_title_calls == 1, "return to title should only fire once")
	await _close_manual(gameover)
	_boot.party.reset()


func _check_room_scene() -> void:
	var scene : MapRoom = await _change_room(ROOM_GAMEOVER)
	var room : DrGameoverRoom = scene as DrGameoverRoom
	_check(room != null and room.room_name == "room_gameover",
		"room_gameover.tscn should load DrGameoverRoom")
	if room == null:
		return
	_check(room.gameover != null and room.gameover.is_open
		and room.gameover.get_parent() == _boot.world.ui_layer,
		"DrGameoverRoom should place DrGameover on the persistent UI layer")
	if room.gameover != null:
		room.gameover.auto_update = false
		_check(room.gameover.is_light == _boot.world.game_over_light,
			"DrGameoverRoom should pass World.game_over_light to the screen")
	var fixture : MapRoom = await _change_room(ROOM_FIXTURE)
	_check(fixture != null, "fixture room should load to leave game over")
	await _ticks(2)
	_check(_boot.world.ui_layer.get_node_or_null("DrGameover") == null
		and _boot.world.ui_layer.get_node_or_null("GameOverFade") == null,
		"leaving room_gameover should close the UI and its fade overlay")
	_boot.world.game_over_snapshot = null
	_boot.world.game_over_light = false


func _check_battle_trigger() -> void:
	# Headless Battle -> room_gameover handoff: temp soul position + World.game_over_light are set
	# before the room changes and DrGameoverRoom opens the screen.
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.encounters.pending_encounter_id = 0
	var battle : Battle = Battle.new()
	battle.name = "VerifyGameOverBattle"
	root.add_child(battle)
	battle.set_process(false)
	var ui : BattleUi = battle.ui
	if ui != null:
		ui.auto_update = false
		if ui.background != null:
			ui.background.auto_update = false
		if ui.darkener != null:
			ui.darkener.auto_update = false
		if ui.tension_bar != null:
			ui.tension_bar.auto_update = false
		if ui.menu_layer != null:
			ui.menu_layer.auto_update = false
	await _ticks(1)
	_check(battle.soul != null, "setup: a real Battle should have a soul for game over")
	if battle.soul == null:
		battle.queue_free()
		await _ticks(2)
		return
	battle.light_world = false
	battle.soul.position = Vector2(222.0, 320.0)
	battle._trigger_game_over()
	for _i : int in range(120):
		await _ticks(1)
		if current_scene is DrGameoverRoom:
			break
	var room : DrGameoverRoom = current_scene as DrGameoverRoom
	_check(room != null and room.gameover != null and room.gameover.is_open,
		"Battle game-over trigger should enter room_gameover and open DrGameover")
	if room != null and room.gameover != null:
		room.gameover.auto_update = false
		_check(room.gameover.soul_position.is_equal_approx(Vector2(222.0, 320.0))
			and _approx(room.gameover.timer, 0.0) and not room.gameover.is_light
			and not _boot.world.game_over_light,
			"Battle should pass the death soul position and dark-world flag into Game Over")
	_check(_approx(_boot.save.temp_general.get_double(Flags.TempGameoverSoulX, 0.0), 222.0)
		and _approx(_boot.save.temp_general.get_double(Flags.TempGameoverSoulY, 0.0), 320.0),
		"Battle game over should store the soul x/y temp flags")
	if is_instance_valid(battle):
		battle.queue_free()
	await _ticks(2)


func _check_real_quick_load() -> void:
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	_boot.save.set_save_slot("0")
	_check(_boot.save.request_overworld_save(ROOM_FIXTURE, "m4_room_a", "spawn", Dir.Down),
		"setup: overworld save request should be accepted")
	_check(_boot.save.save_game("0") and _boot.save.has_save("0"),
		"setup: save slot 0 should be written for Quick Load")
	var gameover : DrGameover = _open_manual(false, null, Vector2(320.0, 240.0))
	_check(gameover != null, "setup: game over should open for real Quick Load")
	if gameover == null:
		return
	gameover._load_quick_save()
	var load_started : bool = gameover._load_started
	for _i : int in range(180):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE:
			break
	_check(current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE,
		"Quick Load should load the saved slot and enter its saved room scene")
	_check(load_started, "Quick Load should guard against duplicate loads")
	_check(_boot.save.get_save_slot() == "0", "Quick Load should keep the saved slot active")
	await _close_manual(gameover)


func _remove_dir_recursive(path : String) -> void:
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry : String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child : String = path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


func _cleanup() -> void:
	_clear_inputs()
	if _boot != null and _boot.world != null and _boot.world.ui_layer != null:
		for child : Node in _boot.world.ui_layer.get_children():
			if child is DrGameover or child is DrGameoverRoom or child is ColorRect:
				child.queue_free()
	await _ticks(4)
	_boot.audio.stop_all_sounds()
	if _boot != null and _boot.save != null:
		_boot.save.clear_overworld_save_request()
		_boot.save.save_root_path = _original_save_root
	_remove_dir_recursive(_test_save_root)
