class_name DarkMenu
extends UiScreen
## Deltarune dark world pause menu, recreated from Kristal's DarkMenu (and its ITEM / EQUIP /
## POWER / CONFIG boxes) using the imported Kristal art and fonts.
##
## UI scope of this milestone:
## - top bar with ITEM / EQUIP / POWER / CONFIG buttons, D$ money and the description strip
##   that replaces the buttons while a submenu has a description;
## - bottom party health strip (head icon, name sprite, HP bar and numbers, selected-member
##   accent line);
## - ITEM box: USE / TOSS / KEY tabs, two-column item grid, heart cursor, item description and
##   Kristal interactions (using healing/key items with target selection, tossing, reactions);
##   items come from the independent dark-world DarkInventoryService, never the light inventories;
## - EQUIP box: party selector, character name, equipped icons/names, weapon/armor tabs, stat
##   icons and rows, ability slots, equipment list with scrolling/capacity dots, stat preview
##   and real equip swaps backed by DarkInventoryService;
## - POWER box: party selector, character name/title, live equipment-adjusted stats, TP caption
##   + spell rows and scroll arrows;
## - CONFIG box: CONFIG heading, option rows with heart cursor and values.
##
## Overworld spells (POWER confirm) remain deferred; party HP/geometry and equipment are driven
## by DarkInventoryService, while titles/spells keep the Kristal chapter 1 view data.

enum Submenu { NONE, ITEM, EQUIP, POWER, CONFIG }
enum ItemState { TABS, LIST, TARGET }
enum EquipState { PARTY, SLOTS, ITEMS }
enum PowerState { PARTY, SPELLS }
enum ConfigState { MAIN, VOLUME, REBIND }

# ---------------------------------------------------------------------------------------
# Layout / palette (mirrors Kristal's dark menu coordinates at 640x480)
# ---------------------------------------------------------------------------------------

const SPRITE_ROOT : String = "res://assets/dr/sprites/"
const FONT_MAIN_PATH : String = "res://assets/dr/fonts/main.ttf"
const FONT_SMALL_PATH : String = "res://assets/dr/fonts/small.ttf"
## Kristal's smallnumbers font, repacked for Godot's Image Font importer (24 columns -> 21
## uniform 14 px cells; the .import character_ranges restore the real 8/14/4 px advances).
const FONT_HP_PATH : String = "res://assets/dr/fonts/smallnumbers_imf.png"

const BUTTON_IDS : Array[String] = ["item", "equip", "power", "config"]
const BUTTON_COUNT : int = 4
const BUTTON_X : float = 120.0
const BUTTON_SPACING : float = 100.0
const BUTTON_Y : float = 20.0
const BUTTON_SCALE : float = 2.0
const TOP_BAR_HEIGHT : float = 80.0
const MONEY_X : float = 520.0
const MONEY_Y : float = 20.0

const HEALTH_BAR_Y : float = 417.0
const HEALTH_CARD_WIDTH : float = 213.0
const HEALTH_BAR_HIDDEN : float = -63.0
const TOP_BAR_HIDDEN : float = -80.0

const ITEM_ORIGIN : Vector2 = Vector2(92.0, 112.0)
const ITEM_SIZE : Vector2 = Vector2(457.0, 227.0)
const EQUIP_ORIGIN : Vector2 = Vector2(82.0, 112.0)
const EQUIP_SIZE : Vector2 = Vector2(477.0, 277.0)
const POWER_ORIGIN : Vector2 = Vector2(82.0, 112.0)
const POWER_SIZE : Vector2 = Vector2(477.0, 277.0)
const CONFIG_ORIGIN : Vector2 = Vector2(82.0, 112.0)
const CONFIG_SIZE : Vector2 = Vector2(477.0, 277.0)
const DR_BOX_BORDER : float = 32.0

const EQUIP_VISIBLE_ROWS : int = 6
const EQUIP_CAPACITY_DOTS : int = DarkInventoryService.EquipCapacity
const REACTION_DISPLAY_FRAMES : float = 50.0
const REACTION_FADE_FRAMES : float = 6.0
const SPELL_LIMIT : int = 6
const CONFIG_MAX_SCROLL : int = 7
const CONFIG_OPTION_HEIGHT : float = 35.0
const CONFIG_TOP : float = 38.0
const DESCRIPTION_FADE_SECONDS : float = 0.08

const FONT_SIZE : int = 32
## Native glyph size of the smallnumbers bitmap font (8x10 px cells, 8 px advance).
const HP_FONT_SIZE : int = 10
const HP_FONT_ADVANCE : float = 8.0
const TITLE_LINE_HEIGHT : float = 32.0

# Kristal PALETTE values used by the dark menu.
const COL_FILL : Color = Color(0.0, 0.0, 0.0, 1.0)
const COL_WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)
const COL_TEXT_SELECTED : Color = Color(1.0, 1.0, 0.0, 1.0)
const COL_TEXT_SHADOW : Color = Color(51.0 / 255.0, 32.0 / 255.0, 51.0 / 255.0, 1.0)
const COL_TEXT_UNUSABLE : Color = Color(192.0 / 255.0, 192.0 / 255.0, 192.0 / 255.0, 1.0)
const COL_GRAY : Color = Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1.0)
const COL_DARK_GRAY : Color = Color(0.25, 0.25, 0.25, 1.0)
const COL_HEADER_SELECTED : Color = Color(1.0, 160.0 / 255.0, 64.0 / 255.0, 1.0)
const COL_ACTION_STRIP : Color = Color(51.0 / 255.0, 32.0 / 255.0, 32.0 / 255.0, 1.0)
const COL_HEALTH_BG : Color = Color(128.0 / 255.0, 0.0, 0.0, 1.0)
const COL_HEALTH_LOW : Color = Color(1.0, 1.0, 0.0, 1.0)
const COL_HEALTH_DOWN : Color = Color(1.0, 0.0, 0.0, 1.0)
const COL_TEXT_HOVER : Color = Color(0.0, 1.0, 1.0, 1.0)
const COL_TEXT_REBIND : Color = Color(1.0, 0.0, 0.0, 1.0)
const REBIND_ROW_COUNT : int = 9

# ---------------------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------------------

var _party : Array[Dictionary] = []
var _submenu : Submenu = Submenu.NONE
var _selected_button : int = 0
var _selected_party : int = 0

var _item_state : ItemState = ItemState.TABS
var _item_tab : int = 0
var _item_index : int = 0
## Pending DarkItemMenu action while ItemState.TARGET is active ("use" or "toss").
var _item_action : String = ""
var _item_target_all : bool = false

## Bottom-strip reactions (Kristal OverworldActionBox.reaction_alpha/reaction_text), keyed by
## party base id.
var _reaction_texts : Dictionary = {}
var _reaction_alphas : Dictionary = {}

var _equip_state : EquipState = EquipState.PARTY
var _equip_slot : int = 0
var _equip_index : int = 0
var _equip_scroll : int = 0

var _power_state : PowerState = PowerState.PARTY
var _power_index : int = 0
var _power_scroll : int = 0

var _config_options : Array[Dictionary] = []
var _config_index : int = 0
var _config_scroll : int = 0
var _config_state : ConfigState = ConfigState.MAIN
var _rebind_index : int = 0
var _rebinding : bool = false
var _reset_flash_timer : float = 0.0
var _volume_noise_timer : float = 3.0

var _description_visible : bool = false
var _description_text : String = ""

var _bar_y : float = TOP_BAR_HIDDEN
var _health_y : float = HEALTH_BAR_HIDDEN
var _time : float = 0.0
## Kristal DarkMenu/HealthBar animation_timer, counted in 30 Hz reference ticks.
var _animation_timer : float = 0.0
var _animation_done : bool = false
var _closing : bool = false
var _closed : bool = false
var _skipInputFrame : bool = true
## Party card that kept its highlight while the menu slides out from EQUIP/POWER (-1 none).
var _closing_highlight_party : int = -1

## Description strip fade (driven by [Easing], visual only).
var _description_alpha : float = 1.0

var _font_main : Font = null
var _font_small : Font = null
var _font_hp : Font = null
## Shared across menu openings to avoid reloading fonts/textures on every open.
static var _font_main_cache : Font = null
static var _font_small_cache : Font = null
static var _font_hp_cache : Font = null
static var _textures : Dictionary = {}


# ---------------------------------------------------------------------------------------
# Open / close / lifecycle
# ---------------------------------------------------------------------------------------

## True while the menu is open and not sliding out.
var is_open : bool:
	get:
		return not _closed and not _closing and is_inside_tree()


## Opens the dark world menu on the UI layer; returns the existing open menu if there is one.
static func open(boot : GameBootstrap = null) -> DarkMenu:
	if boot == null:
		boot = GameBootstrap.instance
	if boot == null or boot.player.is_in_battle:
		return null
	var existing : DarkMenu = boot.world.ui_layer.get_node_or_null("DarkMenu") as DarkMenu
	if existing != null and existing.is_open:
		return existing
	var menu : DarkMenu = DarkMenu.new()
	menu.name = "DarkMenu"
	boot.world.ui_layer.add_child(menu)
	return menu


func _on_init() -> void:
	var boot_ : GameBootstrap = boot
	if _font_main_cache == null:
		_font_main_cache = load(FONT_MAIN_PATH) as Font
	if _font_small_cache == null:
		_font_small_cache = load(FONT_SMALL_PATH) as Font
	if _font_hp_cache == null:
		_font_hp_cache = load(FONT_HP_PATH) as Font
	if _font_hp_cache == null:
		_font_hp_cache = _font_small_cache
	_font_main = _font_main_cache
	_font_small = _font_small_cache
	_font_hp = _font_hp_cache
	_description_alpha = 1.0
	_party = DarkMenuModel.build_party(boot_)
	_config_options = DarkMenuModel.build_config_options(boot_)

	_submenu = Submenu.NONE
	_selected_button = 0
	_selected_party = 0
	_description_visible = false
	_description_text = ""
	_bar_y = TOP_BAR_HIDDEN
	_health_y = HEALTH_BAR_HIDDEN
	_animation_timer = 0.0
	_animation_done = false
	_closing = false
	_closed = false
	_skipInputFrame = true
	_closing_highlight_party = -1
	_item_action = ""
	_item_target_all = false
	_reaction_texts.clear()
	_reaction_alphas.clear()

	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_menu = false
	if boot_ != null:
		_play_sound(boot_, "snd_menu_switch")


func _exit_tree() -> void:
	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_menu = true
		player.swallow_confirm_until_release()
	super._exit_tree()


