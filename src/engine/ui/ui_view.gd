class_name UiView
extends Node2D
## Screen-space canvas for one UI object. The owner node stays in the room (RoomLoader only
## instantiates Node2D scripts there) while this node lives under World.ui_layer and
## draws in reference GUI coordinates (0..640, 0..480).

## Thickness of the DR UI box border drawn by draw_dr_box (16 px source art at 2x).
const DrBoxBorder : float = 32.0

## Root folder of the imported Kristal DR UI box skins.
const DrBoxRoot : String = "res://assets/dr/sprites/ui/box/"

static var _soulTexture : Texture2D = null
static var _sliceTexture : Texture2D = null
static var _soulLoaded : bool = false
static var _sliceLoaded : bool = false
static var _drBoxTextures : Dictionary = {}  # relative path -> Texture2D or null

## Draw callback installed by the owning screen.
var painter : Callable = Callable()


func _init() -> void:
	z_index = 100  # reference -(DEPTH_UI.PANEL); set by the owning UiScreen as well


func _draw() -> void:
	if painter.is_valid():
		painter.call(self)


## Reference Draw_64 pattern: white rectangle with a 6 px black inset.
func draw_frame(outer : Rect2, border : float = 6.0) -> void:
	draw_rect(outer, UiStyle.White, true)
	var inner : Rect2 = Rect2(
		outer.position + Vector2(border, border),
		outer.size - Vector2(border * 2.0, border * 2.0))
	draw_rect(inner, UiStyle.Black, true)


