class_name DrBattleDamageNumber
extends Node2D
## Port of Kristal's `effects/damagenumber.lua` (DamageNumber): the floating damage/heal/mercy
## numbers and status image popups (`msg/miss`, `msg/down`, `msg/up`, ...).
##
## Uses the imported Kristal `bignumbers` / `goldnumbers` image fonts and the original `msg/*`
## sprites. Animation is frame-accurate to the 30 Hz reference: after [member delay] ticks the
## number pops with squash/stretch, flies right while bouncing twice, holds for 35 ticks and then
## rises while fading out. `kill_others` requests shorten older sibling numbers the same way.

## Kristal BATTLE_LAYERS["damage_numbers"] sits above the UI; in this port UI is z=300 and the
## Tension bar is z=350, so floating battle numbers use the layer between them.
const LAYER_Z : int = 330

## Kristal physics/timer rate (DTMULT steps per second).
const ReferenceHz : float = 30.0

var type : String = "msg"
var amount : int = 0
var message_name : String = ""
var text : String = ""
var texture_name : String = ""
var color : Color = Color.WHITE
var darken : bool = false
var delay : float = 2.0
var kill_delay : float = 0.0
var kill_others : bool = false
var killed_by_others : bool = true

## Reference animation state (public so tests/tools can inspect it).
var timer : float = 0.0
var killing : bool = false
var kill : float = 0.0
var kill_timer : float = 0.0
var bounces : int = 0
var stretch : float = 0.2
var stretch_done : bool = false
var start_x : float = NAN
var start_y : float = NAN
var speed_x : float = 0.0
var speed_y : float = 0.0
var start_speed_y : float = 0.0
var do_once : bool = false

var width : float = 0.0
var height : float = 20.0

## Movement multiplier for non-battle contexts (overworld uses 0.5 because its camera is 2x
## and world coordinates are half of screen pixels).
var motion_scale : float = 1.0
## Z layer written by _ready (overworld popups render above room actors/bullets).
var layer_z : int = LAYER_Z
## Right clamp for the popup (overworld leaves it effectively unbounded inside the room).
var max_x : float = 600.0

var auto_update : bool = true
var _texture : Texture2D = null
var _font_name : String = ""
var _started : bool = false
var _finished : bool = false


func setup(p_type : String, arg : Variant, p_color : Color = Color.WHITE,
		p_delay : float = 2.0) -> void:
	type = p_type if not p_type.is_empty() else "msg"
	color = p_color
	delay = p_delay
	amount = 0
	message_name = ""
	text = ""
	texture_name = ""
	_texture = null
	_font_name = ""
	darken = false

	match type:
		"msg":
			message_name = String(arg) if arg != null else "miss"
			if not message_name.begins_with("msg/"):
				message_name = "msg/" + message_name
			texture_name = message_name
			_texture = DrBattleAssets.battle_texture(texture_name)
			if _texture != null:
				width = float(_texture.get_width())
				height = float(_texture.get_height())
			else:
				width = 0.0
				height = 0.0
		"mercy":
			_font_name = DrBattleNumberFont.GOLDNUMBERS
			amount = _to_int(arg)
			if amount == 100:
				type = "msg"
				message_name = "msg/mercy"
				texture_name = message_name
				_texture = DrBattleAssets.battle_texture(texture_name)
				if _texture != null:
					width = float(_texture.get_width())
					height = float(_texture.get_height())
			else:
				if amount < 0:
					text = "%d%%" % amount
					darken = true
				else:
					text = "+%d%%" % amount
				width = DrBattleNumberFont.text_width(_font_name, text)
				height = DrBattleNumberFont.GLYPH_SIZE.y
		_:
			# "damage", "heal" (and any other numeric type) use bignumbers.
			_font_name = DrBattleNumberFont.BIGNUMBERS
			amount = _to_int(arg)
			text = str(amount)
			width = DrBattleNumberFont.text_width(_font_name, text)
			height = DrBattleNumberFont.GLYPH_SIZE.y


static func _to_int(value : Variant) -> int:
	if value == null:
		return 0
	if value is int:
		return value as int
	if value is float:
		return int(roundf(value as float))
	return int(String(value).to_int())


func _ready() -> void:
	z_index = layer_z
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_kill_others()


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


