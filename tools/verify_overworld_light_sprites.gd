extends SceneTree
## Headless check for light-world character sprites: actor definition mapping and live switching
## of the player, party followers and NPCs when the overworld world mode is LIGHT / DARK.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_light_sprites.gd

const ROOM_AREA0 : String = "res://src/game/rooms/room_area_0.tscn"
const DIRECTIONS : Array[String] = ["walk_down", "walk_up", "walk_left", "walk_right"]

var _boot : GameBootstrap = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _npc : NpcEvent = null

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null:
		printerr("[verify_overworld_light_sprites] GameBootstrap not initialised")
		quit(1)
		return
	await _ticks(2)

	_check_actor_definitions()
	await _check_runtime_switching()
	await _check_room_area0_uses_light_sprites()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_overworld_light_sprites] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_light_sprites] FAIL: " + failure)
	print("[verify_overworld_light_sprites] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _frame_file(sprite : AnimatedSprite2D) -> String:
	if sprite == null or sprite.sprite_frames == null:
		return ""
	if not sprite.sprite_frames.has_animation(sprite.animation):
		return ""
	var count : int = sprite.sprite_frames.get_frame_count(sprite.animation)
	if count <= 0:
		return ""
	var frame : int = posmod(sprite.frame, count)
	var texture : Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, frame)
	return texture.resource_path if texture != null else ""


func _check_actor_def(actor_id : StringName, expected_id : StringName, sprite_part : String,
		body : Vector2, hitbox_offset : Vector2, hitbox_size : Vector2) -> void:
	var actor_def : OverworldActorDef = OverworldActors.get_def(actor_id)
	_check(actor_def != null, "%s definition should be registered" % actor_id)
	if actor_def == null:
		return
	_check(actor_def.id == expected_id and actor_def.display_name != "",
		"%s should have id/display name (got id=%s)" % [actor_id, actor_def.id])
	_check(actor_def.walk_frames != null, "%s should have walk_frames" % actor_id)
	if actor_def.walk_frames != null:
		for animation : String in DIRECTIONS:
			_check(actor_def.walk_frames.has_animation(StringName(animation)),
				"%s should have animation %s" % [actor_id, animation])
			if actor_def.walk_frames.has_animation(StringName(animation)):
				_check(actor_def.walk_frames.get_frame_count(StringName(animation)) == 4,
					"%s/%s should have 4 frames" % [actor_id, animation])
				var frame0 : Texture2D = actor_def.walk_frames.get_frame_texture(StringName(animation), 0)
				var suffix : String = "%s_1.png" % animation.trim_prefix("walk_")
				_check(frame0 != null and frame0.resource_path.contains("/party/%s/" % sprite_part)
					and frame0.resource_path.ends_with(suffix),
					"%s/%s frame 0 should come from party/%s (%s)" % [actor_id, animation, sprite_part,
						frame0.resource_path if frame0 != null else "<none>"])
	_check(actor_def.body_size == body, "%s body_size mismatch (got %s)" % [actor_id, actor_def.body_size])
	_check(actor_def.hitbox_offset == hitbox_offset and actor_def.hitbox_size == hitbox_size,
		"%s hitbox mismatch (got %s / %s)" % [actor_id, actor_def.hitbox_offset, actor_def.hitbox_size])


