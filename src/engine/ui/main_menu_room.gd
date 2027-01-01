class_name MainMenuRoom
extends MapRoom
## Standalone main-menu room: the original DR file select is the only main menu screen, with the
## DR FileNamer name-entry screen after choosing Start on an empty file. A black overlay fades
## the room in and fades out for Back/load transitions. Back returns to the chapter-select room.
## File-select <-> name-entry transitions fade only the foreground UI (background stays visible),
## and confirming a name brightens the whole screen to white without fading the name screen out.

const RoomNameText : String = "room_menu"
## Back from the root file select returns to the chapter-select room.
const ChapterSelectScene : String = "res://src/game/rooms/room_chapter_select.tscn"
## Default room entered by a newly created save (reference room_goto_next from room_menu).
const DefaultNewGameScene : String = "res://src/game/rooms/room_area_0.tscn"
const FadeInSpeed : float = 2.4      ## black overlay alpha per second (0.08 * 30 Hz)
const FadeOutSpeed : float = 4.0
const ContentFadeSpeed : float = 4.0
## Kristal FileNamer FADEOUT: whiten tween over 80 reference frames.
const NameConfirmWhiteSpeed : float = 30.0 / 80.0

## Room entered after a new save is named/confirmed. Edit this exported scene path in
## room_menu.tscn (inspector), or call set_new_game_scene_path() at runtime. Empty values fall
## back to DefaultNewGameScene (room_area_0).
@export_file("*.tscn") var new_game_scene_path : String = DefaultNewGameScene

var file_select : MainMenuFileSelect = null
var name_entry : MainMenuNameEntry = null
var naming_menu : Menu = null
var settings_menu : SettingsMenu = null

## Black/white overlay state, exposed for tests.
var fade_alpha : float = 1.0
var fade_target : float = 0.0

var _fade_rect : ColorRect = null
var _fade_color : Color = Color.BLACK
var _fade_speed : float = FadeInSpeed
var _after_fade : Callable = Callable()
var _transitioning : bool = false
var _active_slot_index : int = 0
var _bg_sine : float = 0.0
var _bg_alpha : float = 0.0

var _content_screen : UiScreen = null
var _content_target : float = 1.0
var _content_speed : float = ContentFadeSpeed
var _content_after : Callable = Callable()


## Normalizes the new-game room path, falling back to room_area_0 for empty values.
static func normalize_new_game_scene_path(scene_path : String) -> String:
	var trimmed : String = scene_path.strip_edges()
	if trimmed.begins_with("uid://"):
		var uid : int = ResourceUID.text_to_id(trimmed)
		if uid != ResourceUID.INVALID_ID and ResourceUID.has_id(uid):
			var resolved : String = ResourceUID.get_id_path(uid)
			if not resolved.is_empty():
				trimmed = resolved
	return trimmed if not trimmed.is_empty() else DefaultNewGameScene


## Customizes the room a new save enters at runtime.
func set_new_game_scene_path(scene_path : String) -> void:
	new_game_scene_path = normalize_new_game_scene_path(scene_path)


func _resolved_new_game_scene() -> String:
	return normalize_new_game_scene_path(new_game_scene_path)


func _ready() -> void:
	new_game_scene_path = normalize_new_game_scene_path(new_game_scene_path)
	room_name = RoomNameText
	set_meta("room_size", Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight))
	process_mode = Node.PROCESS_MODE_ALWAYS
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	if boot.save != null:
		boot.save.set_current_room_name(RoomNameText)
	if boot.world != null:
		boot.world.attach_room(self, null)
	_create_fade_overlay(boot)
	open_file_select(1, true)


func _exit_tree() -> void:
	if _fade_rect != null and is_instance_valid(_fade_rect):
		_fade_rect.queue_free()
	_fade_rect = null


func _process(delta : float) -> void:
	if settings_menu != null:
		if is_instance_valid(settings_menu) and settings_menu.is_open:
			return
		settings_menu = null
		if file_select != null and is_instance_valid(file_select) and not _transitioning:
			file_select.input_enabled = true
			# The Confirm that closed Settings must not also activate the file card underneath.
			file_select.skip_input_frames = 2
	if _fade_rect != null and is_instance_valid(_fade_rect) \
			and not is_equal_approx(fade_alpha, fade_target):
		fade_alpha = move_toward(fade_alpha, fade_target, _fade_speed * delta)
		_fade_rect.color = Color(_fade_color.r, _fade_color.g, _fade_color.b, fade_alpha)
		_fade_rect.visible = fade_alpha > 0.001
		if is_equal_approx(fade_alpha, fade_target):
			_fade_rect.visible = fade_target > 0.001
			var callback : Callable = _after_fade
			_after_fade = Callable()
			if callback.is_valid():
				callback.call()
	if _content_screen != null and is_instance_valid(_content_screen) \
			and not is_equal_approx(_content_screen.content_alpha, _content_target):
		var screen_alpha : float = move_toward(_content_screen.content_alpha, _content_target,
			_content_speed * delta)
		if _content_screen is MainMenuFileSelect:
			(_content_screen as MainMenuFileSelect).content_alpha = screen_alpha
		elif _content_screen is MainMenuNameEntry:
			(_content_screen as MainMenuNameEntry).content_alpha = screen_alpha
		if is_equal_approx(screen_alpha, _content_target):
			var screen : UiScreen = _content_screen
			_content_screen = null
			var callback : Callable = _content_after
			_content_after = Callable()
			if callback.is_valid():
				callback.call()
			elif screen != null and is_instance_valid(screen):
				_transitioning = false
				screen.set("input_enabled", true)


