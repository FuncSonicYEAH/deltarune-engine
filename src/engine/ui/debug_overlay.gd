class_name DebugOverlay
extends CanvasLayer
## Runtime Debug HUD and interactive Debug Panel (layer 500, above UI and Fader).
##
## Opened with F10 while Debug Mode is enabled. While the panel is open the SceneTree is paused
## and this layer (PROCESS_MODE_ALWAYS) handles raw keys, then restores the pause state on close.

enum PanelMode { MAIN, GIVE_ITEM }

const MAIN_ROW_IDS : Array[String] = [
	"invincible",
	"heal",
	"tp",
	"gold",
	"item",
	"encounter",
	"warp",
	"reload",
	"world",
	"close",
]
const ITEM_VISIBLE_ROWS : int = 12
const ITEM_ROW_HEIGHT : float = 24.0
const PANEL_RECT : Rect2 = Rect2(70.0, 24.0, 500.0, 432.0)
const HUD_FONT_SIZE : int = 12
const PANEL_FONT_SIZE : int = 16
const ITEM_FONT_SIZE : int = 14

const COL_WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)
const COL_SELECTED : Color = Color(1.0, 1.0, 0.0, 1.0)
const COL_DIM : Color = Color(0.7, 0.7, 0.7, 1.0)
const COL_BORDER : Color = Color(0.35, 0.9, 1.0, 0.9)
const COL_BACKGROUND : Color = Color(0.0, 0.0, 0.0, 0.86)
const COL_HUD_BACKGROUND : Color = Color(0.0, 0.0, 0.0, 0.72)
const COL_OK : Color = Color(0.6, 1.0, 0.7, 1.0)
const COL_ERROR : Color = Color(1.0, 0.55, 0.55, 1.0)

var debug_service : DebugService = null
var panel_open : bool = false
var panel_mode : int = PanelMode.MAIN
var selected_index : int = 0
var item_index : int = 0
var item_scroll : int = 0
var warp_index : int = 0
var status_message : String = ""
var status_ok : bool = true

var _canvas : DebugCanvas = null
var _font : Font = null
var _items : Array[Dictionary] = []
var _warp_targets : Array[Dictionary] = []
var _tree_paused_by_overlay : bool = false
var _tree_paused_before : bool = false
var _was_drawing : bool = false


class DebugCanvas extends Node2D:
	var overlay : DebugOverlay = null

	func _draw() -> void:
		if overlay != null:
			overlay._draw_debug(self)


func _ready() -> void:
	layer = 500
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = DrBattleAssets.font(&"main_mono")
	if _font == null:
		_font = ThemeDB.fallback_font
	_canvas = DebugCanvas.new()
	_canvas.name = "DebugDraw"
	_canvas.overlay = self
	add_child(_canvas)
	set_process(true)
	set_process_input(true)
	_refresh_warp_targets()
	queue_redraw()


func _exit_tree() -> void:
	_restore_tree_pause()


func _process(_delta : float) -> void:
	if _canvas == null or not is_instance_valid(_canvas):
		return
	var should_draw : bool = panel_open or (debug_service != null and debug_service.enabled)
	if should_draw or _was_drawing:
		_canvas.queue_redraw()
	_was_drawing = should_draw


func _input(event : InputEvent) -> void:
	if not panel_open:
		return
	var key : InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code : int = key.keycode if key.keycode != 0 else key.physical_keycode
	if code == int(DebugService.ToggleKey) or code == int(DebugService.PanelKey):
		return
	if handle_key_code(code):
		get_viewport().set_input_as_handled()


func on_debug_changed() -> void:
	if debug_service == null or not debug_service.enabled:
		close_panel()
	_refresh_warp_targets()
	queue_redraw()


func on_service_reset() -> void:
	close_panel()
	status_message = ""
	_refresh_warp_targets()
	queue_redraw()


func toggle_panel() -> void:
	if panel_open:
		close_panel()
	else:
		open_panel()


func open_panel() -> void:
	if panel_open or debug_service == null or not debug_service.enabled:
		return
	panel_open = true
	panel_mode = PanelMode.MAIN
	selected_index = 0
	status_message = ""
	status_ok = true
	_refresh_warp_targets()
	_set_tree_paused(true)
	queue_redraw()


func close_panel() -> void:
	if not panel_open:
		_restore_tree_pause()
		return
	panel_open = false
	panel_mode = PanelMode.MAIN
	status_message = ""
	_restore_tree_pause()
	queue_redraw()


func _set_tree_paused(paused_value : bool) -> void:
	if paused_value:
		if _tree_paused_by_overlay:
			return
		var tree : SceneTree = get_tree()
		if tree == null:
			return
		_tree_paused_before = tree.paused
		_tree_paused_by_overlay = true
		tree.paused = true
	else:
		_restore_tree_pause()