func _check_actor_definitions() -> void:
	_check_actor_def(OverworldActors.KRIS_DARK, OverworldActors.KRIS_DARK, "kris/dark",
		Vector2(19, 37), Vector2(0, 25), Vector2(19, 14))
	_check_actor_def(OverworldActors.SUSIE_DARK, OverworldActors.SUSIE_DARK, "susie/dark",
		Vector2(25, 43), Vector2(3, 31), Vector2(19, 14))
	_check_actor_def(OverworldActors.RALSEI_DARK, OverworldActors.RALSEI_DARK, "ralsei/dark",
		Vector2(21, 40), Vector2(1, 28), Vector2(19, 14))
	_check_actor_def(OverworldActors.RALSEI_DARK_CH1, OverworldActors.RALSEI_DARK_CH1, "ralsei/dark_ch1",
		Vector2(23, 43), Vector2(2, 31), Vector2(19, 14))

	# Light-world definitions: Kristal base light walks (Kris/Susie/Noelle) + MagicalGlassRedux Frisk.
	_check_actor_def(OverworldActors.KRIS_LIGHT, OverworldActors.KRIS_LIGHT, "kris/light",
		Vector2(19, 37), Vector2(0, 25), Vector2(19, 14))
	_check_actor_def(OverworldActors.SUSIE_LIGHT, OverworldActors.SUSIE_LIGHT, "susie/light",
		Vector2(25, 43), Vector2(3, 30), Vector2(19, 14))
	_check_actor_def(OverworldActors.NOELLE_LIGHT, OverworldActors.NOELLE_LIGHT, "noelle/light",
		Vector2(23, 46), Vector2(2, 33), Vector2(19, 14))
	_check_actor_def(OverworldActors.FRISK_LIGHT, OverworldActors.FRISK_LIGHT, "frisk/light",
		Vector2(20, 30), Vector2(1, 17.5), Vector2(18, 12))

	# World-mode lookup keeps roster/actor ids stable and maps to light sprites in LIGHT mode.
	_check(OverworldActors.get_def_for_world(OverworldActors.KRIS_DARK, OverworldRules.WorldMode.LIGHT).id
		== OverworldActors.KRIS_LIGHT, "kris_dark should resolve to kris_light in LIGHT mode")
	_check(OverworldActors.get_def_for_world(OverworldActors.SUSIE_DARK, OverworldRules.WorldMode.LIGHT).id
		== OverworldActors.SUSIE_LIGHT, "susie_dark should resolve to susie_light in LIGHT mode")
	_check(OverworldActors.get_def_for_world(OverworldActors.RALSEI_DARK, OverworldRules.WorldMode.LIGHT).id
		== OverworldActors.RALSEI_DARK,
		"default Ralsei has no light-world sprite and should fall back to ralsei_dark")
	_check(OverworldActors.get_def_for_world(OverworldActors.RALSEI_DARK_CH1, OverworldRules.WorldMode.LIGHT).id
		== OverworldActors.RALSEI_DARK_CH1,
		"chapter 1 Ralsei has no light-world sprite and should fall back to ralsei_dark_ch1")
	_check(OverworldActors.get_def_for_world(OverworldActors.KRIS_DARK, OverworldRules.WorldMode.DARK).id
		== OverworldActors.KRIS_DARK, "kris_dark should stay kris_dark in DARK mode")
	_check(OverworldActors.get_def_for_world(OverworldActors.SUSIE_DARK, OverworldRules.WorldMode.DARK).id
		== OverworldActors.SUSIE_DARK, "susie_dark should stay susie_dark in DARK mode")
	_check(OverworldActors.light_actor_id(OverworldActors.KRIS_DARK) == OverworldActors.KRIS_LIGHT
		and OverworldActors.light_actor_id(OverworldActors.SUSIE_DARK) == OverworldActors.SUSIE_LIGHT
		and OverworldActors.light_actor_id(OverworldActors.RALSEI_DARK) == OverworldActors.RALSEI_DARK
		and OverworldActors.light_actor_id(OverworldActors.RALSEI_DARK_CH1) == OverworldActors.RALSEI_DARK_CH1,
		"light_actor_id mapping mismatch")

	# Imported light-walk frames are present on disk.
	for path : String in [
		"res://assets/dr/sprites/party/kris/light/walk/down_1.png",
		"res://assets/dr/sprites/party/kris/light/walk/right_4.png",
		"res://assets/dr/sprites/party/susie/light/walk/down_1.png",
		"res://assets/dr/sprites/party/susie/light/walk/up_4.png",
		"res://assets/dr/sprites/party/noelle/light/walk/down_1.png",
		"res://assets/dr/sprites/party/frisk/light/walk/down_1.png",
		"res://assets/dr/sprites/party/kris/light/walk_frames.tres",
		"res://assets/dr/sprites/party/susie/light/walk_frames.tres",
		"res://src/game/overworld/actors/kris_light.tres",
		"res://src/game/overworld/actors/susie_light.tres",
	]:
		_check(ResourceLoader.exists(path), "missing light-world asset " + path)


func _build_light_room() -> void:
	_boot.party.reset()
	_room = OverworldRoom.new()
	_room.name = "LightSpriteTestRoom"
	_room.room_name = "light_sprite_test_room"
	_room.room_size = Vector2(640.0, 480.0)
	_room.player_path = ^"char_player"
	_room.world_mode = OverworldRules.WorldMode.LIGHT
	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 160.0)
	_room.add_child(_player)
	_npc = NpcEvent.new()
	_npc.name = "TestNpc"
	_npc.actor_id = "susie_dark"
	_npc.position = Vector2(400.0, 300.0)
	_room.add_child(_npc)
	root.add_child(_room)
	current_scene = _room


