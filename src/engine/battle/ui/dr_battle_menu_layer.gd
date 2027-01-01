class_name DrBattleMenuLayer
extends Node2D
## BattleUI menu rendering layer, ported from Kristal's BattleUI:drawState().
##
## Draws the DR in-panel menus above the action arena: MENUSELECT (two-column list, description,
## TP preview, page arrows), ENEMYSELECT (enemy names, comments, HP + MERCY bars and percentages,
## spare/tired marks), PARTYSELECT (name + HP bar rows) and ATTACKING reference lines. Mode and
## selection are read from [BattleUiModel], keeping the drawing decoupled from battle logic.

var model : BattleUiModel = null

## Animation clock in seconds for the page-arrow bob (sin(time * 6) * 2).
var time : float = 0.0
var auto_update : bool = true

var _font_main : Font = null
var _heart : Texture2D = null
var _arrow_down : Texture2D = null
var _sparestar : Texture2D = null
var _tiredmark : Texture2D = null


func _ready() -> void:
	z_index = 10
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_font_main = DrBattleAssets.font(&"main")
	_heart = DrBattleAssets.player_texture("heart")
	_arrow_down = DrBattleAssets.ui_texture("page_arrow_down")
	_sparestar = DrBattleAssets.battle_texture("sparestar")
	_tiredmark = DrBattleAssets.battle_texture("tiredmark")


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


func step(delta : float) -> void:
	time += delta
	queue_redraw()


func get_mode() -> int:
	if model == null:
		return BattleUiModel.Mode.NONE
	return model.get_mode()


## Current heart-cursor local position for the active menu, or Vector2.ZERO when none is drawn.
func heart_position() -> Vector2:
	if model == null:
		return Vector2.ZERO
	match model.get_mode():
		BattleUiModel.Mode.MENU_SELECT:
			return model.menu_heart_position()
		BattleUiModel.Mode.ENEMY_SELECT:
			return Vector2(DrBattleUiTheme.ENEMY_CURSOR_X,
				DrBattleUiTheme.ENEMY_CURSOR_Y + float((model.selected_enemy_index % 3) + 1) * DrBattleUiTheme.ENEMY_ROW_STEP)
		BattleUiModel.Mode.PARTY_SELECT:
			return Vector2(DrBattleUiTheme.PARTY_CURSOR_X,
				DrBattleUiTheme.PARTY_CURSOR_Y + float((model.party_cursor_index() % 3) + 1) * DrBattleUiTheme.PARTY_ROW_STEP)
	return Vector2.ZERO


func _draw() -> void:
	if model == null or _font_main == null:
		return
	match model.get_mode():
		BattleUiModel.Mode.MENU_SELECT:
			_draw_menu_select()
		BattleUiModel.Mode.ENEMY_SELECT:
			_draw_enemy_select()
		BattleUiModel.Mode.PARTY_SELECT:
			_draw_party_select()
		BattleUiModel.Mode.ATTACKING:
			_draw_attacking()


# ---------------------------------------------------------------------------------------
# MENUSELECT
# ---------------------------------------------------------------------------------------

