class_name DrGameover
extends UiScreen
## Deltarune dark/light Game Over screen, ported from Kristal's GameOver
## (src/engine/game/gameover.lua) in the default (non-oldGameOver) style.
##
## Timeline (reference ticks at 30 Hz, `timer += DTMULT`):
##   0..30   frozen screenshot of the battle (dark world only) + soul
##   30      screenshot cleared, black background + soul
##   50      break1: soul becomes player/heart_break, soul sound
##   90      break2: soul removed, six heart_shard sprites fly with gravity/physics
##   140..150 black fade over the shards (dark) / immediate stage 4 (light)
##   150     AUDIO_DEFEAT (dark) or determination (light); GAME OVER sprite fades in
##   180/230 random party-member game over message (typewriter pages) or choice
##   7/8     CONTINUE / GIVE UP GonerChoice (dark new style)
##   Continue: dtrans_lw sound, white fade (4 s dark / 2.67 s light), quick load
##   Give Up: "THEN THE WORLD..." GONER text, AUDIO_DARKNESS, then return to title
##   Hold Confirm 4x between ticks 80..150 skips straight to quick load.

const REFERENCE_HZ : float = 30.0
const SCREEN_WIDTH : float = 640.0
const SCREEN_HEIGHT : float = 480.0

const STAGE_SCREENSHOT_END : float = 30.0
const STAGE_BREAK_1 : float = 50.0
const STAGE_BREAK_2 : float = 90.0
const STAGE_FADE_START : float = 140.0
const STAGE_TEXT_START : float = 150.0
const STAGE_CHOICES_DARK : float = 180.0
const STAGE_CHOICES_LIGHT : float = 230.0
const STAGE_CONTINUE_WAIT : float = 30.0
const STAGE_FADE_LIMIT_DARK : float = 120.0
const STAGE_FADE_LIMIT_LIGHT : float = 80.0
const SKIP_CONFIRM_COUNT : int = 4
const SHARD_COUNT : int = 6
const SHARD_SPEED : float = 7.0
const SHARD_GRAVITY : float = 0.2
const SHARD_FRAME_TICKS : float = 5.0
const SHARD_X_OFFSETS : Array[float] = [-2.0, 0.0, 2.0, 8.0, 10.0, 12.0]
const SHARD_Y_OFFSETS : Array[float] = [0.0, 3.0, 6.0]
const SOUL_COLOR : Color = Color(1.0, 0.0, 0.0, 1.0)
const YELLOW : Color = Color(1.0, 1.0, 0.0, 1.0)
const WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)

## Relative to DrBattleAssets.PLAYER_ROOT (assets/dr/sprites/player/).
const HEART_PATH : String = "heart"
const HEART_BREAK_PATH : String = "heart_break"
const HEART_BLUR_PATH : String = "heart_blur"
const SHARD_PATH_PREFIX : String = "heart_shard_"
const GAMEOVER_UI_PATH : String = "gameover"
const GAMEOVER_UT_UI_PATH : String = "gameover_ut"

const AUDIO_DEFEAT : String = "res://assets/dr/audio/AUDIO_DEFEAT.ogg"
const AUDIO_DARKNESS : String = "res://assets/dr/audio/AUDIO_DARKNESS.ogg"
const AUDIO_DETERMINATION : String = "res://assets/dr/audio/determination.ogg"
const SOUND_BREAK1 : String = "res://assets/dr/audio/break1.wav"
const SOUND_BREAK2 : String = "res://assets/dr/audio/break2.wav"
const SOUND_DTRANS_LW : String = "res://assets/dr/audio/dtrans_lw.ogg"
const VOICE_SUSIE : String = "res://assets/dr/audio/voice_susie.wav"
const VOICE_RALSEI : String = "res://assets/dr/audio/voice_ralsei.wav"

## Set false by tests to call step() manually at fixed 1/30 s ticks.
var auto_update : bool = true
## Optional overrides for tests/tools; default performs the real quick-load / title return.
var quick_load_action : Callable = Callable()
var return_to_title_action : Callable = Callable()

