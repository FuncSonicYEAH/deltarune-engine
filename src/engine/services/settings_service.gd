class_name SettingsService
extends GameService
## Global player settings shown by the Deltarune CONFIG / SETTINGS menus.
##
## Settings persist in the SaveService settings zone (settings.json) and apply immediately to the
## running engine on boot and reset:
## - master_volume: Master bus gain (Kristal masterVolume, default 0.6; UI displays 0..100%);
## - simplify_vfx: static UIBox corners + no camera shake (Kristal simplifyVFX);
## - fullscreen: windowed/fullscreen mode (Kristal fullscreen; F4 toggles the same value);
## - auto_run: CharPlayer runs by default and holds Cancel to walk (Kristal autoRun);
## - keyboard keybinds: seven core actions (Kristal Controls / REBIND screen);
## - max_fps: global Engine.max_fps cap (0 = uncapped; hidden from in-game CONFIG, adjustable only in the file-select Settings screen).

## Emitted after a setting was committed to settings.json.
signal changed

func init() -> void:
	_load_and_apply()


func reset() -> void:
	_load_and_apply()


func uninit() -> void:
	pass


func _load_and_apply() -> void:
	_ensure_keybinds()
	_apply_master_volume(master_volume)
	_apply_simplify_vfx(simplify_vfx)
	_apply_fullscreen(fullscreen)
	_apply_auto_run(auto_run)
	_apply_max_fps(max_fps)


# ---------------------------------------------------------------------------------------
# Master volume
# ---------------------------------------------------------------------------------------

var master_volume : float:
	get:
		return _get_float(SaveService.SettingsKeyMasterVolume, SaveService.DefaultMasterVolume)
	set(value):
		set_master_volume(value, true)


## Current master volume percentage shown by the config menu (rounded integer 0..100).
func get_master_volume_percent() -> int:
	return roundi(clampf(master_volume, 0.0, 1.0) * 100.0)


## Sets the live master volume; [param persist] false previews while holding Left/Right in the
## volume state (Kristal only calls saveConfig when the volume state is exited).
func set_master_volume(value : float, persist : bool = true) -> void:
	var clamped : float = clampf(value, 0.0, 1.0)
	_store(SaveService.SettingsKeyMasterVolume, clamped)
	_apply_master_volume(clamped)
	if persist:
		_commit()


## Rounds the live volume to whole percent and writes settings.json (Kristal volume state exit).
func commit_master_volume() -> void:
	var rounded : float = roundf(clampf(master_volume, 0.0, 1.0) * 100.0) / 100.0
	set_master_volume(rounded, true)


func _apply_master_volume(value : float) -> void:
	var boot_ : GameBootstrap = _boot()
	if boot_ != null and boot_.audio != null:
		boot_.audio.set_master_volume(value)


# ---------------------------------------------------------------------------------------
# Simplify VFX
# ---------------------------------------------------------------------------------------

var simplify_vfx : bool:
	get:
		return _get_bool(SaveService.SettingsKeySimplifyVfx, SaveService.DefaultSimplifyVfx)
	set(value):
		set_simplify_vfx(value)


func set_simplify_vfx(value : bool) -> void:
	_store(SaveService.SettingsKeySimplifyVfx, value)
	_apply_simplify_vfx(value)
	_commit()


func toggle_simplify_vfx() -> bool:
	var next : bool = not simplify_vfx
	set_simplify_vfx(next)
	return next


func _apply_simplify_vfx(_value : bool) -> void:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or boot_.world == null or boot_.world.ui_layer == null:
		return
	for child : Node in boot_.world.ui_layer.get_children():
		if child is CanvasItem and is_instance_valid(child):
			(child as CanvasItem).queue_redraw()


# ---------------------------------------------------------------------------------------
# Fullscreen
# ---------------------------------------------------------------------------------------

var fullscreen : bool:
	get:
		return _get_bool(SaveService.SettingsKeyFullscreen, SaveService.DefaultFullscreen)
	set(value):
		set_fullscreen(value)


func set_fullscreen(value : bool) -> void:
	_store(SaveService.SettingsKeyFullscreen, value)
	_apply_fullscreen(value)
	_commit()


func toggle_fullscreen() -> bool:
	var next : bool = not fullscreen
	set_fullscreen(next)
	return next


func _apply_fullscreen(value : bool) -> void:
	if not is_inside_tree():
		return
	var window : Window = get_window()
	if window == null:
		return
	# Keep the 4:3 canvas aspect (no stretching) but fill the limiting screen axis in fullscreen:
	# integer scaling in windowed mode (crisp pixels on the 640x480 window), fractional scaling
	# in fullscreen (Godot's integer scale_mode otherwise shrinks e.g. 1920x1080 to 2x/1280x960).
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL if value \
		else Window.CONTENT_SCALE_STRETCH_INTEGER
	# Headless runs have no real display; the persisted boolean still tracks the choice.
	if DisplayServer.get_name() == "headless":
		return
	window.mode = Window.MODE_FULLSCREEN if value else Window.MODE_WINDOWED