func _draw_menu_select() -> void:
	var page : int = model.menu_page()
	var item_count : int = model.menu_items.size()
	var max_page : int = maxi(0, int(ceil(float(item_count) / 6.0)) - 1)

	_draw_heart(model.menu_heart_position())

	var page_offset : int = page * 6
	var last_index : int = mini(page_offset + 6, item_count)
	for i : int in range(page_offset, last_index):
		var slot : int = i - page_offset
		var column : int = slot % 2
		var row : int = int(floor(float(slot) / 2.0))
		var item : Dictionary = model.menu_items[i]
		var able : bool = bool(item.get("selectable", true))
		var x : float = DrBattleUiTheme.MENU_COLUMN_X[column]
		var y : float = DrBattleUiTheme.MENU_ROW_Y + float(row) * DrBattleUiTheme.MENU_ROW_STEP
		var text_offset : float = 0.0

		# Optional party head icons (Kristal MENUSELECT rows for spells/items).
		var party_value : Variant = item.get("party", null)
		if party_value is Array:
			for party_id_value : Variant in (party_value as Array):
				var party_id : String = String(party_id_value)
				if model.party_member(model.selected_party_index) != null \
						and DrBattleAssets.party_folder(party_id)[0] == model.party_member(model.selected_party_index).base_id:
					continue
				var icon : Texture2D = DrBattleAssets.party_icon(party_id, "head")
				if icon != null:
					draw_texture(icon, Vector2(x + 30.0 + text_offset, y),
						Color.WHITE if able else BattlePalette.GRAY)
					text_offset += 30.0
				elif not party_id.is_empty():
					text_offset += 30.0

		# Optional leading icons.
		var icons_value : Variant = item.get("icons", null)
		if icons_value is Array:
			for icon_value : Variant in (icons_value as Array):
				var icon_entry : Dictionary = _icon_entry(icon_value)
				if bool(icon_entry.get("after", false)):
					continue
				var icon_texture : Texture2D = icon_entry.get("texture") as Texture2D
				var icon_w : float = float(icon_entry.get("width", 0.0))
				if icon_texture != null:
					draw_texture(icon_texture, Vector2(x + 30.0 + text_offset + float(icon_entry.get("x", 0.0)),
						y + float(icon_entry.get("y", 0.0))), Color.WHITE if able else BattlePalette.GRAY)
					icon_w = icon_texture.get_width()
				text_offset += float(icon_entry.get("advance", icon_w))

		var text_color : Color = Color.WHITE
		if not able:
			text_color = BattlePalette.GRAY
		else:
			var color_value : Variant = item.get("color", null)
			if color_value is Color:
				text_color = color_value as Color
		var name_text : String = String(item.get("name", ""))
		DrBattleUiDraw.text(self, _font_main, Vector2(x + 30.0 + text_offset, y), name_text,
			text_color, DrBattleUiTheme.FONT_MAIN_SIZE)
		text_offset += DrBattleUiDraw.text_width(_font_main, name_text, DrBattleUiTheme.FONT_MAIN_SIZE)

		if icons_value is Array:
			for icon_value : Variant in (icons_value as Array):
				var icon_entry2 : Dictionary = _icon_entry(icon_value)
				if not bool(icon_entry2.get("after", false)):
					continue
				var icon_texture2 : Texture2D = icon_entry2.get("texture") as Texture2D
				if icon_texture2 != null:
					draw_texture(icon_texture2, Vector2(x + 30.0 + text_offset + float(icon_entry2.get("x", 0.0)),
						y + float(icon_entry2.get("y", 0.0))))
					text_offset += float(icon_entry2.get("advance", icon_texture2.get_width()))

	# Description and TP percentage for the currently selected item.
	var current_item : Dictionary = model.current_menu_item()
	if not current_item.is_empty():
		var description : String = String(current_item.get("description", ""))
		if not description.is_empty():
			var desc_color : Color = BattlePalette.GRAY
			# Battle descriptions are short authored strings with explicit line breaks: `&`
			# (the dialog line-break markup) or legacy newlines (e.g. "Rude\nDamage").
			var desc_lines : PackedStringArray = description.replace("&", "\n").split("\n", true)
			for desc_i : int in range(desc_lines.size()):
				DrBattleUiDraw.text(self, _font_main,
					Vector2(DrBattleUiTheme.MENU_DESC_X,
						DrBattleUiTheme.MENU_DESC_Y + float(desc_i) * 28.0),
					desc_lines[desc_i], desc_color, DrBattleUiTheme.FONT_MAIN_SIZE)
		var tp_value : float = float(current_item.get("tp", 0.0))
		if not is_zero_approx(tp_value):
			var max_tension : float = maxf(model.max_tension_internal, 0.0001)
			var tp_text : String = "%d%% TP" % int(floor((tp_value / max_tension) * 100.0))
			var tp_color : Color = BattlePalette.tension_desc(model.reduced_tension)
			DrBattleUiDraw.text(self, _font_main, DrBattleUiTheme.MENU_TP_PREVIEW_POSITION, tp_text,
				tp_color, DrBattleUiTheme.FONT_MAIN_SIZE)

	_draw_page_arrows(DrBattleUiTheme.MENU_ARROW_X, page, max_page)