func _restore_tree_pause() -> void:
	if not _tree_paused_by_overlay:
		return
	_tree_paused_by_overlay = false
	var tree : SceneTree = get_tree()
	if tree != null:
		tree.paused = _tree_paused_before


func queue_redraw() -> void:
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.queue_redraw()


func _refresh_warp_targets() -> void:
	if debug_service != null:
		_warp_targets = debug_service.get_warp_rooms()
	warp_index = clampi(warp_index, 0, maxi(0, _warp_targets.size() - 1))


func _refresh_items() -> void:
	if debug_service != null:
		_items = debug_service.get_debug_items()
	item_index = clampi(item_index, 0, maxi(0, _items.size() - 1))
	_update_item_scroll()


func _update_item_scroll() -> void:
	if item_index < item_scroll:
		item_scroll = item_index
	elif item_index >= item_scroll + ITEM_VISIBLE_ROWS:
		item_scroll = item_index - ITEM_VISIBLE_ROWS + 1
	item_scroll = clampi(item_scroll, 0, maxi(0, _items.size() - ITEM_VISIBLE_ROWS))


## Raw key navigation for the panel; returns true when the key was consumed.
func handle_key_code(code : int) -> bool:
	if not panel_open:
		return false
	if panel_mode == PanelMode.MAIN:
		if code == int(KEY_UP):
			selected_index = posmod(selected_index - 1, MAIN_ROW_IDS.size())
			status_message = ""
			queue_redraw()
			return true
		if code == int(KEY_DOWN):
			selected_index = posmod(selected_index + 1, MAIN_ROW_IDS.size())
			status_message = ""
			queue_redraw()
			return true
		if code == int(KEY_LEFT) or code == int(KEY_RIGHT):
			if MAIN_ROW_IDS[selected_index] == "warp" and not _warp_targets.is_empty():
				var step : int = 1 if code == int(KEY_RIGHT) else -1
				warp_index = posmod(warp_index + step, _warp_targets.size())
				status_message = ""
				queue_redraw()
			return true
		if _is_confirm_key(code):
			_activate_main_row()
			return true
		if _is_cancel_key(code):
			close_panel()
			return true
		return true
	if panel_mode == PanelMode.GIVE_ITEM:
		if code == int(KEY_UP):
			_move_item(-1)
			return true
		if code == int(KEY_DOWN):
			_move_item(1)
			return true
		if code == int(KEY_PAGEUP):
			_move_item(-ITEM_VISIBLE_ROWS)
			return true
		if code == int(KEY_PAGEDOWN):
			_move_item(ITEM_VISIBLE_ROWS)
			return true
		if _is_confirm_key(code):
			_give_selected_item()
			return true
		if _is_cancel_key(code):
			panel_mode = PanelMode.MAIN
			status_message = ""
			queue_redraw()
			return true
		return true
	return false


static func _is_confirm_key(code : int) -> bool:
	return code == int(KEY_ENTER) or code == int(KEY_KP_ENTER) or code == int(KEY_Z) \
		or code == int(KEY_SPACE)


static func _is_cancel_key(code : int) -> bool:
	return code == int(KEY_ESCAPE) or code == int(KEY_X) or code == int(KEY_BACKSPACE)


func _main_rows() -> Array[Dictionary]:
	var debug : DebugService = debug_service
	var boot : GameBootstrap = GameBootstrap.instance
	var warp_value : String = "-"
	if not _warp_targets.is_empty():
		warp_value = String(_warp_targets[warp_index].get("name", "-"))
	var world_value : String = "-"
	if boot != null and boot.party != null:
		world_value = "LIGHT" if boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT else "DARK"
	return [
		{"id": "invincible", "label": "Invincibility",
			"value": "ON" if debug != null and debug.invincible else "OFF"},
		{"id": "heal", "label": "Heal / Revive Party", "value": ""},
		{"id": "tp", "label": "Max TP", "value": ""},
		{"id": "gold", "label": "Add D$ %d" % DebugService.GoldStep, "value": ""},
		{"id": "item", "label": "Give Item...", "value": ""},
		{"id": "encounter", "label": "Trigger Dummy Encounter", "value": "id %d" % EncounterService.DummyEncounterId},
		{"id": "warp", "label": "Warp Room", "value": warp_value},
		{"id": "reload", "label": "Reload Current Room", "value": ""},
		{"id": "world", "label": "Toggle World Mode", "value": world_value},
		{"id": "close", "label": "Close", "value": ""},
	]


