class_name World
extends Node
## Port of objects/world (Create_0, Other_2 - engine startup -, Other_3 - every *Uninit call -,
## Other_4 - room_persistent=false -, Step_0): the persistent object that owns the camera, the fader
## and the closed captions, counts elapsed time and handles the global hotkeys (F2 restart, F4
## fullscreen). GameBootstrap performs Other_2/Other_3; this node owns the per-frame Step_0 work.
## It lives under GameBootstrap so it survives room changes.

## Raised once per elapsed second with the new second count.
signal second_elapsed(seconds : int)

## Raised when an overworld bullet is spawned/removed through World.spawn_bullet/cleanup.
signal bullet_spawned(bullet : WorldBullet)
signal bullet_removed(bullet : WorldBullet)

## Kristal WORLD_LAYERS["bullets"] / ["soul"] above room actors (z=2000+y).
const BULLET_LAYER_NAME : String = "OverworldBulletLayer"
const BULLET_LAYER_Z_INDEX : int = 4000
const SOUL_LAYER_Z_INDEX : int = 3990
## Base 30 Hz reference rate used by overworld bullet fading/invulnerability.
const BulletReferenceHz : float = 30.0
## World battle fade rate (World:update: battle_alpha +/- 0.08 per reference tick).
const BattleFadePerTick : float = 0.08
## Battle fader sits over the room map/floor but under room actors (z=2000+y).
const BATTLE_FADER_Z_INDEX : int = 1000
## Overworld damage popups sit above bullets (4000) / soul (3990), below UI layers.
const DAMAGE_POPUP_Z_INDEX : int = 4050

## Follow camera (reference objects/camera).
var camera : UtCamera = null

## Layer holding GUI-space UI (closed captions, menus).
var ui_layer : CanvasLayer = null

## Full-screen colour wipe (reference objects/fader).
var fader : Fader = null

## Subtitle bar (reference objects/closed_captions).
var captions : ClosedCaptions = null

## Whole seconds elapsed (reference FLAG_STATIC_TIME, incremented once every 61 process frames).
var seconds : float = 0.0

## Port of <c>world._frame_skip</c> (Game_SetFrameSkip / Game_GetFrameSkip): a runtime field, initial 0
## on every world creation, never persisted in settings. F2 / game_restart() starts from 0 again.
var frame_skip : int = 0

## Kristal World.encountering_enemy: true while a ChaserEnemy contact sequence transitions into
## the encounter; other overworld enemies stay idle during it.
var encountering_enemy : bool = false

## The room node currently attached, if any.
var current_room : Node2D = null

## Frozen battle frame captured just before entering room_gameover (consumed by DrGameover).
var game_over_snapshot : Texture2D = null
## True when the triggering battle used the LIGHT world (Kristal Game:isLight()).
var game_over_light : bool = false

## Persistent overlay layer and active bullet list for overworld danmaku.
var bullet_layer : Node2D = null
var bullets : Array[WorldBullet] = []
## Overworld soul marker/collider that follows the player (port of OverworldSoul).
var soul : OverworldSoul = null
## Room-map darkening overlay (World.battle_fader) and hurt-triggered party health strip.
var battle_fader : OverworldBattleFader = null
var health_bar : OverworldHealthBar = null
## World:setBattle state and map battle-area overlap state.
var in_battle : bool = false
var in_battle_area : bool = false
## Fades world bullets/soul in and out while in battle / battle areas (0..1).
var battle_alpha : float = 0.0
## Kristal Game.inv_frames: > -1 means invulnerable (0 is the final invulnerable tick).
var invulnerable_frames : float = -1.0
## Allows tests to drive step_overworld_bullets() manually while World._process is paused.
var combat_auto_update : bool = true

## Persistent Deltarune overworld flow controller (fade-out -> change room -> fade-in).
var overworld : OverworldDirector = null

## Persistent scripted-overworld cutscene runner (WorldCutscene equivalent).
var cutscenes : OverworldCutsceneService = null

## Persistent cutscene debug/preview overlay (F3 toggles markers/actor boxes/action HUD).
var cutscene_debug : CutsceneDebugOverlay = null

## Frames skipped since the last drawn frame (reference <c>_frame_skipped</c>).
var frames_skipped : int:
	get:
		return _frame_skipped

## Whether this frame's drawing is enabled (reference <c>draw_enable_drawevent</c>). The reference
## runs Game_GetFrameSkip(): with N > 0 it disables drawing for N frames after every drawn frame,
## which is how the engine's "frame skip" option speeds up animations without touching logic.
var draw_enabled : bool = true