func _icon_entry(value : Variant) -> Dictionary:
	# Accepts a Texture2D, a relative texture name or a dictionary
	# {texture/path, before/after, x, y, advance}.
	if value is Dictionary:
		var entry : Dictionary = (value as Dictionary).duplicate()
		if not entry.has("texture") and entry.has("path"):
			entry["texture"] = _load_icon_texture(String(entry["path"]))
		return entry
	var texture : Texture2D = null
	if value is Texture2D:
		texture = value as Texture2D
	elif value is String:
		texture = _load_icon_texture(String(value))
	return {"texture": texture, "advance": texture.get_width() if texture != null else 0.0}


func _load_icon_texture(path : String) -> Texture2D:
	if path.is_empty():
		return null
	if path.begins_with("res://"):
		return DrBattleAssets.texture(path)
	var battle_tex : Texture2D = DrBattleAssets.battle_texture(path)
	if battle_tex != null:
		return battle_tex
	return DrBattleAssets.ui_texture(path)


# ---------------------------------------------------------------------------------------
# ENEMYSELECT
# ---------------------------------------------------------------------------------------

func _draw_enemy_select() -> void:
	var enemies : Array[BattleEnemy] = model.enemies
	var page : int = int(ceil(float(model.selected_enemy_index + 1) / 3.0)) - 1
	page = maxi(0, page)
	var page_offset : int = page * 3

	_draw_heart(heart_position())

	# Column headers, vertically squashed to half height like Kristal's scale (1, 0.5).
	if not model.enemy_select_xact:
		DrBattleUiDraw.text_scaled(self, _font_main, DrBattleUiTheme.ENEMY_HP_TITLE_POSITION, "HP",
			Color.WHITE, DrBattleUiTheme.FONT_MAIN_SIZE, Vector2(1.0, 0.5))
	DrBattleUiDraw.text_scaled(self, _font_main, DrBattleUiTheme.ENEMY_MERCY_TITLE_POSITION, "MERCY",
		Color.WHITE, DrBattleUiTheme.FONT_MAIN_SIZE, Vector2(1.0, 0.5))

	var xact_x : float = DrBattleUiTheme.ENEMY_XACT_X
	if model.enemy_select_xact:
		for enemy_value : BattleEnemy in enemies:
			if enemy_value != null:
				xact_x = maxf(xact_x, DrBattleUiDraw.text_width(_font_main, enemy_value.enemy_name,
					DrBattleUiTheme.FONT_MAIN_SIZE) + DrBattleUiTheme.ENEMY_XACT_X)

	var last_index : int = mini(page_offset + 3, enemies.size())
	for index : int in range(page_offset, last_index):
		var enemy : BattleEnemy = enemies[index]
		if enemy == null:
			continue
		var row_y : float = float(index - page_offset) * DrBattleUiTheme.ENEMY_ROW_STEP
		_draw_enemy_row(enemy, row_y, index, xact_x)

	var arrow_down : bool = enemies.size() > page_offset + 3
	var arrow_up : bool = page_offset > 0
	_draw_enemy_page_arrows(arrow_up, arrow_down)


