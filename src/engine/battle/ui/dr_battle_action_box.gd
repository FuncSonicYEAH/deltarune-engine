class_name DrBattleActionBox
extends Node2D
## One party member's ActionBox in the DR battle UI, ported from Kristal's actionbox.lua and
## actionboxdisplay.lua.
##
## Draws the selection matrix (black backing + sine lines), the static action-strip box and the
## raised header/HP box; owns the member's [DrBattleActionButton] children at y=21.

var model : BattleUiModel = null
var member : BattlePartyMember = null
var index : int = 0
var party_count : int = 1

## True while this box belongs to the currently selecting party member.
var active : bool = false

## Action id currently hovered on this box (mapped from the legacy menu choice in phase 2).
var hovered_action_id : String = "fight"

## Reference selected_button (1-based index into selectable buttons).
var selected_button : int = 1

## True only while this box is actively selecting and the member has no committed action.
var buttons_visible : bool = true

## Reference box.y animation value (0 resting, -32 raised when selected).
var box_y : float = 0.0

## Reference data_offset: UI transition lag applied to header/head/name/HP contents.
var data_offset : float = 0.0

## Reference selection_siner (advances 2 per 30 Hz tick).
var selection_siner : float = 0.0

var buttons : Array[DrBattleActionButton] = []

var auto_update : bool = true

var _button_ids_key : String = ""


func setup(p_model : BattleUiModel, p_member : BattlePartyMember, p_index : int, p_count : int) -> void:
	model = p_model
	member = p_member
	index = p_index
	party_count = p_count
	position = Vector2(DrBattleUiTheme.action_box_x(index, party_count), 0.0)
	_rebuild_buttons()


## Re-evaluates active/hover/special button flags from the presentation model.
func update_from_model(p_model : BattleUiModel, selection_enabled : bool = true) -> void:
	model = p_model
	if model != null:
		var updated_member : BattlePartyMember = model.party_member(index)
		if updated_member != null and updated_member != member:
			member = updated_member
		party_count = maxi(1, model.party_count())
		position = Vector2(DrBattleUiTheme.action_box_x(index, party_count), 0.0)
		active = selection_enabled and index == model.selected_party_index
		hovered_action_id = model.hovered_action_id
		_rebuild_buttons_if_needed()
	else:
		active = false

	selected_button = _selectable_index_for_id(hovered_action_id)
	# Only the party member currently choosing an action shows their option buttons; other
	# members (not yet selecting or already committed) hide theirs.
	buttons_visible = active and (member == null or member.selected_action.is_empty())
	for button : DrBattleActionButton in buttons:
		button.action_box = self
		button.active = active
		button.disabled = false
		button.hovered = button.button_id == hovered_action_id
		button.special = _button_has_special(button.button_id)
		button.visible = buttons_visible


func _button_has_special(button_id : String) -> bool:
	if model == null or member == null:
		return false
	match button_id:
		"spare":
			return model.has_full_mercy_enemy()
		"magic":
			return member.has_spells and model.has_tired_enemy()
		_:
			return false


func _selectable_index_for_id(button_id : String) -> int:
	var selectable_index : int = 0
	for button : DrBattleActionButton in buttons:
		if button.disabled:
			continue
		selectable_index += 1
		if button.button_id == button_id:
			return selectable_index
	return 1


func _desired_button_ids() -> Array[String]:
	if member == null:
		var all_ids : Array[String] = []
		all_ids.assign(DrBattleUiTheme.ACTION_BUTTON_IDS)
		return all_ids
	return member.available_action_ids()


func _rebuild_buttons_if_needed() -> void:
	var ids : Array[String] = _desired_button_ids()
	var key : String = ",".join(ids)
	if key != _button_ids_key or buttons.size() != ids.size():
		_rebuild_buttons()


func _rebuild_buttons() -> void:
	var ids : Array[String] = _desired_button_ids()
	var key : String = ",".join(ids)
	if key == _button_ids_key and buttons.size() == ids.size() and not buttons.is_empty():
		return
	_button_ids_key = key
	for button : DrBattleActionButton in buttons:
		if is_instance_valid(button):
			button.queue_free()
	buttons.clear()

	var count : int = ids.size()
	for i : int in range(count):
		var button : DrBattleActionButton = DrBattleActionButton.new()
		button.name = "Button_" + ids[i]
		button.button_id = ids[i]
		button.action_box = self
		button.position = Vector2(DrBattleUiTheme.action_button_x(i, count), DrBattleUiTheme.ACTION_BUTTON_Y)
		add_child(button)
		buttons.append(button)


