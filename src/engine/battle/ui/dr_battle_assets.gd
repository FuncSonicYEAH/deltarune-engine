class_name DrBattleAssets
extends RefCounted
## Loaded/cached DR battle UI textures, fonts and party metadata paths from assets/dr.
##
## Phase 1 of the battle UI restore: one place for Kristal asset paths so the new UI components
## do not each hardcode res:// paths. All lookups are cached; missing assets return null (tests
## and tools can call reset() between checks).

const SPRITES_ROOT : String = "res://assets/dr/sprites/"
const BATTLE_UI_ROOT : String = "res://assets/dr/sprites/ui/battle/"
const BUBBLES_ROOT : String = "res://assets/dr/sprites/bubbles/"
const PLAYER_ROOT : String = "res://assets/dr/sprites/player/"
const PARTY_ROOT : String = "res://assets/dr/sprites/party/"
const UI_ROOT : String = "res://assets/dr/sprites/ui/"
const ENEMY_ROOT : String = "res://assets/dr/sprites/enemies/"
const BULLET_ROOT : String = "res://assets/dr/sprites/bullets/"
const EFFECTS_ROOT : String = "res://assets/dr/sprites/effects/"

const FONT_MAIN_PATH : String = "res://assets/dr/fonts/main.ttf"
const FONT_MAIN_MONO_PATH : String = "res://assets/dr/fonts/main_mono.ttf"
const FONT_SMALL_PATH : String = "res://assets/dr/fonts/small.ttf"
## Kristal smallnumbers image font repacked for Godot's Image Font importer.
const FONT_SMALLNUMBERS_PATH : String = "res://assets/dr/fonts/smallnumbers_imf.png"
const FONT_SMALLNUMBERS_RAW_PATH : String = "res://assets/dr/fonts/smallnumbers.png"
const FONT_BIGNUMBERS_PATH : String = "res://assets/dr/fonts/bignumbers.png"
const FONT_GOLDNUMBERS_PATH : String = "res://assets/dr/fonts/goldnumbers.png"

const AUDIO_ROOT : String = "res://assets/dr/audio/"

static var _textures : Dictionary = {}
static var _fonts : Dictionary = {}


static func reset() -> void:
	_textures.clear()
	_fonts.clear()


static func _with_png(path : String) -> String:
	return path if not path.get_extension().is_empty() else path + ".png"


## Loads and caches an arbitrary imported texture path.
static func texture(path : String) -> Texture2D:
	var full_path : String = _with_png(path)
	if _textures.has(full_path):
		return _textures[full_path] as Texture2D
	var loaded : Texture2D = null
	if ResourceLoader.exists(full_path):
		loaded = load(full_path) as Texture2D
	_textures[full_path] = loaded
	return loaded


static func battle_texture(relative_path : String) -> Texture2D:
	if relative_path.begins_with("res://"):
		return texture(relative_path)
	return texture(BATTLE_UI_ROOT + relative_path)


static func bubble_texture(name : String) -> Texture2D:
	if name.begins_with("res://"):
		return texture(name)
	return texture(BUBBLES_ROOT + name)


static func player_texture(name : String) -> Texture2D:
	if name.begins_with("res://"):
		return texture(name)
	return texture(PLAYER_ROOT + name)


static func ui_texture(relative_path : String) -> Texture2D:
	if relative_path.begins_with("res://"):
		return texture(relative_path)
	return texture(UI_ROOT + relative_path)


static func party_texture(relative_path : String) -> Texture2D:
	if relative_path.begins_with("res://"):
		return texture(relative_path)
	return texture(PARTY_ROOT + relative_path)


static func enemy_texture(relative_path : String) -> Texture2D:
	if relative_path.begins_with("res://"):
		return texture(relative_path)
	return texture(ENEMY_ROOT + relative_path)


static func bullet_texture(relative_path : String) -> Texture2D:
	if relative_path.begins_with("res://"):
		return texture(relative_path)
	return texture(BULLET_ROOT + relative_path)


## Loads a battle spell/effect texture from assets/dr/sprites/effects/.
static func effect_texture(relative_path : String) -> Texture2D:
	if relative_path.begins_with("res://"):
		return texture(relative_path)
	return texture(EFFECTS_ROOT + relative_path)


## Loads numbered effect frames `<path>_1.png`, `<path>_2.png`, ... in order (stops at the first
## missing frame). Accepts zero-padded variants too.
static func effect_frames(relative_path : String, max_frames : int = 64) -> Array[Texture2D]:
	var frames : Array[Texture2D] = []
	for i : int in range(1, max_frames + 1):
		var frame : Texture2D = effect_texture("%s_%d" % [relative_path, i])
		if frame == null:
			frame = effect_texture("%s_%02d" % [relative_path, i])
		if frame == null:
			break
		frames.append(frame)
	return frames


