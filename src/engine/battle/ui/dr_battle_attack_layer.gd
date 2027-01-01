class_name DrBattleAttackLayer
extends Node2D
## Multi-attacker DR FIGHT timing minigame layer drawn inside the BattleUi action area.
##
## Ported from Kristal's attackbox.lua / attackbar.lua / BattleUI:beginAttack: every selected
## FIGHT party member gets an attack box at once on their own party row (y=40+38*index) with
## Kristal's staggered bolt offsets (first offset 30-1, later ones + random 0/10/15), instead of
## starting attackers one at a time.

var battle : Battle = null
var flow : DrBattleFlow = null

var active : bool = false
var boxes : Array[DrBattleAttackBox] = []

## Legacy compatibility fields mirroring the first box.
var attacker : BattleAction = null
var member : BattlePartyMember = null
var char_index : int = 0
var row_y : float = 40.0
var target_x : float = DrBattleUiTheme.ATTACK_BOX_TARGET_X
var bolt_x : float = 0.0
var bolt_start_x : float = 0.0
var bolt_speed : float = DrBattleUiTheme.ATTACK_BOX_BOLT_SPEED
var crit_box_size : int = 1
var bolt_alive : bool = false
var attacked : bool = false
var flash : float = 0.0
var hit_color : Color = Color.WHITE

var _press_texture : Texture2D = null
var _anim_time : float = 0.0


func _ready() -> void:
	# Above BattleUi's own draw (background), the action boxes (z=0) and the menu-layer
	# attack lines (z=10), while staying inside the UI above the arena fill.
	z_index = 20
	visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_press_texture = DrBattleAssets.battle_texture("press")


## Starts the timing minigame for ALL queued attackers simultaneously.
func begin_attacks(actions : Array[BattleAction], p_battle : Battle, p_flow : DrBattleFlow) -> void:
	battle = p_battle
	flow = p_flow
	boxes.clear()
	if battle == null or actions.is_empty():
		finish()
		return
	var last_offset : float = -1.0
	var offset : float = 0.0
	var count : int = actions.size()
	for i : int in range(count):
		var action : BattleAction = actions[i]
		if action == null:
			continue
		offset += last_offset
		var acting_member : BattlePartyMember = battle.party_members[action.character_index] \
			if action.character_index >= 0 and action.character_index < battle.party_members.size() else null
		var box : DrBattleAttackBox = DrBattleAttackBox.new()
		box.setup(p_flow, battle, action, acting_member, action.character_index, 30.0 + offset)
		boxes.append(box)
		if i < count - 1 and not is_zero_approx(last_offset):
			last_offset = float([0, 10, 15][randi_range(0, 2)])
		else:
			last_offset = float([10, 15][randi_range(0, 1)])
	active = not boxes.is_empty()
	visible = active
	_anim_time = 0.0
	_sync_legacy_fields()
	queue_redraw()


## Legacy single-attacker entry (kept for tools/tests; creates one box).
func begin_attack(p_member : BattlePartyMember, p_char_index : int, p_action : BattleAction,
		start_offset_units : float = 15.0) -> void:
	boxes.clear()
	if p_action == null or battle == null:
		finish()
		return
	var box : DrBattleAttackBox = DrBattleAttackBox.new()
	box.setup(flow, battle, p_action, p_member, p_char_index, start_offset_units)
	boxes.append(box)
	active = true
	visible = true
	_sync_legacy_fields()
	queue_redraw()


func _sync_legacy_fields() -> void:
	if boxes.is_empty():
		attacker = null
		member = null
		bolt_alive = false
		attacked = false
		bolt_x = 0.0
		bolt_start_x = 0.0
		return
	var box : DrBattleAttackBox = boxes[0]
	attacker = box.action
	member = box.member
	char_index = box.char_index
	row_y = box.row_y
	target_x = box.target_x
	bolt_speed = box.bolt_speed
	bolt_start_x = box.bolt_start_x
	bolt_x = box.bolt_x
	crit_box_size = box.crit_box_size
	bolt_alive = box.bolt_alive
	attacked = box.attacked
	flash = box.flash
	hit_color = box.hit_color


func finish() -> void:
	active = false
	boxes.clear()
	attacker = null
	member = null
	bolt_alive = false
	visible = false
	queue_redraw()


func remaining_unattacked() -> int:
	var count : int = 0
	for box : DrBattleAttackBox in boxes:
		if not box.attacked:
			count += 1
	return count


func box_for_member(member_index : int) -> DrBattleAttackBox:
	for box : DrBattleAttackBox in boxes:
		if box.char_index == member_index:
			return box
	return null


func find_closest_boxes() -> Array[DrBattleAttackBox]:
	# Kristal handleAttackingInput: among unattacked boxes with -5 < close < 15, hit all boxes
	# sharing the smallest close value.
	var result : Array[DrBattleAttackBox] = []
	var closest : float = INF
	for box : DrBattleAttackBox in boxes:
		if box.attacked:
			continue
		var close : float = float(box.get_close())
		if close >= 15.0 or close <= -5.0:
			continue
		if close < closest:
			closest = close
			result = [box]
		elif close == closest:
			result.append(box)
	return result


func step(delta : float) -> void:
	if not active:
		return
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_anim_time += dt_mult
	for box : DrBattleAttackBox in boxes:
		box.step(delta)
	_sync_legacy_fields()
	queue_redraw()