var _accumulator : float = 0.0
var _initialised : bool = false
var _frame_skipped : int = 0
# The reference keeps the overworld room alive across an encounter with room_persistent=true
# (Encounter_Start) and returns to that same instance (Battle_End / room_goto). Godot replaces
# CurrentScene when entering battle, so the port detaches the whole RoomHost from the tree and
# reattaches it on return instead of rebuilding it from the manifest.
var _preserved_room : MapRoom = null
var _preserved_room_scene_path : String = ""
var _restore_pending : bool = false


func init() -> void:
	if _initialised:
		return

	camera = UtCamera.new()
	camera.name = "Camera"
	add_child(camera)

	ui_layer = CanvasLayer.new()
	ui_layer.name = "UiLayer"
	ui_layer.layer = 100
	add_child(ui_layer)

	captions = ClosedCaptions.new()
	captions.name = "ClosedCaptions"
	ui_layer.add_child(captions)

	fader = Fader.new()
	fader.name = "Fader"
	add_child(fader)

	overworld = OverworldDirector.new()
	overworld.name = "OverworldDirector"
	add_child(overworld)

	cutscenes = OverworldCutsceneService.new()
	cutscenes.name = "OverworldCutsceneService"
	add_child(cutscenes)

	cutscene_debug = CutsceneDebugOverlay.new()
	cutscene_debug.name = "CutsceneDebugOverlay"
	add_child(cutscene_debug)
	if "--cutscene-debug" in OS.get_cmdline_args() or "--cutscene-debug" in OS.get_cmdline_user_args():
		cutscene_debug.set_enabled(true)

	_ensure_combat_nodes()

	# Encounter_Start cannot change rooms by itself in a scene-based engine: the service raises the
	# request and the persistent world performs it, which also keeps the return scene intact.
	var encounters : EncounterService = null
	if GameBootstrap.instance != null:
		encounters = GameBootstrap.instance.encounters
	if encounters != null:
		encounters.battle_requested.connect(_on_battle_requested)

	_initialised = true


func _on_battle_requested(_encounter_id : int, _return_scene : String, _pause_bgm : bool) -> void:
	# Kristal enters the battle directly after the contact sequence; defer the scene work to an
	# idle callback like change_room does.
	call_deferred("_enter_battle_scene")


## port of Encounter_Start's room_goto(room_battle) with room_persistent=true: the current overworld
## RoomHost is detached from the tree (kept alive with all instance state and signal wiring) and
## restored by _restore_preserved_room when Battle_End goes back to that scene path.
func _enter_battle_scene() -> void:
	var tree : SceneTree = get_tree()
	var room : MapRoom = tree.current_scene as MapRoom
	var snapshot : Texture2D = null
	# Non-headless capture waits for the current frame to be drawn with the party hidden, then
	# immediately switches to the battle scene in the same frame boundary.
	if room != null and is_instance_valid(room) and DisplayServer.get_name() != "headless":
		snapshot = await _capture_battle_world_snapshot(room)
	if not is_inside_tree() or not is_instance_valid(room):
		return
	if tree.current_scene != room:
		return
	if GameBootstrap.instance != null and GameBootstrap.instance.encounters != null \
			and GameBootstrap.instance.encounters.pending_battle_entry_enabled:
		GameBootstrap.instance.encounters.pending_battle_entry_snapshot = snapshot
	if room != null and is_instance_valid(room) and not room.scene_file_path.is_empty():
		_release_preserved_room()
		_preserved_room = room
		_preserved_room_scene_path = room.scene_file_path
		tree.current_scene = null
		var parent : Node = room.get_parent()
		if parent != null:
			parent.remove_child(room)
	else:
		_release_preserved_room()

	tree.change_scene_to_file(EncounterService.BattleScenePath)


## Captures a frozen frame of the overworld (with the battle party and enemy hidden) so Battle can
## display it under DrBattleBackground during TRANSITION. The frozen frame is the same 640x480
## camera view the player saw; headless runs skip the capture and fall back to the opaque room
## background.
func _capture_battle_world_snapshot(room : MapRoom) -> Texture2D:
	if room == null or not is_instance_valid(room):
		return null
	if DisplayServer.get_name() == "headless":
		return null
	var viewport : Viewport = get_viewport()
	if viewport == null:
		return null
	var hidden : Array[CanvasItem] = []
	var player : CanvasItem = Char.find_player() as CanvasItem
	if player != null and is_instance_valid(player) and player.visible:
		player.visible = false
		hidden.append(player)
	if room.has_method("get_party_followers"):
		var followers_value : Variant = room.call("get_party_followers")
		if followers_value is Array:
			for follower_value : Variant in followers_value as Array:
				var follower : CanvasItem = follower_value as CanvasItem
				if follower != null and is_instance_valid(follower) and follower.visible:
					follower.visible = false
					hidden.append(follower)
	await RenderingServer.frame_post_draw
	var image : Image = null
	if is_inside_tree():
		var viewport_texture : ViewportTexture = viewport.get_texture()
		if viewport_texture != null:
			image = viewport_texture.get_image()
	for node : CanvasItem in hidden:
		if node != null and is_instance_valid(node):
			node.visible = true
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


