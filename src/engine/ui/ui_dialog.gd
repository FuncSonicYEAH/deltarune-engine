class_name UiDialog
extends UiScreen
## Port of objects/ui_dialog (Create_0, Step_0, Draw_0 - empty in the reference -, Draw_64,
## CleanUp_0) restyled to Kristal's overworld Textbox: the box that drains DialogService one
## line at a time. Each line becomes a TextTyper at the Kristal Textbox text origin
## (fill + (2,-5), plus the 116 px face column when a portrait is visible) carrying the DR
## prefix plus "{pause}{end}"; when the queue is empty and no typer is alive the box destroys
## itself.

## Deltarune/Kristal Textbox geometry (WorldCutscene:text + Textbox:init):
## - fill rect starts at (56, 344) for the bottom box, and at (56, 34) for the top box
##   (Textbox.y = getBorder().y + 2 = 34 in WorldCutscene:text);
## - fill size is 529x103 in the DARK world and 530x104 in the LIGHT world;
## - UIBox draws its 32 px border outside the fill (getBorder()), so the outer boxes are
##   fill.grow(32): DARK bottom (24,312,593,167), LIGHT bottom (24,312,594,168),
##   DARK top (24,2,593,167), LIGHT top (24,2,594,168).
## The static TopBox/BottomBox/TopTextPosition/BottomTextPosition values are the LIGHT-world
## reference; active dialogs resolve both world modes through the helpers below.
const BottomFillPosition : Vector2 = Vector2(56.0, 344.0)
const TopFillPosition : Vector2 = Vector2(56.0, 34.0)
const DarkFillSize : Vector2 = Vector2(529.0, 103.0)
const LightFillSize : Vector2 = Vector2(530.0, 104.0)
## Textbox:init text_x / text_y relative to the fill rect (same in LIGHT and DARK).
## Deltarune tweak: text_y is 1 px higher than Kristal's -4 so the typewriter sits slightly
## closer to the upper edge of the dialog box.
const TextInset : Vector2 = Vector2(2.0, -5.0)

static var TopBox : Rect2 = Rect2(24.0, 2.0, 594.0, 168.0)

## Deltarune bottom dialog box rectangle (outer edges; the box touches the screen bottom).
static var BottomBox : Rect2 = Rect2(24.0, 312.0, 594.0, 168.0)

## Text origins for the LIGHT-world top/bottom boxes: fill origin + TextInset.
static var TopTextPosition : Vector2 = Vector2(58.0, 29.0)
static var BottomTextPosition : Vector2 = Vector2(58.0, 339.0)


## Fill rectangle of the Kristal Textbox for the requested placement and world mode.
static func fill_rect(is_top : bool, light : bool) -> Rect2:
	return Rect2(TopFillPosition if is_top else BottomFillPosition, LightFillSize if light else DarkFillSize)


## Outer rectangle including the 32 px UIBox border drawn outside the fill.
static func outer_rect(is_top : bool, light : bool) -> Rect2:
	return fill_rect(is_top, light).grow(UiView.DrBoxBorder)


## Text origin for the requested placement/world mode, shifted right by 116 px while a face
## texture is visible (Textbox:updateTextBounds).
static func text_position_for(is_top : bool, light : bool, with_face : bool = false) -> Vector2:
	var base : Vector2 = fill_rect(is_top, light).position + TextInset
	return base + Vector2(FaceTextShift if with_face else 0.0, 0.0)

## Deltarune/Kristal dialog face geometry (Textbox: face scale 2, face_x/face_y = 13/18, 6;
## text shifts right by 116 px while a face texture is visible).
const FaceScale : Vector2 = Vector2(2.0, 2.0)
const FaceTextShift : float = 116.0
const FaceLightAnchor : Vector2 = Vector2(13.0, 6.0)
const FaceDarkAnchor : Vector2 = Vector2(18.0, 6.0)
const DefaultFaceBasePath : String = "face"

var _typer : TextTyper = null
var _closed : bool = false
var _closedEmitted : bool = false
var _isTop : bool = false
var _worldLight : bool = false
var _lastChoice : int = -1

