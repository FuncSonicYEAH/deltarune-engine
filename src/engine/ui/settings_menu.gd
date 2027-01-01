class_name SettingsMenu
extends UiScreen
## Dedicated file-select SETTINGS screen (Kristal/MagicalGlassRedux LightConfigMenu +
## DarkConfigMenu VOLUME / REBIND states), opened from MainMenuFileSelect's Settings entry.
##
## Rows: Master Volume, Controls, Simplify VFX, Fullscreen, Auto-Run, Max FPS, Exit. Unlike the
## in-game DarkMenu CONFIG, this screen intentionally removes Return to Title and exposes the
## otherwise-hidden global frame cap.
## All actions are backed by SettingsService (persisted to settings.json) and the keybind
## rebind screen edits InputService keyboard controls.

enum State { MAIN, VOLUME, FPS, REBIND }

const FPS_VALUES : Array[int] = [30, 60, 90, 120, 144, 240, 0]

const ORIGIN : Vector2 = Vector2(82.0, 112.0)
const SIZE : Vector2 = Vector2(477.0, 277.0)
const BOX_BORDER : float = 32.0
const FONT_MAIN_PATH : String = "res://assets/dr/fonts/main.ttf"
const FONT_SIZE : int = 32
const OPTION_HEIGHT : float = 35.0
const OPTION_TOP : float = 38.0
const VALUE_X : float = 348.0
const NAME_X : float = 88.0
const MAX_SCROLL : int = 7
const REBIND_ROW_COUNT : int = 9

const COL_WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)
const COL_SELECTED : Color = Color(1.0, 1.0, 0.0, 1.0)
const COL_HOVER : Color = Color(0.0, 1.0, 1.0, 1.0)
const COL_REBIND : Color = Color(1.0, 0.0, 0.0, 1.0)

var _options : Array[Dictionary] = []
var _index : int = 0
var _scroll : int = 0
var _state : State = State.MAIN
var _rebind_index : int = 0
var _rebinding : bool = false
var _reset_flash_timer : float = 0.0
var _volume_noise_timer : float = 3.0
var _closed : bool = false
var _skip_input_frame : bool = true
var _time : float = 0.0

var _font_main : Font = null
## Shared across openings to avoid reloading fonts/textures when the overlay reopens.
static var _font_cache : Font = null
static var _textures : Dictionary = {}  # String -> Texture2D or null


## Opens (or returns) the single settings overlay on the UI layer.
static func open(boot_ : GameBootstrap = null) -> SettingsMenu:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null or boot_.world == null or boot_.world.ui_layer == null:
		return null

	var existing : SettingsMenu = boot_.world.ui_layer.get_node_or_null("SettingsMenu") as SettingsMenu
	if existing != null and existing.is_open:
		return existing

	var menu : SettingsMenu = SettingsMenu.new()
	menu.name = "SettingsMenu"
	boot_.world.ui_layer.add_child(menu)
	return menu


var is_open : bool:
	get:
		return not _closed and is_inside_tree()


## Current sub-state (MAIN / VOLUME / REBIND).
func state() -> State:
	return _state


## Selected MAIN row index.
func selected_index() -> int:
	return _index


## Selected REBIND row index (0..6 actions, 7 Reset, 8 Finish).
func rebind_index() -> int:
	return _rebind_index


func is_rebinding() -> bool:
	return _rebinding


func options() -> Array[Dictionary]:
	return _options


func selected_option_id() -> String:
	if _index < 0 or _index >= _options.size():
		return ""
	return String(_options[_index].get("id", ""))


func _on_init() -> void:
	if _font_cache == null:
		_font_cache = load(FONT_MAIN_PATH) as Font
	_font_main = _font_cache
	_state = State.MAIN
	_index = 0
	_scroll = 0
	_rebind_index = 0
	_rebinding = false
	_reset_flash_timer = 0.0
	_volume_noise_timer = 3.0
	_closed = false
	_skip_input_frame = true
	_refresh_options()
	set_process_unhandled_input(true)


func _exit_tree() -> void:
	_closed = true
	super._exit_tree()


func close() -> void:
	if _closed:
		return
	_closed = true
	queue_free()


func _refresh_options() -> void:
	_options = _build_options()
	_index = clampi(_index, 0, maxi(0, _options.size() - 1))