## Drops a preserved room (leaving it for any other scene, game restart or shutdown).
func _release_preserved_room() -> void:
	var room : MapRoom = _preserved_room
	_preserved_room = null
	_preserved_room_scene_path = ""
	_restore_pending = false
	if room == null or not is_instance_valid(room):
		return

	if room.is_inside_tree():
		room.queue_free()
	else:
		room.free()


## Reattaches the detached overworld room for room_goto(room_persistent room): the battle scene is
## removed, the preserved RoomHost becomes current_scene again with its instance state intact, and the
## camera / save room name are rebuilt the way RoomHost._ready did on first entry.
func _restore_preserved_room(scene_path : String) -> void:
	var tree : SceneTree = get_tree()
	var room : MapRoom = _preserved_room
	var preserved_path : String = _preserved_room_scene_path
	_preserved_room = null
	_preserved_room_scene_path = ""
	_restore_pending = false

	if room == null or not is_instance_valid(room) or preserved_path != scene_path:
		if room != null and is_instance_valid(room):
			if room.is_inside_tree():
				room.queue_free()
			else:
				room.free()
		tree.change_scene_to_file(scene_path)
		return

	var battle_scene : Node = tree.current_scene
	if battle_scene != null and battle_scene != room:
		tree.current_scene = null
		var battle_parent : Node = battle_scene.get_parent()
		if battle_parent != null:
			battle_parent.remove_child(battle_scene)
		battle_scene.queue_free()

	var old_parent : Node = room.get_parent()
	if old_parent != null:
		old_parent.remove_child(room)
	tree.root.add_child(room)
	tree.current_scene = room
	attach_room(room, room.find_follow_target())
	if GameBootstrap.instance != null and GameBootstrap.instance.save != null:
		GameBootstrap.instance.save.set_current_room_name(room.room_name)

	# RoomHost._ready does not run again on a node that was only detached: re-apply the camera
	# setup from char_player.Alarm_0 and hint_half_size.Alarm_0 when they had already fired.
	var follow : Node2D = room.find_follow_target()
	if follow is CharPlayer:
		var character : CharPlayer = follow as CharPlayer
		# Consume the battle-return placement flags written by EncounterService.request_battle, then
		# rebuild the 2x follow camera on the restored player.
		character._try_restore_battle_return()
		# The enemy contact sequence locks the player; battle entry switches away immediately, so
		# hand movement back when the preserved overworld room returns.
		character.moveable_encounter = true
		character.restore_camera()

	for child : Node in _find_descendants(room):
		if child is HintHalfSize and (child as HintHalfSize).applied():
			(child as HintHalfSize).apply()


func _find_descendants(root : Node) -> Array[Node]:
	# Equivalent of FindChildren("*", "", true, false): every descendant, owned or not.
	var result : Array[Node] = []
	var stack : Array[Node] = []
	for child : Node in root.get_children():
		stack.append(child)
	while not stack.is_empty():
		var node : Node = stack.pop_back()
		result.append(node)
		for child : Node in node.get_children():
			stack.append(child)
	return result


func reset() -> void:
	_accumulator = 0.0
	sync_seconds()
	if camera != null:
		camera.reset()
	if overworld != null:
		overworld.reset()
	if cutscenes != null:
		cutscenes.reset()
	_release_preserved_room()
	clear_bullets()
	clear_overworld_popups()
	_clear_health_bar()
	in_battle = false
	in_battle_area = false
	battle_alpha = 0.0
	invulnerable_frames = -1.0
	_reset_battle_visuals()
	# F2 re-runs Create_0 / Other_0 of the persistent objects: world._frame_skip, _frame_skipped,
	# draw_enable_drawevent(true) and fader.color / alpha go back to their creation values.
	frame_skip = 0
	_frame_skipped = 0
	encountering_enemy = false
	game_over_snapshot = null
	game_over_light = false
	draw_enabled = true
	RenderingServer.render_loop_enabled = true
	fader.color = Color.BLACK
	fader.alpha = 0.0
	captions.clear()
	# game_restart() (F2) rebuilds the whole game: UI screens (ui_menu, ui_dialog, ui_box,
	# ui_save, the dialog presenter, legacy UI overlays) live under the
	# persistent UiLayer in this port, so they must be destroyed here or they survive the
	# restart and stay drawn over the first room. ClosedCaptions is a persistent World child and
	# is only cleared.
	if ui_layer != null:
		for child : Node in ui_layer.get_children():
			if child == captions:
				continue
			ui_layer.remove_child(child)
			child.free()
	current_room = null