## Screen-space portrait sprite (Kristal's Textbox.face), added before the typer so the text
## draws above it. Its texture/visibility follow the actor's portrait path and [face:...] markup.
var _face_sprite : Sprite2D = null
var _face_portrait_path : String = ""
var _face_base_path : String = DefaultFaceBasePath
var _face_expression : String = ""
var _face_actor_offset : Vector2 = Vector2.ZERO
var _face_command_offset : Vector2 = Vector2.ZERO

## Raised when the player confirms a choice block (0 left / 1 right).
signal choice_confirmed(choice : int)

## Raised once when the dialog box has fully closed (used by cutscene await say()).
signal closed

## The dialog box currently owned by the tree, if any.
static var active : UiDialog = null


## Reference _top: the box sits at the top when the player is low on screen.
var is_top : bool:
	get:
		return _isTop


## True while this dialog box exists; the presenter's is_busy maps onto it.
var is_open : bool:
	get:
		return not _closed and is_inside_tree()


## Last choice confirmed while this box was open (reference Player_GetTextTyperChoice).
var last_choice : int:
	get:
		return _lastChoice


## Number of lines still queued in the dialog service.
func queue_count() -> int:
	var boot_ : GameBootstrap = boot
	if boot_ == null:
		return 0
	return boot_.dialog.count


## True while a TextTyper child is alive (reference instance_exists(_inst)).
func has_typer() -> bool:
	return _typer != null and is_instance_valid(_typer)


## Text of the live typer (mirrors _inst.text).
func current_text() -> String:
	return _typer.text_value if has_typer() else ""


## Measured width of the live paragraph, 0 before the first layout pass.
func text_width() -> float:
	return _typer.text_width if has_typer() else 0.0


## Reference text_typer pause state.
func typer_paused() -> bool:
	return has_typer() and _typer.paused


## True once the live typer has revealed the whole paragraph.
func typer_done() -> bool:
	return has_typer() and _typer.is_done


## Inner fill rectangle of the current top/bottom box in Kristal Textbox coordinates.
func box_inner_rect() -> Rect2:
	return fill_rect(_isTop, _worldLight)


## Outer box rectangle including the 32 px UIBox border.
func box_outer_rect() -> Rect2:
	return outer_rect(_isTop, _worldLight)


## Current portrait sprite (Kristal Textbox.face), or null before the dialog is ready.
func face_sprite() -> Sprite2D:
	if _face_sprite != null and is_instance_valid(_face_sprite):
		return _face_sprite
	return null


## True while a face texture is visible beside the current line.
func face_visible() -> bool:
	var sprite : Sprite2D = face_sprite()
	return sprite != null and sprite.visible and sprite.texture != null


## Texture currently shown in the face slot, or null.
func face_texture() -> Texture2D:
	var sprite : Sprite2D = face_sprite()
	return sprite.texture if sprite != null and sprite.visible else null


## Current portrait base path (actor portrait_path, or "face" after a [facec:...] command).
func face_path() -> String:
	return _face_base_path


## Actor portrait_path of the page (unchanged by [facec:...]).
func face_source_portrait_path() -> String:
	return _face_portrait_path


## Current face expression file name (e.g. "neutral", "smile"), or "".
func face_expression() -> String:
	return _face_expression


## Effective face offset from the anchor: actor portrait_offset + [face:...] x/y offsets.
func face_offset() -> Vector2:
	return _face_actor_offset + _face_command_offset


## Screen-space rectangle covered by the scaled face texture; empty when no face is shown.
func face_rect() -> Rect2:
	if not face_visible():
		return Rect2()
	var texture : Texture2D = _face_sprite.texture
	var sprite_scale : Vector2 = _face_sprite.scale.abs()
	return Rect2(_face_sprite.position, texture.get_size() * sprite_scale)


## Screen-space text origin of the current/next line: Kristal shifts it right by 116 px while
## a face texture is displayed (Textbox:updateTextBounds).
func text_position() -> Vector2:
	return text_position_for(_isTop, _worldLight, face_visible())