# ---------------------------------------------------------------------------------------
# Auto-Run
# ---------------------------------------------------------------------------------------

var auto_run : bool:
	get:
		return _get_bool(SaveService.SettingsKeyAutoRun, SaveService.DefaultAutoRun)
	set(value):
		set_auto_run(value)


func set_auto_run(value : bool) -> void:
	_store(SaveService.SettingsKeyAutoRun, value)
	_apply_auto_run(value)
	_commit()


func toggle_auto_run() -> bool:
	var next : bool = not auto_run
	set_auto_run(next)
	return next


func _apply_auto_run(value : bool) -> void:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or boot_.get_tree() == null:
		return
	for node : Node in boot_.get_tree().get_nodes_in_group(Char.GroupName):
		if node is CharPlayer and is_instance_valid(node):
			(node as CharPlayer).auto_run = value


# ---------------------------------------------------------------------------------------
# Max FPS (global cap; hidden from in-game CONFIG, adjustable only in file-select Settings)
# ---------------------------------------------------------------------------------------

## Global maximum rendered frames per second. 0 leaves the engine uncapped / vsync driven.
var max_fps : int:
	get:
		return _get_int(SaveService.SettingsKeyMaxFps, SaveService.DefaultMaxFps)
	set(value):
		set_max_fps(value)


## Current hidden max FPS cap (0 = uncapped).
func get_max_fps() -> int:
	return max_fps


## Applies the live Engine.max_fps cap; [param persist] false previews without writing settings.json.
## Negative values are clamped to 0 (uncapped).
func set_max_fps(value : int, persist : bool = true) -> void:
	var clamped : int = maxi(0, value)
	_store(SaveService.SettingsKeyMaxFps, clamped)
	_apply_max_fps(clamped)
	if persist:
		_commit()


func _apply_max_fps(value : int) -> void:
	Engine.max_fps = maxi(0, value)


# ---------------------------------------------------------------------------------------
# Keyboard bindings
# ---------------------------------------------------------------------------------------

func get_control_order() -> Array[int]:
	var input_service : InputService = _input_service()
	return input_service.get_control_order() if input_service != null else []


func get_control_key_label(input : int) -> String:
	var input_service : InputService = _input_service()
	return input_service.get_control_key_label(input) if input_service != null else "?"


func rebind_key(input : int, keycode : int) -> bool:
	var input_service : InputService = _input_service()
	if input_service == null:
		return false
	if not input_service.rebind_control_primary(input, keycode):
		return false
	_store(SaveService.SettingsKeyKeybinds, input_service.get_control_snapshot())
	_commit()
	return true


func reset_keybinds() -> void:
	var input_service : InputService = _input_service()
	if input_service == null:
		return
	input_service.reset_control_keys()
	_store(SaveService.SettingsKeyKeybinds, input_service.get_control_snapshot())
	_commit()


func _ensure_keybinds() -> void:
	var input_service : InputService = _input_service()
	var zone : SaveZone = _zone()
	if input_service == null or zone == null:
		return
	if not zone.has(SaveService.SettingsKeyKeybinds):
		zone.set_value(SaveService.SettingsKeyKeybinds, input_service.get_control_snapshot())
		return
	input_service.apply_control_snapshot(zone.get_value(SaveService.SettingsKeyKeybinds))


# ---------------------------------------------------------------------------------------
# Returning to title / persistence helpers
# ---------------------------------------------------------------------------------------

## Closes the current session and returns to the main menu/title scene with settings applied.
func return_to_title() -> void:
	var boot_ : GameBootstrap = _boot()
	if boot_ != null:
		boot_.return_to_title()


## Writes the settings zone to settings.json.
func save() -> bool:
	var save_service : SaveService = _save()
	return save_service.save_settings() if save_service != null else false


func _boot() -> GameBootstrap:
	if boot != null:
		return boot
	return GameBootstrap.instance


func _save() -> SaveService:
	var boot_ : GameBootstrap = _boot()
	if boot_ != null and boot_.save != null:
		return boot_.save
	return SaveService.instance


func _input_service() -> InputService:
	var boot_ : GameBootstrap = _boot()
	if boot_ != null and boot_.input != null:
		return boot_.input
	return null


func _zone() -> SaveZone:
	var save_service : SaveService = _save()
	return save_service.settings_general if save_service != null else null


func _store(key : String, value : Variant) -> bool:
	var zone : SaveZone = _zone()
	return zone.set_value(key, value) if zone != null else false


func _get_float(key : String, default_value : float) -> float:
	var zone : SaveZone = _zone()
	if zone == null:
		return default_value
	return zone.get_double(key, default_value)


func _get_bool(key : String, default_value : bool) -> bool:
	var zone : SaveZone = _zone()
	if zone == null:
		return default_value
	return zone.get_bool(key, default_value)


func _get_int(key : String, default_value : int) -> int:
	var zone : SaveZone = _zone()
	if zone == null:
		return default_value
	return zone.get_int(key, default_value)


func _commit() -> void:
	save()
	changed.emit()