func _draw_enemy_row(enemy : BattleEnemy, y_off : float, row_index : int = -1,
		xact_x : float = 0.0) -> void:
	var name_text : String = enemy.enemy_name
	var name_width : float = DrBattleUiDraw.text_width(_font_main, name_text, DrBattleUiTheme.FONT_MAIN_SIZE)
	var name_color : Color = Color.WHITE
	if enemy.can_spare():
		name_color = BattlePalette.YELLOW
	elif not enemy.selectable:
		name_color = BattlePalette.GRAY
	DrBattleUiDraw.text(self, _font_main, Vector2(DrBattleUiTheme.ENEMY_NAME_X, DrBattleUiTheme.ENEMY_ROW_Y + y_off),
		name_text, name_color, DrBattleUiTheme.FONT_MAIN_SIZE)

	# Spare star / tired mark next to the name.
	var spare_icon : bool = false
	var tired_icon : bool = false
	if enemy.is_tired() and enemy.can_spare():
		_draw_optional_texture(_sparestar, Vector2(80.0 + name_width + 20.0, 60.0 + y_off))
		_draw_optional_texture(_tiredmark, Vector2(80.0 + name_width + 40.0, 60.0 + y_off))
		spare_icon = true
		tired_icon = true
	elif enemy.is_tired():
		_draw_optional_texture(_tiredmark, Vector2(80.0 + name_width + 40.0, 60.0 + y_off))
		tired_icon = true
	elif enemy.mercy >= 100.0:
		_draw_optional_texture(_sparestar, Vector2(80.0 + name_width + 20.0, 60.0 + y_off))
		spare_icon = true

	if enemy.icons is Array:
		var icons : Array = enemy.icons
		for icon_idx : int in range(icons.size()):
			var icon_number : int = icon_idx + 1
			if (spare_icon and icon_number == 1) or (tired_icon and icon_number == 2):
				continue
			var icon_value : Variant = icons[icon_idx]
			var icon_texture : Texture2D = null
			if icon_value is Texture2D:
				icon_texture = icon_value as Texture2D
			elif icon_value is String:
				icon_texture = _load_icon_texture(String(icon_value))
			_draw_optional_texture(icon_texture,
				Vector2(80.0 + name_width + float(icon_number) * 20.0, 60.0 + y_off), Color.WHITE)

	var bar_y : float = 55.0 + y_off
	if model.enemy_select_xact:
		# Kristal ENEMYSELECT reason XACT: show the X-Action name beside the enemy name (the
		# party member's X-Action color) and skip comment / HP bar.
		var xact_text : String = model.enemy_x_action_name(row_index)
		if not xact_text.is_empty():
			DrBattleUiDraw.text(self, _font_main,
				Vector2(xact_x if xact_x > 0.0 else DrBattleUiTheme.ENEMY_XACT_X,
					DrBattleUiTheme.ENEMY_ROW_Y + y_off),
				xact_text, model.xact_color, DrBattleUiTheme.FONT_MAIN_SIZE)
	else:
		# Gray comment after the name; squashed horizontally if it would cross the HP column.
		if not enemy.comment.is_empty():
			var comment_x : float = 80.0 + name_width + DrBattleUiTheme.ENEMY_COMMENT_OFFSET_X
			var comment_y : float = DrBattleUiTheme.ENEMY_ROW_Y + y_off
			var comment_color : Color = Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1.0)
			var comment_w : float = DrBattleUiDraw.text_width(_font_main, enemy.comment, DrBattleUiTheme.FONT_MAIN_SIZE)
			if comment_x + comment_w * 0.5 < 415.0:
				DrBattleUiDraw.text(self, _font_main, Vector2(comment_x, comment_y), enemy.comment,
					comment_color, DrBattleUiTheme.FONT_MAIN_SIZE)
			else:
				DrBattleUiDraw.text_scaled(self, _font_main, Vector2(comment_x, comment_y), enemy.comment,
					comment_color, DrBattleUiTheme.FONT_MAIN_SIZE, Vector2(0.5, 1.0))

		var hp_x : float = DrBattleUiTheme.ENEMY_HP_BAR_POSITION_WITH_MERCY.x \
			if DrBattleUiTheme.MERCY_BAR else DrBattleUiTheme.ENEMY_HP_BAR_POSITION_NO_MERCY.x

		# HP bar (only for selectable enemies).
		if enemy.selectable:
			DrBattleUiDraw.rect(self, Rect2(hp_x, bar_y, DrBattleUiTheme.ENEMY_BAR_SIZE.x,
				DrBattleUiTheme.ENEMY_BAR_SIZE.y), BattlePalette.ACTION_HEALTH_BG)
			var hp_percent : float = 0.0
			if enemy.hp_max > 0.0:
				hp_percent = clampf(enemy.hp / enemy.hp_max, 0.0, 1.0)
			DrBattleUiDraw.rect(self, Rect2(hp_x, bar_y, ceilf(hp_percent * DrBattleUiTheme.ENEMY_BAR_SIZE.x),
				DrBattleUiTheme.ENEMY_BAR_SIZE.y), BattlePalette.ACTION_HEALTH)
			if DrBattleUiTheme.ENEMY_BAR_PERCENTAGES:
				DrBattleUiDraw.text_scaled(self, _font_main, Vector2(hp_x + 4.0, bar_y),
					enemy.get_health_display(), BattlePalette.ACTION_HEALTH_TEXT,
					DrBattleUiTheme.FONT_MAIN_SIZE, Vector2(1.0, 0.5))

	# MERCY bar.
	if DrBattleUiTheme.MERCY_BAR:
		var mercy_x : float = DrBattleUiTheme.ENEMY_MERCY_BAR_POSITION.x
		var mercy_color : Color = BattlePalette.BATTLE_MERCY_BG if enemy.selectable \
			else Color(127.0 / 255.0, 127.0 / 255.0, 127.0 / 255.0, 1.0)
		DrBattleUiDraw.rect(self, Rect2(mercy_x, bar_y, DrBattleUiTheme.ENEMY_BAR_SIZE.x,
			DrBattleUiTheme.ENEMY_BAR_SIZE.y), mercy_color)
		if _enemy_disables_mercy(enemy):
			var cross_color : Color = BattlePalette.BATTLE_MERCY_TEXT
			draw_line(Vector2(mercy_x, bar_y + 1.0),
				Vector2(mercy_x + DrBattleUiTheme.ENEMY_BAR_SIZE.x, bar_y + DrBattleUiTheme.ENEMY_BAR_SIZE.y - 1.0),
				cross_color, 2.0)
			draw_line(Vector2(mercy_x, bar_y + DrBattleUiTheme.ENEMY_BAR_SIZE.y - 1.0),
				Vector2(mercy_x + DrBattleUiTheme.ENEMY_BAR_SIZE.x, bar_y + 1.0), cross_color, 2.0)
		else:
			var mercy_percent : float = clampf(enemy.mercy / 100.0, 0.0, 1.0)
			DrBattleUiDraw.rect(self, Rect2(mercy_x, bar_y,
				mercy_percent * DrBattleUiTheme.ENEMY_BAR_SIZE.x, DrBattleUiTheme.ENEMY_BAR_SIZE.y),
				BattlePalette.YELLOW)
			if DrBattleUiTheme.ENEMY_BAR_PERCENTAGES and enemy.selectable:
				DrBattleUiDraw.text_scaled(self, _font_main, Vector2(mercy_x + 4.0, bar_y),
					enemy.get_mercy_display(), enemy.get_mercy_color(),
					DrBattleUiTheme.FONT_MAIN_SIZE, Vector2(1.0, 0.5))