## Voice sound path currently configured on the active dialog typer ("" = legacy default).
func voice_sound_path() -> String:
	if _typer != null and is_instance_valid(_typer):
		return _typer.voice_sound
	return ""


## Reference Dialog_Start: create the box when none exists and the player is not in battle.
static func open(boot : GameBootstrap = null) -> UiDialog:
	if boot == null:
		boot = GameBootstrap.instance
	if boot == null:
		return null

	if active != null and is_instance_valid(active) and active.is_open:
		return active

	if boot.player.is_in_battle:
		# TODO(battle): the battle screen owns its own dialog box in the reference engine.
		return null

	var dialog : UiDialog = UiDialog.new()
	dialog.name = "UiDialog"
	# Active is set before add_child so the box is already discoverable (is_open) when its _ready runs.
	active = dialog
	boot.world.ui_layer.add_child(dialog)
	return dialog


func _on_init() -> void:
	active = self
	_isTop = _is_player_low()
	_worldLight = _is_light_world()
	_ensure_face_sprite()

	# Create_0.gml: char_player._moveable_dialog = false
	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_dialog = false


func _on_update(_delta : float) -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or _closed:
		return

	if _typer != null and not is_instance_valid(_typer):
		_typer = null

	if _typer != null:
		return

	# Step_0.gml: pull the next queued line, or destroy the box when the queue is empty.
	if boot_.dialog.count > 0:
		var page : Dictionary = boot_.dialog.take_page()
		var meta_value : Variant = page.get("meta", {})
		var meta : Dictionary = meta_value if meta_value is Dictionary else {}
		_spawn_typer(String(page.get("text", "")), meta)
		return

	close()


## Destroys the box (reference instance_destroy).
func close() -> void:
	if _closed:
		return
	_closed = true
	_emit_closed()
	if is_inside_tree():
		queue_free()


func _emit_closed() -> void:
	if _closedEmitted:
		return
	_closedEmitted = true
	closed.emit()


func _draw_view(view : UiView) -> void:
	# Deltarune overworld textbox: black box with the animated Kristal UIBox border.
	view.draw_dr_box(box_outer_rect())


func _exit_tree() -> void:
	# Make sure an awaited cutscene say() resumes even if the box is freed externally.
	_emit_closed()

	# CleanUp_0.gml restores char_player._moveable_dialog when the box is destroyed. QueueFree
	# defers that to the end of the frame, so a dialog opened again in the same frame (active
	# already points at the new box) must not be unlocked by the outgoing one.
	var wasActive : bool = active == self
	if active == self:
		active = null

	if _view != null and is_instance_valid(_view) and not _view.is_queued_for_deletion():
		_view.queue_free()
	_face_sprite = null
	_created = false

	var player : CharPlayer = _find_player()
	if player != null and wasActive:
		# CleanUp_0.gml: char_player._moveable_dialog = true
		player.moveable_dialog = true
		player.swallow_confirm_until_release()


func _spawn_typer(text : String, meta : Dictionary = {}) -> void:
	_typer = null
	# Cutscene pages may force the top/bottom box placement regardless of player position.
	var box_top_value : Variant = meta.get("box_top", null)
	if box_top_value is bool:
		_isTop = box_top_value
		_redraw()
	# Configure the Kristal-style portrait before creating the typer so a default face already
	# reserves its 116 px text column on the first frame.
	_reset_face(meta)

	# Text starts at Textbox:init text_x = 2, text_y = -4 relative to the fill rect (light/dark),
	# so bottom (58,339) and top (58,29). DrDialogPrefix keeps the engine typewriter 36 px pitch.
	var typer : TextTyper = TextTyper.new()
	typer.name = "DialogText"
	typer.position = text_position()
	var voice_path : String = OverworldActors.voice_sound_for_meta(meta)
	if not voice_path.is_empty():
		typer.voice_sound = voice_path
	typer.text_value = UiStyle.DrDialogPrefix + text + "{pause}{end}"
	typer.choice_confirmed.connect(_on_typer_choice_confirmed)
	typer.dr_command.connect(_on_typer_dr_command)

	_view.add_child(typer)
	_typer = typer
	_redraw()