## True while any black/white or foreground-content transition is running.
func is_fading() -> bool:
	return not is_equal_approx(fade_alpha, fade_target) or _after_fade.is_valid() \
		or _content_screen != null and is_instance_valid(_content_screen) \
		or _content_after.is_valid() or _transitioning


## True while a foreground-only content fade is moving (background stays untouched).
func is_content_fading() -> bool:
	return _content_screen != null and is_instance_valid(_content_screen)


## RGB of the active fade overlay (black for room fades, white for name confirmation).
func fade_overlay_color() -> Color:
	return _fade_color


func _create_fade_overlay(boot : GameBootstrap) -> void:
	_fade_rect = ColorRect.new()
	_fade_rect.name = "MainMenuFade"
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_fade_rect.position = Vector2.ZERO
	_fade_rect.size = Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.z_index = 4096
	_fade_rect.z_as_relative = false
	boot.world.ui_layer.add_child(_fade_rect)
	fade_alpha = 1.0
	fade_target = 1.0
	_fade_color = Color.BLACK


## Opens the standalone file select on room entry with the initial black fade-in.
func open_file_select(initial_row : int = 1, with_fade : bool = false) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	var panel : MainMenuFileSelect = MainMenuFileSelect.open(boot, initial_row)
	if panel == null:
		return
	_setup_file_select(panel)
	file_select = panel
	name_entry = null
	if with_fade:
		_begin_fade_in(panel)


func _setup_file_select(panel : MainMenuFileSelect) -> void:
	panel.close_on_cancel = false
	panel.defer_external_actions = true
	panel.input_enabled = false
	if not panel.new_game_requested.is_connected(_on_new_game_requested):
		panel.new_game_requested.connect(_on_new_game_requested)
	if not panel.back_requested.is_connected(_on_back_requested):
		panel.back_requested.connect(_on_back_requested)
	if not panel.load_requested.is_connected(_on_load_requested):
		panel.load_requested.connect(_on_load_requested)
	if not panel.settings_requested.is_connected(_on_settings_requested):
		panel.settings_requested.connect(_on_settings_requested)
	if panel.background != null and (_bg_sine > 0.0 or _bg_alpha > 0.0):
		panel.background.set_time_state(_bg_sine, _bg_alpha)


func _begin_fade_in(screen : Node) -> void:
	_transitioning = true
	_fade_color = Color.BLACK
	fade_alpha = 1.0
	fade_target = 0.0
	_fade_speed = FadeInSpeed
	_after_fade = func() -> void:
		_transitioning = false
		if screen != null and is_instance_valid(screen):
			screen.set("input_enabled", true)


func _fade_out_then(callback : Callable) -> void:
	if _transitioning:
		return
	_transitioning = true
	_fade_color = Color.BLACK
	fade_target = 1.0
	_fade_speed = FadeOutSpeed
	_after_fade = callback


func _begin_content_fade(screen : UiScreen, target_alpha : float, callback : Callable) -> void:
	_transitioning = true
	_content_screen = screen
	_content_target = target_alpha
	_content_speed = ContentFadeSpeed
	_content_after = callback


func _capture_background(screen : UiScreen) -> void:
	if screen is MainMenuFileSelect:
		var fs : MainMenuFileSelect = screen as MainMenuFileSelect
		if fs.background != null:
			_bg_sine = fs.background.animation_sine
			_bg_alpha = fs.background.background_alpha
	elif screen is MainMenuNameEntry:
		var ne : MainMenuNameEntry = screen as MainMenuNameEntry
		if ne.background != null:
			_bg_sine = ne.background.animation_sine
			_bg_alpha = ne.background.background_alpha


func _on_back_requested() -> void:
	if _transitioning:
		return
	if file_select != null and is_instance_valid(file_select):
		file_select.input_enabled = false
	_fade_out_then(func() -> void:
		if file_select != null and is_instance_valid(file_select):
			file_select.close()
		file_select = null
		var boot : GameBootstrap = GameBootstrap.instance
		if boot != null and boot.world != null:
			boot.world.change_room(ChapterSelectScene)
	)