## File-select settings rows. This is intentionally separate from DarkMenuModel's in-game
## CONFIG list: Return to Title is omitted and Max FPS is added only here.
func _build_options() -> Array[Dictionary]:
	var boot_ : GameBootstrap = boot
	var settings : SettingsService = boot_.settings if boot_ != null else null
	var volume_percent : int = settings.get_master_volume_percent() if settings != null else 100
	var simplify_vfx : bool = settings.simplify_vfx if settings != null else false
	var fullscreen : bool = settings.fullscreen if settings != null else false
	var auto_run : bool = settings.auto_run if settings != null else false
	var fps : int = settings.get_max_fps() if settings != null else SaveService.DefaultMaxFps
	var on_text : String = LangService.translate("ui.dark.config.on")
	var off_text : String = LangService.translate("ui.dark.config.off")
	return [
		{"id": "volume", "name": LangService.translate("ui.dark.config.volume"),
			"value": str(volume_percent) + "%"},
		{"id": "controls", "name": LangService.translate("ui.dark.config.controls"), "value": ""},
		{"id": "vfx", "name": LangService.translate("ui.dark.config.vfx"),
			"value": on_text if simplify_vfx else off_text},
		{"id": "fullscreen", "name": LangService.translate("ui.dark.config.fullscreen"),
			"value": on_text if fullscreen else off_text},
		{"id": "autorun", "name": LangService.translate("ui.dark.config.autorun"),
			"value": on_text if auto_run else off_text},
		{"id": "fps", "name": LangService.translate("ui.settings.fps", "Max FPS"),
			"value": _fps_label(fps)},
		{"id": "back", "name": LangService.translate("ui.dark.config.exit"), "value": ""},
	]


static func _fps_label(fps : int) -> String:
	if fps <= 0:
		return LangService.translate("ui.settings.fps_unlimited", "Unlimited")
	return str(fps)


func _on_update(delta : float) -> void:
	_time += delta
	if _closed:
		return
	if _skip_input_frame:
		_skip_input_frame = false
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null:
		return
	var input : InputService = boot_.input
	if input == null:
		return
	match _state:
		State.MAIN:
			_update_main(boot_, input)
		State.VOLUME:
			_update_volume(boot_, input, delta)
		State.FPS:
			_update_fps(boot_, input)
		State.REBIND:
			_update_rebind(boot_, input, delta)


func _update_main(boot_ : GameBootstrap, input : InputService) -> void:
	if _options.is_empty():
		close()
		return
	if input.is_pressed(UtInput.Up) and _index > 0:
		_index -= 1
		_update_scroll()
		_play(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Down) and _index < _options.size() - 1:
		_index += 1
		_update_scroll()
		_play(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Confirm):
		var settings : SettingsService = boot_.settings
		match selected_option_id():
			"volume":
				_state = State.VOLUME
				_volume_noise_timer = 3.0
				_play(boot_, "snd_menu_confirm")
			"controls":
				_state = State.REBIND
				_rebind_index = 0
				_rebinding = false
				_reset_flash_timer = 0.0
				_play(boot_, "snd_menu_confirm")
			"vfx":
				if settings != null:
					settings.toggle_simplify_vfx()
				_refresh_options()
				_play(boot_, "snd_menu_confirm")
			"fullscreen":
				if settings != null:
					settings.toggle_fullscreen()
				_refresh_options()
				_play(boot_, "snd_menu_confirm")
			"autorun":
				if settings != null:
					settings.toggle_auto_run()
				_refresh_options()
				_play(boot_, "snd_menu_confirm")
			"fps":
				_state = State.FPS
				_play(boot_, "snd_menu_confirm")
			"back":
				_play(boot_, "snd_menu_switch")
				close()
	elif input.is_pressed(UtInput.Cancel):
		_play(boot_, "snd_menu_switch")
		close()


## Max FPS sub-state: Left/Right cycles the available cap values and applies/persists immediately.
func _update_fps(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Confirm) or input.is_pressed(UtInput.Cancel):
		_state = State.MAIN
		_refresh_options()
		_play(boot_, "snd_menu_confirm")
		return
	var direction : int = 0
	if input.is_pressed(UtInput.Left):
		direction = -1
	elif input.is_pressed(UtInput.Right):
		direction = 1
	if direction == 0 or boot_.settings == null:
		return
	var current : int = boot_.settings.get_max_fps()
	var index : int = FPS_VALUES.find(current)
	if index < 0:
		# Custom value (e.g. loaded from an older settings.json): start from the nearest preset.
		var best_distance : int = 1000000
		for i : int in range(FPS_VALUES.size()):
			var distance : int = absi(FPS_VALUES[i] - current)
			if distance < best_distance:
				best_distance = distance
				index = i
	index = posmod(index + direction, FPS_VALUES.size())
	boot_.settings.set_max_fps(FPS_VALUES[index])
	_update_fps_option(boot_)
	_play(boot_, "snd_menu_switch")


func _update_fps_option(boot_ : GameBootstrap) -> void:
	if boot_ == null or boot_.settings == null or _options.size() < 6:
		return
	_options[5]["value"] = _fps_label(boot_.settings.get_max_fps())


func _update_scroll() -> void:
	if _index < _scroll:
		_scroll = _index
	elif _index >= _scroll + MAX_SCROLL:
		_scroll = _index - MAX_SCROLL + 1