## Selectable buttons (reference ActionBox:getSelectableButtons).
func get_selectable_buttons() -> Array[DrBattleActionButton]:
	var result : Array[DrBattleActionButton] = []
	for button : DrBattleActionButton in buttons:
		if not button.disabled:
			result.append(button)
	return result


## Returns the button node with the given action id, or null.
func get_button(button_id : String) -> DrBattleActionButton:
	for button : DrBattleActionButton in buttons:
		if button.button_id == button_id:
			return button
	return null


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


## Advances selection animation and raised-box movement (tests call this directly).
func step(delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	selection_siner += 2.0 * dt_mult
	box_y = advance_box_y(box_y, active, dt_mult)
	queue_redraw()


## Kristal ActionBox:animateBox(), one update with dt_mult reference ticks.
static func advance_box_y(current : float, selected : bool, dt_mult : float) -> float:
	var y : float = current
	if selected:
		if y > -32.0:
			y -= 2.0 * dt_mult
		if y > -24.0:
			y -= 4.0 * dt_mult
		if y > -16.0:
			y -= 6.0 * dt_mult
		if y > -8.0:
			y -= 8.0 * dt_mult
		if y < -32.0:
			y = -32.0
	else:
		if y < -14.0:
			y += 15.0 * dt_mult
		else:
			y = 0.0
		if y > 0.0:
			y = 0.0
	return y


func _draw() -> void:
	_draw_selection_matrix()
	_draw_action_box()
	_draw_raised_box()
	_draw_header_content()


func _member_color() -> Color:
	return member.color if member != null else Color.WHITE


func _draw_selection_matrix() -> void:
	# Reference ActionBox:drawSelectionMatrix(): black matrix backing plus 12 vertical sine lines.
	DrBattleUiDraw.rect(self, DrBattleUiTheme.ACTION_BOX_SELECTION_BG, Color.BLACK)
	if not active:
		return
	var color : Color = _member_color()
	for i : int in range(12):
		var siner : float = selection_siner + float(i) * (10.0 * PI)
		var sin_value : float = sin(siner / 60.0)
		var cos_value : float = cos(siner / 60.0)
		if cos_value >= 0.0:
			continue
		var alpha : float = clampf(color.a * sin_value, 0.0, 1.0)
		if alpha <= 0.0:
			continue
		var line_color : Color = Color(color.r, color.g, color.b, alpha)
		var x1 : float = 1.0 - sin_value * 30.0 + 30.0
		var x2 : float = 211.0 + sin_value * 30.0 - 30.0
		draw_line(Vector2(x1, 0.0), Vector2(x1, 37.0), line_color, 2.0)
		draw_line(Vector2(x2, 0.0), Vector2(x2, 37.0), line_color, 2.0)


func _draw_action_box() -> void:
	# Static lower box accent (ActionBox:drawActionBox).
	if active:
		var color : Color = _member_color()
		draw_line(Vector2(1.0, 2.0), Vector2(1.0, 37.0), color, 2.0)
		draw_line(Vector2(212.0, 2.0), Vector2(212.0, 37.0), color, 2.0)
		draw_line(Vector2(0.0, 6.0), Vector2(212.0, 6.0), color, 2.0)


func _draw_raised_box() -> void:
	var y : float = box_y
	var line_color : Color = _member_color() if active else BattlePalette.ACTION_STRIP
	# ActionBoxDisplay top line (0,1)-(213,1), line width 2.
	draw_line(Vector2(0.0, y + DrBattleUiTheme.ACTION_BOX_LINE_Y),
		Vector2(DrBattleUiTheme.ACTION_BOX_WIDTH, y + DrBattleUiTheme.ACTION_BOX_LINE_Y), line_color, 2.0)

	if active:
		var color : Color = _member_color()
		draw_line(Vector2(1.0, y + 2.0), Vector2(1.0, y + 36.0), color, 2.0)
		draw_line(Vector2(212.0, y + 2.0), Vector2(212.0, y + 36.0), color, 2.0)

	# ActionBoxDisplay draws the fill and HP bar even when this box is not selecting (e.g.
	# during the enemy turn while the box descends to rest with its option buttons hidden).
	DrBattleUiDraw.rect(self, Rect2(2.0, y + 2.0, 209.0, 35.0), BattlePalette.ACTION_FILL)

	# HP bar backing and fill.
	var bar_y : float = y + DrBattleUiTheme.ACTION_HP_BAR_POSITION.y - data_offset
	DrBattleUiDraw.rect(self, Rect2(DrBattleUiTheme.ACTION_HP_BAR_POSITION.x, bar_y,
		DrBattleUiTheme.ACTION_HP_BAR_SIZE.x, DrBattleUiTheme.ACTION_HP_BAR_SIZE.y),
		BattlePalette.ACTION_HEALTH_BG)
	if member != null:
		var health_width : float = member.hp_ratio() * DrBattleUiTheme.ACTION_HP_BAR_SIZE.x
		if member.hp > 0 and health_width > 0.0:
			DrBattleUiDraw.rect(self, Rect2(DrBattleUiTheme.ACTION_HP_BAR_POSITION.x, bar_y,
				ceilf(health_width), DrBattleUiTheme.ACTION_HP_BAR_SIZE.y), _member_color())


func _draw_header_content() -> void:
	if member == null:
		return
	var y_offset : float = box_y - data_offset

	# Head icon at (13, 11 - data_offset).
	if member.head_icon != null:
		draw_texture(member.head_icon,
			Vector2(DrBattleUiTheme.ACTION_HEAD_POSITION.x, DrBattleUiTheme.ACTION_HEAD_POSITION.y + y_offset))

	# Name sprite at (51, 14 - data_offset), with the reference letter-spaced fallback text.
	if member.name_sprite != null:
		draw_texture(member.name_sprite,
			Vector2(DrBattleUiTheme.ACTION_NAME_POSITION.x, DrBattleUiTheme.ACTION_NAME_POSITION.y + y_offset))
	else:
		var name_font : Font = DrBattleAssets.font(&"small")
		if name_font != null:
			var display : String = member.display_name.to_upper()
			var text_x : float = DrBattleUiTheme.ACTION_NAME_POSITION.x
			var spacing : float = DrBattleUiTheme.ACTION_NAME_SPACING - float(display.length())
			for i : int in range(display.length()):
				var letter : String = display[i]
				DrBattleUiDraw.text(self, name_font,
					Vector2(text_x, DrBattleUiTheme.ACTION_NAME_POSITION.y + y_offset - 1.0),
					letter, Color.WHITE, DrBattleUiTheme.FONT_SMALL_SIZE)
				text_x += DrBattleUiDraw.text_width(name_font, letter, DrBattleUiTheme.FONT_SMALL_SIZE) + spacing

	# HP label (`ui/hp`) at (109, 22 - data_offset).
	var hp_label : Texture2D = DrBattleAssets.ui_texture("hp")
	if hp_label != null:
		draw_texture(hp_label, Vector2(DrBattleUiTheme.ACTION_HP_LABEL_POSITION.x,
			DrBattleUiTheme.ACTION_HP_LABEL_POSITION.y + y_offset))

	# HP numbers in Kristal's smallnumbers image font.
	var hp_font : Font = DrBattleAssets.font(&"smallnumbers")
	if hp_font == null:
		return
	var text_y : float = y_offset + DrBattleUiTheme.ACTION_HP_TEXT_Y
	var color : Color = member.health_text_color()
	var hp_text : String = str(member.hp)
	var hp_x : float = DrBattleUiTheme.ACTION_HP_TEXT_VALUE_X \
		- float(maxi(0, hp_text.length() - 1)) * DrBattleUiTheme.FONT_SMALLNUMBERS_ADVANCE
	DrBattleUiDraw.text(self, hp_font, Vector2(hp_x, text_y), hp_text, color,
		DrBattleUiTheme.FONT_SMALLNUMBERS_SIZE)
	DrBattleUiDraw.text(self, hp_font, Vector2(DrBattleUiTheme.ACTION_HP_TEXT_SLASH_X, text_y), "/",
		BattlePalette.ACTION_HEALTH_TEXT, DrBattleUiTheme.FONT_SMALLNUMBERS_SIZE)
	var max_text : String = str(member.hp_max)
	var max_x : float = DrBattleUiTheme.ACTION_HP_TEXT_MAX_RIGHT_X \
		- float(max_text.length()) * DrBattleUiTheme.FONT_SMALLNUMBERS_ADVANCE
	DrBattleUiDraw.text(self, hp_font, Vector2(max_x, text_y), max_text, color,
		DrBattleUiTheme.FONT_SMALLNUMBERS_SIZE)