func _on_typer_choice_confirmed(choice : int) -> void:
	_lastChoice = choice
	choice_confirmed.emit(choice)


func _ensure_face_sprite() -> void:
	if _view == null:
		return
	_face_sprite = _view.get_node_or_null("Face") as Sprite2D
	if _face_sprite != null:
		return
	_face_sprite = Sprite2D.new()
	_face_sprite.name = "Face"
	_face_sprite.centered = false
	_face_sprite.scale = FaceScale
	_face_sprite.visible = false
	_view.add_child(_face_sprite)


## Metadata keys read from a DialogService page:
##   portrait_path   actor's Kristal portrait base path (e.g. "face/ralsei_hat")
##   portrait_offset actor's Kristal portrait_offset (Vector2)
##   face            expression file name shown before any [face:...] command
func _reset_face(meta : Dictionary) -> void:
	var path_value : Variant = meta.get("portrait_path", "")
	_face_portrait_path = String(path_value) if path_value != null else ""
	_face_base_path = _face_portrait_path if not _face_portrait_path.is_empty() else DefaultFaceBasePath

	var face_value : Variant = meta.get("face", "")
	_face_expression = String(face_value).strip_edges() if face_value != null else ""

	var offset_value : Variant = meta.get("portrait_offset", Vector2.ZERO)
	if offset_value is Vector2:
		_face_actor_offset = offset_value
	elif offset_value is Array and offset_value.size() >= 2:
		_face_actor_offset = Vector2(float(offset_value[0]), float(offset_value[1]))
	else:
		_face_actor_offset = Vector2.ZERO
	_face_command_offset = Vector2.ZERO
	_refresh_face()


## Applies [face:expression,x,y] / [facec:expression,x,y] markup as it is typed (Kristal
## Textbox:setFace). Empty expression or a missing texture hides the face and pulls the text back.
func _on_typer_dr_command(command : String, arguments : PackedStringArray) -> void:
	match command:
		"face":
			_face_expression = arguments[0].strip_edges() if arguments.size() > 0 else ""
			_face_command_offset = Vector2(
				_face_argument_float(arguments, 1), _face_argument_float(arguments, 2))
			_refresh_face()
		"facec":
			_face_base_path = DefaultFaceBasePath
			_face_expression = arguments[0].strip_edges() if arguments.size() > 0 else ""
			# Kristal subtracts the actor offset before setFace adds it back, so [facec] offsets
			# are absolute from the textbox face anchor.
			_face_command_offset = Vector2(
				_face_argument_float(arguments, 1), _face_argument_float(arguments, 2)) \
				- _face_actor_offset
			_refresh_face()


static func _face_argument_float(arguments : PackedStringArray, index : int) -> float:
	if index < 0 or index >= arguments.size():
		return 0.0
	var text_value : String = arguments[index].strip_edges()
	if text_value.is_empty() or not text_value.is_valid_float():
		return 0.0
	return text_value.to_float()


func _is_light_world() -> bool:
	var boot_ : GameBootstrap = boot
	return boot_ != null and boot_.party != null \
		and boot_.party.get_world_mode() == OverworldRules.WorldMode.LIGHT


func _face_anchor() -> Vector2:
	return FaceLightAnchor if _worldLight else FaceDarkAnchor


func _refresh_face() -> void:
	if _face_sprite == null or not is_instance_valid(_face_sprite):
		return
	var texture : Texture2D = DrFaceLibrary.texture(_face_base_path, _face_expression)
	_face_sprite.texture = texture
	_face_sprite.visible = texture != null
	if texture != null:
		_face_sprite.scale = FaceScale
		_face_sprite.position = box_inner_rect().position + _face_anchor() \
			+ _face_actor_offset + _face_command_offset
	if has_typer():
		_typer.position = text_position()