# Reference GameOver state.
var current_stage : int = 0
var timer : float = 0.0
var fader_alpha : float = 0.0
var fade_white : bool = false
var is_light : bool = false
var screenshot : Texture2D = null
var soul_position : Vector2 = Vector2(320.0, 240.0)
var soul_visible : bool = true
var soul_broken : bool = false
var shards : Array[Dictionary] = []
var gameover_text_visible : bool = false
var gameover_text_alpha : float = 0.0
var skip_count : int = 0

# GONER choice state (CONTINUE / GIVE UP).
var choice_active : bool = false
var choice_phase : int = 0  # 0 none, 1 fade-in, 2 active, 3 fade-out
var choice_alpha : float = 0.0
var choice : String = ""
var choice_x : int = 0
var choice_y : int = 0
var selected_x : int = 2  # 2 = hidden middle cell, 1 CONTINUE, 4 GIVE UP
var selected_y : int = 1
var choice_heart_position : Vector2 = Vector2(300.0, 360.0)
var selected_message_member : String = ""
## Test hook to force a specific party member's game-over message (e.g. "susie"/"ralsei").
var message_member_override : String = ""

var _closed : bool = false
var _font_main : Font = null
var _font_mono : Font = null
var _main_font_engine : EngineFont = null
var _heart_texture : Texture2D = null
var _heart_break_texture : Texture2D = null
var _heart_blur_texture : Texture2D = null
var _shard_textures : Array[Texture2D] = []
var gameover_text_texture : Texture2D = null
var gameover_text_scale : float = 2.0
var gameover_text_position : Vector2 = Vector2.ZERO
var _dialogue_typer : TextTyper = null
var _dialogue_remaining : Array[String] = []
var _dialogue_is_goner : bool = false
var _fade_rect : ColorRect = null
var _main_member_id : String = "kris"
var _load_started : bool = false
var _return_started : bool = false


var is_open : bool:
	get:
		return not _closed and is_inside_tree()


static func open(boot_ : GameBootstrap = null) -> DrGameover:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null:
		return null
	var existing : DrGameover = boot_.world.ui_layer.get_node_or_null("DrGameover") as DrGameover
	if existing != null and is_instance_valid(existing):
		if existing.is_open:
			return existing
		existing.name = "DrGameoverClosing"
	var panel : DrGameover = DrGameover.new()
	panel.name = "DrGameover"
	boot_.world.ui_layer.add_child(panel)
	return panel


func close() -> void:
	if _closed:
		return
	_closed = true
	if _fade_rect != null and is_instance_valid(_fade_rect):
		_fade_rect.queue_free()
	_fade_rect = null
	queue_free()


func _on_init() -> void:
	_font_main = DrBattleAssets.font(&"main")
	_font_mono = DrBattleAssets.font(&"main_mono")
	_main_font_engine = EngineFont.make(_font_mono, 32, false) if _font_mono != null else null
	_heart_texture = DrBattleAssets.player_texture(HEART_PATH)
	_heart_break_texture = DrBattleAssets.player_texture(HEART_BREAK_PATH)
	_heart_blur_texture = DrBattleAssets.player_texture(HEART_BLUR_PATH)
	_shard_textures.clear()
	for i : int in range(1, 5):
		_shard_textures.append(DrBattleAssets.player_texture(SHARD_PATH_PREFIX + str(i)))

	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.party != null and not boot_.party.get_party_ids().is_empty():
		_main_member_id = _base_id(boot_.party.get_leader_id())

	if boot_ != null and boot_.world != null:
		is_light = boot_.world.game_over_light
		if not is_light:
			screenshot = boot_.world.game_over_snapshot
		boot_.world.game_over_snapshot = null

	if boot_ != null and boot_.save != null and boot_.save.temp_general != null:
		var temp : SaveZone = boot_.save.temp_general
		soul_position = Vector2(
			temp.get_double(Flags.TempGameoverSoulX, 320.0),
			temp.get_double(Flags.TempGameoverSoulY, 240.0))

	timer = 28.0 if is_light else 0.0
	fader_alpha = 0.0
	fade_white = false
	current_stage = 0
	gameover_text_alpha = 0.0
	gameover_text_visible = false
	choice_active = false
	choice_phase = 0
	choice_alpha = 0.0
	choice = ""
	choice_x = 0
	choice_y = 0
	selected_x = 2
	selected_y = 1
	skip_count = 0
	_load_started = false
	_return_started = false

	# GameOver:init creates an empty Music and the battle screen is removed; silence everything.
	if boot_ != null and boot_.audio != null:
		boot_.audio.stop_all_sounds()

	_create_fade_overlay()