## Reads FLAG_STATIC_TIME back from the static general zone. The zone is the single source of truth
## (objects/world/Step_0.gml keeps the counter there, objects/menu/Alarm_0.gml clears the zone on a
## new game and Storage_LoadGame overwrites it on load), so call this after either of those.
func sync_seconds() -> void:
	if GameBootstrap.instance != null and GameBootstrap.instance.save != null:
		seconds = float(GameBootstrap.instance.save.static_general.get_int(Flags.StaticTime, 0))
	else:
		seconds = 0.0


func uninit() -> void:
	if cutscenes != null:
		cutscenes.reset()
	_release_preserved_room()
	_initialised = false


## Makes the camera follow the room and clamps it to the room rectangle.
func attach_room(room : Node2D, follow : Node2D = null) -> void:
	# Old-room bullets/popups/HUD must not leak into a newly loaded/restored room.
	clear_bullets()
	clear_overworld_popups()
	_clear_health_bar()
	in_battle = false
	in_battle_area = false
	battle_alpha = 0.0
	invulnerable_frames = -1.0
	_reset_battle_visuals()
	if soul != null and is_instance_valid(soul):
		soul.alpha = 0.0
		soul.visible = false
	# objects/camera/Other_4.gml (Room Start) calls event_user(0), which resets the camera
	# (width 640, height 480, scale 1, angle 0, target noone, room limit on, shake cleared)
	# before enabling the view. Without this reset the 2x scale set by hint_half_size /
	# char_player in the previous room leaked into rooms without either object (battle,
	# gameover, shop, settings), rendering the next room zoomed 2x and cropped.
	camera.reset()
	current_room = room
	camera.room_size = RoomExtensions.size(room)

	if follow != null:
		camera.target = follow
	else:
		# No follow target: the view stays fixed on the room centre (reference rooms are 640x480).
		camera.target = null
		camera.set_centre(RoomExtensions.size(room) / 2.0)

	camera.enabled = true
	camera.make_current()
	# Room-start camera reset/placement must be visible on the very first rendered frame (battle
	# entry no longer hides it behind an opaque fade-in).
	camera.snap_to_target()


## Changes room by scene path (reference room_goto).
func change_room(scene_path : String) -> void:
	# Battle_End returns to the persisted overworld RoomHost instance rather than reloading it.
	if _preserved_room != null and is_instance_valid(_preserved_room) \
			and _preserved_room_scene_path == scene_path:
		if _restore_pending:
			return
		_restore_pending = true
		call_deferred("_restore_preserved_room", scene_path)
		return

	_release_preserved_room()
	get_tree().call_deferred("change_scene_to_file", scene_path)


func _process(delta : float) -> void:
	if combat_auto_update:
		step_overworld_bullets(delta)
	# objects/world/Step_0.gml:4-11 - if(_time >= 60){ tick; _time = 0 } else { _time += 1 }.
	# _time starts at 0, so with 60 frames per second the first tick is on frame 61 and every
	# following one 61 frames later (~1.64% slower than a real second). Count frames, not seconds.
	if _accumulator >= 60.0 - 1e-6:
		_accumulator = 0.0
		_tick_second()
		second_elapsed.emit(int(seconds))
	else:
		_accumulator += delta * GameConstants.FramesPerSecond

	_update_frame_skip()


## Port of the time block of objects/world/Step_0.gml: once every 61 frames (the counter goes 0..60) read FLAG_STATIC_TIME from
## the static general zone, add one and write it back. The zone stores seconds, which is what
## ui_save/menu format as floor(time/60) : time % 60.
func _tick_second() -> void:
	if GameBootstrap.instance == null or GameBootstrap.instance.save == null:
		seconds += 1.0
		return

	var zone : SaveZone = GameBootstrap.instance.save.static_general
	if zone == null:
		seconds += 1.0
		return

	var time : int = zone.get_int(Flags.StaticTime, 0) + 1
	zone.set_value(Flags.StaticTime, time)
	seconds = float(time)


## Port of the frame-skip block of objects/world/Step_0.gml.
func _update_frame_skip() -> void:
	var skip : int = frame_skip
	if skip > 0:
		if _frame_skipped >= skip:
			draw_enabled = true
			_frame_skipped = 0
		else:
			_frame_skipped += 1
			draw_enabled = false
	else:
		draw_enabled = true

	# Godot's equivalent of draw_enable_drawevent: freeze rendering while logic keeps running.
	if RenderingServer.render_loop_enabled != draw_enabled:
		RenderingServer.render_loop_enabled = draw_enabled