## Starts the slide-out animation; the node frees itself after the same 30 Hz frame budget as
## Kristal's DarkMenu:transitionOut (animation_timer > 3 + 1). The health strip slides out with
## it, mirroring World:afterMenuClosed() -> HealthBar:transitionOut().
func close() -> void:
	if _closing or _closed:
		return
	_closing = true
	# Kristal's transitionOut keeps the party-select highlight on the health cards until the
	# strip removes itself, so remember it before the submenu returns to MAIN.
	if _submenu == Submenu.EQUIP or _submenu == Submenu.POWER:
		_closing_highlight_party = _selected_party
	else:
		_closing_highlight_party = -1
	# transitionOut sets state = MAIN and removes the box, but leaves the description box as it
	# was; do the same so a visible description strip does not flash into buttons while closing.
	_submenu = Submenu.NONE
	_animation_timer = 0.0
	_animation_done = false


func _finish_close() -> void:
	if _closed:
		return
	_closed = true
	# Kristal World:afterMenuClosed() -> hideHealthBars().
	if boot != null and boot.world != null and is_instance_valid(boot.world):
		boot.world.hide_health_bars()
	queue_free()


func _on_update(delta : float) -> void:
	_time += delta
	_update_reactions(delta)
	_step_description_fade(delta)
	if _step_animation(delta):
		return

	var boot_ : GameBootstrap = boot
	if boot_ == null or _closed:
		return

	# The player opens the menu from its physics step on the C key edge; skip the idle frame
	# of the same iteration so that edge does not close the menu immediately.
	if _skipInputFrame:
		_skipInputFrame = false
		return
	if _closing:
		return

	var input : InputService = boot_.input
	if input.is_pressed(UtInput.Menu):
		_start_close(boot_)
		return

	match _submenu:
		Submenu.NONE:
			_update_main(boot_, input)
		Submenu.ITEM:
			_update_item(boot_, input)
		Submenu.EQUIP:
			_update_equip(boot_, input)
		Submenu.POWER:
			_update_power(boot_, input)
		Submenu.CONFIG:
			_update_config(boot_, input, delta)


## Runs Kristal's DarkMenu:update()/HealthBar:update() timing (DTMULT = delta * 30):
## opening advances 30 px per reference tick until within 40 px of the target, then eases out
## with ceil(remaining / 2.5) per tick (about 8 ticks), and becomes input-complete after 8 + 1
## ticks. Closing moves 30 px per tick toward the hidden edge and frees the menu once
## animation_timer passes 3 + 1 (one-shot max_time = 3). Returns true when the node was freed.
func _step_animation(delta : float) -> bool:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_animation_timer += dt_mult

	var max_time : float = 3.0 if _closing else 8.0
	if _animation_timer > max_time + 1.0:
		_animation_done = true
		_animation_timer = max_time + 1.0
		if _closing:
			_finish_close()
			return true

	if not _closing:
		_bar_y = advance_slide_open(_bar_y, dt_mult)
		_health_y = advance_slide_open(_health_y, dt_mult)
		return false

	# Slide out: top bar returns to y = -80, health strip's animation_y returns to -63.
	_bar_y = advance_slide_closed(_bar_y, TOP_BAR_HIDDEN, dt_mult)
	_health_y = advance_slide_closed(_health_y, HEALTH_BAR_HIDDEN, dt_mult)
	return false


## One opening-animation step (Kristal DarkMenu/HealthBar update): 30 px per reference tick
## until within 40 px of 0, then ceil(remaining / 2.5) per tick (30 Hz steps from -80:
## -80, -50, -20, -12, -7, -4, -2, -1, 0).
static func advance_slide_open(current : float, dt_mult : float) -> float:
	if current >= 0.0:
		return 0.0
	if current > -40.0:
		return current + ceilf(-current / 2.5) * dt_mult
	return current + 30.0 * dt_mult


## One closing-animation step: 30 px per reference tick toward [param hidden]; values already
## at or below [param hidden] snap to it (top bar -80, health strip -63).
static func advance_slide_closed(current : float, hidden : float, dt_mult : float) -> float:
	if current <= hidden:
		return hidden
	if current > 0.0:
		return current - maxf(1.0, floorf(current / 2.5)) * dt_mult
	return current - 30.0 * dt_mult


func _start_close(boot_ : GameBootstrap) -> void:
	if _closing or _closed:
		return
	_play_sound(boot_, "snd_menu_switch")
	close()


func _play_sound(boot_ : GameBootstrap, sound_name : String) -> void:
	if boot_ != null and boot_.audio != null:
		boot_.audio.play_sound(sound_name)


# ---------------------------------------------------------------------------------------
# Input: main bar
# ---------------------------------------------------------------------------------------

func _update_main(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Left):
		_selected_button = posmod(_selected_button - 1, BUTTON_COUNT)
		_play_sound(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Right):
		_selected_button = posmod(_selected_button + 1, BUTTON_COUNT)
		_play_sound(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Confirm):
		_play_sound(boot_, "snd_menu_confirm")
		match _selected_button:
			0:
				_open_item(boot_)
			1:
				_open_equip(boot_)
			2:
				_open_power(boot_)
			_:
				_open_config(boot_)
	elif input.is_pressed(UtInput.Cancel):
		_start_close(boot_)


func _open_item(boot_ : GameBootstrap) -> void:
	_submenu = Submenu.ITEM
	_item_state = ItemState.TABS
	_item_tab = 0
	_item_index = 0
	_item_action = ""
	_item_target_all = false
	_refresh_party()
	_set_description("", false)


func _open_equip(boot_ : GameBootstrap) -> void:
	_submenu = Submenu.EQUIP
	_equip_state = EquipState.PARTY
	_equip_slot = 0
	_equip_index = 0
	_equip_scroll = 0
	# Each Kristal submenu box creates a fresh party selector starting on the leader.
	_selected_party = 0
	_refresh_party()
	_set_description("", false)


func _open_power(boot_ : GameBootstrap) -> void:
	_submenu = Submenu.POWER
	_power_state = PowerState.PARTY
	_power_index = 0
	_power_scroll = 0
	_selected_party = 0
	_refresh_party()
	_set_description("", false)


func _open_config(boot_ : GameBootstrap) -> void:
	_submenu = Submenu.CONFIG
	_config_state = ConfigState.MAIN
	_config_index = 0
	_config_scroll = 0
	_rebind_index = 0
	_rebinding = false
	_reset_flash_timer = 0.0
	_volume_noise_timer = 3.0
	_config_options = DarkMenuModel.build_config_options(boot_)
	_set_description("", false)


func _close_submenu(boot_ : GameBootstrap) -> void:
	_submenu = Submenu.NONE
	_config_state = ConfigState.MAIN
	_rebinding = false
	_item_action = ""
	_item_target_all = false
	_set_description("", false)
	_play_sound(boot_, "snd_menu_switch")


func _set_description(text : String, visible_flag : bool) -> void:
	var changed : bool = not _description_visible or text != _description_text
	_description_text = text
	_description_visible = visible_flag
	if not visible_flag:
		_description_alpha = 1.0
	elif changed:
		_description_alpha = 0.0


func _step_description_fade(delta : float) -> void:
	if not _description_visible or _description_alpha >= 1.0:
		return
	_description_alpha = minf(1.0, _description_alpha + maxf(delta, 0.0) / DESCRIPTION_FADE_SECONDS)


func _refresh_party() -> void:
	_party = DarkMenuModel.build_party(boot)


func _dark_inventory() -> DarkInventoryService:
	var boot_ : GameBootstrap = boot
	return boot_.dark_inventory if boot_ != null else null


func _update_reactions(delta : float) -> void:
	if _reaction_alphas.is_empty():
		return
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	var stale : Array[String] = []
	for base_id : String in _reaction_alphas.keys():
		var alpha : float = float(_reaction_alphas[base_id]) - dt_mult
		if alpha <= 0.0:
			stale.append(base_id)
		else:
			_reaction_alphas[base_id] = alpha
	for base_id : String in stale:
		_reaction_alphas.erase(base_id)
		_reaction_texts.erase(base_id)


func _set_reaction(base_id : String, text : String) -> void:
	if base_id.is_empty() or text.is_empty():
		return
	_reaction_texts[base_id] = text
	_reaction_alphas[base_id] = REACTION_DISPLAY_FRAMES


func _apply_reactions(reactions : Dictionary) -> void:
	for base_id : Variant in reactions.keys():
		_set_reaction(String(base_id), String(reactions[base_id]))


func _clear_reactions() -> void:
	_reaction_texts.clear()
	_reaction_alphas.clear()


func _member_base_id(index : int) -> String:
	if index < 0 or index >= _party.size():
		return ""
	return String(_party[index].get("base_id", ""))


func _party_base_ids() -> Array[String]:
	var result : Array[String] = []
	for member : Dictionary in _party:
		var base_id : String = String(member.get("base_id", ""))
		if not base_id.is_empty():
			result.append(base_id)
	return result


## Returns the dark item selected on the active ITEM tab, or null when the selection is empty.
func _selected_item_id() -> String:
	var ids : Array[String] = DarkMenuModel.get_item_ids(boot, _item_tab)
	if _item_index < 0 or _item_index >= ids.size():
		return ""
	return ids[_item_index]


func _item_description_for(item_id : String) -> String:
	if item_id.is_empty():
		return ""
	return DarkMenuModel.get_item_description(boot, item_id)


# ---------------------------------------------------------------------------------------
# Input: ITEM box
# ---------------------------------------------------------------------------------------

func _update_item(boot_ : GameBootstrap, input : InputService) -> void:
	if _item_state == ItemState.TARGET:
		_update_item_target(boot_, input)
		return

	if _item_state == ItemState.TABS:
		if input.is_pressed(UtInput.Left):
			_item_tab = posmod(_item_tab - 1, 3)
			_play_sound(boot_, "snd_menu_switch")
		elif input.is_pressed(UtInput.Right):
			_item_tab = posmod(_item_tab + 1, 3)
			_play_sound(boot_, "snd_menu_switch")
		elif input.is_pressed(UtInput.Confirm):
			var ids : Array[String] = DarkMenuModel.get_item_ids(boot_, _item_tab)
			if ids.is_empty():
				_play_sound(boot_, "snd_menu_cancel")
				return
			_item_state = ItemState.LIST
			_item_index = 0
			_set_description(_item_description_for(ids[0]), true)
			_play_sound(boot_, "snd_menu_confirm")
		elif input.is_pressed(UtInput.Cancel):
			_close_submenu(boot_)
		return

	# Item grid (2 columns, up to 12 dark items).
	var item_ids : Array[String] = DarkMenuModel.get_item_ids(boot_, _item_tab)
	if item_ids.is_empty():
		_item_state = ItemState.TABS
		_set_description("", false)
		return
	if _item_index >= item_ids.size():
		_item_index = item_ids.size() - 1

	var count : int = item_ids.size()
	var old_index : int = _item_index
	if input.is_pressed(UtInput.Left) or input.is_pressed(UtInput.Right):
		if _item_index % 2 == 0:
			if _item_index + 1 < count:
				_item_index += 1
		else:
			_item_index -= 1
	elif input.is_pressed(UtInput.Up):
		if _item_index >= 2:
			_item_index -= 2
	elif input.is_pressed(UtInput.Down):
		if _item_index + 2 < count:
			_item_index += 2
		else:
			# Bottom row: step onto its left item if we are on the right one that has no pair.
			var last : int = count - 1
			var current_row : int = int(floor(float(_item_index) / 2.0))
			if int(floor(float(last) / 2.0)) == current_row + 1:
				_item_index = last
	elif input.is_pressed(UtInput.Confirm):
		_confirm_item_grid(boot_)
		return
	elif input.is_pressed(UtInput.Cancel):
		_item_state = ItemState.TABS
		_set_description("", false)
		_play_sound(boot_, "snd_menu_switch")
		return

	if _item_index != old_index:
		_play_sound(boot_, "snd_menu_switch")
		_set_description(_item_description_for(item_ids[_item_index]), true)