func _on_settings_requested() -> void:
	if _transitioning:
		return
	if file_select == null or not is_instance_valid(file_select):
		return
	if settings_menu != null and is_instance_valid(settings_menu) and settings_menu.is_open:
		return
	file_select.input_enabled = false
	file_select.skip_input_frames = 0
	settings_menu = SettingsMenu.open(GameBootstrap.instance)


func _on_load_requested(index : int) -> void:
	if _transitioning:
		return
	if file_select != null and is_instance_valid(file_select):
		file_select.input_enabled = false
	_fade_out_then(func() -> void:
		if file_select != null and is_instance_valid(file_select):
			file_select.perform_load(index)
	)


## File select -> name entry: fade only the file-select foreground; the animated background
## stays visible and is carried over into the name-entry screen.
func _on_new_game_requested(slot : String) -> void:
	if _transitioning:
		return
	var slot_index : int = SaveService.slot_index(slot)
	if slot_index < 0:
		return
	_active_slot_index = slot_index
	if file_select == null or not is_instance_valid(file_select):
		return
	_capture_background(file_select)
	file_select.input_enabled = false
	_begin_content_fade(file_select, 0.0, func() -> void: _open_name_entry(slot_index))


func _open_name_entry(slot_index : int) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	var entry : MainMenuNameEntry = MainMenuNameEntry.open(boot, _bg_sine, _bg_alpha, 0.0)
	if entry == null:
		return
	entry.defer_external_actions = true
	entry.input_enabled = false
	if not entry.name_confirmed.is_connected(_on_name_confirmed):
		entry.name_confirmed.connect(_on_name_confirmed)
	if not entry.cancelled.is_connected(_on_name_cancelled):
		entry.cancelled.connect(_on_name_cancelled)
	name_entry = entry
	# Open the new background first, then remove the old screen to avoid a one-frame gap.
	if file_select != null and is_instance_valid(file_select):
		file_select.close()
	file_select = null
	_begin_content_fade(entry, 1.0, func() -> void:
		_transitioning = false
		if entry != null and is_instance_valid(entry):
			entry.input_enabled = true
	)


## Name cancel -> file select: fade only the name-entry foreground out; background stays and the
## file select foreground fades back in on that same background.
func _on_name_cancelled() -> void:
	if _transitioning:
		return
	if name_entry == null or not is_instance_valid(name_entry):
		return
	_capture_background(name_entry)
	name_entry.input_enabled = false
	_begin_content_fade(name_entry, 0.0, func() -> void: _reopen_file_select())


func _reopen_file_select() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	var panel : MainMenuFileSelect = MainMenuFileSelect.open(boot, _active_slot_index + 1,
		0.0, _bg_sine, _bg_alpha)
	if panel == null:
		return
	_setup_file_select(panel)
	file_select = panel
	if name_entry != null and is_instance_valid(name_entry):
		name_entry.close()
		name_entry = null
	_begin_content_fade(panel, 1.0, func() -> void:
		_transitioning = false
		if panel != null and is_instance_valid(panel):
			panel.input_enabled = true
	)


## Name confirmed: keep the name screen visible and brighten the whole screen to white
## (Kristal FileNamer FADEOUT); no fade-out of the name screen itself.
func _on_name_confirmed(chosen_name : String) -> void:
	if _transitioning:
		return
	if name_entry != null and is_instance_valid(name_entry):
		name_entry.input_enabled = false
	_transitioning = true
	_fade_color = Color.WHITE
	fade_alpha = 0.0
	fade_target = 1.0
	_fade_speed = NameConfirmWhiteSpeed
	if _fade_rect != null and is_instance_valid(_fade_rect):
		_fade_rect.color = Color(1.0, 1.0, 1.0, 0.0)
		_fade_rect.visible = true
	_after_fade = func() -> void: _finish_name_confirm(chosen_name)


func _finish_name_confirm(chosen_name : String) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if name_entry != null and is_instance_valid(name_entry):
		name_entry.close()
	name_entry = null
	if boot == null or boot.save == null:
		return
	if not boot.save.initial_data_factory.is_valid():
		boot.save.initial_data_factory = Callable(boot.player, "custom_initial_data")
	boot.save.new_game(SaveService.slot_key(_active_slot_index))
	if boot.world != null:
		boot.world.sync_seconds()
	if boot.player != null:
		boot.player.set_player_name(chosen_name)
	# The white overlay is full; switch underneath to the world black fader and start the room.
	if boot.world != null and boot.world.fader != null:
		boot.world.fader.color = Color.BLACK
		boot.world.fader.alpha = 1.0
		if boot.anim != null:
			boot.anim.destroy(boot.world.fader, "alpha")
			boot.anim.tween(boot.world.fader, "alpha", AnimTween.Linear, AnimEase.InOut,
				1.0, -1.0, 20.0 / 60.0)
		boot.world.change_room(_resolved_new_game_scene())