func _unhandled_input(event : InputEvent) -> void:
	var key : InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_F2:
			# Step_0.gml: keyboard_check_pressed(vk_f2) -> game_restart().
			if GameBootstrap.instance != null:
				GameBootstrap.instance.restart()
		KEY_F3:
			# Toggle the cutscene debug/preview overlay (markers, actor boxes, action HUD).
			if GameBootstrap.instance != null and GameBootstrap.instance.world != null \
					and GameBootstrap.instance.world.cutscene_debug != null:
				GameBootstrap.instance.world.cutscene_debug.toggle()
		KEY_F4:
			# Step_0.gml: F4 toggles fullscreen only without alt/control/shift held.
			if key.alt_pressed or key.ctrl_pressed or key.shift_pressed:
				return
			if GameBootstrap.instance != null and GameBootstrap.instance.settings != null:
				# F4 toggles the persisted global Fullscreen setting (Kristal.toggleFullscreen).
				GameBootstrap.instance.settings.toggle_fullscreen()
				return
			var window : Window = get_window()
			window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


# ---------------------------------------------------------------------------------------
# Overworld danmaku: WorldBullet / OverworldSoul / battle areas
# ---------------------------------------------------------------------------------------

func _ensure_combat_nodes() -> void:
	if battle_fader == null or not is_instance_valid(battle_fader):
		battle_fader = OverworldBattleFader.new()
		battle_fader.name = "BattleFader"
		battle_fader.world = self
		battle_fader.z_index = BATTLE_FADER_Z_INDEX
		battle_fader.z_as_relative = false
		add_child(battle_fader)
	if bullet_layer == null or not is_instance_valid(bullet_layer):
		bullet_layer = Node2D.new()
		bullet_layer.name = BULLET_LAYER_NAME
		bullet_layer.z_index = BULLET_LAYER_Z_INDEX
		bullet_layer.z_as_relative = false
		add_child(bullet_layer)
	if soul == null or not is_instance_valid(soul):
		soul = OverworldSoul.new()
		soul.name = "OverworldSoul"
		soul.world = self
		soul.z_index = SOUL_LAYER_Z_INDEX
		soul.z_as_relative = false
		add_child(soul)


func get_player() -> CharPlayer:
	return Char.find_player() as CharPlayer


func get_player_soul_position() -> Vector2:
	var player : CharPlayer = get_player()
	return player.get_soul_position() if player != null else Vector2.ZERO


func get_bullet_bounds() -> Rect2:
	var size : Vector2 = Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight)
	if current_room != null and is_instance_valid(current_room):
		size = RoomExtensions.size(current_room)
	return Rect2(Vector2.ZERO, size)


## True when [param bullet] is outside the current room bounds grown by [param margin].
func is_bullet_offscreen(bullet : WorldBullet, margin : float = WorldBullet.DefaultOffscreenMargin) -> bool:
	if bullet == null or not is_instance_valid(bullet):
		return true
	return not get_bullet_bounds().grow(margin).has_point(bullet.position)


## Spawns an overworld bullet. [param source] may be a WorldBullet instance, a Texture2D, an
## array of frames, or a texture id under assets/dr/sprites/bullets (default "smallbullet").
## Positions and velocities are in world pixels (use `kristal_speed` in options for Kristal units).
func spawn_bullet(source : Variant = null, x : float = 0.0, y : float = 0.0,
		options : Dictionary = {}) -> WorldBullet:
	_ensure_combat_nodes()
	var bullet : WorldBullet = null
	var existing : bool = source is WorldBullet
	if existing:
		bullet = source as WorldBullet
		if bullets.has(bullet):
			if not options.is_empty():
				bullet.apply_options(options)
			return bullet
	else:
		bullet = WorldBullet.new()
		if source == null:
			bullet.set_texture(options.get("texture", WorldBullet.DefaultTextureName))
		else:
			bullet.set_texture(source)
		bullet.position = Vector2(x, y)
	bullet.apply_options(options)
	bullet.world = self
	bullets.append(bullet)
	if bullet.get_parent() == null:
		bullet_layer.add_child(bullet)
	if not bullet.finished:
		bullet_spawned.emit(bullet)
	return bullet


func unregister_bullet(bullet : WorldBullet) -> void:
	if bullet == null:
		return
	if bullets.has(bullet):
		bullets.erase(bullet)
		bullet_removed.emit(bullet)


## Removes every active overworld bullet (room change / reset / world:setBattle cleanup).
func clear_bullets() -> void:
	var snapshot : Array[WorldBullet] = bullets.duplicate()
	bullets.clear()
	for bullet : WorldBullet in snapshot:
		if bullet == null or not is_instance_valid(bullet):
			continue
		bullet.finished = true
		bullet.active = false
		var parent : Node = bullet.get_parent()
		if parent != null:
			parent.remove_child(bullet)
		bullet.queue_free()
		bullet_removed.emit(bullet)
	if bullet_layer != null and is_instance_valid(bullet_layer):
		for child : Node in bullet_layer.get_children():
			if child is WorldBullet:
				bullet_layer.remove_child(child)
				child.queue_free()