func _confirm_item_grid(boot_ : GameBootstrap) -> void:
	var item_ids : Array[String] = DarkMenuModel.get_item_ids(boot_, _item_tab)
	if _item_index < 0 or _item_index >= item_ids.size():
		return
	var item_id : String = item_ids[_item_index]
	var item_def : DarkItemDef = DarkMenuModel.get_item(boot_, item_id)
	if item_def == null:
		_play_sound(boot_, "snd_menu_cancel")
		return
	if _item_tab == 1:
		# Kristal TOSS tab asks "Really throw away the X?" through partySelect("ALL").
		_item_action = "toss"
		_item_target_all = true
		_item_state = ItemState.TARGET
		_selected_party = 0
		_set_description(LangService.translate("ui.dark.toss.confirm") % item_def.get_name(), true)
		_play_sound(boot_, "snd_menu_confirm")
		return
	if not item_def.is_usable_in_world():
		_play_sound(boot_, "snd_menu_cancel")
		return
	if item_def.target == DarkItemDef.TARGET_ALLY or item_def.target == DarkItemDef.TARGET_PARTY:
		_item_action = "use"
		_item_target_all = item_def.target == DarkItemDef.TARGET_PARTY
		_item_state = ItemState.TARGET
		_selected_party = 0
		_set_description(item_def.get_description(), true)
		_play_sound(boot_, "snd_menu_confirm")
		return
	# Target "none" / enemy items are used on the whole party like Kristal useItem(item, Game.party).
	_perform_item_use(boot_, _party_base_ids())
	_after_item_list_changed(boot_)


func _update_item_target(boot_ : GameBootstrap, input : InputService) -> void:
	if input.is_pressed(UtInput.Cancel):
		_item_action = ""
		_item_target_all = false
		_item_state = ItemState.LIST
		_set_description(_item_description_for(_selected_item_id()), true)
		_play_sound(boot_, "snd_menu_switch")
		return

	if not _item_target_all and not _party.is_empty():
		if input.is_pressed(UtInput.Left):
			_selected_party = posmod(_selected_party - 1, _party.size())
			_play_sound(boot_, "snd_menu_switch")
		elif input.is_pressed(UtInput.Right):
			_selected_party = posmod(_selected_party + 1, _party.size())
			_play_sound(boot_, "snd_menu_switch")

	if input.is_pressed(UtInput.Confirm):
		var action : String = _item_action
		_item_action = ""
		var all_targets : bool = _item_target_all
		_item_target_all = false
		_item_state = ItemState.LIST
		if action == "toss":
			_perform_item_toss(boot_)
			_after_item_list_changed(boot_)
			return
		var targets : Array[String] = []
		if all_targets:
			targets = _party_base_ids()
		else:
			targets = [_member_base_id(_selected_party)]
		_perform_item_use(boot_, targets)
		_after_item_list_changed(boot_)


func _perform_item_use(boot_ : GameBootstrap, targets : Array[String]) -> void:
	var service : DarkInventoryService = _dark_inventory()
	if service == null:
		return
	var storage_id : String = DarkInventoryService.StorageKeyItems \
		if _item_tab == 2 else DarkInventoryService.StorageItems
	var result : Dictionary = service.use_world_item(storage_id, _item_index, targets)
	var sound_name : String = String(result.get("sound", ""))
	if not sound_name.is_empty():
		_play_sound(boot_, sound_name)
	var reactions_value : Variant = result.get("reactions", {})
	if reactions_value is Dictionary:
		_apply_reactions(reactions_value as Dictionary)
	_refresh_party()
	var close_menu : bool = bool(result.get("close_menu", false))
	var messages : Array = result.get("messages", []) as Array
	if close_menu and not messages.is_empty():
		_close_for_dialog(boot_, messages)


func _perform_item_toss(boot_ : GameBootstrap) -> void:
	var service : DarkInventoryService = _dark_inventory()
	if service == null:
		_play_sound(boot_, "snd_menu_cancel")
		return
	if service.toss_item(DarkInventoryService.StorageItems, _item_index):
		_play_sound(boot_, "snd_menu_cancel")
	else:
		_play_sound(boot_, "snd_menu_cancel")


func _after_item_list_changed(boot_ : GameBootstrap) -> void:
	if _closing or _closed:
		return
	var item_ids : Array[String] = DarkMenuModel.get_item_ids(boot_, _item_tab)
	if item_ids.is_empty():
		_item_state = ItemState.TABS
		_item_action = ""
		_item_target_all = false
		_set_description("", false)
		return
	_item_state = ItemState.LIST
	_item_index = clampi(_item_index, 0, item_ids.size() - 1)
	_set_description(_item_description_for(item_ids[_item_index]), true)


## World-use dialog (Cell Phone / ShadowCrystal / Tension items): Kristal WorldCutscene:init
## closes the dark menu before opening the textbox.
func _close_for_dialog(boot_ : GameBootstrap, messages : Array) -> void:
	if boot_ == null:
		return
	_set_description("", false)
	_item_action = ""
	_item_target_all = false
	for page : Variant in messages:
		boot_.dialog.add(String(page))
	close()
	UiDialog.open(boot_)


# ---------------------------------------------------------------------------------------
# Input: EQUIP box
# ---------------------------------------------------------------------------------------

func _update_equip(boot_ : GameBootstrap, input : InputService) -> void:
	if _party.is_empty():
		_close_submenu(boot_)
		return
	_selected_party = clampi(_selected_party, 0, _party.size() - 1)
	var member : Dictionary = _party[_selected_party]

	match _equip_state:
		EquipState.PARTY:
			if input.is_pressed(UtInput.Left):
				_selected_party = posmod(_selected_party - 1, _party.size())
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Right):
				_selected_party = posmod(_selected_party + 1, _party.size())
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Confirm):
				_equip_state = EquipState.SLOTS
				_equip_slot = 0
				_set_description(_equip_description(member, _equip_slot), true)
				_play_sound(boot_, "snd_menu_confirm")
			elif input.is_pressed(UtInput.Cancel):
				_close_submenu(boot_)
		EquipState.SLOTS:
			if input.is_pressed(UtInput.Up) and _equip_slot > 0:
				_equip_slot -= 1
				_set_description(_equip_description(member, _equip_slot), true)
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Down) and _equip_slot < 2:
				_equip_slot += 1
				_set_description(_equip_description(member, _equip_slot), true)
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Confirm):
				_equip_state = EquipState.ITEMS
				_equip_index = 0
				_equip_scroll = 0
				_set_description(_equip_items_description(member), true)
				_play_sound(boot_, "snd_menu_confirm")
			elif input.is_pressed(UtInput.Cancel):
				_equip_state = EquipState.PARTY
				_set_description("", false)
				_play_sound(boot_, "snd_menu_switch")
		EquipState.ITEMS:
			var capacity : int = _equip_capacity()
			if input.is_pressed(UtInput.Up) and _equip_index > 0:
				_equip_index -= 1
				_update_equip_scroll(capacity)
				_set_description(_equip_items_description(member), true)
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Down) and _equip_index < capacity - 1:
				_equip_index += 1
				_update_equip_scroll(capacity)
				_set_description(_equip_items_description(member), true)
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Confirm):
				if _confirm_equip_item(boot_, member):
					return
			elif input.is_pressed(UtInput.Cancel):
				_equip_state = EquipState.SLOTS
				_set_description(_equip_description(member, _equip_slot), true)
				_play_sound(boot_, "snd_menu_switch")


func _equip_capacity() -> int:
	var storage : DarkInventoryStorage = _equip_storage()
	return storage.get_capacity() if storage != null else EQUIP_CAPACITY_DOTS


func _equip_storage_id() -> String:
	return DarkInventoryService.get_storage_for_slot(_equip_slot)


func _equip_storage() -> DarkInventoryStorage:
	var service : DarkInventoryService = _dark_inventory()
	if service == null:
		return null
	return service.get_storage(_equip_storage_id())


func _update_equip_scroll(capacity : int) -> void:
	# Kristal DarkEquipMenu: min_scroll = max(1, selected - 5); max_scroll =
	# min(max(1, max_items - 5), selected) in 1-based coordinates.
	var selected : int = _equip_index + 1
	var min_scroll : int = maxi(1, selected - (EQUIP_VISIBLE_ROWS - 1))
	var max_scroll : int = mini(maxi(1, capacity - (EQUIP_VISIBLE_ROWS - 1)), selected)
	var scroll : int = clampi(_equip_scroll + 1, min_scroll, max_scroll)
	_equip_scroll = clampi(scroll - 1, 0, maxi(0, capacity - EQUIP_VISIBLE_ROWS))


func _equip_items_description(member : Dictionary) -> String:
	var storage : DarkInventoryStorage = _equip_storage()
	if storage == null:
		return ""
	var item_id : String = storage.get_at(_equip_index)
	if item_id.is_empty():
		return ""
	return DarkMenuModel.get_item_description(boot, item_id)


func _confirm_equip_item(boot_ : GameBootstrap, member : Dictionary) -> bool:
	var service : DarkInventoryService = _dark_inventory()
	var storage : DarkInventoryStorage = _equip_storage()
	if service == null or storage == null:
		return false
	var selected_id : String = storage.get_at(_equip_index)
	var base_id : String = String(member.get("base_id", ""))
	if selected_id.is_empty() and _equip_slot == 0:
		_play_sound(boot_, "snd_menu_cancel")
		return false
	if not selected_id.is_empty():
		_apply_reactions(service.get_equip_reactions(selected_id, base_id))
	if not service.can_equip(_equip_slot, base_id, selected_id):
		_play_sound(boot_, "snd_menu_cancel")
		return false
	if not service.equip_from_storage(base_id, _equip_slot, _equip_index):
		_play_sound(boot_, "snd_menu_cancel")
		return false
	_play_sound(boot_, "snd_item_equip")
	_refresh_party()
	# Keep the selected party member; the equipped list returns to the SLOTS state like Kristal.
	_equip_state = EquipState.SLOTS
	var refreshed_member : Dictionary = _party[clampi(_selected_party, 0, _party.size() - 1)]
	_set_description(_equip_description(refreshed_member, _equip_slot), true)
	return true