func _update_volume(boot_ : GameBootstrap, input : InputService, delta : float) -> void:
	if input.is_pressed(UtInput.Confirm) or input.is_pressed(UtInput.Cancel):
		if boot_.settings != null:
			boot_.settings.commit_master_volume()
		_state = State.MAIN
		_refresh_options()
		_play(boot_, "snd_menu_confirm")
		return

	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_volume_noise_timer += dt_mult
	var left : bool = input.is_held(UtInput.Left)
	var right : bool = input.is_held(UtInput.Right)
	if boot_.settings != null:
		if left and not right:
			boot_.settings.set_master_volume(
				boot_.settings.master_volume - (2.0 * dt_mult) / 100.0, false)
			if _volume_noise_timer >= 3.0:
				_volume_noise_timer -= 3.0
				_play(boot_, "snd_noise")
			_update_volume_option(boot_)
		elif right and not left:
			boot_.settings.set_master_volume(
				boot_.settings.master_volume + (2.0 * dt_mult) / 100.0, false)
			if _volume_noise_timer >= 3.0:
				_volume_noise_timer -= 3.0
				_play(boot_, "snd_noise")
			_update_volume_option(boot_)
	if not left and not right:
		_volume_noise_timer = 3.0


## Updates only the master-volume row text while Left/Right are held, avoiding a full
## config-options rebuild (and locale lookups) every frame.
func _update_volume_option(boot_ : GameBootstrap) -> void:
	if boot_ == null or boot_.settings == null or _options.is_empty():
		return
	_options[0]["value"] = "%d%%" % boot_.settings.get_master_volume_percent()