func _check_runtime_switching() -> void:
	_build_light_room()
	await _ticks(4)
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"room world_mode LIGHT override should set PartyService LIGHT")

	var susie : PartyFollower = null
	var ralsei : PartyFollower = null
	for follower : PartyFollower in _room.get_party_followers():
		if follower.actor_id == String(OverworldActors.SUSIE_DARK):
			susie = follower
		elif follower.actor_id == String(OverworldActors.RALSEI_DARK):
			ralsei = follower
	_check(susie != null and ralsei != null, "light room should spawn Susie and Ralsei followers")

	# LIGHT: player Kris and follower Susie use light sprites; Ralsei falls back to dark sprite.
	_check(_player.world_mode == OverworldRules.WorldMode.LIGHT, "player should be in LIGHT mode")
	_check(_player.actor_id == String(OverworldActors.KRIS_DARK),
		"player's stable actor_id should remain kris_dark")
	_check(_player.get_actor_def() != null and _player.get_actor_def().id == OverworldActors.KRIS_LIGHT,
		"LIGHT player should display the kris_light definition")
	_check(_player.sprite().sprite_frames == _player.get_actor_def().walk_frames,
		"LIGHT player sprite should use kris_light SpriteFrames")
	_check(_frame_file(_player.sprite()).contains("/party/kris/light/walk/")
		and _frame_file(_player.sprite()).ends_with("/walk/down_1.png"),
		"LIGHT player idle should display kris/light/walk/down_1.png (got %s)" % _frame_file(_player.sprite()))
	_check(_player.get_world_body_rect().size == Vector2(19.0, 14.0),
		"LIGHT Kris hitbox should be 19x14")
	_check(_player.sprite().offset == Vector2(-9.5, -37.0),
		"LIGHT Kris sprite offset mismatch: %s" % str(_player.sprite().offset))

	if susie != null:
		_check(susie.actor_id == String(OverworldActors.SUSIE_DARK),
			"Susie follower should keep stable actor_id susie_dark")
		_check(susie.get_actor_def().id == OverworldActors.SUSIE_LIGHT,
			"LIGHT Susie follower should display susie_light")
		_check(susie.sprite().sprite_frames == OverworldActors.get_def(OverworldActors.SUSIE_LIGHT).walk_frames,
			"LIGHT Susie follower sprite should use susie_light SpriteFrames")
		_check(_frame_file(susie.sprite()).contains("/party/susie/light/walk/"),
			"LIGHT Susie follower should display light walk texture (got %s)" % _frame_file(susie.sprite()))
		_check(susie.sprite().offset == Vector2(-12.5, -43.0),
			"LIGHT Susie follower sprite offset should follow the 25x43 light body")
	if ralsei != null:
		_check(ralsei.get_actor_def().id == OverworldActors.RALSEI_DARK,
			"Ralsei should keep ralsei_dark because no light-world sprite exists")
		_check(_frame_file(ralsei.sprite()).contains("/party/ralsei/dark/walk/"),
			"Ralsei follower should keep its non-ch1 dark texture in LIGHT mode")

	_check(_npc.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"NPC should follow PartyService LIGHT mode after room override")
	_check(_npc.get_actor_def() != null and _npc.get_actor_def().id == OverworldActors.SUSIE_LIGHT,
		"LIGHT NPC with susie_dark actor_id should display susie_light")
	_check(_frame_file(_npc.sprite()).contains("/party/susie/light/walk/"),
		"LIGHT NPC sprite should display light texture (got %s)" % _frame_file(_npc.sprite()))

	# Walk in LIGHT mode: animations still advance on the light frames.
	_boot.input.set_state_override(UtInput.Right, UtInputState.Held)
	await _ticks(18)
	_boot.input.remove_state_override(UtInput.Right)
	_check(_player.sprite().animation == &"walk_right"
		and _frame_file(_player.sprite()).contains("/party/kris/light/walk/right_"),
		"LIGHT player walking right should stay on kris/light/walk/right_* frames (got %s)" % _frame_file(_player.sprite()))
	await _ticks(8)

	# DARK: every actor switches back to its dark-world sprites and bodies.
	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	await _ticks(3)
	_check(_player.world_mode == OverworldRules.WorldMode.DARK
		and _player.get_actor_def().id == OverworldActors.KRIS_DARK,
		"changing to DARK should restore kris_dark on the player")
	_check(_frame_file(_player.sprite()).contains("/party/kris/dark/walk/"),
		"DARK player should display dark walk texture (got %s)" % _frame_file(_player.sprite()))
	if susie != null:
		_check(susie.get_actor_def().id == OverworldActors.SUSIE_DARK
			and _frame_file(susie.sprite()).contains("/party/susie/dark/walk/"),
			"DARK Susie follower should switch back to dark sprite")
		_check(susie.sprite().offset == Vector2(-12.5, -43.0),
			"DARK Susie follower sprite offset should keep 25x43 body")
	_check(_npc.get_world_mode() == OverworldRules.WorldMode.DARK
		and _npc.get_actor_def().id == OverworldActors.SUSIE_DARK
		and _frame_file(_npc.sprite()).contains("/party/susie/dark/walk/"),
		"NPC should switch back to susie_dark sprite in DARK mode")

	# LIGHT again: switching is reversible while staying in the same room.
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	await _ticks(3)
	_check(_player.get_actor_def().id == OverworldActors.KRIS_LIGHT
		and _frame_file(_player.sprite()).contains("/party/kris/light/walk/"),
		"returning to LIGHT should restore kris_light")
	if susie != null:
		_check(susie.get_actor_def().id == OverworldActors.SUSIE_LIGHT
			and _frame_file(susie.sprite()).contains("/party/susie/light/walk/"),
			"returning to LIGHT should restore susie_light on the follower")
	_check(_npc.get_actor_def().id == OverworldActors.SUSIE_LIGHT,
		"returning to LIGHT should restore susie_light on the NPC")

	# Susie's light hitbox differs from dark (offset y=30 vs 31): the body rect must follow.
	if susie != null:
		var light_body : Rect2 = susie.get_world_body_rect()
		_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
		await _ticks(2)
		var dark_body : Rect2 = susie.get_world_body_rect()
		_check(light_body.size == Vector2(19.0, 14.0) and dark_body.size == Vector2(19.0, 14.0),
			"Susie follower hitbox size should stay 19x14 in both modes")
		_check(light_body.position.y < dark_body.position.y,
			"light Susie hitbox (y offset 30) should sit 1 px higher than dark Susie (y offset 31)")

	current_scene = null
	_room.queue_free()
	await _ticks(4)
	_boot.party.reset()
	if _boot.world != null and _boot.world.overworld != null:
		_boot.world.overworld.reset()