func _equip_item_name(member : Dictionary, slot : int) -> String:
	if slot == 0:
		return String(member.weapon)
	var armor : Array = member.armor
	if slot - 1 < armor.size():
		return String(armor[slot - 1])
	return ""


func _equip_item_icon(member : Dictionary, slot : int) -> String:
	if slot == 0:
		return String(member.get("weapon_item_icon", ""))
	var icons : Array = member.get("armor_item_icons", []) as Array
	if slot - 1 >= 0 and slot - 1 < icons.size():
		return String(icons[slot - 1])
	return ""


func _equip_description(member : Dictionary, slot : int) -> String:
	var item_id : String = _equip_item_name(member, slot)
	if item_id.is_empty():
		return ""
	var base_id : String = String(member.get("base_id", ""))
	var service : DarkInventoryService = _dark_inventory()
	if service == null:
		return ""
	var equipped_id : String = service.get_equipped_item_id(base_id, slot)
	if equipped_id.is_empty():
		return ""
	return DarkMenuModel.get_item_description(boot, equipped_id)


# ---------------------------------------------------------------------------------------
# Input: POWER box
# ---------------------------------------------------------------------------------------

func _update_power(boot_ : GameBootstrap, input : InputService) -> void:
	if _party.is_empty():
		_close_submenu(boot_)
		return
	_selected_party = clampi(_selected_party, 0, _party.size() - 1)
	var member : Dictionary = _party[_selected_party]
	var spells : Array = member.spells

	match _power_state:
		PowerState.PARTY:
			if input.is_pressed(UtInput.Left):
				_selected_party = posmod(_selected_party - 1, _party.size())
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Right):
				_selected_party = posmod(_selected_party + 1, _party.size())
				_play_sound(boot_, "snd_menu_switch")
			elif input.is_pressed(UtInput.Confirm):
				_play_sound(boot_, "snd_menu_confirm")
				if not spells.is_empty():
					_power_state = PowerState.SPELLS
					_power_index = 0
					_power_scroll = 0
					_set_description(String(spells[0].description), true)
			elif input.is_pressed(UtInput.Cancel):
				_close_submenu(boot_)
		PowerState.SPELLS:
			if spells.is_empty():
				_power_state = PowerState.PARTY
				_set_description("", false)
				return
			var old_index : int = _power_index
			if input.is_pressed(UtInput.Up) and _power_index > 0:
				_power_index -= 1
			elif input.is_pressed(UtInput.Down) and _power_index < spells.size() - 1:
				_power_index += 1
			elif input.is_pressed(UtInput.Confirm):
				# Deferred: cast the selected overworld spell.
				_play_sound(boot_, "snd_menu_confirm")
				return
			elif input.is_pressed(UtInput.Cancel):
				_power_state = PowerState.PARTY
				_power_scroll = 0
				_set_description("", false)
				_play_sound(boot_, "snd_menu_switch")
				return

			if _power_index != old_index:
				_power_scroll = clampi(_power_scroll, maxi(0, _power_index - (SPELL_LIMIT - 1)), mini(_power_index, maxi(0, spells.size() - SPELL_LIMIT)))
				_set_description(String(spells[_power_index].description), true)
				_play_sound(boot_, "snd_menu_switch")


# ---------------------------------------------------------------------------------------
# Input: CONFIG box
# ---------------------------------------------------------------------------------------

func _update_config(boot_ : GameBootstrap, input : InputService, delta : float) -> void:
	match _config_state:
		ConfigState.MAIN:
			_update_config_main(boot_, input)
		ConfigState.VOLUME:
			_update_config_volume(boot_, input, delta)
		ConfigState.REBIND:
			_update_config_rebind(boot_, input, delta)


func _update_config_main(boot_ : GameBootstrap, input : InputService) -> void:
	if _config_options.is_empty():
		_close_submenu(boot_)
		return

	_config_index = clampi(_config_index, 0, _config_options.size() - 1)
	if input.is_pressed(UtInput.Up) and _config_index > 0:
		_config_index -= 1
		_update_config_scroll()
		_play_sound(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Down) and _config_index < _config_options.size() - 1:
		_config_index += 1
		_update_config_scroll()
		_play_sound(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Confirm):
		var option_id : String = String(_config_options[_config_index].id)
		var settings : SettingsService = boot_.settings
		match option_id:
			"volume":
				_config_state = ConfigState.VOLUME
				_volume_noise_timer = 3.0
				_play_sound(boot_, "snd_menu_confirm")
			"controls":
				_config_state = ConfigState.REBIND
				_rebind_index = 0
				_rebinding = false
				_reset_flash_timer = 0.0
				_play_sound(boot_, "snd_menu_confirm")
			"vfx":
				if settings != null:
					settings.toggle_simplify_vfx()
				_config_options = DarkMenuModel.build_config_options(boot_)
				_play_sound(boot_, "snd_menu_confirm")
			"fullscreen":
				if settings != null:
					settings.toggle_fullscreen()
				_config_options = DarkMenuModel.build_config_options(boot_)
				_play_sound(boot_, "snd_menu_confirm")
			"autorun":
				if settings != null:
					settings.toggle_auto_run()
				_config_options = DarkMenuModel.build_config_options(boot_)
				_play_sound(boot_, "snd_menu_confirm")
			"title":
				if settings != null:
					settings.return_to_title()
			"back":
				_close_submenu(boot_)
			_:
				_play_sound(boot_, "snd_menu_confirm")
	elif input.is_pressed(UtInput.Cancel):
		_close_submenu(boot_)


## Kristal DarkConfigVolumeState: holding Left/Right changes volume 2/100 per 30 Hz tick,
## Confirm/Cancel rounds to whole percent, saves config and returns to MAIN.
func _update_config_volume(boot_ : GameBootstrap, input : InputService, delta : float) -> void:
	if input.is_pressed(UtInput.Confirm) or input.is_pressed(UtInput.Cancel):
		if boot_.settings != null:
			boot_.settings.commit_master_volume()
		_config_state = ConfigState.MAIN
		_config_options = DarkMenuModel.build_config_options(boot_)
		_play_sound(boot_, "snd_menu_confirm")
		return

	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_volume_noise_timer += dt_mult
	var left : bool = input.is_held(UtInput.Left)
	var right : bool = input.is_held(UtInput.Right)
	if boot_.settings != null:
		if left and not right:
			boot_.settings.set_master_volume(boot_.settings.master_volume - (2.0 * dt_mult) / 100.0, false)
			if _volume_noise_timer >= 3.0:
				_volume_noise_timer -= 3.0
				_play_sound(boot_, "snd_noise")
			_update_config_volume_option(boot_)
		elif right and not left:
			boot_.settings.set_master_volume(boot_.settings.master_volume + (2.0 * dt_mult) / 100.0, false)
			if _volume_noise_timer >= 3.0:
				_volume_noise_timer -= 3.0
				_play_sound(boot_, "snd_noise")
			_update_config_volume_option(boot_)
	if not left and not right:
		_volume_noise_timer = 3.0


## Updates only the master-volume row text while Left/Right are held, avoiding a full
## config-options rebuild every frame.
func _update_config_volume_option(boot_ : GameBootstrap) -> void:
	if boot_ == null or boot_.settings == null or _config_options.is_empty():
		return
	_config_options[0]["value"] = "%d%%" % boot_.settings.get_master_volume_percent()


## Kristal DarkConfigRebindState: 7 action rows + Reset to default + Finish.
func _update_config_rebind(boot_ : GameBootstrap, input : InputService, delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_reset_flash_timer = maxf(_reset_flash_timer - dt_mult, 0.0)
	if _rebinding:
		return

	if input.is_pressed(UtInput.Up) and _rebind_index > 0:
		_rebind_index -= 1
		_play_sound(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Down) and _rebind_index < REBIND_ROW_COUNT - 1:
		_rebind_index += 1
		_play_sound(boot_, "snd_menu_switch")
	elif input.is_pressed(UtInput.Confirm):
		if _rebind_index < 7:
			_rebinding = true
			_play_sound(boot_, "snd_menu_confirm")
		elif _rebind_index == 7:
			if boot_.settings != null:
				boot_.settings.reset_keybinds()
			_reset_flash_timer = 10.0
			_play_sound(boot_, "snd_menu_confirm")
		else:
			_config_state = ConfigState.MAIN
			_config_index = 1
			_rebinding = false
			_play_sound(boot_, "snd_menu_confirm")
	elif input.is_pressed(UtInput.Cancel):
		_config_state = ConfigState.MAIN
		_config_index = 1
		_rebinding = false
		_play_sound(boot_, "snd_menu_switch")


func _unhandled_input(event : InputEvent) -> void:
	if _closed or _closing or _submenu != Submenu.CONFIG:
		return
	if _config_state != ConfigState.REBIND or not _rebinding:
		return
	var key_event : InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var keycode : int = int(key_event.keycode)
	if keycode == 0:
		keycode = int(key_event.physical_keycode)
	if keycode != 0:
		_apply_rebind_key(keycode)
		var viewport : Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Applies the key captured for the selected action row. Escape cancels rebinding.
func _apply_rebind_key(keycode : int) -> bool:
	if _config_state != ConfigState.REBIND:
		return false
	if keycode == KEY_ESCAPE:
		_rebinding = false
		_play_sound(boot, "snd_menu_cancel")
		return false
	var boot_ : GameBootstrap = boot
	var settings : SettingsService = boot_.settings if boot_ != null else null
	if settings == null:
		_rebinding = false
		return false
	var order : Array[int] = settings.get_control_order()
	if _rebind_index < 0 or _rebind_index >= order.size():
		_rebinding = false
		return false
	var ok : bool = settings.rebind_key(order[_rebind_index], keycode)
	_rebinding = false
	_play_sound(boot_, "snd_menu_confirm" if ok else "snd_menu_cancel")
	return ok


## Public hook for tests/tools to complete a pending rebind with a Godot Key code.
func apply_rebind_key(keycode : int) -> bool:
	return _apply_rebind_key(keycode)


func _update_config_scroll() -> void:
	if _config_index < _config_scroll:
		_config_scroll = _config_index
	elif _config_index >= _config_scroll + CONFIG_MAX_SCROLL:
		_config_scroll = _config_index - CONFIG_MAX_SCROLL + 1


# ---------------------------------------------------------------------------------------
# Drawing helpers
# ---------------------------------------------------------------------------------------

func _texture(relative_path : String) -> Texture2D:
	if relative_path.is_empty():
		return null
	if _textures.has(relative_path):
		return _textures[relative_path] as Texture2D
	var full_path : String = SPRITE_ROOT + relative_path
	var texture : Texture2D = null
	if ResourceLoader.exists(full_path):
		texture = load(full_path) as Texture2D
	_textures[relative_path] = texture
	return texture


func _draw_texture(view : UiView, relative_path : String, position : Vector2, scale_ : float = 1.0,
		modulate : Color = COL_WHITE) -> void:
	var texture : Texture2D = _texture(relative_path)
	if texture == null:
		return
	view.draw_texture_rect(texture, Rect2(position, texture.get_size() * scale_), false, modulate)


func _draw_texture_centered(view : UiView, relative_path : String, center : Vector2, scale_ : float = 1.0,
		modulate : Color = COL_WHITE) -> void:
	var texture : Texture2D = _texture(relative_path)
	if texture == null:
		return
	var size : Vector2 = texture.get_size() * scale_
	view.draw_texture_rect(texture, Rect2(center - size * 0.5, size), false, modulate)


## Draws [param text] with [param top_left] as the visual top-left (the baseline is offset by the
## font ascent, mirroring LÖVE's print position). Supports alignment within [param width].
func _draw_text(view : UiView, top_left : Vector2, text : String, color : Color = COL_WHITE,
		font : Font = null, font_size : int = FONT_SIZE, width : float = -1.0,
		align : HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if text.is_empty():
		return
	var use_font : Font = font if font != null else _font_main
	if use_font == null:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + use_font.get_ascent(font_size))
	view.draw_string(use_font, baseline, text, align, width, font_size, color)


func _draw_multiline(view : UiView, top_left : Vector2, text : String, color : Color = COL_WHITE,
		font : Font = null, font_size : int = FONT_SIZE, width : float = -1.0) -> void:
	if text.is_empty():
		return
	var use_font : Font = font if font != null else _font_main
	if use_font == null:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + use_font.get_ascent(font_size))
	view.draw_multiline_string(use_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, -1, color)