func _enemy_disables_mercy(enemy : BattleEnemy) -> bool:
	return enemy.disable_mercy


func _draw_optional_texture(texture : Texture2D, position_value : Vector2,
		modulate : Color = Color.WHITE) -> void:
	if texture != null:
		draw_texture(texture, position_value, modulate)


func _draw_enemy_page_arrows(arrow_up : bool, arrow_down : bool) -> void:
	var x : float = DrBattleUiTheme.ENEMY_ARROW_X
	var bob : float = sin(time * DrBattleUiTheme.PAGE_ARROW_BOB_SPEED) * DrBattleUiTheme.PAGE_ARROW_BOB_AMPLITUDE
	if arrow_down:
		_draw_page_arrow(Vector2(x, 120.0 + bob), false)
	if arrow_up:
		_draw_page_arrow(Vector2(x, 70.0 - bob), true)


# ---------------------------------------------------------------------------------------
# PARTYSELECT
# ---------------------------------------------------------------------------------------

func _draw_party_select() -> void:
	var party : Array[BattlePartyMember] = model.party
	var page : int = int(ceil(float(model.selected_party_index + 1) / 3.0)) - 1
	page = maxi(0, page)
	var page_offset : int = page * 3

	_draw_heart(heart_position())

	var last_index : int = mini(page_offset + 3, party.size())
	for index : int in range(page_offset, last_index):
		var member : BattlePartyMember = party[index]
		if member == null:
			continue
		var y_off : float = float(index - page_offset) * DrBattleUiTheme.PARTY_ROW_STEP
		DrBattleUiDraw.text(self, _font_main, Vector2(DrBattleUiTheme.PARTY_NAME_X,
			DrBattleUiTheme.PARTY_ROW_Y + y_off), member.display_name, Color.WHITE,
			DrBattleUiTheme.FONT_MAIN_SIZE)
		DrBattleUiDraw.rect(self, Rect2(DrBattleUiTheme.PARTY_HP_BAR_X,
			DrBattleUiTheme.PARTY_HP_BAR_Y + y_off, DrBattleUiTheme.PARTY_HP_BAR_SIZE.x,
			DrBattleUiTheme.PARTY_HP_BAR_SIZE.y), BattlePalette.ACTION_HEALTH_BG)
		var percentage : float = 0.0
		if member.hp_max > 0:
			percentage = maxf(-1.0, float(member.hp) / float(member.hp_max))
		var fill_width : float = clampf(ceilf(percentage * DrBattleUiTheme.PARTY_HP_BAR_SIZE.x),
			0.0, DrBattleUiTheme.PARTY_HP_BAR_SIZE.x)
		DrBattleUiDraw.rect(self, Rect2(DrBattleUiTheme.PARTY_HP_BAR_X,
			DrBattleUiTheme.PARTY_HP_BAR_Y + y_off, fill_width, DrBattleUiTheme.PARTY_HP_BAR_SIZE.y),
			BattlePalette.ACTION_HEALTH)

	var max_page : int = maxi(0, int(ceil(float(party.size()) / 3.0)) - 1)
	_draw_page_arrows_x(20.0, page, max_page)


