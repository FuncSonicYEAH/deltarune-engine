class_name DrFaceLibrary
extends RefCounted
## Resolves Deltarune/Kristal dialogue face textures for the overworld textbox.
##
## Kristal actors name a portrait folder (e.g. "face/ralsei_hat") and dialogue text swaps
## expressions with [face:<expression>]. Files live under assets/dr/sprites/<portrait>/<face>.png
## (imported from Kristal's assets/sprites/face by tools/import_kristal_assets.py). Textures are
## loaded lazily and cached by resolved resource path.

const Root : String = "res://assets/dr/sprites/"
const DefaultBasePath : String = "face"

static var _textures : Dictionary[String, Texture2D] = {}
static var _missing : Dictionary[String, bool] = {}


## Resolves the relative texture name (without extension) for [param portrait_path] +
## [param expression]. An empty portrait path uses Kristal's default "face" base path, so
## facec-style expressions like "ralsei/angry" resolve to face/ralsei/angry.
static func relative_path(portrait_path : String, expression : String) -> String:
	var expr : String = expression.strip_edges()
	if expr.is_empty():
		return ""

	var base_path : String = portrait_path.strip_edges().trim_prefix("/").trim_suffix("/")
	if base_path.is_empty():
		base_path = DefaultBasePath
	return base_path + "/" + expr


## Full res:// path to the face PNG, or "" when the expression is empty.
static func resource_path(portrait_path : String, expression : String) -> String:
	var relative : String = relative_path(portrait_path, expression)
	return "" if relative.is_empty() else Root + relative + ".png"


## Returns the imported face texture, or null when the expression is empty or the file is absent.
static func texture(portrait_path : String, expression : String) -> Texture2D:
	var path : String = resource_path(portrait_path, expression)
	if path.is_empty():
		return null
	if _textures.has(path):
		return _textures[path]
	if _missing.has(path):
		return null

	var loaded : Texture2D = null
	if ResourceLoader.exists(path):
		loaded = load(path) as Texture2D
	if loaded == null:
		_missing[path] = true
		return null

	_textures[path] = loaded
	return loaded


## True when a face texture exists for the given portrait path and expression.
static func has_texture(portrait_path : String, expression : String) -> bool:
	return texture(portrait_path, expression) != null


## Drops the cached textures/negative lookups (tests and asset reloads).
static func clear_cache() -> void:
	_textures.clear()
	_missing.clear()