func _member_color(member : Dictionary) -> Color:
	var value : Variant = member.get("color", COL_WHITE)
	return value if value is Color else COL_WHITE


func _soul_color() -> Color:
	if not _party.is_empty():
		var value : Variant = _party[0].get("soul_color", Color(1.0, 0.0, 0.0, 1.0))
		if value is Color:
			return value
	return Color(1.0, 0.0, 0.0, 1.0)


func _draw_dr_box(view : UiView, origin : Vector2, inner_size : Vector2) -> void:
	var outer : Rect2 = Rect2(origin - Vector2(DR_BOX_BORDER, DR_BOX_BORDER),
		inner_size + Vector2(DR_BOX_BORDER * 2.0, DR_BOX_BORDER * 2.0))
	view.draw_dr_box(outer, "dark")


func _health_card_x(index : int) -> float:
	var count : int = _party.size()
	if count >= 3:
		return float(index) * HEALTH_CARD_WIDTH
	if count == 2:
		# Kristal chapter 1 (oldUIPositions) layout for two party members.
		return 105.0 if index == 0 else 325.0
	if count == 1:
		return 213.0
	return float(index) * HEALTH_CARD_WIDTH


func _is_card_selected(index : int) -> bool:
	if _closing:
		return index == _closing_highlight_party
	if _submenu == Submenu.ITEM and _item_state == ItemState.TARGET:
		return _item_target_all or index == _selected_party
	return (_submenu == Submenu.EQUIP or _submenu == Submenu.POWER) and index == _selected_party


# ---------------------------------------------------------------------------------------
# Drawing: root
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	if _party.is_empty():
		return
	_draw_health_bar(view)
	_draw_top_bar(view)
	match _submenu:
		Submenu.ITEM:
			_draw_item_box(view)
		Submenu.EQUIP:
			_draw_equip_box(view)
		Submenu.POWER:
			_draw_power_box(view)
		Submenu.CONFIG:
			_draw_config_box(view)


# ---------------------------------------------------------------------------------------
# Drawing: top bar + description strip
# ---------------------------------------------------------------------------------------

func _draw_top_bar(view : UiView) -> void:
	var y : float = _bar_y
	view.draw_rect(Rect2(0.0, y, 640.0, TOP_BAR_HEIGHT), COL_FILL, true)

	if _description_visible:
		var description_color : Color = Color(COL_WHITE.r, COL_WHITE.g, COL_WHITE.b,
			Easing.cubic_out(_description_alpha))
		_draw_multiline(view, Vector2(20.0, y + 10.0), _description_text, description_color,
			_font_main, FONT_SIZE, 600.0)
		return

	# Selected submenu label texture (ui/menu/desc/item.png etc.), drawn at (20, 24) scale 2.
	_draw_texture(view, "ui/menu/desc/%s.png" % BUTTON_IDS[_selected_button],
		Vector2(20.0, 24.0 + y), BUTTON_SCALE)

	for i : int in range(BUTTON_COUNT):
		var x : float = BUTTON_X + float(i) * BUTTON_SPACING
		var button_y : float = BUTTON_Y + y
		# The selected button keeps its highlighted art while its box is open (Kristal
		# drawButton); the small heart is only drawn on the main bar.
		var highlighted : bool = i == _selected_button
		var suffix : String = "_h" if highlighted else ""
		_draw_texture(view, "ui/menu/btn/%s%s.png" % [BUTTON_IDS[i], suffix],
			Vector2(x, button_y), BUTTON_SCALE)
		if highlighted and _submenu == Submenu.NONE:
			_draw_texture_centered(view, "player/heart_menu_small.png",
				Vector2(x + 15.0, button_y + 25.0), 2.0, _soul_color())

	var boot_ : GameBootstrap = boot
	if boot_ != null:
		var money_text : String = "%s %d" % [DarkMenuModel.get_currency_short(), DarkMenuModel.get_money(boot_)]
		_draw_text(view, Vector2(MONEY_X, MONEY_Y + y), money_text, COL_WHITE, _font_main, FONT_SIZE)


# ---------------------------------------------------------------------------------------
# Drawing: bottom party health strip (Kristal HealthBar + OverworldActionBox)
# ---------------------------------------------------------------------------------------

func _draw_health_bar(view : UiView) -> void:
	# _health_y is Kristal's HealthBar.animation_y (-63 hidden, 0 shown); the strip's screen y
	# is 417 - animation_y, so it starts at y=480 (below the screen) and slides UP into place.
	var bar_y : float = HEALTH_BAR_Y - _health_y
	view.draw_rect(Rect2(0.0, bar_y + 2.0, 640.0, 62.0), COL_FILL, true)

	for i : int in range(_party.size()):
		_draw_action_box(view, _party[i], i, Vector2(_health_card_x(i), bar_y))


func _draw_action_box(view : UiView, member : Dictionary, index : int, top_left : Vector2) -> void:
	var x : float = top_left.x
	var y : float = top_left.y
	var selected : bool = _is_card_selected(index)
	var line_color : Color = _member_color(member) if selected else COL_ACTION_STRIP

	# Selected accent strip above the card (with the oldUIPositions end caps).
	view.draw_line(Vector2(x, y + 1.0), Vector2(x + HEALTH_CARD_WIDTH, y + 1.0), line_color, 2.0)
	view.draw_line(Vector2(x, y + 2.0), Vector2(x + 2.0, y + 2.0), line_color, 2.0)
	view.draw_line(Vector2(x + HEALTH_CARD_WIDTH - 2.0, y + 2.0),
		Vector2(x + HEALTH_CARD_WIDTH, y + 2.0), line_color, 2.0)

	# Head icon and name sprite.
	_draw_texture(view, String(member.head_icon), Vector2(x + 13.0, y + 13.0))
	var name_sprite : String = String(member.name_sprite)
	if not name_sprite.is_empty():
		_draw_texture(view, name_sprite, Vector2(x + 51.0, y + 16.0))
	else:
		_draw_text(view, Vector2(x + 51.0, y + 8.0), String(member.name).to_upper(), COL_WHITE,
			_font_small, 16)

	# HP label, bar and numbers.
	_draw_texture(view, "ui/hp.png", Vector2(x + 109.0, y + 24.0))
	var bar_rect : Rect2 = Rect2(x + 128.0, y + 24.0, 76.0, 9.0)
	view.draw_rect(bar_rect, COL_HEALTH_BG, true)
	var hp : int = int(member.hp)
	var hp_max : int = maxi(1, int(member.hp_max))
	var health_width : float = clampf(float(hp) / float(hp_max), 0.0, 1.0) * 76.0
	if health_width > 0.0:
		view.draw_rect(Rect2(bar_rect.position, Vector2(ceilf(health_width), 9.0)), _member_color(member), true)

	var number_color : Color = COL_WHITE
	if hp <= 0:
		number_color = COL_HEALTH_DOWN
	elif hp <= int(floor(float(hp_max) / 4.0)):
		number_color = COL_HEALTH_LOW

	# HP numbers use Kristal's smallnumbers image font (8x10 px glyphs) at the same offsets as
	# OverworldActionBox: current HP right-aligned at 152..160, "/" at 161, max ending at 205.
	var hp_text : String = str(hp)
	var hp_x : float = x + 152.0 - float(maxi(0, hp_text.length() - 1)) * HP_FONT_ADVANCE
	_draw_text(view, Vector2(hp_x, y + 11.0), hp_text, number_color, _font_hp, HP_FONT_SIZE)
	# The "/" glyph is 14 px wide in Kristal's font and always uses the plain health-text colour.
	_draw_text(view, Vector2(x + 161.0, y + 11.0), "/", COL_WHITE, _font_hp, HP_FONT_SIZE)
	var max_text : String = str(hp_max)
	_draw_text(view, Vector2(x + 205.0 - float(max_text.length()) * HP_FONT_ADVANCE, y + 11.0),
		max_text, number_color, _font_hp, HP_FONT_SIZE)

	# OverworldActionBox reaction text: x = -1 (3 on the leftmost card), y = 43, scale 0.5,
	# alpha = reaction_alpha / 6 (Kristal OverworldActionBox:draw()).
	var base_id : String = String(member.get("base_id", ""))
	if _reaction_texts.has(base_id):
		var reaction_text : String = String(_reaction_texts[base_id])
		var reaction_alpha : float = Easing.quad_out(
			clampf(float(_reaction_alphas.get(base_id, 0.0)) / REACTION_FADE_FRAMES, 0.0, 1.0))
		if not reaction_text.is_empty() and reaction_alpha > 0.0:
			var reaction_x : float = x - 1.0
			if _approx_card_x(x, 0.0):
				reaction_x = x + 3.0
			_draw_text(view, Vector2(reaction_x, y + 43.0), reaction_text,
				Color(1.0, 1.0, 1.0, reaction_alpha), _font_main, 16)


static func _approx_card_x(x : float, expected : float) -> bool:
	return absf(x - expected) <= 0.01


# ---------------------------------------------------------------------------------------
# Drawing: ITEM box
# ---------------------------------------------------------------------------------------