func get_close() -> int:
	if boxes.is_empty():
		return 0
	# Prefer the first unattacked box (single-attacker behavior / tests).
	for box : DrBattleAttackBox in boxes:
		if not box.attacked:
			return box.get_close()
	return boxes[0].get_close()


## Resolves the legacy single-box timing press. Returns Kristal points.
func hit() -> int:
	for box : DrBattleAttackBox in boxes:
		if not box.attacked:
			var result : int = box.hit(box.get_close())
			_sync_legacy_fields()
			queue_redraw()
			return result
	return 0


func miss() -> void:
	for box : DrBattleAttackBox in boxes:
		if not box.attacked:
			box.miss()
	_sync_legacy_fields()
	queue_redraw()


## Kristal AttackBox:hit() points table.
static func points_for_close(close : int, crit_size : int = 1) -> int:
	var p : int = absi(close)
	if p < maxi(1, crit_size):
		return 150
	if p == 1:
		return 120
	if p == 2:
		return 110
	if p < 15:
		return 100 - p * 2
	return 0


func _draw() -> void:
	if not active:
		return
	for box : DrBattleAttackBox in boxes:
		_draw_box(box)


func _draw_box(box : DrBattleAttackBox) -> void:
	if box.member == null:
		return
	var y : float = box.row_y
	# Fading afterimage trail behind the live bolt (Kristal AttackBox afterimages, each alpha
	# starts at 0.4 and fades toward 0 independently, including after a hit).
	for i : int in range(box.afterimages.size()):
		var alpha : float = box.afterimage_alphas[i] \
			if i < box.afterimage_alphas.size() else 0.0
		if alpha <= 0.0:
			continue
		draw_rect(Rect2(box.afterimages[i], y, DrBattleUiTheme.ATTACK_BOX_BOLT_SIZE.x,
			DrBattleUiTheme.ATTACK_BOX_BOLT_SIZE.y), Color(box.member.attack_bar_color.r,
			box.member.attack_bar_color.g, box.member.attack_bar_color.b, alpha))

	if _press_texture != null and not box.attacked:
		draw_texture(_press_texture, Vector2(DrBattleUiTheme.ATTACK_BOX_PRESS_POSITION.x,
			y + DrBattleUiTheme.ATTACK_BOX_PRESS_POSITION.y))

	if box.head_texture != null:
		var head_center : Vector2 = Vector2(DrBattleUiTheme.ATTACK_BOX_HEAD_OFFSET.x,
			y + DrBattleUiTheme.ATTACK_BOX_HEAD_OFFSET.y)
		var head_size : Vector2 = box.head_texture.get_size()
		draw_texture_rect(box.head_texture, Rect2(head_center - head_size * 0.5, head_size), false,
			Color.WHITE)

	# Attack box outline at (80, y+1) 123x36 with line width 2.
	var box_color : Color = box.member.attack_box_color.lerp(Color.WHITE, box.flash)
	var box_pos : Vector2 = Vector2(DrBattleUiTheme.ATTACK_BOX_REFERENCE_LEFT,
		y + DrBattleUiTheme.ATTACK_BOX_REFERENCE_Y)
	var box_size : Vector2 = Vector2(DrBattleUiTheme.ATTACK_BOX_REFERENCE_WIDTH,
		DrBattleUiTheme.ATTACK_BOX_REFERENCE_HEIGHT)
	draw_rect(Rect2(box_pos, box_size), box_color, false, 2.0)

	# Crit target box: width 6 + 8*(crit_size-1) (+1 when crit_size > 1), outline in bar color,
	# black interior.
	var target_width : float = 6.0 + DrBattleUiTheme.ATTACK_BOX_BOLT_SIZE.x * float(maxi(1, box.crit_box_size) - 1)
	if box.crit_box_size > 1:
		target_width += 1.0
	var target_pos : Vector2 = Vector2(box.target_x - 1.0, y + DrBattleUiTheme.ATTACK_BOX_TARGET_Y)
	draw_rect(Rect2(target_pos, Vector2(target_width + 2.0, DrBattleUiTheme.ATTACK_BOX_TARGET_HEIGHT)),
		box.member.attack_bar_color, false, 2.0)
	draw_rect(Rect2(Vector2(box.target_x, y + DrBattleUiTheme.ATTACK_BOX_TARGET_Y + 1.0),
		Vector2(target_width, DrBattleUiTheme.ATTACK_BOX_TARGET_HEIGHT - 2.0)), Color.BLACK)

	if box.bolt_alive:
		var bolt_color : Color = box.member.attack_bar_color
		draw_rect(Rect2(box.bolt_x, y, DrBattleUiTheme.ATTACK_BOX_BOLT_SIZE.x,
			DrBattleUiTheme.ATTACK_BOX_BOLT_SIZE.y), bolt_color)
	elif box.bursting and box.burst_alpha > 0.0:
		# Kristal AttackBar:burst(): the hit bolt expands around its centre while fading out.
		var base_size : Vector2 = DrBattleUiTheme.ATTACK_BOX_BOLT_SIZE
		var centre : Vector2 = Vector2(box.bolt_x + base_size.x * 0.5,
			y + base_size.y * 0.5)
		var burst_size : Vector2 = base_size * box.burst_scale
		draw_rect(Rect2(centre - burst_size * 0.5, burst_size),
			Color(box.hit_color.r, box.hit_color.g, box.hit_color.b,
				clampf(box.burst_alpha, 0.0, 1.0)))