func _exit_tree() -> void:
	if _fade_rect != null and is_instance_valid(_fade_rect):
		_fade_rect.queue_free()
	_fade_rect = null
	super._exit_tree()


func _create_fade_overlay() -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.world == null or boot_.world.ui_layer == null:
		return
	_fade_rect = ColorRect.new()
	_fade_rect.name = "GameOverFade"
	_fade_rect.position = Vector2.ZERO
	_fade_rect.size = Vector2(SCREEN_WIDTH, SCREEN_HEIGHT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.z_index = 4096
	_fade_rect.z_as_relative = false
	_fade_rect.visible = false
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	boot_.world.ui_layer.add_child(_fade_rect)


func _on_update(delta : float) -> void:
	if _closed:
		return
	if auto_update:
		step(delta)


## Advances the Game Over sequence by [param delta] seconds. Also callable manually by tests.
func step(delta : float) -> void:
	if _closed:
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null:
		return
	var input : InputService = boot_.input
	var dt_mult : float = delta * REFERENCE_HZ
	timer += dt_mult

	_update_shards(dt_mult)
	# GonerChoice is a child in the reference, so it updates before GameOver's own stage logic.
	_update_choice(dt_mult, input)

	var confirm_pressed : bool = input != null and input.is_pressed(UtInput.Confirm)
	var menu_pressed : bool = input != null and input.is_pressed(UtInput.Menu)

	if timer >= STAGE_SCREENSHOT_END and current_stage == 0:
		screenshot = null
		current_stage = 1

	if timer >= STAGE_BREAK_1 and current_stage == 1:
		_play_sound(SOUND_BREAK1)
		soul_broken = true
		current_stage = 2

	if timer >= STAGE_BREAK_2 and current_stage == 2:
		_play_sound(SOUND_BREAK2)
		_spawn_shards()
		soul_visible = false
		current_stage = 3

	if timer >= STAGE_FADE_START and current_stage == 3:
		if is_light:
			fader_alpha = 0.0
			current_stage = 4
		else:
			fader_alpha = (timer - STAGE_FADE_START) / 10.0
			if fader_alpha >= 1.0:
				_clear_shards()
				fader_alpha = 0.0
				current_stage = 4

	if timer >= STAGE_TEXT_START and current_stage == 4:
		_start_end_music()
		if is_light:
			gameover_text_texture = DrBattleAssets.ui_texture(GAMEOVER_UT_UI_PATH)
			gameover_text_scale = 1.0
			gameover_text_position = Vector2(111.0, 32.0)
		else:
			gameover_text_texture = DrBattleAssets.ui_texture(GAMEOVER_UI_PATH)
			gameover_text_scale = 2.0
			gameover_text_position = Vector2(0.0, 40.0)
		gameover_text_visible = true
		gameover_text_alpha = 0.0
		current_stage = 5

	var message_threshold : float = STAGE_CHOICES_LIGHT if is_light else STAGE_CHOICES_DARK
	if timer >= message_threshold and current_stage == 5:
		var options : Array[String] = _message_member_options()
		if options.is_empty():
			if is_light:
				if confirm_pressed or menu_pressed:
					_fade_bgm(2.0)
					current_stage = 10
					timer = 0.0
			else:
				current_stage = 7
		else:
			selected_message_member = _pick_message_member(options)
			var lines : Array[String] = _build_gameover_lines(selected_message_member)
			_dialogue_remaining = lines.duplicate()
			if is_light:
				# Undertale/light Game Over shows one trailing blank page before closing.
				_dialogue_remaining.append("")
			if not _dialogue_remaining.is_empty():
				var first_line : String = _dialogue_remaining[0]
				_dialogue_remaining.remove_at(0)
				_spawn_dialogue(first_line, false)
			current_stage = 6

	if current_stage == 6 and confirm_pressed:
		if _dialogue_typer != null and is_instance_valid(_dialogue_typer) and _dialogue_typer.is_done:
			if not _dialogue_remaining.is_empty():
				var next_line : String = _dialogue_remaining[0]
				_dialogue_remaining.remove_at(0)
				_dialogue_typer.text_value = next_line
			else:
				_remove_dialogue_typer()
				if is_light:
					_fade_bgm(2.0)
					current_stage = 10
					timer = 0.0
				else:
					current_stage = 7

	if current_stage == 7:
		_create_choice()
		current_stage = 8

	if current_stage == 8 and not choice.is_empty():
		_stop_bgm()
		if choice_x == 1:
			current_stage = 9
			timer = 0.0
		else:
			current_stage = 20
			gameover_text_visible = false
			var world_ended : String = LangService.translate("ui.gameover.world_ended",
				" THEN THE WORLD{sleep 60} & WAS COVERED{sleep 60} & IN DARKNESS.")
			_spawn_dialogue(world_ended, true)

	if current_stage == 9 and timer >= STAGE_CONTINUE_WAIT:
		timer = 0.0
		current_stage = 10
		_play_sound(SOUND_DTRANS_LW)
		fade_white = true

	if current_stage == 10:
		fade_white = not is_light
		var fade_rate : float = 0.02 if is_light else 0.01
		fader_alpha += fade_rate * dt_mult
		var limit : float = STAGE_FADE_LIMIT_LIGHT if is_light else STAGE_FADE_LIMIT_DARK
		if timer >= limit:
			current_stage = 11
			_load_quick_save()
			_sync_fade_overlay()
			return

	if current_stage == 20 and confirm_pressed:
		if _dialogue_typer != null and is_instance_valid(_dialogue_typer) and _dialogue_typer.is_done:
			_remove_dialogue_typer()
			_play_darkness_music()
			current_stage = 21

	if current_stage == 21:
		if not _is_darkness_music_playing():
			current_stage = 0
			_return_to_title()
			_sync_fade_overlay()
			return

	# 80 <= timer < 150: four Confirm presses skip directly to the quick load.
	if timer >= 80.0 and timer < 150.0 and confirm_pressed:
		skip_count += 1
		if skip_count >= SKIP_CONFIRM_COUNT:
			_load_quick_save()
			_sync_fade_overlay()
			return

	if gameover_text_visible:
		gameover_text_alpha = minf(1.0, gameover_text_alpha + 0.02 * dt_mult)

	_sync_fade_overlay()


func _sync_fade_overlay() -> void:
	if _fade_rect == null or not is_instance_valid(_fade_rect):
		return
	var alpha : float = clampf(fader_alpha, 0.0, 1.0)
	_fade_rect.visible = alpha > 0.001
	if not _fade_rect.visible:
		return
	_fade_rect.color = Color(1.0, 1.0, 1.0, alpha) if fade_white else Color(0.0, 0.0, 0.0, alpha)


# ---------------------------------------------------------------------------------------
# Audio helpers
# ---------------------------------------------------------------------------------------

func _play_sound(path : String) -> void:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.audio != null and not path.is_empty():
		boot_.audio.play_sound(path)


func _start_end_music() -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null:
		return
	var path : String = AUDIO_DETERMINATION if is_light else AUDIO_DEFEAT
	boot_.audio.play_bgm(0, path, true)


func _fade_bgm(duration : float) -> void:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.audio != null:
		boot_.audio.set_bgm_volume(0, 0.0, duration)


func _stop_bgm() -> void:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.audio != null:
		boot_.audio.stop_bgm(0)


func _play_darkness_music() -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null:
		return
	boot_.audio.stop_bgm(0)
	boot_.audio.play_bgm(0, AUDIO_DARKNESS, false)


func _is_darkness_music_playing() -> bool:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null:
		return false
	return boot_.audio.is_bgm_playing(0)


# ---------------------------------------------------------------------------------------
# Soul / shards
# ---------------------------------------------------------------------------------------

func _spawn_shards() -> void:
	shards.clear()
	for i : int in range(SHARD_COUNT):
		var angle : float = deg_to_rad(randf_range(0.0, 360.0))
		shards.append({
			"position": soul_position + Vector2(
				SHARD_X_OFFSETS[i % SHARD_X_OFFSETS.size()],
				SHARD_Y_OFFSETS[i % SHARD_Y_OFFSETS.size()]),
			"direction": angle,
			"speed": SHARD_SPEED,
			"gravity_direction": PI * 0.5,
			"gravity": SHARD_GRAVITY,
			"anim_time": 0.0,
			"frame": 0,
		})


func _update_shards(dt_mult : float) -> void:
	for shard : Dictionary in shards:
		# Kristal Object:updatePhysicsTransform: gravity rotates the direction and grows the
		# speed magnitude, then the shard moves along the pre-gravity direction at the new speed.
		var direction : float = float(shard["direction"])
		var speed : float = float(shard["speed"])
		var gravity : float = float(shard["gravity"])
		var gravity_direction : float = float(shard["gravity_direction"])
		var speed_x : float = cos(direction) * speed
		var speed_y : float = sin(direction) * speed
		var new_speed_x : float = speed_x + cos(gravity_direction) * gravity * dt_mult
		var new_speed_y : float = speed_y + sin(gravity_direction) * gravity * dt_mult
		shard["direction"] = atan2(new_speed_y, new_speed_x)
		shard["speed"] = sqrt(new_speed_x * new_speed_x + new_speed_y * new_speed_y)
		shard["position"] = (shard["position"] as Vector2) + Vector2(cos(direction), sin(direction)) \
			* float(shard["speed"]) * dt_mult
		shard["anim_time"] = float(shard["anim_time"]) + dt_mult
		shard["frame"] = int(float(shard["anim_time"]) / SHARD_FRAME_TICKS) % 4


func _clear_shards() -> void:
	shards.clear()


# ---------------------------------------------------------------------------------------
# Party game-over messages and GONER-style text
# ---------------------------------------------------------------------------------------

func _base_id(actor_id : Variant) -> String:
	var text : String = String(actor_id)
	for base_id : String in ["kris", "susie", "ralsei", "noelle", "frisk"]:
		if text == base_id or text.begins_with(base_id + "_"):
			return base_id
	return text


func _message_member_options() -> Array[String]:
	var options : Array[String] = []
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.party == null:
		return options
	for actor_id : StringName in boot_.party.get_party_ids():
		var base_id : String = _base_id(actor_id)
		if base_id == _main_member_id:
			continue
		if _has_gameover_message(base_id) and not options.has(base_id):
			options.append(base_id)
	return options


static func _has_gameover_message(base_id : String) -> bool:
	return base_id == "susie" or base_id == "ralsei"


func _main_member_name() -> String:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.player != null:
		var player_name : String = boot_.player.get_player_name().strip_edges()
		# A new game overwrites the Player_CustomInitialData placeholder; untitled test
		# sessions still fall back to the locale party name (Kris).
		if not player_name.is_empty() and player_name != "???" and player_name != "PLAYER":
			return player_name
	var localized : String = LangService.translate("ui.party." + _main_member_id + ".name", "")
	if not localized.is_empty():
		return localized
	return _main_member_id.capitalize()


func _pick_message_member(options : Array[String]) -> String:
	if not message_member_override.is_empty() and options.has(message_member_override):
		return message_member_override
	return options[randi_range(0, options.size() - 1)]


func _build_gameover_lines(member : String) -> Array[String]:
	var lines : Array[String] = []
	match member:
		"susie":
			lines.append(LangService.translate("ui.gameover.susie.0",
				"  Come on,{sleep 10}&  that all you got!?"))
			lines.append(LangService.translate("ui.gameover.susie.1",
				"  %s,{sleep 10}&  get up...!") % _main_member_name())
		"ralsei":
			lines.append(LangService.translate("ui.gameover.ralsei.0",
				"  This is not&  your fate...!"))
			lines.append(LangService.translate("ui.gameover.ralsei.1",
				"  Please,{sleep 10}&  don't give up!"))
	return lines


func _spawn_dialogue(markup : String, goner : bool) -> void:
	_destroy_dialogue_typer()
	_dialogue_is_goner = goner
	if _main_font_engine == null or _view == null or not is_instance_valid(_view):
		return
	var typer : TextTyper = TextTyper.new()
	typer.name = "GameOverDialogue"
	typer.font_override = _main_font_engine
	typer.goner_style = goner
	typer.speed_frames = 4.0
	typer.shadow = false
	typer.outline = false
	if goner:
		typer.voice = -1
		typer.position = Vector2(120.0, 160.0)
		typer.line_height_override = 40.0
		typer.space_x = 8.0
		typer.skippable = false
	else:
		typer.voice_sound = VOICE_SUSIE if selected_message_member == "susie" else VOICE_RALSEI
		typer.position = Vector2(114.0, 320.0) if is_light else Vector2(100.0, 300.0)
		typer.line_height_override = 36.0 if is_light else 42.0
		typer.space_x = 6.0 if is_light else 8.0
		typer.skippable = not is_light
	_view.add_child(typer)
	typer.text_value = markup
	_dialogue_typer = typer


func _destroy_dialogue_typer() -> void:
	if _dialogue_typer != null and is_instance_valid(_dialogue_typer):
		_dialogue_typer.queue_free()
	_dialogue_typer = null


func _remove_dialogue_typer() -> void:
	_destroy_dialogue_typer()
	_dialogue_remaining.clear()


# ---------------------------------------------------------------------------------------
# CONTINUE / GIVE UP GonerChoice
# ---------------------------------------------------------------------------------------

func _create_choice() -> void:
	choice = ""
	choice_x = 0
	choice_y = 0
	selected_x = 2
	selected_y = 1
	choice_phase = 1
	choice_alpha = 0.0
	choice_active = true
	choice_heart_position = Vector2(300.0, 360.0)


func _update_choice(dt_mult : float, input : InputService) -> void:
	if not choice_active:
		return
	if choice_phase == 1:
		choice_alpha = _approach(choice_alpha, 1.0, 0.1 * dt_mult)
		if choice_alpha >= 1.0:
			choice_alpha = 1.0
			choice_phase = 2
	elif choice_phase == 2 and input != null:
		if input.is_pressed(UtInput.Left):
			if selected_x != 1:
				selected_x = 1
		elif input.is_pressed(UtInput.Right):
			if selected_x != 4:
				selected_x = 4
		if input.is_pressed(UtInput.Confirm) and (selected_x == 1 or selected_x == 4):
			_finish_choice(selected_x)
			choice_phase = 3
	elif choice_phase == 3:
		choice_alpha = _approach(choice_alpha, 0.0, 0.1 * dt_mult)
		if choice_alpha <= 0.0:
			choice_alpha = 0.0
			choice_phase = 0
			choice_active = false

	var target : Vector2 = _choice_heart_target()
	if absf(target.x - choice_heart_position.x) <= 2.0:
		choice_heart_position.x = target.x
	else:
		choice_heart_position.x += (target.x - choice_heart_position.x) * 0.3 * dt_mult
	if absf(target.y - choice_heart_position.y) <= 2.0:
		choice_heart_position.y = target.y
	else:
		choice_heart_position.y += (target.y - choice_heart_position.y) * 0.3 * dt_mult


func _finish_choice(index : int) -> void:
	selected_x = index
	selected_y = 1
	choice_x = index
	choice_y = 1
	if index == 1:
		choice = LangService.translate("ui.gameover.continue", "CONTINUE")
	else:
		choice = LangService.translate("ui.gameover.give_up", "GIVE UP")


func _choice_heart_target() -> Vector2:
	if selected_x != 1 and selected_x != 4:
		return Vector2(300.0, 360.0)
	var label : String = LangService.translate("ui.gameover.continue", "CONTINUE") \
		if selected_x == 1 else LangService.translate("ui.gameover.give_up", "GIVE UP")
	var base_x : float = 160.0 if selected_x == 1 else 380.0
	var width : float = 0.0
	if _font_main != null:
		width = _font_main.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 32).x
	return Vector2(base_x + width * 0.5 - 20.0, 360.0)