func _draw_item_box(view : UiView) -> void:
	var origin : Vector2 = ITEM_ORIGIN
	var ox : float = origin.x
	var oy : float = origin.y
	_draw_dr_box(view, origin, ITEM_SIZE)

	var headers : Array[String] = [
		LangService.translate("ui.dark.item.use"),
		LangService.translate("ui.dark.item.toss"),
		LangService.translate("ui.dark.item.key"),
	]
	for i : int in range(headers.size()):
		var color : Color = COL_HEADER_SELECTED if (_item_state != ItemState.TABS and _item_tab == i) else COL_GRAY
		if _item_state == ItemState.TABS:
			color = COL_WHITE
		_draw_text(view, Vector2(ox + 88.0 + float(i) * 120.0, oy - 2.0), headers[i], color,
			_font_main, FONT_SIZE)

	# Heart cursor: on the selected tab in TABS, or on the selected grid cell in LIST. It is hidden
	# while partySelect/confirm (state USE) is active, matching Kristal DarkItemMenu:draw().
	if _item_state != ItemState.TARGET:
		var heart_pos : Vector2
		if _item_state == ItemState.TABS:
			heart_pos = Vector2(ox + 88.0 + float(_item_tab) * 120.0 - 25.0, oy + 8.0)
		else:
			var column : int = _item_index % 2
			var row : int = int(floor(float(_item_index) / 2.0))
			heart_pos = Vector2(ox + 28.0 + float(column) * 210.0, oy + 50.0 + float(row) * 30.0)
		_draw_texture(view, "player/heart.png", heart_pos, 1.0, _soul_color())

	var boot_ : GameBootstrap = boot
	if boot_ == null:
		return
	var item_ids : Array[String] = DarkMenuModel.get_item_ids(boot_, _item_tab)
	for i : int in range(item_ids.size()):
		var item_id : String = item_ids[i]
		var item_name : String = DarkMenuModel.get_item_name(boot_, item_id)
		var column : int = i % 2
		var row : int = int(floor(float(i) / 2.0))
		var x : float = ox + 54.0 + float(column) * 210.0
		var y : float = oy + 40.0 + float(row) * 30.0
		# Shadow first, then the item name (grey while only browsing tabs; unusable items
		# (battle-only) use world_text_unusable in the grid).
		_draw_text(view, Vector2(x + 2.0, y + 2.0), item_name, COL_TEXT_SHADOW, _font_main, FONT_SIZE)
		var text_color : Color = COL_GRAY
		if _item_state != ItemState.TABS:
			var item_def : DarkItemDef = DarkMenuModel.get_item(boot_, item_id)
			text_color = COL_WHITE if item_def != null and item_def.is_usable_in_world() else COL_TEXT_UNUSABLE
		_draw_text(view, Vector2(x, y), item_name, text_color, _font_main, FONT_SIZE)


# ---------------------------------------------------------------------------------------
# Drawing: EQUIP box
# ---------------------------------------------------------------------------------------

func _equip_preview_stats(member : Dictionary) -> Dictionary:
	var current : Dictionary = {
		"attack": int(member.attack),
		"defense": int(member.defense),
		"magic": int(member.magic),
	}
	var result : Dictionary = {"stats": current.duplicate(true), "compare": current.duplicate(true), "previewing": false}
	if _equip_state != EquipState.ITEMS:
		return result
	var service : DarkInventoryService = _dark_inventory()
	var storage : DarkInventoryStorage = _equip_storage()
	if service == null or storage == null:
		return result
	var selected_id : String = storage.get_at(_equip_index)
	var base_id : String = String(member.get("base_id", ""))
	if not service.can_equip(_equip_slot, base_id, selected_id):
		return result
	var preview : Dictionary = current.duplicate(true)
	var equipped_def : DarkItemDef = service.get_equipped_item(base_id, _equip_slot)
	if equipped_def != null:
		for stat : Variant in equipped_def.get_stat_bonuses(base_id).keys():
			var key : String = String(stat)
			preview[key] = int(preview.get(key, 0)) - int((equipped_def.get_stat_bonuses(base_id))[stat])
	var selected_def : DarkItemDef = service.get_item(selected_id)
	if selected_def != null:
		for stat : Variant in selected_def.get_stat_bonuses(base_id).keys():
			var key : String = String(stat)
			preview[key] = int(preview.get(key, 0)) + int((selected_def.get_stat_bonuses(base_id))[stat])
	result["stats"] = preview
	result["previewing"] = true
	return result


func _equip_abilities_for(member : Dictionary, override_slot : int = -1, override_id : String = "") -> Array[Dictionary]:
	var service : DarkInventoryService = _dark_inventory()
	var rows : Array[Dictionary] = []
	if service == null:
		var existing : Array = member.get("abilities", []) as Array
		for i : int in range(3):
			if i < existing.size() and existing[i] is Dictionary:
				rows.append((existing[i] as Dictionary).duplicate(true))
			else:
				rows.append({} as Dictionary)
		return rows
	var base_id : String = String(member.get("base_id", ""))
	for slot_index : int in range(3):
		var item_id : String = service.get_equipped_item_id(base_id, slot_index)
		if slot_index == override_slot:
			item_id = override_id
		var item_def : DarkItemDef = service.get_item(item_id)
		if item_def != null and item_def.has_bonus_name():
			rows.append({"name": item_def.get_bonus_name(), "icon": item_def.bonus_icon})
		else:
			var empty_row : Dictionary = {}
			rows.append(empty_row)
	return rows


func _equip_ability_preview(member : Dictionary) -> Dictionary:
	var current : Array[Dictionary] = _equip_abilities_for(member)
	if _equip_state != EquipState.ITEMS:
		return {"abilities": current, "compare": current, "previewing": false}
	var service : DarkInventoryService = _dark_inventory()
	var storage : DarkInventoryStorage = _equip_storage()
	if service == null or storage == null:
		return {"abilities": current, "compare": current, "previewing": false}
	var base_id : String = String(member.get("base_id", ""))
	var selected_id : String = storage.get_at(_equip_index)
	if not service.can_equip(_equip_slot, base_id, selected_id):
		return {"abilities": current, "compare": current, "previewing": false}
	return {
		"abilities": _equip_abilities_for(member, _equip_slot, selected_id),
		"compare": current,
		"previewing": true,
	}


func _draw_equip_stat_value(view : UiView, position : Vector2, value : int, compare : int,
		show_difference : bool) -> void:
	var color : Color = COL_WHITE
	if value > compare:
		color = COL_TEXT_SELECTED
	elif value < compare:
		color = COL_TEXT_REBIND
	var display : String = str(value)
	if show_difference and value != compare:
		var difference : int = value - compare
		if difference > 0:
			display += "(+%d)" % difference
		else:
			display += "(%d)" % difference
	_draw_text(view, position, display, color, _font_main, FONT_SIZE)


func _draw_equip_ability_row(view : UiView, position : Vector2, ability : Dictionary,
		compare_ability : Dictionary, previewing : bool, slot_matches : bool) -> void:
	var ability_name : String = String(ability.get("name", ""))
	var compare_name : String = String(compare_ability.get("name", ""))
	var ability_icon : String = String(ability.get("icon", ""))
	if not ability_icon.is_empty():
		_draw_texture(view, ability_icon, position + Vector2(0.0, 2.0), 2.0)
	var text_color : Color = COL_DARK_GRAY
	var display_name : String = LangService.translate("ui.dark.equip.no_ability")
	if not ability_name.is_empty():
		display_name = ability_name
	if ability_name != compare_name:
		if not ability_name.is_empty():
			text_color = COL_TEXT_SELECTED
		else:
			text_color = COL_TEXT_REBIND
	elif not ability_name.is_empty():
		if previewing and not slot_matches:
			text_color = COL_GRAY
		else:
			text_color = COL_WHITE
	_draw_text(view, position + Vector2(26.0, -6.0), display_name, text_color, _font_main, FONT_SIZE)


