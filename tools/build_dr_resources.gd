extends SceneTree
## Builds Godot resources for the Deltarune overworld baseline from the imported Kristal assets.
##
## Run after tools/import_kristal_assets.py and a Godot import pass:
##   python3 tools/import_kristal_assets.py
##   godot --headless --path . --import
##   godot --headless --path . --script res://tools/build_dr_resources.gd
##
## Outputs:
##   assets/dr/sprites/party/<actor>/walk_frames.tres   SpriteFrames (walk_down/up/left/right)
##   src/game/overworld/actors/<actor>.tres             OverworldActorDef (sprite, hitbox, portrait metadata)
##   assets/dr/sprites/world/events/savepoint_frames.tres   AnimatedSprite2D frames for save points
##
## Actor size and hitbox numbers are copied from Kristal's data/actors/*.lua definitions
## (kris.lua, susie.lua, ralsei.lua initChapter2 as the default plus initChapter1 for the legacy
## ch1 actor). Walking frame speed is driven by the actor at runtime, so the SpriteFrames speed is
## only a sensible editor preview value.

const DIRECTIONS : Array[String] = ["down", "up", "left", "right"]
const FRAMES_PER_DIRECTION : int = 4
const ANIMATION_PREFIX : String = "walk_"
const PREVIEW_FPS : float = 4.0