# ---------------------------------------------------------------------------------------
# ATTACKING + shared cursor/arrow helpers
# ---------------------------------------------------------------------------------------

func _draw_attacking() -> void:
	for rect : Rect2 in DrBattleUiTheme.ATTACK_LINES_MODERN:
		DrBattleUiDraw.rect(self, rect, BattlePalette.BATTLE_ATTACK_LINES)


func _draw_heart(position_value : Vector2) -> void:
	if _heart == null or model == null:
		return
	draw_texture(_heart, position_value, model.soul_color)


func _draw_page_arrows(x : float, page : int, max_page : int) -> void:
	var bob : float = sin(time * DrBattleUiTheme.PAGE_ARROW_BOB_SPEED) * DrBattleUiTheme.PAGE_ARROW_BOB_AMPLITUDE
	if page < max_page:
		_draw_page_arrow(Vector2(x, DrBattleUiTheme.PAGE_ARROW_DOWN_Y + bob), false)
	if page > 0:
		_draw_page_arrow(Vector2(x, DrBattleUiTheme.PAGE_ARROW_UP_Y - bob), true)


func _draw_page_arrows_x(x : float, page : int, max_page : int) -> void:
	_draw_page_arrows(x, page, max_page)


func _draw_page_arrow(position_value : Vector2, flipped_up : bool) -> void:
	if _arrow_down == null:
		return
	if flipped_up:
		# Kristal Draw.draw(arrow, x, y, 0, 1, -1): the 13x16 texture is flipped upward from y.
		draw_set_transform(position_value, 0.0, Vector2(1.0, -1.0))
		draw_texture(_arrow_down, Vector2.ZERO, Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture(_arrow_down, position_value, Color.WHITE)