func _draw_equip_box(view : UiView) -> void:
	var origin : Vector2 = EQUIP_ORIGIN
	var ox : float = origin.x
	var oy : float = origin.y
	_draw_dr_box(view, origin, EQUIP_SIZE)
	if _party.is_empty():
		return

	var member : Dictionary = _party[clampi(_selected_party, 0, _party.size() - 1)]
	var in_party_state : bool = _equip_state == EquipState.PARTY
	var in_slots_state : bool = _equip_state == EquipState.SLOTS
	var in_items_state : bool = _equip_state == EquipState.ITEMS

	# White divider bars (Draw): (188,-24,6,139), (-24,109,58,6), (130,109,160,6),
	# (422,109,79,6), (241,109,6,192).
	view.draw_rect(Rect2(ox + 188.0, oy - 24.0, 6.0, 139.0), COL_WHITE, true)
	view.draw_rect(Rect2(ox - 24.0, oy + 109.0, 58.0, 6.0), COL_WHITE, true)
	view.draw_rect(Rect2(ox + 130.0, oy + 109.0, 160.0, 6.0), COL_WHITE, true)
	view.draw_rect(Rect2(ox + 422.0, oy + 109.0, 79.0, 6.0), COL_WHITE, true)
	view.draw_rect(Rect2(ox + 241.0, oy + 109.0, 6.0, 192.0), COL_WHITE, true)

	# Captions.
	_draw_texture(view, "ui/menu/caption_char.png", Vector2(ox + 36.0, oy - 26.0), 2.0)
	_draw_texture(view, "ui/menu/caption_equipped.png", Vector2(ox + 294.0, oy - 26.0), 2.0)
	_draw_texture(view, "ui/menu/caption_stats.png", Vector2(ox + 34.0, oy + 104.0), 2.0)
	var item_caption : String = "ui/menu/caption_weapons.png" if _equip_slot == 0 else "ui/menu/caption_armors.png"
	_draw_texture(view, item_caption, Vector2(ox + 290.0, oy + 104.0), 2.0)

	# Character name.
	_draw_text(view, Vector2(ox + 53.0, oy - 5.0), String(member.name), COL_WHITE, _font_main, FONT_SIZE)

	# Party selector inside the panel.
	_draw_party_selector(view, Vector2(ox + 8.0, oy + 48.0), in_party_state)

	# Equipped slot icons on the top right (hidden while that slot is being changed).
	var weapon_icon : String = String(member.weapon_icon)
	if not weapon_icon.is_empty() and (not in_slots_state or _equip_slot != 0):
		_draw_texture(view, weapon_icon, Vector2(ox + 220.0, oy - 4.0), 2.0)
	var armor : Array = member.armor
	var armor_icons : Array = member.armor_icons
	for armor_index : int in range(2):
		if in_slots_state and _equip_slot == armor_index + 1:
			continue
		if armor_index < armor.size() and String(armor[armor_index]).is_empty():
			continue
		if armor_index < armor_icons.size():
			_draw_texture(view, String(armor_icons[armor_index]),
				Vector2(ox + 220.0, oy + 30.0 + float(armor_index) * 30.0), 2.0)
	if in_slots_state:
		_draw_texture(view, "player/heart.png", Vector2(ox + 226.0, oy + 10.0 + float(_equip_slot) * 30.0),
			1.0, _soul_color())

	# Equipped weapon / armor names at (261, 6 + row*30).
	for i : int in range(3):
		var item_x : float = ox + 261.0
		var item_y : float = oy + 6.0 + float(i) * 30.0
		var item_name : String = _equip_item_name(member, i)
		if item_name.is_empty():
			_draw_text(view, Vector2(item_x + 22.0, item_y - 6.0),
				LangService.translate("ui.dark.equip.nothing"), COL_DARK_GRAY, _font_main, FONT_SIZE)
		else:
			var icon_path : String = _equip_item_icon(member, i)
			if not icon_path.is_empty():
				_draw_texture(view, icon_path, Vector2(item_x, item_y), 2.0)
			_draw_text(view, Vector2(item_x + 22.0, item_y - 6.0), item_name, COL_WHITE, _font_main, FONT_SIZE)

	# Stats block (attack / defense / magic icons + labels + values), including the Kristal
	# DarkEquipMenu stat preview while choosing an item.
	var stat_preview : Dictionary = _equip_preview_stats(member)
	var preview_stats : Dictionary = stat_preview.get("stats", {}) as Dictionary
	var current_stats : Dictionary = stat_preview.get("compare", {}) as Dictionary
	var previewing : bool = bool(stat_preview.get("previewing", false))
	_draw_texture(view, "ui/menu/icon/sword.png", Vector2(ox - 8.0, oy + 124.0), 2.0)
	_draw_texture(view, "ui/menu/icon/armor.png", Vector2(ox - 8.0, oy + 151.0), 2.0)
	_draw_texture(view, "ui/menu/icon/magic.png", Vector2(ox - 8.0, oy + 178.0), 2.0)
	_draw_text(view, Vector2(ox + 18.0, oy + 118.0),
		LangService.translate("ui.dark.stats.attack"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 18.0, oy + 145.0),
		LangService.translate("ui.dark.stats.defense"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 18.0, oy + 172.0),
		LangService.translate("ui.dark.stats.magic"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_equip_stat_value(view, Vector2(ox + 148.0, oy + 118.0), int(preview_stats.get("attack", 0)),
		int(current_stats.get("attack", 0)), previewing and _equip_slot == 0)
	_draw_equip_stat_value(view, Vector2(ox + 148.0, oy + 145.0), int(preview_stats.get("defense", 0)),
		int(current_stats.get("defense", 0)), false)
	_draw_equip_stat_value(view, Vector2(ox + 148.0, oy + 172.0), int(preview_stats.get("magic", 0)),
		int(current_stats.get("magic", 0)), false)

	# Ability rows: (-8, 178 + 27*i) for i = 1..3.
	var ability_preview : Dictionary = _equip_ability_preview(member)
	var preview_abilities : Array = ability_preview.get("abilities", []) as Array
	var current_abilities : Array = ability_preview.get("compare", []) as Array
	var previewing_abilities : bool = bool(ability_preview.get("previewing", false))
	for i : int in range(3):
		var ability_pos : Vector2 = Vector2(ox - 8.0, oy + 178.0 + float(i + 1) * 27.0)
		var ability : Dictionary = {}
		if i < preview_abilities.size() and preview_abilities[i] is Dictionary:
			ability = preview_abilities[i] as Dictionary
		var compare_ability : Dictionary = {}
		if i < current_abilities.size() and current_abilities[i] is Dictionary:
			compare_ability = current_abilities[i] as Dictionary
		_draw_equip_ability_row(view, ability_pos, ability, compare_ability, previewing_abilities, i == _equip_slot)

	# Equipment list frame on the right (x = 282, y = 124; six visible rows of 27 px).
	var list_x : float = ox + 282.0
	var list_y : float = oy + 124.0
	var storage : DarkInventoryStorage = _equip_storage()
	var capacity : int = _equip_capacity()
	var base_id : String = String(member.get("base_id", ""))
	var service : DarkInventoryService = _dark_inventory()
	for row : int in range(EQUIP_VISIBLE_ROWS):
		var slot_index : int = _equip_scroll + row
		var item_y : float = list_y + float(row) * 27.0
		var item_id : String = ""
		if storage != null and slot_index < capacity:
			item_id = storage.get_at(slot_index)
		if item_id.is_empty():
			_draw_text(view, Vector2(list_x + 20.0, item_y - 6.0),
				LangService.translate("ui.dark.equip.empty_slot"), COL_DARK_GRAY, _font_main, FONT_SIZE)
			continue
		var item_def : DarkItemDef = DarkMenuModel.get_item(boot, item_id)
		var item_name : String = item_def.get_name() if item_def != null else item_id
		var item_color : Color = COL_WHITE
		if service != null and not service.can_equip(_equip_slot, base_id, item_id):
			item_color = Color(0.5, 0.5, 0.5, 1.0)
		if item_def != null and not item_def.get_equip_icon().is_empty():
			_draw_texture(view, item_def.get_equip_icon(), Vector2(list_x, item_y), 2.0)
		_draw_text(view, Vector2(list_x + 20.0, item_y - 6.0), item_name, item_color,
			_font_main, FONT_SIZE)

	if capacity > EQUIP_VISIBLE_ROWS:
		var sine_offset : float = sin(_time * 30.0 / 12.0) * 3.0 if in_items_state else 0.0
		if _equip_scroll + EQUIP_VISIBLE_ROWS < capacity:
			_draw_texture(view, "ui/page_arrow_down.png",
				Vector2(list_x + 187.0, list_y + 149.0 + sine_offset), 1.0)
		if _equip_scroll > 0:
			_draw_flipped_down_arrow(view, Vector2(list_x + 187.0, list_y + 14.0 - sine_offset))

	if in_items_state:
		_draw_texture(view, "player/heart.png",
			Vector2(list_x - 20.0, list_y + 4.0 + float(_equip_index - _equip_scroll) * 27.0),
			1.0, _soul_color())

		# Capacity dots (Kristal DarkEquipMenu:drawItems): a filled slot with the cursor is a
		# 10x10 square, an empty selected slot 8x8, non-selected filled 4x4, empty 2x2.
		for i : int in range(capacity):
			var percentage : float = float(i) / float(maxi(1, capacity - 1))
			var dot_y : float = list_y + 24.0 + percentage * 110.0
			var has_item : bool = storage != null and not storage.get_at(i).is_empty()
			if _equip_index == i:
				if has_item:
					view.draw_rect(Rect2(list_x + 188.0, dot_y - 3.0, 10.0, 10.0), COL_WHITE, true)
				else:
					view.draw_rect(Rect2(list_x + 189.0, dot_y - 2.0, 8.0, 8.0), COL_WHITE, true)
			elif has_item:
				view.draw_rect(Rect2(list_x + 191.0, dot_y, 4.0, 4.0), COL_WHITE, true)
			else:
				view.draw_rect(Rect2(list_x + 192.0, dot_y + 1.0, 2.0, 2.0), COL_WHITE, true)


func _draw_party_selector(view : UiView, top_left : Vector2, show_arrows : bool) -> void:
	for i : int in range(_party.size()):
		var member : Dictionary = _party[i]
		var modulate : Color = COL_WHITE if i == _selected_party else Color(1.0, 1.0, 1.0, 0.4)
		var icon_path : String = String(member.menu_icon)
		if not icon_path.is_empty():
			_draw_texture(view, icon_path, top_left + Vector2(float(i) * 50.0, 0.0), 2.0, modulate)
	if show_arrows and not _party.is_empty():
		var frame : int = int(floor(_time * 30.0 / 20.0)) % 4 + 1
		_draw_texture(view, "player/heart_harrows_%d.png" % frame,
			top_left + Vector2(float(_selected_party) * 50.0 + 10.0, -18.0), 1.0, _soul_color())


# ---------------------------------------------------------------------------------------
# Drawing: POWER box
# ---------------------------------------------------------------------------------------

func _draw_power_box(view : UiView) -> void:
	var origin : Vector2 = POWER_ORIGIN
	var ox : float = origin.x
	var oy : float = origin.y
	_draw_dr_box(view, origin, POWER_SIZE)
	if _party.is_empty():
		return

	var member : Dictionary = _party[clampi(_selected_party, 0, _party.size() - 1)]
	var in_party_state : bool = _power_state == PowerState.PARTY

	# Dividers: (-24,104,525,6) and (212,104,6,191) for chapter 1 oldUIPositions.
	view.draw_rect(Rect2(ox - 24.0, oy + 104.0, 525.0, 6.0), COL_WHITE, true)
	view.draw_rect(Rect2(ox + 212.0, oy + 104.0, 6.0, 191.0), COL_WHITE, true)

	# Captions.
	_draw_texture(view, "ui/menu/caption_char.png", Vector2(ox + 42.0, oy - 28.0), 2.0)
	_draw_texture(view, "ui/menu/caption_stats.png", Vector2(ox + 42.0, oy + 98.0), 2.0)
	_draw_texture(view, "ui/menu/caption_spells.png", Vector2(ox + 298.0, oy + 98.0), 2.0)

	# Character name and title block.
	_draw_text(view, Vector2(ox + 48.0, oy - 7.0), String(member.name), COL_WHITE, _font_main, FONT_SIZE)
	_draw_multiline(view, Vector2(ox + 238.0, oy - 7.0), String(member.title), COL_WHITE, _font_main, FONT_SIZE)

	# Stats: icons at (-8, 124 / 149 / 174), labels at (18, 118 / 143 / 168), values at 148.
	_draw_texture(view, "ui/menu/icon/sword.png", Vector2(ox - 8.0, oy + 124.0), 2.0)
	_draw_texture(view, "ui/menu/icon/armor.png", Vector2(ox - 8.0, oy + 149.0), 2.0)
	_draw_texture(view, "ui/menu/icon/magic.png", Vector2(ox - 8.0, oy + 174.0), 2.0)
	_draw_text(view, Vector2(ox + 18.0, oy + 118.0),
		LangService.translate("ui.dark.stats.attack"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 18.0, oy + 143.0),
		LangService.translate("ui.dark.stats.defense"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 18.0, oy + 168.0),
		LangService.translate("ui.dark.stats.magic"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 148.0, oy + 118.0), str(int(member.attack)), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 148.0, oy + 143.0), str(int(member.defense)), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 148.0, oy + 168.0), str(int(member.magic)), COL_WHITE, _font_main, FONT_SIZE)

	# Extra power stats are not part of the placeholder party data yet: draw Kristal's "???" rows.
	for i : int in range(1, 4):
		_draw_text(view, Vector2(ox + 18.0, oy + 168.0 + float(i) * 25.0),
			LangService.translate("ui.dark.power.unknown"), COL_DARK_GRAY, _font_main, FONT_SIZE)

	# Spell list.
	var spells : Array = member.spells
	var spell_count : int = spells.size()
	var tp_x : float = 258.0
	var tp_y : float = 118.0
	var name_x : float = 328.0
	var name_y : float = 118.0
	if spell_count > SPELL_LIMIT:
		tp_x = 242.0
		name_x = 302.0

	_draw_texture(view, "ui/menu/caption_tp.png", Vector2(ox + tp_x, oy + tp_y - 5.0), 1.0)

	if spells.is_empty():
		_draw_text(view, Vector2(ox + name_x, oy + name_y),
			LangService.translate("ui.dark.power.no_spells"), COL_DARK_GRAY, _font_main, FONT_SIZE)
	else:
		var last_row : int = mini(spell_count, _power_scroll + SPELL_LIMIT)
		for i : int in range(_power_scroll, last_row):
			var spell : Dictionary = spells[i]
			var row_offset : int = i - _power_scroll
			var spell_color : Color = COL_WHITE
			if not bool(spell.get("usable", true)):
				spell_color = COL_TEXT_UNUSABLE
			_draw_text(view, Vector2(ox + tp_x, oy + tp_y + float(row_offset) * 25.0),
				String(spell.cost), spell_color, _font_main, FONT_SIZE)
			_draw_text(view, Vector2(ox + name_x, oy + name_y + float(row_offset) * 25.0),
				String(spell.name), spell_color, _font_main, FONT_SIZE)

		if spell_count > SPELL_LIMIT:
			var sine_offset : float = sin(_time * 30.0 / 12.0) * 3.0 if not in_party_state else 0.0
			if _power_scroll > 0:
				_draw_flipped_down_arrow(view, Vector2(ox + 469.0, oy + (name_y + 25.0 - 3.0) - sine_offset))
			if _power_scroll + SPELL_LIMIT < spell_count:
				_draw_texture(view, "ui/page_arrow_down.png",
					Vector2(ox + 469.0, oy + (name_y + 25.0 * float(SPELL_LIMIT) - 12.0) + sine_offset), 1.0)

		if _power_state == PowerState.SPELLS and _power_index >= 0:
			_draw_texture(view, "player/heart.png",
				Vector2(ox + tp_x - 20.0, oy + tp_y + 10.0 + float(_power_index - _power_scroll) * 25.0),
				1.0, _soul_color())

	# Party selection strip over the left column header area (inside the panel).
	_draw_party_selector(view, Vector2(ox + 8.0, oy + 48.0), in_party_state)