func get_bullet_count() -> int:
	var count : int = 0
	for bullet : WorldBullet in bullets:
		if bullet != null and is_instance_valid(bullet) and not bullet.finished:
			count += 1
	return count


func _get_party_followers() -> Array[PartyFollower]:
	var followers : Array[PartyFollower] = []
	if current_room != null and is_instance_valid(current_room) \
			and current_room.has_method("get_party_followers"):
		return current_room.call("get_party_followers") as Array[PartyFollower]
	if not is_inside_tree():
		return followers
	for node : Node in get_tree().get_nodes_in_group(PartyFollower.FollowerGroupName):
		if node is PartyFollower and is_instance_valid(node):
			followers.append(node as PartyFollower)
	return followers


func _update_battle_visuals(delta : float) -> void:
	if battle_fader != null and is_instance_valid(battle_fader):
		battle_fader.queue_redraw()
	var half_alpha : float = battle_alpha * 0.52
	var follower_shade : float = clampf(1.0 - half_alpha, 0.0, 1.0)
	for follower : PartyFollower in _get_party_followers():
		if follower != null and is_instance_valid(follower):
			follower.set_overworld_shade(follower_shade)
	var player : CharPlayer = get_player()
	if player != null and is_instance_valid(player):
		player.step_battle_visual(delta, in_battle or in_battle_area)


func _reset_battle_visuals() -> void:
	if battle_fader != null and is_instance_valid(battle_fader):
		battle_fader.queue_redraw()
	for follower : PartyFollower in _get_party_followers():
		if follower != null and is_instance_valid(follower):
			follower.set_overworld_shade(1.0)
	var player : CharPlayer = get_player()
	if player != null and is_instance_valid(player):
		player.reset_battle_visual()


## Removes all overworld floating damage popups (room change / reset / tests).
func clear_overworld_popups() -> void:
	for child : Node in get_children():
		if child is DrBattleDamageNumber:
			remove_child(child)
			child.queue_free()


## Shows the persistent dark-world party health strip (Kristal World:showHealthBars).
func show_health_bars() -> void:
	if not is_inside_tree():
		return
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.party != null \
			and boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT:
		return
	if health_bar != null and is_instance_valid(health_bar):
		health_bar.transition_in()
		return
	if ui_layer == null or not is_instance_valid(ui_layer):
		return
	health_bar = OverworldHealthBar.new()
	health_bar.name = "OverworldHealthBar"
	health_bar.world = self
	ui_layer.add_child(health_bar)


## Hides the persistent health strip (Kristal World:hideHealthBars).
func hide_health_bars() -> void:
	if health_bar != null and is_instance_valid(health_bar):
		health_bar.transition_out()


func _clear_health_bar() -> void:
	if health_bar != null and is_instance_valid(health_bar):
		if health_bar.get_parent() != null:
			health_bar.get_parent().remove_child(health_bar)
		health_bar.queue_free()
	health_bar = null


## Spawns a floating overworld damage number above [param character] (Kristal
## Character:statusMessage -> DamageNumber in world coordinates, half-scaled for the 2x camera).
func spawn_overworld_damage_popup(character : Char, amount : int) -> DrBattleDamageNumber:
	if character == null or not is_instance_valid(character) or amount <= 0:
		return null
	var popup : DrBattleDamageNumber = DrBattleDamageNumber.new()
	popup.name = "OverworldDamagePopup"
	popup.setup("damage", amount, Color.WHITE, 2.0)
	popup.motion_scale = OverworldRules.KristalToWorldSpeed
	popup.layer_z = DAMAGE_POPUP_Z_INDEX
	popup.max_x = 100000.0
	popup.scale = Vector2(OverworldRules.KristalToWorldSpeed, OverworldRules.KristalToWorldSpeed)
	var body_size : Vector2 = character.sprite_size()
	popup.position = character.global_position + Vector2(-body_size.x * 0.5, -10.0)
	add_child(popup)
	return popup


func _spawn_damage_popups_for_party_member(actor_id : StringName, amount : int) -> void:
	if amount <= 0 or not is_inside_tree():
		return
	var seen : Array[Char] = []
	var nodes : Array[Node] = []
	nodes.append_array(get_tree().get_nodes_in_group(Char.GroupName))
	nodes.append_array(get_tree().get_nodes_in_group(PartyFollower.FollowerGroupName))
	for node : Node in nodes:
		if not (node is Char) or not is_instance_valid(node):
			continue
		var character : Char = node as Char
		if seen.has(character):
			continue
		seen.append(character)
		if String(character.actor_id) != String(actor_id):
			continue
		if not character.is_visible_in_tree() or character.modulate.a <= 0.0:
			continue
		spawn_overworld_damage_popup(character, amount)