func _check_room_area0_uses_light_sprites() -> void:
	_boot.party.reset()
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK,
		"precondition: PartyService DARK before room_area_0")
	_boot.party.clear_pending_arrival()
	_boot.world.change_room(ROOM_AREA0)
	var loaded : OverworldRoom = null
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is OverworldRoom and scene.scene_file_path == ROOM_AREA0:
			loaded = scene as OverworldRoom
			break
	_check(loaded != null, "room_area_0 should load")
	if loaded == null:
		return
	await _ticks(3)
	var player : CharPlayer = loaded.find_follow_target() as CharPlayer
	_check(loaded.world_mode == OverworldRules.WorldMode.LIGHT
		and _boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"room_area_0 should be LIGHT world")
	_check(player != null and player.get_actor_def().id == OverworldActors.KRIS_LIGHT,
		"room_area_0 player should display kris_light")
	_check(player != null and _frame_file(player.sprite()).contains("/party/kris/light/walk/"),
		"room_area_0 player should display light walk texture")
	var followers : Array[PartyFollower] = loaded.get_party_followers()
	var susie : PartyFollower = null
	for follower : PartyFollower in followers:
		if follower.actor_id == String(OverworldActors.SUSIE_DARK):
			susie = follower
	_check(susie != null and susie.get_actor_def().id == OverworldActors.SUSIE_LIGHT
		and _frame_file(susie.sprite()).contains("/party/susie/light/walk/"),
		"room_area_0 Susie follower should display susie_light")
	_check(susie != null and susie.get_world_body_rect().position.y
		== susie.global_position.y - 13.0,
		"room_area_0 light Susie hitbox should start 13 px above the feet (base y = -43 + 30)")
	await _ticks(12)


func _cleanup() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(4)
	_boot.party.reset()
	if _boot.world != null and _boot.world.overworld != null:
		_boot.world.overworld.reset()