func _update_rebind(boot_ : GameBootstrap, input : InputService, delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_reset_flash_timer = maxf(_reset_flash_timer - dt_mult, 0.0)
	if _rebinding:
		return

	if input.is_pressed(UtInput.Up) and _rebind_index > 0:
		_rebind_index -= 1
		_play(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Down) and _rebind_index < REBIND_ROW_COUNT - 1:
		_rebind_index += 1
		_play(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Confirm):
		if _rebind_index < 7:
			_rebinding = true
			_play(boot_, "snd_menu_confirm")
		elif _rebind_index == 7:
			if boot_.settings != null:
				boot_.settings.reset_keybinds()
			_reset_flash_timer = 10.0
			_play(boot_, "snd_menu_confirm")
		else:
			_state = State.MAIN
			_index = 1
			_rebinding = false
			_play(boot_, "snd_menu_confirm")
	elif input.is_pressed(UtInput.Cancel):
		_state = State.MAIN
		_index = 1
		_rebinding = false
		_play(boot_, "snd_menu_switch")


func _unhandled_input(event : InputEvent) -> void:
	if _closed or _state != State.REBIND or not _rebinding:
		return
	var key_event : InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var keycode : int = int(key_event.keycode)
	if keycode == 0:
		keycode = int(key_event.physical_keycode)
	if keycode == 0:
		return
	_apply_rebind_key(keycode)
	var viewport : Viewport = get_viewport()
	if viewport != null:
		viewport.set_input_as_handled()


## Applies the key captured for the selected action row (Escape cancels rebinding).
func _apply_rebind_key(keycode : int) -> bool:
	if _state != State.REBIND:
		return false
	var boot_ : GameBootstrap = boot
	if keycode == KEY_ESCAPE:
		_rebinding = false
		_play(boot_, "snd_menu_cancel")
		return false
	var settings : SettingsService = boot_.settings if boot_ != null else null
	if settings == null:
		_rebinding = false
		return false
	var order : Array[int] = settings.get_control_order()
	if _rebind_index < 0 or _rebind_index >= order.size():
		_rebinding = false
		return false
	var ok : bool = settings.rebind_key(order[_rebind_index], keycode)
	_rebinding = false
	_play(boot_, "snd_menu_confirm" if ok else "snd_menu_cancel")
	return ok


## Public hook for tests/tools to complete a pending rebind with a Godot Key code.
func apply_rebind_key(keycode : int) -> bool:
	return _apply_rebind_key(keycode)


func _play(boot_ : GameBootstrap, sound_name : String) -> void:
	if boot_ != null and boot_.audio != null:
		boot_.audio.play_sound(sound_name)


func _draw_view(view : UiView) -> void:
	var ox : float = ORIGIN.x
	var oy : float = ORIGIN.y
	# The config box is a UIBox at (82,112,477,277) with the 32 px border outside it.
	view.draw_dr_box(Rect2(ORIGIN - Vector2(BOX_BORDER, BOX_BORDER),
		SIZE + Vector2(BOX_BORDER * 2.0, BOX_BORDER * 2.0)), "dark")

	if _state == State.REBIND:
		_draw_rebind(view)
		return

	_draw_text(view, Vector2(ox + 188.0, oy - 12.0),
		LangService.translate("ui.settings.heading"), COL_WHITE)
	var count : int = _options.size()
	var last : int = mini(count, _scroll + MAX_SCROLL)
	for i : int in range(_scroll, last):
		var row_top : float = oy + OPTION_TOP + float(i - _scroll) * OPTION_HEIGHT
		var option : Dictionary = _options[i]
		if i == _index:
			_draw_texture(view, "player/heart_menu.png",
				Vector2(ox + 64.0, oy + 46.0 + float(i - _scroll) * OPTION_HEIGHT), 2.0, _soul_color())
		var row_color : Color = COL_WHITE
		if (_state == State.VOLUME or _state == State.FPS) and i == _index:
			row_color = COL_SELECTED
		_draw_text(view, Vector2(ox + NAME_X, row_top), String(option.name), row_color)
		var value_text : String = String(option.value)
		if not value_text.is_empty():
			_draw_text(view, Vector2(ox + VALUE_X, row_top), value_text, row_color)


func _draw_rebind(view : UiView) -> void:
	var ox : float = ORIGIN.x
	var oy : float = ORIGIN.y
	var boot_ : GameBootstrap = boot
	var settings : SettingsService = boot_.settings if boot_ != null else null
	var input_service : InputService = boot_.input if boot_ != null else null
	var order : Array[int] = settings.get_control_order() if settings != null else []

	_draw_text(view, Vector2(ox + 23.0, oy - 12.0),
		LangService.translate("ui.dark.config.function"), COL_WHITE)
	_draw_text(view, Vector2(ox + 243.0, oy - 12.0),
		LangService.translate("ui.dark.config.key"), COL_WHITE)
	if Input.get_connected_joypads().size() > 0:
		_draw_text(view, Vector2(ox + 353.0, oy - 12.0),
			LangService.translate("ui.dark.config.gamepad"), COL_WHITE)

	for i : int in range(mini(7, order.size())):
		var row_y : float = oy + 28.0 * float(i + 1)
		var row_color : Color = COL_WHITE
		if i == _rebind_index and _rebinding:
			row_color = COL_SELECTED
		var alias : String = input_service.get_control_alias(order[i]) if input_service != null else ""
		var alias_fallback : String = alias.replace("_", " ").to_upper()
		_draw_text(view, Vector2(ox + 23.0, row_y),
			LangService.translate("ui.dark.control." + alias.to_lower(), alias_fallback), row_color)
		if settings != null:
			_draw_text(view, Vector2(ox + 243.0, row_y), settings.get_control_key_label(order[i]), row_color)

	var reset_y : float = oy + 28.0 * 8.0
	var reset_color : Color = COL_WHITE
	if _reset_flash_timer > 0.0:
		reset_color = COL_SELECTED.lerp(COL_HOVER,
			Easing.sine_in_out(clampf(1.0 - _reset_flash_timer / 10.0, 0.0, 1.0)))
	_draw_text(view, Vector2(ox + 23.0, reset_y),
		LangService.translate("ui.dark.config.reset_default"), reset_color)
	_draw_text(view, Vector2(ox + 23.0, oy + 28.0 * 9.0),
		LangService.translate("ui.dark.config.finish"), COL_WHITE)

	_draw_texture(view, "player/heart_menu.png",
		Vector2(ox - 1.0, oy + 36.0 + float(_rebind_index) * 28.0), 2.0, _soul_color())


func _soul_color() -> Color:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.party != null and not boot_.party.get_party_ids().is_empty():
		if boot_.party.get_party_ids()[0] == OverworldActors.KRIS_DARK:
			return Color(1.0, 0.0, 0.0, 1.0)
	return Color(1.0, 0.0, 0.0, 1.0)


func _draw_text(view : UiView, top_left : Vector2, text : String, color : Color = COL_WHITE) -> void:
	if text.is_empty() or _font_main == null:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + _font_main.get_ascent(FONT_SIZE))
	view.draw_string(_font_main, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


func _draw_texture(view : UiView, relative_path : String, position : Vector2,
		scale_ : float = 1.0, modulate : Color = COL_WHITE) -> void:
	var texture : Texture2D = _texture(relative_path)
	if texture == null:
		return
	view.draw_texture_rect(texture, Rect2(position, texture.get_size() * scale_), false, modulate)


func _texture(relative_path : String) -> Texture2D:
	if _textures.has(relative_path):
		return _textures[relative_path] as Texture2D
	var full_path : String = "res://assets/dr/sprites/" + relative_path
	var texture : Texture2D = null
	if ResourceLoader.exists(full_path):
		texture = load(full_path) as Texture2D
	_textures[relative_path] = texture
	return texture