func _pattern_source(source : Variant, options : Dictionary) -> Variant:
	if source != null:
		return source
	if options.has("texture"):
		return options.get("texture")
	return WorldBullet.DefaultTextureName


## Spawns [param count] bullets evenly around a circle at [param speed] world px/s.
func spawn_bullet_ring(center : Vector2, count : int, speed : float, options : Dictionary = {},
		start_angle : float = 0.0, source : Variant = null) -> Array[WorldBullet]:
	var result : Array[WorldBullet] = []
	var total : int = maxi(1, count)
	var bullet_source : Variant = _pattern_source(source, options)
	for i : int in range(total):
		var angle : float = start_angle + TAU * float(i) / float(total)
		var spawn_options : Dictionary = options.duplicate(true)
		spawn_options["velocity"] = Vector2(cos(angle), sin(angle)) * speed
		var bullet : WorldBullet = spawn_bullet(bullet_source, center.x, center.y, spawn_options)
		if bullet != null:
			result.append(bullet)
	return result


## Spawns [param count] bullets in a fan around [param center_angle] with total [param spread] rad.
func spawn_bullet_fan(center : Vector2, count : int, speed : float, center_angle : float,
		spread : float, options : Dictionary = {}, source : Variant = null) -> Array[WorldBullet]:
	var result : Array[WorldBullet] = []
	var total : int = maxi(1, count)
	var bullet_source : Variant = _pattern_source(source, options)
	for i : int in range(total):
		var t : float = 0.0 if total == 1 else float(i) / float(total - 1) - 0.5
		var angle : float = center_angle + t * spread
		var spawn_options : Dictionary = options.duplicate(true)
		spawn_options["velocity"] = Vector2(cos(angle), sin(angle)) * speed
		var bullet : WorldBullet = spawn_bullet(bullet_source, center.x, center.y, spawn_options)
		if bullet != null:
			result.append(bullet)
	return result


## Spawns one bullet from [param origin] aimed at a Vector2 / Node2D / null target.
func spawn_bullet_aimed(origin : Vector2, target : Variant, speed : float,
		options : Dictionary = {}, source : Variant = null) -> WorldBullet:
	var target_position : Vector2 = origin + Vector2.RIGHT
	if target is Vector2:
		target_position = target as Vector2
	elif target is Node2D and is_instance_valid(target as Node2D):
		target_position = (target as Node2D).global_position
	var direction : Vector2 = target_position - origin
	var angle : float = direction.angle() if direction.length_squared() > 0.000001 else 0.0
	var spawn_options : Dictionary = options.duplicate(true)
	spawn_options["velocity"] = Vector2(cos(angle), sin(angle)) * speed
	return spawn_bullet(_pattern_source(source, options), origin.x, origin.y, spawn_options)


## Spawns [param count] downward rain bullets across [param span] around [param origin].
func spawn_bullet_rain(origin : Vector2, span : float, count : int, speed : float,
		tilt_radians : float = deg_to_rad(15.0), options : Dictionary = {},
		source : Variant = null) -> Array[WorldBullet]:
	var result : Array[WorldBullet] = []
	var total : int = maxi(1, count)
	var bullet_source : Variant = _pattern_source(source, options)
	for _i : int in range(total):
		var x : float = origin.x + randf_range(-span * 0.5, span * 0.5)
		var angle : float = PI * 0.5 + randf_range(-tilt_radians, tilt_radians)
		var spawn_options : Dictionary = options.duplicate(true)
		spawn_options["velocity"] = Vector2(cos(angle), sin(angle)) * speed
		var bullet : WorldBullet = spawn_bullet(bullet_source, x, origin.y, spawn_options)
		if bullet != null:
			result.append(bullet)
	return result


func set_battle(value : bool) -> void:
	in_battle = value


## Kristal World:inBattle(): in a world battle or inside a battle area.
func in_battle_state() -> bool:
	return in_battle or in_battle_area


## Kristal World:shouldBulletsHurt(): bullets only collide/damage inside battle / battle areas.
func should_bullets_hurt() -> bool:
	return in_battle or in_battle_area


func has_invulnerability() -> bool:
	return invulnerable_frames > -1.0


func set_invulnerability_frames(frames : float) -> void:
	invulnerable_frames = maxf(frames, -1.0)


func reset_invulnerability() -> void:
	invulnerable_frames = -1.0


