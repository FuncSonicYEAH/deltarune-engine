class_name ChapterSelectRoom
extends MapRoom
## Standalone Deltarune chapter-select room (Obscura Chapters room). Opens DrChapterSelect on the
## persistent UI layer, hosts the dedicated SettingsMenu via Options, enters the selected chapter
## through Obscura's ChapterTransitionEffect (snapshot shrink/fade + 1 s black fade), and fades
## out then quits the game from Quit.

const RoomNameText : String = "room_chapter_select"
## Background loop for the chapter-select screen: Deltarune's AUDIO_DRONE (a droning sound
## that pulses every few seconds).
const BackgroundMusicPath : String = "res://assets/dr/audio/AUDIO_DRONE.ogg"
## Default chapter entry sound (overridden by a chapter's `enter_sound` value).
const DefaultChapterTransitionSound : String = DrChapterSelect.DEFAULT_ENTER_SOUND
## Kristal Fader fadeOut speed = 0.5 s for Quit (our alpha rate is 1 / seconds).
const QuitFadeSpeed : float = 2.0
## Obscura ChapterTransitionEffect fades out with {speed = 1} = 1 s after the shrink effect.
const ChapterFadeSpeed : float = 1.0
const ChapterTransitionSoundVolume : float = 0.74

## Chapter definitions keyed by chapter number/id (e.g. "1"). Each value dictionary holds:
## - `name`: chapter display name (e.g. "Test Chapter")
## - `image`: chapter icon/avatar as a `Texture2D` resource
## - `scene`: target room scene path
## Optional flags: `unlocked` (default true), `saves` (show save-slot stars, default false).
## Edit this exported dictionary in the inspector, or use set_chapters()/set_chapter_definition().
@export var chapters : Dictionary = {
	"1": {
		"name": "Test Chapter",
		"image": preload("res://assets/dr/sprites/chapters/ch1.png"),
		"scene": DrChapterSelect.DefaultChapterScene,
		"saves": true,
		"enter_sound": DrChapterSelect.DEFAULT_ENTER_SOUND,
	},
}

var chapter_select : DrChapterSelect = null
var settings_menu : SettingsMenu = null
## Active Obscura ChapterTransitionEffect node, exposed for tests/tooling.
var chapter_transition : DrChapterTransition = null
## Optional test hook replacing the actual SceneTree.quit() call after the Quit fade.
var quit_action : Callable = Callable()

## Fade overlay state, exposed for tests.
var fade_alpha : float = 0.0
var fade_target : float = 0.0

var _fade_rect : ColorRect = null
var _background_rect : ColorRect = null
var _fade_speed : float = QuitFadeSpeed
var _after_fade : Callable = Callable()
var _transitioning : bool = false
var _pending_chapter_scene : String = ""
var _pending_chapter_enter_sound : String = ""
var _bgm_started : bool = false


func _ready() -> void:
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
	_pending_chapter_enter_sound = ""
	_create_fade_overlay(boot)
	open_chapter_select()
	_start_bgm()


func _exit_tree() -> void:
	if chapter_select != null and is_instance_valid(chapter_select):
		chapter_select.close()
	chapter_select = null
	if settings_menu != null and is_instance_valid(settings_menu):
		settings_menu.close()
	settings_menu = null
	if chapter_transition != null and is_instance_valid(chapter_transition):
		chapter_transition.queue_free()
	chapter_transition = null
	if _background_rect != null and is_instance_valid(_background_rect):
		_background_rect.queue_free()
	_background_rect = null
	if _fade_rect != null and is_instance_valid(_fade_rect):
		_fade_rect.queue_free()
	_fade_rect = null
	_stop_bgm()


func _create_fade_overlay(boot : GameBootstrap) -> void:
	# Opaque black backdrop stays behind the menu and the shrinking snapshot (the reference map
	# background is black once ChapterSelect is closed).
	_background_rect = ColorRect.new()
	_background_rect.name = "ChapterSelectBackground"
	_background_rect.color = Color.BLACK
	_background_rect.position = Vector2.ZERO
	_background_rect.size = Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight)
	_background_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background_rect.z_index = -100
	_background_rect.z_as_relative = false
	boot.world.ui_layer.add_child(_background_rect)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "ChapterSelectFade"
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade_rect.position = Vector2.ZERO
	_fade_rect.size = Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.z_index = 4096
	_fade_rect.z_as_relative = false
	_fade_rect.visible = false
	boot.world.ui_layer.add_child(_fade_rect)
	fade_alpha = 0.0
	fade_target = 0.0
	_fade_speed = QuitFadeSpeed