func _activate_main_row() -> void:
	if selected_index < 0 or selected_index >= MAIN_ROW_IDS.size():
		return
	var row_id : String = MAIN_ROW_IDS[selected_index]
	var debug : DebugService = debug_service
	if debug == null:
		return
	match row_id:
		"invincible":
			debug.toggle_invincible()
			_set_status("Invincibility: %s" % ("ON" if debug.invincible else "OFF"), true)
		"heal":
			var healed : bool = debug.heal_party()
			_set_status("Party healed" if healed else "No party", healed)
		"tp":
			if debug.max_tension():
				_set_status("TP maxed", true)
			else:
				_set_status("No active battle", false)
		"gold":
			var new_gold : int = debug.add_gold()
			_set_status("D$ = %d" % new_gold if new_gold >= 0 else "No player", new_gold >= 0)
		"item":
			panel_mode = PanelMode.GIVE_ITEM
			item_index = 0
			item_scroll = 0
			status_message = ""
			_refresh_items()
			queue_redraw()
		"encounter":
			if debug.trigger_dummy_encounter():
				close_panel()
			else:
				_set_status("Cannot start encounter here", false)
		"warp":
			if _warp_targets.is_empty():
				_set_status("No warp rooms", false)
			else:
				var target : String = String(_warp_targets[warp_index].get("path", ""))
				if debug.warp_room(target):
					close_panel()
				else:
					_set_status("Warp failed", false)
		"reload":
			if debug.reload_current_room():
				close_panel()
			else:
				_set_status("Nothing to reload", false)
		"world":
			var mode : int = debug.toggle_world_mode()
			if mode < 0:
				_set_status("No party", false)
			else:
				_set_status("World: %s" % ("LIGHT" if mode == OverworldRules.WorldMode.LIGHT else "DARK"), true)
		"close":
			close_panel()


func _move_item(delta : int) -> void:
	if _items.is_empty():
		return
	item_index = posmod(item_index + delta, _items.size())
	_update_item_scroll()
	status_message = ""
	queue_redraw()


func _give_selected_item() -> void:
	if _items.is_empty() or debug_service == null:
		_set_status("No items", false)
		return
	var entry : Dictionary = _items[item_index]
	var result : Dictionary = debug_service.give_item(
		String(entry.get("id", "")), String(entry.get("source", "")))
	_set_status(String(result.get("message", "")), bool(result.get("success", false)))


func _set_status(message : String, success : bool) -> void:
	status_message = message
	status_ok = success
	queue_redraw()


# ---------------------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------------------

func _draw_debug(canvas : Node2D) -> void:
	if debug_service == null:
		return
	if debug_service.enabled:
		_draw_hud(canvas)
	if panel_open:
		_draw_panel(canvas)


func _draw_hud(canvas : Node2D) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	var lines : Array[String] = []
	lines.append("DEBUG MODE  %s" % ("INVINCIBLE" if debug_service.is_invincible() else "VULNERABLE"))
	var room_label : String = "-"
	if boot != null:
		if boot.world != null and boot.world.current_room != null \
				and not boot.world.current_room.scene_file_path.is_empty():
			room_label = boot.world.current_room.scene_file_path.get_file()
		elif boot.save != null and not String(boot.save.current_room_name).is_empty():
			room_label = String(boot.save.current_room_name)
	lines.append("Room: %s" % room_label)
	var world_label : String = "-"
	if boot != null and boot.party != null:
		world_label = "LIGHT" if boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT else "DARK"
	lines.append("World: %s" % world_label)
	if boot != null and boot.player != null:
		lines.append("LV %d  HP %d/%d  D$ %d" % [
			boot.player.lv, boot.player.hp, boot.player.hp_max, boot.player.gold])
	var party_text : String = ""
	if boot != null and boot.party != null and boot.dark_inventory != null:
		for actor_id : StringName in boot.party.get_party_ids():
			var base_id : String = DarkInventoryService.base_id_for_actor(actor_id)
			if base_id.is_empty() or not DarkInventoryService.BaseStats.has(base_id):
				continue
			if not party_text.is_empty():
				party_text += "  "
			party_text += "%s %d/%d" % [base_id.capitalize(),
				boot.dark_inventory.get_party_hp(base_id), boot.dark_inventory.get_party_hp_max(base_id)]
	if not party_text.is_empty():
		lines.append("Party: " + party_text)
	var battle : Battle = debug_service.get_active_battle()
	if battle != null:
		lines.append("TP %d/%d" % [int(battle.get_tension()), int(battle.get_max_tension())])
	lines.append("FPS %d   F9 Debug Off   F10 Panel" % int(Engine.get_frames_per_second()))

	var width : float = 0.0
	for line : String in lines:
		width = maxf(width, _text_width(line, HUD_FONT_SIZE))
	var panel_width : float = width + 16.0
	var panel_height : float = float(lines.size()) * 15.0 + 10.0
	var origin : Vector2 = Vector2(640.0 - panel_width - 8.0, 8.0)
	canvas.draw_rect(Rect2(origin, Vector2(panel_width, panel_height)), COL_HUD_BACKGROUND, true)
	canvas.draw_rect(Rect2(origin, Vector2(panel_width, panel_height)), COL_BORDER, false, 1.0)
	var y : float = origin.y + 4.0
	for line : String in lines:
		_draw_text(canvas, Vector2(origin.x + 8.0, y), line, HUD_FONT_SIZE, COL_WHITE)
		y += 15.0