## Plays a Kristal sound effect name (e.g. "rudebuster_swing") through the persistent AudioService.
static func play_fx_sound(sound_name : String, volume_db : float = 0.0) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var path : String = sound_path(sound_name)
	if not path.is_empty():
		boot.audio.play_sound(path, volume_db)


## Loads/caches one of Kristal's battle fonts: "main", "main_mono", "small" or "smallnumbers".
static func font(font_key : StringName) -> Font:
	if _fonts.has(font_key):
		return _fonts[font_key] as Font
	var path : String = ""
	match font_key:
		&"main":
			path = FONT_MAIN_PATH
		&"main_mono":
			path = FONT_MAIN_MONO_PATH
		&"small":
			path = FONT_SMALL_PATH
		&"smallnumbers":
			path = FONT_SMALLNUMBERS_PATH
		_:
			push_warning("[DrBattleAssets] unknown battle font '%s'" % String(font_key))
			_fonts[font_key] = null
			return null
	var loaded : Font = null
	if ResourceLoader.exists(path):
		loaded = load(path) as Font
	_fonts[font_key] = loaded
	return loaded


## Existing res:// path under assets/dr/audio for a Kristal sound name (with or without extension),
## or "" when not imported.
static func sound_path(sound_name : String) -> String:
	if sound_name.is_empty():
		return ""
	if sound_name.begins_with("res://"):
		return sound_name if ResourceLoader.exists(sound_name) else ""
	var lower : String = sound_name.to_lower()
	if lower.ends_with(".wav") or lower.ends_with(".ogg"):
		var direct : String = AUDIO_ROOT + sound_name
		return direct if ResourceLoader.exists(direct) else ""
	for extension : String in ["wav", "ogg"]:
		var candidate : String = AUDIO_ROOT + sound_name + "." + extension
		if ResourceLoader.exists(candidate):
			return candidate
	return ""


# ---------------------------------------------------------------------------------------
# Party actor metadata (head icons / name sprites / battle frame paths)
# ---------------------------------------------------------------------------------------

## Splits a Deltarune actor id into its Kristal party folder and world folder.
## e.g. "kris_dark" -> ["kris", "dark"], "ralsei_dark" -> ["ralsei", "dark"],
## "ralsei_dark_ch1" -> ["ralsei", "dark_ch1"],
## "noelle_light" -> ["noelle", "light"], "frisk_light" -> ["frisk", "light"].
static func party_folder(actor_id : String) -> Array[String]:
	var id : String = actor_id
	var base : String = id
	var world : String = "dark"
	var suffix_pos : int = id.find("_dark_ch")
	if suffix_pos >= 0:
		base = id.substr(0, suffix_pos)
		world = id.substr(suffix_pos + 1)
	elif id.ends_with("_dark_transition"):
		base = id.substr(0, id.length() - "_dark_transition".length())
		world = "dark_transition"
	elif id.ends_with("_light"):
		base = id.substr(0, id.length() - "_light".length())
		world = "light"
	elif id.ends_with("_dark"):
		base = id.substr(0, id.length() - "_dark".length())
		world = "dark"
	elif id.ends_with("_dark_ch1"):
		base = id.substr(0, id.length() - "_dark_ch1".length())
		world = "dark_ch1"
	return [base, world]


static func _party_icon_candidates(actor_id : String, icon_name : String, light : bool) -> Array[String]:
	var parts : Array[String] = party_folder(actor_id)
	var base : String = parts[0]
	var world : String = parts[1]
	if light:
		world = "light"
	elif world == "dark_ch1":
		world = "dark_ch1"
	var icon : String = icon_name if not icon_name.ends_with(".png") else icon_name.get_basename()
	var candidates : Array[String] = [
		"party/%s/%s/icon/%s.png" % [base, world, icon],
		"party/%s/icon/%s.png" % [base, icon],
		"party/%s/%s/icon/head.png" % [base, world],
		"party/%s/icon/head.png" % base,
	]
	return candidates


## Existing res:// path for a party member's battle/menu head icon (head/act/attack/defend/...).
static func party_icon_path(actor_id : String, icon_name : String = "head", light : bool = false) -> String:
	for relative_path : String in _party_icon_candidates(actor_id, icon_name, light):
		var full_path : String = SPRITES_ROOT + relative_path
		if ResourceLoader.exists(full_path):
			return full_path
	return ""


static func party_icon(actor_id : String, icon_name : String = "head", light : bool = false) -> Texture2D:
	var path : String = party_icon_path(actor_id, icon_name, light)
	return texture(path) if not path.is_empty() else null


## Existing res:// path for the party member's name sprite (party/<base>/name.png), or "".
static func party_name_path(actor_id : String) -> String:
	var parts : Array[String] = party_folder(actor_id)
	var base : String = parts[0]
	var full_path : String = SPRITES_ROOT + "party/%s/name.png" % base
	return full_path if ResourceLoader.exists(full_path) else ""


static func party_name_sprite(actor_id : String) -> Texture2D:
	var path : String = party_name_path(actor_id)
	return texture(path) if not path.is_empty() else null