func _draw_flipped_down_arrow(view : UiView, top_left : Vector2) -> void:
	var texture : Texture2D = _texture("ui/page_arrow_down.png")
	if texture == null:
		return
	var size : Vector2 = texture.get_size()
	# Draw the down arrow flipped vertically around its bounding box (Kristal scale 1,-1).
	view.draw_set_transform(Vector2(top_left.x, top_left.y + size.y), 0.0, Vector2(1.0, -1.0))
	view.draw_texture_rect(texture, Rect2(0.0, 0.0, size.x, size.y), false, COL_WHITE)
	view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------------------------------
# Drawing: CONFIG box
# ---------------------------------------------------------------------------------------

func _draw_config_box(view : UiView) -> void:
	var origin : Vector2 = CONFIG_ORIGIN
	var ox : float = origin.x
	var oy : float = origin.y
	_draw_dr_box(view, origin, CONFIG_SIZE)

	if _config_state == ConfigState.REBIND:
		_draw_config_controls(view)
		return

	# CONFIG heading is a child text at (188, -12).
	_draw_text(view, Vector2(ox + 188.0, oy - 12.0),
		LangService.translate("ui.dark.config.heading"), COL_WHITE, _font_main, FONT_SIZE)

	var count : int = _config_options.size()
	var last_option : int = mini(count, _config_scroll + CONFIG_MAX_SCROLL)
	for i : int in range(_config_scroll, last_option):
		var row_top : float = oy + CONFIG_TOP + float(i - _config_scroll) * CONFIG_OPTION_HEIGHT
		var option : Dictionary = _config_options[i]
		if i == _config_index:
			_draw_texture(view, "player/heart.png", Vector2(ox + 63.0, row_top + 10.0), 1.0, _soul_color())
		var row_color : Color = COL_WHITE
		if _config_state == ConfigState.VOLUME and i == _config_index:
			# Kristal DarkConfigVolumeOption draws the selected row yellow while adjusting.
			row_color = COL_TEXT_SELECTED
		_draw_text(view, Vector2(ox + 88.0, row_top), String(option.name), row_color, _font_main, FONT_SIZE)
		var value_text : String = String(option.value)
		if not value_text.is_empty():
			_draw_text(view, Vector2(ox + 348.0, row_top), value_text, row_color, _font_main, FONT_SIZE)

	# Scrollbar / arrows only when the list is taller than the visible window.
	if count > CONFIG_MAX_SCROLL:
		var bar_x : float = ox + 469.0
		var bar_top : float = oy + 38.0
		var bar_height : float = 190.0
		var sine_offset : float = sin(_time * 30.0 / 12.0) * 3.0
		if _config_scroll + CONFIG_MAX_SCROLL < count:
			_draw_texture(view, "ui/page_arrow_down.png",
				Vector2(bar_x, bar_top + bar_height + 39.0 + sine_offset), 1.0)
		if _config_scroll > 0:
			_draw_flipped_down_arrow(view, Vector2(bar_x, bar_top + 14.0 - sine_offset))

		var track_rect : Rect2 = Rect2(ox + 473.0, bar_top + 24.0, 6.0, bar_height + 9.0)
		view.draw_rect(track_rect, COL_DARK_GRAY, true)
		var max_scroll : int = count - CONFIG_MAX_SCROLL
		var percent : float = float(_config_scroll) / float(maxi(1, max_scroll))
		view.draw_rect(Rect2(bar_x + 4.0, bar_top + 24.0 + floor(percent * bar_height), 6.0, 6.0),
			COL_WHITE, true)


## Kristal DarkConfigRebindState: Function / Key columns, 7 controls, Reset to default, Finish.
func _draw_config_controls(view : UiView) -> void:
	var origin : Vector2 = CONFIG_ORIGIN
	var ox : float = origin.x
	var oy : float = origin.y
	var settings : SettingsService = boot.settings if boot != null else null
	var input_service : InputService = boot.input if boot != null else null
	var order : Array[int] = settings.get_control_order() if settings != null else [] as Array[int]

	_draw_text(view, Vector2(ox + 23.0, oy - 12.0),
		LangService.translate("ui.dark.config.function"), COL_WHITE, _font_main, FONT_SIZE)
	_draw_text(view, Vector2(ox + 243.0, oy - 12.0),
		LangService.translate("ui.dark.config.key"), COL_WHITE, _font_main, FONT_SIZE)
	if Input.get_connected_joypads().size() > 0:
		_draw_text(view, Vector2(ox + 353.0, oy - 12.0),
			LangService.translate("ui.dark.config.gamepad"), COL_WHITE, _font_main, FONT_SIZE)

	for i : int in range(mini(7, order.size())):
		var row_y : float = oy + 28.0 * float(i + 1)
		var row_color : Color = COL_WHITE
		if i == _rebind_index:
			row_color = COL_TEXT_REBIND if _rebinding else COL_TEXT_HOVER
		var alias : String = input_service.get_control_alias(order[i]) if input_service != null else ""
		var alias_fallback : String = alias.replace("_", " ").to_upper()
		_draw_text(view, Vector2(ox + 23.0, row_y),
			LangService.translate("ui.dark.control." + alias.to_lower(), alias_fallback),
			row_color, _font_main, FONT_SIZE)
		if settings != null:
			_draw_text(view, Vector2(ox + 243.0, row_y), settings.get_control_key_label(order[i]),
				row_color, _font_main, FONT_SIZE)

	var reset_y : float = oy + 28.0 * 8.0
	var reset_color : Color = COL_WHITE
	if _rebind_index == 7:
		if _reset_flash_timer > 0.0:
			reset_color = COL_TEXT_SELECTED
		else:
			reset_color = COL_TEXT_REBIND if _rebinding else COL_TEXT_HOVER
	_draw_text(view, Vector2(ox + 23.0, reset_y),
		LangService.translate("ui.dark.config.reset_default"), reset_color, _font_main, FONT_SIZE)

	var finish_y : float = oy + 28.0 * 9.0
	var finish_color : Color = COL_WHITE
	if _rebind_index == 8:
		finish_color = COL_TEXT_REBIND if _rebinding else COL_TEXT_HOVER
	_draw_text(view, Vector2(ox + 23.0, finish_y),
		LangService.translate("ui.dark.config.finish"), finish_color, _font_main, FONT_SIZE)

	# Player heart cursor (16x16 heart.png at local (-2, 34 + row*28 + 2)).
	_draw_texture(view, "player/heart.png",
		Vector2(ox - 2.0, oy + 36.0 + float(_rebind_index) * 28.0), 1.0, _soul_color())


# ---------------------------------------------------------------------------------------
# Read-only state accessors (tests / tooling)
# ---------------------------------------------------------------------------------------

func submenu() -> Submenu:
	return _submenu


func selected_button() -> int:
	return _selected_button


func selected_party() -> int:
	return _selected_party


func item_tab() -> int:
	return _item_tab


func item_state() -> ItemState:
	return _item_state


func selected_item_index() -> int:
	return _item_index


func item_action() -> String:
	return _item_action


func item_target_all() -> bool:
	return _item_target_all


func reaction_text(base_id : String) -> String:
	return String(_reaction_texts.get(base_id, ""))


func equip_state() -> EquipState:
	return _equip_state


func equip_slot() -> int:
	return _equip_slot


func equip_index() -> int:
	return _equip_index


func equip_scroll() -> int:
	return _equip_scroll


func power_state() -> PowerState:
	return _power_state


func selected_spell_index() -> int:
	return _power_index


func config_index() -> int:
	return _config_index


func config_state() -> ConfigState:
	return _config_state


func rebind_index() -> int:
	return _rebind_index


func is_rebinding() -> bool:
	return _rebinding


func description_visible() -> bool:
	return _description_visible


func description_text() -> String:
	return _description_text


func party_view() -> Array[Dictionary]:
	return _party


func is_closing() -> bool:
	return _closing


func animation_done() -> bool:
	return _animation_done


func animation_timer() -> float:
	return _animation_timer


func top_bar_y() -> float:
	return _bar_y


func health_bar_y() -> float:
	return _health_y


## Screen y of the health strip's top edge: 480 when hidden below the screen, 417 when shown.
func health_bar_top() -> float:
	return HEALTH_BAR_Y - _health_y