const ACTOR_SPECS : Array[Dictionary] = [
	{
		"id": &"kris_dark",
		"display_name": "Kris",
		"sprite_root": "res://assets/dr/sprites/party/kris/dark",
		"body_size": Vector2(19.0, 37.0),
		"hitbox_offset": Vector2(0.0, 25.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"resource_path": "res://src/game/overworld/actors/kris_dark.tres",
	},
	{
		"id": &"susie_dark",
		"display_name": "Susie",
		"sprite_root": "res://assets/dr/sprites/party/susie/dark",
		"body_size": Vector2(25.0, 43.0),
		"hitbox_offset": Vector2(3.0, 31.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"portrait_path": "face/susie",
		"portrait_offset": Vector2(-5.0, 0.0),
		"default_face": "neutral",
		"voice": "susie",
		"resource_path": "res://src/game/overworld/actors/susie_dark.tres",
	},
	{
		# Default non-chapter-1 Ralsei (Kristal ralsei.lua initChapter2).
		"id": &"ralsei_dark",
		"display_name": "Ralsei",
		"sprite_root": "res://assets/dr/sprites/party/ralsei/dark",
		"body_size": Vector2(21.0, 40.0),
		"hitbox_offset": Vector2(1.0, 28.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"portrait_path": "face/ralsei",
		"portrait_offset": Vector2(-15.0, -10.0),
		"default_face": "neutral",
		"voice": "ralsei",
		"resource_path": "res://src/game/overworld/actors/ralsei_dark.tres",
	},
	{
		# Explicit chapter 1 hatted Ralsei (initChapter1); kept for old saves/cutscenes.
		"id": &"ralsei_dark_ch1",
		"display_name": "Ralsei",
		"sprite_root": "res://assets/dr/sprites/party/ralsei/dark_ch1",
		"body_size": Vector2(23.0, 43.0),
		"hitbox_offset": Vector2(2.0, 31.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"portrait_path": "face/ralsei_hat",
		"portrait_offset": Vector2(-15.0, -10.0),
		"default_face": "neutral",
		"voice": "ralsei",
		"resource_path": "res://src/game/overworld/actors/ralsei_dark_ch1.tres",
	},
	# Light world actor variants (selected by OverworldActors.get_def_for_world when the room/
	# PartyService world mode is LIGHT; values from Kristal's *_lw.lua / MagicalGlassRedux).
	{
		"id": &"kris_light",
		"display_name": "Kris",
		"sprite_root": "res://assets/dr/sprites/party/kris/light",
		"body_size": Vector2(19.0, 37.0),
		"hitbox_offset": Vector2(0.0, 25.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"resource_path": "res://src/game/overworld/actors/kris_light.tres",
	},
	{
		"id": &"susie_light",
		"display_name": "Susie",
		"sprite_root": "res://assets/dr/sprites/party/susie/light",
		"body_size": Vector2(25.0, 43.0),
		"hitbox_offset": Vector2(3.0, 30.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"portrait_path": "face/susie",
		"portrait_offset": Vector2(-5.0, 0.0),
		"default_face": "neutral",
		"voice": "susie",
		"resource_path": "res://src/game/overworld/actors/susie_light.tres",
	},
	{
		"id": &"noelle_light",
		"display_name": "Noelle",
		"sprite_root": "res://assets/dr/sprites/party/noelle/light",
		"body_size": Vector2(23.0, 46.0),
		"hitbox_offset": Vector2(2.0, 33.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"portrait_path": "face/noelle",
		"portrait_offset": Vector2(-19.0, -20.0),
		"default_face": "smile",
		"resource_path": "res://src/game/overworld/actors/noelle_light.tres",
	},
	{
		"id": &"frisk_light",
		"display_name": "Frisk",
		"sprite_root": "res://assets/dr/sprites/party/frisk/light",
		"body_size": Vector2(20.0, 30.0),
		"hitbox_offset": Vector2(1.0, 17.5),
		"hitbox_size": Vector2(18.0, 12.0),
		"resource_path": "res://src/game/overworld/actors/frisk_light.tres",
	},
]

## Overworld enemy actors (Kristal dvls dummy): a single idle texture exposed under the
## actor/sprite animations used by OverworldEnemy/Char (idle + four walk facings + hurt/alert).
const ENEMY_ACTOR_SPECS : Array[Dictionary] = [
	{
		"id": &"dummy",
		"display_name": "Dummy",
		"texture_path": "res://assets/dr/sprites/enemies/dummy/idle.png",
		"animations": ["idle", "walk_down", "walk_up", "walk_left", "walk_right", "hurt", "alerted", "chasing", "frozen"],
		"body_size": Vector2(27.0, 45.0),
		"hitbox_offset": Vector2(0.0, 25.0),
		"hitbox_size": Vector2(19.0, 14.0),
		"resource_path": "res://src/game/overworld/actors/dummy.tres",
	},
]

## Single-animation SpriteFrames for overworld event sprites (frame paths are numbered PNGs).
const EVENT_FRAME_SPECS : Array[Dictionary] = [
	{
		"id": &"savepoint",
		"frame_prefix": "res://assets/dr/sprites/world/events/savepoint_",
		"frame_count": 6,
		"fps": 6.0,
		"resource_path": "res://assets/dr/sprites/world/events/savepoint_frames.tres",
	},
]


func _init() -> void:
	var failures : Array[String] = []
	var outputs : Array[String] = []

	for spec : Dictionary in ACTOR_SPECS:
		var actor_id : StringName = spec["id"] as StringName
		var sprite_root : String = spec["sprite_root"] as String
		var frames_path : String = sprite_root + "/walk_frames.tres"

		var frames : SpriteFrames = _build_sprite_frames(sprite_root, failures, actor_id)
		if frames == null:
			continue
		if not _save_resource(frames, frames_path, failures):
			continue
		outputs.append(frames_path)

		# Reload the saved resource so the actor definition stores an external reference
		# (res:// path) instead of embedding the SpriteFrames in the .tres file.
		var saved_frames : SpriteFrames = ResourceLoader.load(frames_path, "SpriteFrames", ResourceLoader.CACHE_MODE_REPLACE) as SpriteFrames
		if saved_frames == null:
			failures.append("could not reload %s" % frames_path)
			continue

		var actor_def : OverworldActorDef = OverworldActorDef.new()
		actor_def.id = actor_id
		actor_def.display_name = spec["display_name"] as String
		actor_def.walk_frames = saved_frames
		actor_def.body_size = spec["body_size"] as Vector2
		actor_def.hitbox_offset = spec["hitbox_offset"] as Vector2
		actor_def.hitbox_size = spec["hitbox_size"] as Vector2
		actor_def.portrait_path = String(spec.get("portrait_path", ""))
		actor_def.portrait_offset = spec.get("portrait_offset", Vector2.ZERO) as Vector2
		actor_def.default_face = String(spec.get("default_face", ""))
		actor_def.voice = String(spec.get("voice", ""))

		var actor_path : String = spec["resource_path"] as String
		if not _save_resource(actor_def, actor_path, failures):
			continue
		outputs.append(actor_path)

	for spec : Dictionary in ENEMY_ACTOR_SPECS:
		var enemy_frames : SpriteFrames = _build_enemy_sprite_frames(spec, failures)
		if enemy_frames == null:
			continue

		var enemy_def : OverworldActorDef = OverworldActorDef.new()
		enemy_def.id = spec["id"] as StringName
		enemy_def.display_name = spec["display_name"] as String
		enemy_def.walk_frames = enemy_frames
		enemy_def.body_size = spec["body_size"] as Vector2
		enemy_def.hitbox_offset = spec["hitbox_offset"] as Vector2
		enemy_def.hitbox_size = spec["hitbox_size"] as Vector2

		var enemy_path : String = spec["resource_path"] as String
		if not _save_resource(enemy_def, enemy_path, failures):
			continue
		outputs.append(enemy_path)

	for spec : Dictionary in EVENT_FRAME_SPECS:
		var event_frames : SpriteFrames = _build_event_sprite_frames(spec, failures)
		if event_frames == null:
			continue
		var event_path : String = spec["resource_path"] as String
		if not _save_resource(event_frames, event_path, failures):
			continue
		outputs.append(event_path)

	if not failures.is_empty():
		for failure : String in failures:
			printerr("[build_dr_resources] " + failure)
		quit(1)
		return

	print("[build_dr_resources] saved " + str(outputs.size()) + " resources")
	for output : String in outputs:
		print("  " + output)
	quit(0)


func _build_sprite_frames(sprite_root : String, failures : Array[String], actor_id : StringName) -> SpriteFrames:
	var frames : SpriteFrames = SpriteFrames.new()
	# SpriteFrames.new() starts with a "default" animation; keep only our four walk animations.
	frames.remove_animation(&"default")

	for direction : String in DIRECTIONS:
		var animation : StringName = StringName(ANIMATION_PREFIX + direction)
		frames.add_animation(animation)
		frames.set_animation_speed(animation, PREVIEW_FPS)
		frames.set_animation_loop(animation, true)

		for frame_index : int in range(1, FRAMES_PER_DIRECTION + 1):
			var texture_path : String = "%s/walk/%s_%d.png" % [sprite_root, direction, frame_index]
			if not ResourceLoader.exists(texture_path):
				failures.append("%s: missing imported texture %s" % [actor_id, texture_path])
				continue
			var texture : Texture2D = ResourceLoader.load(texture_path, "Texture2D") as Texture2D
			if texture == null:
				failures.append("%s: could not load texture %s" % [actor_id, texture_path])
				continue
			frames.add_frame(animation, texture)

	return frames


func _build_enemy_sprite_frames(spec : Dictionary, failures : Array[String]) -> SpriteFrames:
	var texture_path : String = spec["texture_path"] as String
	if not ResourceLoader.exists(texture_path):
		failures.append("%s: missing imported enemy texture %s" % [spec["id"], texture_path])
		return null
	var texture : Texture2D = ResourceLoader.load(texture_path, "Texture2D") as Texture2D
	if texture == null:
		failures.append("%s: could not load enemy texture %s" % [spec["id"], texture_path])
		return null

	var frames : SpriteFrames = SpriteFrames.new()
	frames.remove_animation(&"default")
	for animation_name : String in spec["animations"] as Array:
		var animation : StringName = StringName(animation_name)
		frames.add_animation(animation)
		frames.set_animation_speed(animation, 4.0)
		frames.set_animation_loop(animation, true)
		frames.add_frame(animation, texture)
	return frames


func _build_event_sprite_frames(spec : Dictionary, failures : Array[String]) -> SpriteFrames:
	var frames : SpriteFrames = SpriteFrames.new()
	frames.set_animation_speed(&"default", spec["fps"] as float)
	frames.set_animation_loop(&"default", true)

	var prefix : String = spec["frame_prefix"] as String
	var count : int = spec["frame_count"] as int
	for frame_index : int in range(1, count + 1):
		var texture_path : String = "%s%d.png" % [prefix, frame_index]
		if not ResourceLoader.exists(texture_path):
			failures.append("%s: missing imported texture %s" % [spec["id"], texture_path])
			continue
		var texture : Texture2D = ResourceLoader.load(texture_path, "Texture2D") as Texture2D
		if texture == null:
			failures.append("%s: could not load texture %s" % [spec["id"], texture_path])
			continue
		frames.add_frame(&"default", texture)

	return frames


func _save_resource(resource : Resource, path : String, failures : Array[String]) -> bool:
	var absolute_directory : String = ProjectSettings.globalize_path(path.get_base_dir())
	var directory_error : Error = DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		failures.append("could not create directory %s (error %d)" % [absolute_directory, directory_error])
		return false

	var error : Error = ResourceSaver.save(resource, path)
	if error != OK:
		failures.append("could not save %s (error %d)" % [path, error])
		return false
	return true
