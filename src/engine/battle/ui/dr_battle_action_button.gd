class_name DrBattleActionButton
extends Node2D
## One DR action button (FIGHT / ACT / MAGIC / ITEM / SPARE / DEFEND), ported from Kristal's
## actionbutton.lua and ui/buttons/*.lua. The node is a child of [DrBattleActionBox] at the
## reference local position (x, 21) with origin (0.5, 13/32).

## Action id: "fight", "act", "magic", "item", "spare" or "defend".
var button_id : String = "fight"

## Owning action box (for active/hover checks).
var action_box : DrBattleActionBox = null

## True when this button belongs to the currently selecting party member.
var active : bool = false

## True while the player is hovering this button.
var hovered : bool = false

## Disabled buttons use the `_d` texture and are skipped by selection.
var disabled : bool = false

## Special glow (SPARE at 100% MERCY, MAGIC while a TIRED enemy is present and usable).
var special : bool = false

## Animation clock in seconds for the special pulse (sin(time * 5)).
var pulse_time : float = 0.0

var auto_update : bool = true


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		pulse_time += delta
		queue_redraw()


## Advances the glow clock manually (tests call this with auto_update disabled).
func step(delta : float) -> void:
	pulse_time += delta
	queue_redraw()


func is_active_button() -> bool:
	return active and action_box != null and action_box.active


func get_texture_state() -> String:
	if disabled:
		return "disabled"
	if is_active_button() and hovered:
		return "hover"
	return "normal"


## Current texture path (relative to assets/dr/sprites/ui/battle/).
func get_texture_name() -> String:
	return DrBattleUiTheme.action_button_texture_name(button_id, get_texture_state())


func get_texture() -> Texture2D:
	var texture : Texture2D = DrBattleAssets.battle_texture(get_texture_name())
	if texture == null:
		texture = DrBattleAssets.battle_texture(
			DrBattleUiTheme.action_button_texture_name("exclamation", get_texture_state()))
	return texture


func get_special_texture() -> Texture2D:
	return DrBattleAssets.battle_texture(
		DrBattleUiTheme.action_button_texture_name(button_id, "special"))


## Reference ActionButton:draw pulse alpha: 0.4 + sin(time * 30 / 6) * 0.4.
func special_alpha() -> float:
	return clampf(DrBattleUiTheme.ACTION_BUTTON_SPECIAL_PULSE_BASE
		+ sin(pulse_time * 5.0) * DrBattleUiTheme.ACTION_BUTTON_SPECIAL_PULSE_AMOUNT, 0.0, 1.0)


func should_draw_special() -> bool:
	return not disabled and is_active_button() and not hovered and special


func _draw() -> void:
	var origin : Vector2 = Vector2(
		DrBattleUiTheme.ACTION_BUTTON_SIZE.x * DrBattleUiTheme.ACTION_BUTTON_ORIGIN.x,
		DrBattleUiTheme.ACTION_BUTTON_SIZE.y * DrBattleUiTheme.ACTION_BUTTON_ORIGIN.y)
	var draw_pos : Vector2 = -origin

	var texture : Texture2D = get_texture()
	if texture != null:
		draw_texture(texture, draw_pos)

	if should_draw_special():
		var special_texture : Texture2D = get_special_texture()
		if special_texture != null:
			draw_texture(special_texture, draw_pos, Color(1.0, 1.0, 1.0, special_alpha()))