func open_chapter_select() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	var panel : DrChapterSelect = DrChapterSelect.open(boot, chapters)
	if panel == null:
		return
	if not panel.quit_requested.is_connected(_on_quit_requested):
		panel.quit_requested.connect(_on_quit_requested)
	if not panel.options_requested.is_connected(_on_options_requested):
		panel.options_requested.connect(_on_options_requested)
	if not panel.chapter_selected.is_connected(_on_chapter_selected):
		panel.chapter_selected.connect(_on_chapter_selected)
	chapter_select = panel


## Replaces the chapter definition dictionary at runtime and updates the open chapter screen.
func set_chapters(definitions : Dictionary) -> void:
	chapters = DrChapterSelect.normalize_chapters(definitions)
	if chapter_select != null and is_instance_valid(chapter_select):
		chapter_select.set_chapters(chapters)


## Sets one chapter definition at runtime (key e.g. "1"); an empty dictionary removes the chapter.
func set_chapter_definition(chapter_key : String, definition : Dictionary) -> void:
	var updated : Dictionary = chapters.duplicate(false)
	if definition.is_empty():
		updated.erase(chapter_key)
	else:
		updated[chapter_key] = definition.duplicate(false)
	set_chapters(updated)


func _process(delta : float) -> void:
	if settings_menu != null:
		if is_instance_valid(settings_menu) and settings_menu.is_open:
			return
		settings_menu = null
		if chapter_select != null and is_instance_valid(chapter_select) and not _transitioning:
			chapter_select.input_enabled = true
			chapter_select.skip_input_frames = 2
	if _fade_rect == null or not is_instance_valid(_fade_rect):
		return
	if is_equal_approx(fade_alpha, fade_target):
		return
	fade_alpha = move_toward(fade_alpha, fade_target, _fade_speed * delta)
	_fade_rect.color = Color(0.0, 0.0, 0.0, fade_alpha)
	_fade_rect.visible = fade_alpha > 0.001
	if is_equal_approx(fade_alpha, fade_target):
		var callback : Callable = _after_fade
		_after_fade = Callable()
		if callback.is_valid():
			callback.call()


func is_fading() -> bool:
	return not is_equal_approx(fade_alpha, fade_target) or _after_fade.is_valid() \
		or _transitioning or (chapter_transition != null and is_instance_valid(chapter_transition))


func _fade_out_then(callback : Callable, speed : float = QuitFadeSpeed) -> void:
	if _transitioning:
		return
	_transitioning = true
	_fade_speed = speed
	fade_target = 1.0
	_after_fade = callback


func _on_quit_requested() -> void:
	if _transitioning:
		return
	if chapter_select != null and is_instance_valid(chapter_select):
		chapter_select.input_enabled = false
	_fade_out_then(func() -> void:
		_close_chapter_select()
		_stop_bgm()
		_quit_game()
	)


## Quits the game after the Quit fade (reference love.event.quit / returnToMenu when no target).
func _quit_game() -> void:
	if quit_action.is_valid():
		quit_action.call()
		return
	var tree : SceneTree = get_tree()
	if tree != null:
		tree.quit()


func _on_options_requested() -> void:
	if _transitioning:
		return
	if chapter_select == null or not is_instance_valid(chapter_select):
		return
	if settings_menu != null and is_instance_valid(settings_menu) and settings_menu.is_open:
		return
	chapter_select.input_enabled = false
	settings_menu = SettingsMenu.open(GameBootstrap.instance)


## Chapter Play: capture the chapter-select frame, close the menu, play Obscura's
## ChapterTransitionEffect (snapshot shrinks/fades over ~1.43 s), then fade to black over 1 s and
## change to the configured chapter scene.
func _on_chapter_selected(scene_path : String) -> void:
	var target_scene : String = scene_path.strip_edges()
	if _transitioning or target_scene.is_empty():
		return
	if chapter_select != null and is_instance_valid(chapter_select):
		_pending_chapter_enter_sound = chapter_select.selected_chapter_enter_sound()
		chapter_select.input_enabled = false
	_transitioning = true
	_pending_chapter_scene = target_scene
	if DisplayServer.get_name().to_lower() == "headless":
		_begin_chapter_transition(null)
		return
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or not _transitioning or chapter_transition != null:
		return
	_begin_chapter_transition(_capture_chapter_snapshot())