## Deltarune UI box skin (Kristal UIBox): black fill with a 32 px white border assembled from
## the imported left/top strips and corner frames. [param skin] is "dark", "light" or "" to
## follow the PartyService world mode. Falls back to the UT white frame when the box art is
## missing or [param outer] is too small for the border.
func draw_dr_box(outer : Rect2, skin : String = "") -> void:
	var resolved : String = skin
	if resolved.is_empty():
		var boot : GameBootstrap = GameBootstrap.instance
		var light : bool = boot != null and boot.party != null \
			and boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT
		resolved = "light" if light else "dark"
	if resolved != "dark" and resolved != "light":
		resolved = "dark"

	var border : float = DrBoxBorder
	if outer.size.x < border * 2.0 or outer.size.y < border * 2.0:
		draw_frame(outer)
		return

	var left_texture : Texture2D = _dr_box_texture(resolved + "/left.png")
	var top_texture : Texture2D = _dr_box_texture(resolved + "/top.png")
	var corner_texture : Texture2D = null
	if resolved == "dark":
		# Eight-frame corner animation at 3 fps (Kristal UIBox speed 10 at 30 Hz); Simplify VFX
		# freezes Kristal's UIBox corners on frame 1 just like uibox.lua.
		var frame : int = 1 if _simplify_vfx_enabled() else int(Time.get_ticks_msec() / 333) % 8 + 1
		corner_texture = _dr_box_texture("dark/corner_%d.png" % frame)
	else:
		corner_texture = _dr_box_texture("light/corner.png")

	if left_texture == null or top_texture == null or corner_texture == null:
		draw_frame(outer)
		return

	var x : float = outer.position.x
	var y : float = outer.position.y
	var w : float = outer.size.x
	var h : float = outer.size.y
	var inner_w : float = w - border * 2.0
	var inner_h : float = h - border * 2.0

	# Black fill of the inner area. The border strips only span the inner box edges (like
	# Kristal's UIBox); the four 32x32 corners are drawn separately on top. Drawing strips under
	# the corners would show as black pixels through the transparent outer pixels of the corner
	# art (the visible outline starts 8 px inside the outer box).
	draw_rect(Rect2(x + border, y + border, inner_w, inner_h), UiStyle.Black, true)

	# Left / right strips (right mirrored), top / bottom strips (bottom mirrored).
	draw_texture_rect(left_texture, Rect2(x, y + border, border, inner_h), false)

	draw_set_transform(Vector2(x + w, y + border), 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect(left_texture, Rect2(0.0, 0.0, border, inner_h), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_texture_rect(top_texture, Rect2(x + border, y, inner_w, border), false)

	draw_set_transform(Vector2(x + border, y + h), 0.0, Vector2(1.0, -1.0))
	draw_texture_rect(top_texture, Rect2(0.0, 0.0, inner_w, border), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Corners, mirrored into each corner of the box (no strip art underneath).
	draw_texture_rect(corner_texture, Rect2(x, y, border, border), false)

	draw_set_transform(Vector2(x + w, y), 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect(corner_texture, Rect2(0.0, 0.0, border, border), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_set_transform(Vector2(x, y + h), 0.0, Vector2(1.0, -1.0))
	draw_texture_rect(corner_texture, Rect2(0.0, 0.0, border, border), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	draw_set_transform(Vector2(x + w, y + h), 0.0, Vector2(-1.0, -1.0))
	draw_texture_rect(corner_texture, Rect2(0.0, 0.0, border, border), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## True when the global Simplify VFX option is enabled (static UIBox corners / no shake).
static func _simplify_vfx_enabled() -> bool:
	var boot : GameBootstrap = GameBootstrap.instance
	return boot != null and boot.settings != null and boot.settings.simplify_vfx


## True when the DR box art for [param skin] ("dark" / "light") was imported.
static func has_dr_box_art(skin : String) -> bool:
	if skin != "dark" and skin != "light":
		return false
	if _dr_box_texture(skin + "/left.png") == null or _dr_box_texture(skin + "/top.png") == null:
		return false
	if skin == "dark":
		return _dr_box_texture("dark/corner_1.png") != null
	return _dr_box_texture("light/corner.png") != null


static func _dr_box_texture(relative_path : String) -> Texture2D:
	if _drBoxTextures.has(relative_path):
		return _drBoxTextures[relative_path] as Texture2D
	var full_path : String = DrBoxRoot + relative_path
	var texture : Texture2D = null
	if ResourceLoader.exists(full_path):
		texture = load(full_path) as Texture2D
	_drBoxTextures[relative_path] = texture
	return texture


## Red soul cursor (spr_battle_soul_red, drawn through its origin like draw_sprite).
func draw_soul(position_ : Vector2) -> void:
	var texture : Texture2D = _get_soul_texture()
	if texture == null:
		return
	var origin : Vector2 = SpriteLibrary.origin("spr_battle_soul_red")
	draw_texture(texture, position_ - origin)


## True when the soul artwork could be resolved.
func has_soul_art() -> bool:
	return _get_soul_texture() != null


## One frame of an arbitrary sprite, drawn through its origin.
func draw_sprite_frame(sprite : String, frame : int, position_ : Vector2, scale_ : float = 1.0) -> void:
	var frames : SpriteFrames = SpriteLibrary.frames(sprite)
	var texture : Texture2D = null
	if frames != null:
		texture = frames.get_frame_texture("default", frame)
	if texture == null:
		return
	var origin : Vector2 = SpriteLibrary.origin(sprite) * scale_
	if absf(scale_ - 1.0) < 0.001:
		draw_texture(texture, position_ - origin)
		return
	draw_texture_rect(texture, Rect2(position_ - origin, texture.get_size() * scale_), false)


## A one-pixel bar (reference spr_pixel + draw_sprite_ext with width/height scale).
func draw_bar(rect : Rect2, color : Color) -> void:
	draw_rect(rect, color, true)


static func _get_soul_texture() -> Texture2D:
	if not _soulLoaded:
		_soulLoaded = true
		var frames : SpriteFrames = SpriteLibrary.frames("spr_battle_soul_red")
		if frames != null:
			_soulTexture = frames.get_frame_texture("default", 0)
	return _soulTexture


## Reference spr_battle_soul_slice frame 0, used by the game-over shards.
static func slice_texture() -> Texture2D:
	if not _sliceLoaded:
		_sliceLoaded = true
		var frames : SpriteFrames = SpriteLibrary.frames("spr_battle_soul_slice")
		if frames != null:
			_sliceTexture = frames.get_frame_texture("default", 0)
	return _sliceTexture