static func _approach(value : float, target : float, step : float) -> float:
	if absf(target - value) <= step + 0.000001:
		return target
	return value + signf(target - value) * step


# ---------------------------------------------------------------------------------------
# Quick load / return to title
# ---------------------------------------------------------------------------------------

func _load_quick_save() -> void:
	if _load_started:
		return
	_load_started = true
	if quick_load_action.is_valid():
		quick_load_action.call()
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.save == null:
		_return_to_title()
		return
	var slot : String = boot_.save.save_slot
	if not boot_.save.has_save(slot):
		var latest : String = boot_.save.get_latest_save_slot()
		if not latest.is_empty() and boot_.save.has_save(latest):
			slot = latest
	if not boot_.save.has_save(slot) or not UiPersistence.load_game(boot_, slot):
		_return_to_title()
		return
	var scene_path : String = UiPersistence.room_scene_path(boot_)
	if scene_path.is_empty() or boot_.world == null:
		_return_to_title()
		return
	boot_.world.change_room(scene_path)


func _return_to_title() -> void:
	if _return_started:
		return
	_return_started = true
	if return_to_title_action.is_valid():
		return_to_title_action.call()
		return
	var boot_ : GameBootstrap = boot
	if boot_ != null:
		boot_.return_to_title()


# ---------------------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	view.draw_rect(Rect2(0.0, 0.0, SCREEN_WIDTH, SCREEN_HEIGHT), Color.BLACK, true)

	if soul_visible:
		var soul_texture : Texture2D = _heart_break_texture if soul_broken else _heart_texture
		if soul_texture != null:
			var soul_size : Vector2 = soul_texture.get_size()
			view.draw_texture_rect(soul_texture,
				Rect2(soul_position - soul_size * 0.5, soul_size), false, SOUL_COLOR)

	for shard : Dictionary in shards:
		var frame_index : int = int(shard.get("frame", 0))
		if _shard_textures.is_empty():
			continue
		var texture : Texture2D = _shard_textures[clampi(frame_index, 0, _shard_textures.size() - 1)]
		if texture == null:
			continue
		var pos_value : Vector2 = shard.get("position", Vector2.ZERO) as Vector2
		view.draw_texture_rect(texture, Rect2(pos_value, texture.get_size()), false, SOUL_COLOR)

	if gameover_text_visible and gameover_text_texture != null:
		var size : Vector2 = gameover_text_texture.get_size() * gameover_text_scale
		view.draw_texture_rect(gameover_text_texture, Rect2(gameover_text_position, size),
			false, Color(1.0, 1.0, 1.0, clampf(gameover_text_alpha, 0.0, 1.0)))

	if choice_active and choice_alpha > 0.0:
		if _heart_blur_texture != null:
			var heart_size : Vector2 = _heart_blur_texture.get_size() * 2.0
			var heart_color : Color = SOUL_COLOR
			heart_color.a = 0.6
			view.draw_texture_rect(_heart_blur_texture,
				Rect2(choice_heart_position, heart_size), false, heart_color)
		if _font_main != null:
			var continue_label : String = LangService.translate("ui.gameover.continue", "CONTINUE")
			var give_up_label : String = LangService.translate("ui.gameover.give_up", "GIVE UP")
			var continue_color : Color = YELLOW if selected_x == 1 else WHITE
			continue_color.a = choice_alpha
			var give_up_color : Color = YELLOW if selected_x == 4 else WHITE
			give_up_color.a = choice_alpha
			_draw_text(view, _font_main, Vector2(160.0, 360.0), continue_label, continue_color)
			_draw_text(view, _font_main, Vector2(380.0, 360.0), give_up_label, give_up_color)

	# GameOver:draw paints the frozen battle screenshot after its children (soul/shards/text);
	# it is only set for stage 0 of a dark-world death.
	if screenshot != null:
		view.draw_texture_rect(screenshot, Rect2(0.0, 0.0, SCREEN_WIDTH, SCREEN_HEIGHT), false,
			Color.WHITE)


func _draw_text(view : UiView, font : Font, top_left : Vector2, text : String, color : Color) -> void:
	if font == null or text.is_empty() or color.a <= 0.0:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + font.get_ascent(32))
	view.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 32, color)