func _draw_panel(canvas : Node2D) -> void:
	canvas.draw_rect(Rect2(0.0, 0.0, 640.0, 480.0), Color(0.0, 0.0, 0.0, 0.35), true)
	canvas.draw_rect(PANEL_RECT, COL_BACKGROUND, true)
	canvas.draw_rect(PANEL_RECT, COL_BORDER, false, 2.0)
	if panel_mode == PanelMode.MAIN:
		_draw_main_panel(canvas)
	else:
		_draw_item_panel(canvas)


func _draw_main_panel(canvas : Node2D) -> void:
	var rows : Array[Dictionary] = _main_rows()
	_draw_text(canvas, Vector2(PANEL_RECT.position.x + 20.0, PANEL_RECT.position.y + 12.0),
		"DEBUG PANEL", 20, COL_SELECTED)
	var y : float = PANEL_RECT.position.y + 48.0
	for i : int in range(rows.size()):
		var row : Dictionary = rows[i]
		var selected : bool = i == selected_index
		var color : Color = COL_SELECTED if selected else COL_WHITE
		var prefix : String = "> " if selected else "  "
		_draw_text(canvas, Vector2(PANEL_RECT.position.x + 18.0, y),
			prefix + String(row.get("label", "")), PANEL_FONT_SIZE, color)
		var value : String = String(row.get("value", ""))
		if not value.is_empty():
			var value_width : float = _text_width(value, PANEL_FONT_SIZE)
			_draw_text(canvas, Vector2(PANEL_RECT.end.x - 20.0 - value_width, y),
				value, PANEL_FONT_SIZE, color)
		y += 27.0
	_draw_status(canvas, PANEL_RECT.position.y + 342.0)
	_draw_footer(canvas, PANEL_RECT.position.y + 382.0,
		"Up/Down Select   Left/Right Warp Room   Confirm Use   Cancel/Close")


func _draw_item_panel(canvas : Node2D) -> void:
	_refresh_items()
	var total : int = _items.size()
	_draw_text(canvas, Vector2(PANEL_RECT.position.x + 20.0, PANEL_RECT.position.y + 12.0),
		"GIVE ITEM  %d/%d" % [item_index + 1 if total > 0 else 0, total], 20, COL_SELECTED)
	var y : float = PANEL_RECT.position.y + 50.0
	var first : int = clampi(item_scroll, 0, maxi(0, total - 1))
	var last : int = mini(total, first + ITEM_VISIBLE_ROWS)
	for i : int in range(first, last):
		var entry : Dictionary = _items[i]
		var selected : bool = i == item_index
		var color : Color = COL_SELECTED if selected else COL_WHITE
		var prefix : String = "> " if selected else "  "
		var tag : String = "L" if String(entry.get("source", "")) == DebugService.LightSource else "D"
		_draw_text(canvas, Vector2(PANEL_RECT.position.x + 18.0, y),
			"%s[%s] %s - %s" % [prefix, tag, String(entry.get("name", "")), String(entry.get("id", ""))],
			ITEM_FONT_SIZE, color)
		y += ITEM_ROW_HEIGHT
	if total > ITEM_VISIBLE_ROWS:
		var scroll_text : String = "Scroll %d-%d / %d" % [first + 1, last, total]
		_draw_text(canvas, Vector2(PANEL_RECT.end.x - 20.0 - _text_width(scroll_text, HUD_FONT_SIZE),
			PANEL_RECT.position.y + 18.0), scroll_text, HUD_FONT_SIZE, COL_DIM)
	_draw_status(canvas, PANEL_RECT.position.y + 356.0)
	_draw_footer(canvas, PANEL_RECT.position.y + 398.0,
		"Up/Down Select   Confirm Give   Cancel Back")


func _draw_status(canvas : Node2D, y : float) -> void:
	if status_message.is_empty():
		return
	_draw_text(canvas, Vector2(PANEL_RECT.position.x + 18.0, y),
		status_message, PANEL_FONT_SIZE - 2,
		COL_OK if status_ok else COL_ERROR)


func _draw_footer(canvas : Node2D, y : float, text : String) -> void:
	_draw_text(canvas, Vector2(PANEL_RECT.position.x + 18.0, y),
		text, HUD_FONT_SIZE, COL_DIM)


func _text_width(text : String, size : int) -> float:
	if _font == null:
		return 0.0
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


func _draw_text(canvas : Node2D, top_left : Vector2, text : String, size : int, color : Color) -> void:
	if _font == null or text.is_empty():
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + _font.get_ascent(size))
	canvas.draw_string(_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