## Kristal DamageNumber:onAdd sibling interaction.
func _apply_kill_others() -> void:
	var parent : Node = get_parent()
	if parent == null:
		return
	for child : Node in parent.get_children():
		if child == self or not (child is DrBattleDamageNumber):
			continue
		var other : DrBattleDamageNumber = child as DrBattleDamageNumber
		if kill_others:
			if other.timer >= 1.0 and other.killed_by_others:
				other.killing = true
		else:
			other.kill_timer = 0.0
	killing = false


## Advances the reference animation by [param delta] seconds (tests call this with auto_update off).
func step(delta : float) -> void:
	if _finished or delta <= 0.0:
		return
	if not _started:
		_started = true
		start_x = position.x
		start_y = position.y

	var dt : float = delta * ReferenceHz

	# Object:update() physics runs before DamageNumber:update()'s velocity adjustments.
	if speed_x != 0.0 or speed_y != 0.0:
		position += Vector2(speed_x, speed_y) * dt

	timer += dt

	if timer >= delay and not do_once:
		do_once = true
		speed_x = 10.0 * motion_scale
		speed_y = (-5.0 - randf() * 2.0) * motion_scale
		start_speed_y = speed_y

	if timer >= delay:
		speed_x = move_toward(speed_x, 0.0, dt)

		if bounces < 2:
			speed_y += dt
		if position.y > start_y and not killing:
			position.y = start_y
			speed_y = start_speed_y / 2.0
			bounces += 1
		if bounces >= 2 and not killing:
			speed_y = 0.0
			position.y = start_y

		if not stretch_done:
			stretch += 0.4 * dt
		if stretch >= 1.2:
			stretch = 1.0
			stretch_done = true

		kill_timer += dt
		if kill_timer > 35.0 + kill_delay:
			killing = true
		if killing:
			kill += 0.08 * dt
			position.y -= 4.0 * motion_scale * dt
		if kill > 1.0:
			_finished = true
			queue_free()
			return

	if position.x >= max_x:
		position.x = max_x
	queue_redraw()


## Current reference scale: `setScale(2 - stretch, stretch + kill)`.
func current_scale() -> Vector2:
	return Vector2(2.0 - stretch, stretch + kill)


func is_killing() -> bool:
	return killing


func is_finished() -> bool:
	return _finished


func _draw() -> void:
	if timer < delay:
		return
	var draw_color : Color = color
	if darken:
		draw_color = Color(draw_color.r * 0.75, draw_color.g * 0.75, draw_color.b * 0.75, draw_color.a)
	draw_color.a *= 1.0 - kill

	var scale_x : float = 2.0 - stretch
	var scale_y : float = stretch + kill
	# Reference origin is (1,0) relative to width/height and draws at local (30,0).
	var draw_pos : Vector2 = Vector2(scale_x * (30.0 - width), 0.0)

	if _texture != null:
		draw_texture_rect(_texture,
			Rect2(draw_pos, Vector2(width * scale_x, height * scale_y)), false, draw_color)
	elif not text.is_empty():
		DrBattleNumberFont.draw_text(self, _font_name, text, draw_pos, draw_color,
			Vector2(scale_x, scale_y))


## Spawns an enemy battler status message/number following EnemyBattler:statusMessage
## (`width/2, height/2` -> `center_pos`, +4/+20 offsets, hit_count stacking unless kill).
static func spawn_enemy_status(battle : Battle, enemy : BattleEnemy, p_type : String,
		arg : Variant, p_color : Color = Color.WHITE, kill : bool = false,
		p_delay : float = 2.0, node_name : String = "") -> DrBattleDamageNumber:
	if battle == null or enemy == null or not is_instance_valid(enemy):
		return null
	var offset : float = 0.0 if kill else float(enemy.hit_count) * 20.0
	var spawn_position : Vector2 = enemy.center_pos + Vector2(4.0, 20.0 - offset)
	var popup : DrBattleDamageNumber = DrBattleDamageNumber.new()
	if not node_name.is_empty():
		popup.name = node_name
	elif p_type == "damage" or p_type == "heal" or p_type == "mercy":
		popup.name = "Damage"
	else:
		popup.name = "EnemyStatusPopup"
	popup.setup(p_type, arg, p_color, p_delay)
	popup.kill_others = kill
	popup.position = spawn_position
	battle.add_child(popup, true)
	if not kill:
		enemy.hit_count += 1
	return popup