func _update_battle_area() -> void:
	var found : bool = false
	var player : CharPlayer = get_player()
	if player != null and is_inside_tree():
		var body : Rect2 = player.get_world_body_rect()
		for node : Node in get_tree().get_nodes_in_group(OverworldBattleArea.GroupName):
			if not (node is OverworldBattleArea):
				continue
			var area : OverworldBattleArea = node as OverworldBattleArea
			if area.active and area.is_inside_tree() and area.get_world_rect().intersects(body):
				found = true
				break
	in_battle_area = found


## Damages the overworld party. [param target] may be null/"ALL" (whole party), an actor order
## index, an actor id, or a base id. Mirrors Kristal World:hurtParty (each hit clamps a member to
## at least 1 HP; returns true when the damage would knock out all targeted members).
func hurt_party(amount : int, target : Variant = null) -> bool:
	if amount <= 0 or DebugService.damage_blocked():
		return false
	DrBattleAssets.play_fx_sound("hurt")
	if camera != null:
		camera.shake(4.0, 4.0)
	show_health_bars()
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return false
	var any_killed : bool = false
	var any_alive : bool = false
	var any_target : bool = false
	if boot.party != null and boot.dark_inventory != null:
		var actor_ids : Array[StringName] = boot.party.get_party_ids()
		for index : int in range(actor_ids.size()):
			var actor_id : StringName = actor_ids[index]
			var base_id : String = DarkInventoryService.base_id_for_actor(actor_id)
			if not _target_matches_party_member(target, actor_id, base_id, index):
				continue
			if not DarkInventoryService.BaseStats.has(base_id):
				continue
			any_target = true
			var current : int = boot.dark_inventory.get_party_hp(base_id)
			var next_hp : int = current - amount
			if next_hp <= 0:
				next_hp = 1
				any_killed = true
			else:
				any_alive = true
			boot.dark_inventory.set_party_hp(base_id, next_hp)
			var dealt_amount : int = current - next_hp
			if dealt_amount > 0:
				_spawn_damage_popups_for_party_member(actor_id, dealt_amount)
			if base_id == "kris" and boot.player != null and boot.player.hp > 0:
				boot.player.hp = maxi(1, boot.player.hp - amount)
	elif boot.player != null and boot.player.hp > 0:
		any_target = true
		var old_player_hp : int = boot.player.hp
		var next_player_hp : int = boot.player.hp - amount
		if next_player_hp <= 0:
			next_player_hp = 1
			any_killed = true
		else:
			any_alive = true
		boot.player.hp = next_player_hp
		var dealt_player : int = old_player_hp - next_player_hp
		if dealt_player > 0 and boot.party != null:
			_spawn_damage_popups_for_party_member(boot.party.get_leader_id(), dealt_player)
	if any_target and _is_all_target(target):
		return any_killed and not any_alive
	return any_killed


static func _is_all_target(target : Variant) -> bool:
	return target == null or target == "ALL" or String(target).to_upper() == "ALL"


static func _target_matches_party_member(target : Variant, actor_id : StringName,
		base_id : String, index : int) -> bool:
	if _is_all_target(target):
		return true
	if target is int:
		return int(target) == index
	if target is float:
		return int(target) == index
	var text : String = String(target)
	return text == String(actor_id) or text == base_id or text == str(index)


## Advances battle-area detection, battle fade, invulnerability, soul position and bullets.
func step_overworld_bullets(delta : float) -> void:
	if delta <= 0.0:
		return
	_ensure_combat_nodes()
	_update_battle_area()
	var target_alpha : float = 1.0 if in_battle or in_battle_area else 0.0
	battle_alpha = move_toward(battle_alpha, target_alpha, BattleFadePerTick * delta * BulletReferenceHz)
	if should_bullets_hurt() and invulnerable_frames > -1.0:
		invulnerable_frames = maxf(-1.0, invulnerable_frames - delta * BulletReferenceHz)
	_update_battle_visuals(delta)
	if soul != null and is_instance_valid(soul):
		soul.step(delta)
	var snapshot : Array[WorldBullet] = bullets.duplicate()
	for bullet_value : WorldBullet in snapshot:
		var bullet : WorldBullet = bullet_value
		if bullet == null or not is_instance_valid(bullet) or bullet.finished or not bullet.active:
			continue
		bullet.step(delta)
		if bullet.finished or not is_instance_valid(bullet):
			continue
		if soul != null and is_instance_valid(soul) and should_bullets_hurt() \
				and bullet.meets_circle(soul.get_center(), soul.radius):
			soul.on_collide(bullet)


## Small helpers shared by the room nodes (C# extension methods on Node2D).
class RoomExtensions:
	## Reference room size; every room in the project is 640x480 unless it overrides it (the
	## "room_size" meta).
	static func size(room : Node2D) -> Vector2:
		if room.has_meta("room_size"):
			return room.get_meta("room_size") as Vector2
		return Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight)