func _capture_chapter_snapshot() -> Texture2D:
	if DisplayServer.get_name().to_lower() == "headless":
		return null
	var viewport : Viewport = get_viewport()
	if viewport == null:
		return null
	var viewport_texture : ViewportTexture = viewport.get_texture()
	if viewport_texture == null:
		return null
	var image : Image = viewport_texture.get_image()
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


func _begin_chapter_transition(snapshot : Texture2D) -> void:
	_close_chapter_select()
	_stop_bgm()
	_play_chapter_transition_sound()
	var effect : DrChapterTransition = DrChapterTransition.new()
	effect.texture = snapshot
	if not effect.finished.is_connected(_on_chapter_transition_finished):
		effect.finished.connect(_on_chapter_transition_finished)
	chapter_transition = effect
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.world != null and boot.world.ui_layer != null:
		boot.world.ui_layer.add_child(effect)
	else:
		add_child(effect)


func _play_chapter_transition_sound() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var sound_name : String = _pending_chapter_enter_sound.strip_edges()
	if sound_name.is_empty():
		sound_name = DefaultChapterTransitionSound
	if sound_name.to_lower() == "none" or sound_name.to_lower() == "silent":
		return
	var sound_path : String = _resolve_enter_sound(sound_name)
	if sound_path.is_empty() and sound_name != DefaultChapterTransitionSound:
		sound_path = _resolve_enter_sound(DefaultChapterTransitionSound)
	if not sound_path.is_empty():
		# AudioService plays both logical names (assets/audio) and res:// paths.
		boot.audio.play_sound(sound_path, linear_to_db(ChapterTransitionSoundVolume))


func _resolve_enter_sound(sound_name : String) -> String:
	var value : String = sound_name.strip_edges()
	if value.is_empty():
		return ""
	if value.begins_with("res://"):
		return value if ResourceLoader.exists(value) else ""
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.audio != null and boot.audio.has_sound(value):
		return value
	return DrBattleAssets.sound_path(value)


func _start_bgm() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null or not ResourceLoader.exists(BackgroundMusicPath):
		return
	if boot.audio.is_bgm_playing(0) and boot.audio.get_bgm(0) == BackgroundMusicPath:
		_bgm_started = true
		return
	boot.audio.stop_bgm(0)
	boot.audio.play_bgm(0, BackgroundMusicPath, true)
	_bgm_started = true


func _stop_bgm() -> void:
	if not _bgm_started:
		return
	_bgm_started = false
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	if boot.audio.is_bgm_playing(0) and boot.audio.get_bgm(0) == BackgroundMusicPath:
		boot.audio.stop_bgm(0)


## True while the chapter-select BGM is the active slot-0 track.
func is_bgm_playing() -> bool:
	var boot : GameBootstrap = GameBootstrap.instance
	return _bgm_started and boot != null and boot.audio != null \
		and boot.audio.is_bgm_playing(0) and boot.audio.get_bgm(0) == BackgroundMusicPath


func _on_chapter_transition_finished() -> void:
	chapter_transition = null
	# Obscura: after the effect removes itself, Game.fader:fadeOut(..., {speed = 1}) = 1 s.
	_fade_speed = ChapterFadeSpeed
	fade_target = 1.0
	_after_fade = func() -> void:
		_close_chapter_select()
		var scene_path : String = _pending_chapter_scene
		_pending_chapter_scene = ""
		var boot : GameBootstrap = GameBootstrap.instance
		if boot != null and boot.world != null and not scene_path.is_empty():
			boot.world.change_room(scene_path)


func _close_chapter_select() -> void:
	if chapter_select != null and is_instance_valid(chapter_select):
		chapter_select.close()
		if chapter_select.has_view() and chapter_select._view != null \
				and is_instance_valid(chapter_select._view):
			chapter_select._view.visible = false
	chapter_select = null
