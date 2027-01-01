class_name Shop
extends UiScreen
## Deltarune dark-world shop, ported from Kristal's Shop (src/engine/game/shop.lua).
##
## States: MAINMENU, BUYMENU, BUYCONFIRM, SELLMENU, SELLING, SELLCONFIRM, TALKMENU,
## DIALOGUE, LEAVE, LEAVING. Layout follows Kristal's 640x480 coordinates and UIBox borders.

const StateMainMenu : String = "MAINMENU"
const StateBuyMenu : String = "BUYMENU"
const StateBuyConfirm : String = "BUYCONFIRM"
const StateSellMenu : String = "SELLMENU"
const StateSelling : String = "SELLING"
const StateSellConfirm : String = "SELLCONFIRM"
const StateTalkMenu : String = "TALKMENU"
const StateDialogue : String = "DIALOGUE"
const StateLeave : String = "LEAVE"
const StateLeaving : String = "LEAVING"

const ScreenWidth : float = 640.0
const ScreenHeight : float = 480.0
const BoxBorder : float = 32.0
const LargeBoxInner : Rect2 = Rect2(32.0, 272.0, 577.0, 177.0)
const LeftBoxInner : Rect2 = Rect2(32.0, 272.0, 352.0, 177.0)
const RightBoxInner : Rect2 = Rect2(432.0, 272.0, 177.0, 177.0)
const InfoBoxX : float = 432.0
const InfoBoxBottomY : float = 224.0
const InfoBoxWidth : float = 177.0
const InfoBoxMaxHeight : float = 172.0
const InfoBoxMinHeight : float = -8.0
const DialoguePosition : Vector2 = Vector2(30.0, 270.0)
const RightTextPosition : Vector2 = Vector2(450.0, 260.0)
const DialogueWidth : float = 372.0
const DialogueWideWidth : float = 598.0
const RightTextWidth : float = 176.0
const MainMenuX : float = 480.0
const MainMenuY : float = 220.0
const MainMenuRowHeight : float = 40.0
const HeartMenuX : float = 450.0
const BuyTextX : float = 60.0
const BuyPriceX : float = 300.0
const BuyHeartX : float = 30.0
const BuyRowHeight : float = 40.0
const SellMenuX : float = 80.0
const SellHeartX : float = 50.0
const SellTextX : float = 60.0
const SellPriceX : float = 300.0
const SellHeartItemX : float = 30.0
const MoneyPosition : Vector2 = Vector2(440.0, 420.0)
const ConfirmTextX : float = 460.0
const ConfirmY : float = 260.0
const ConfirmYesPosition : Vector2 = Vector2(480.0, 340.0)
const ConfirmNoPosition : Vector2 = Vector2(480.0, 370.0)
const SellConfirmTextX : float = 460.0
const SellConfirmHeartX : float = 450.0
const OldStorageTextPosition : Vector2 = Vector2(520.0, 430.0)

const FONT_SIZE : int = 32
const SMALL_FONT_SIZE : int = 16
const DIALOGUE_FONT_SIZE : int = 32
const DIALOGUE_LINE_HEIGHT : float = 36.0

const COL_WHITE : Color = Color(1.0, 1.0, 1.0, 1.0)
const COL_YELLOW : Color = Color(1.0, 1.0, 0.0, 1.0)
const COL_GRAY : Color = Color(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, 1.0)
const COL_DKGRAY : Color = Color(0.25, 0.25, 0.25, 1.0)
const COL_LTGRAY : Color = Color(0.75, 0.75, 0.75, 1.0)
const COL_AQUA : Color = Color(0.0, 1.0, 1.0, 1.0)
const COL_BLACK : Color = Color(0.0, 0.0, 0.0, 1.0)
const SOUL_COLOR : Color = Color(1.0, 0.0, 0.0, 1.0)

const SHOP_ASSET_ROOT : String = "res://assets/dr/sprites/ui/shop/"
const SHOPKEEPER_ROOT : String = "res://assets/dr/sprites/"
const HEART_PATH : String = "res://assets/dr/sprites/player/heart.png"
const ARROW_PATH : String = "res://assets/dr/sprites/ui/page_arrow_down.png"
const LOCKER_SOUND_PATH : String = "res://assets/dr/audio/locker.wav"
const VOICE_DEFAULT_PATH : String = "res://assets/dr/audio/voice_default.wav"
const SHOP_MUSIC_ROOT : String = "res://assets/dr/audio/"

# Reference Shop fields.
var shop_id : String = "shop"
var currency_text : String = "$%d"
var encounter_text : String = "* Encounter text"
var shop_text : String = "* Shop text"
var leaving_text : String = "* Leaving text"
var buy_menu_text : String = "Purchase\ntext"
var buy_confirmation_text : String = "Buy it for\n%s ?"
var buy_refuse_text : String = "Buy\nrefused\ntext"
var buy_text : String = "Buy text"
var buy_storage_text : String = "Storage\nbuy text"
var buy_too_expensive_text : String = "Not\nenough\nmoney."
var buy_no_space_text : String = "You're\ncarrying\ntoo much."
var sell_no_price_text : String = "No\nprice\ntext"
var sell_menu_text : String = "Sell\nmenu\ntext"
var sell_nothing_text : String = "Sell\nnothing\nattempt"
var sell_confirmation_text : String = "Sell it for\n%s ?"
var sell_refuse_text : String = "Sell\nrefuse\ntext"
var sell_text : String = "Sell\ntext"
var sell_no_storage_text : String = "Empty\ninventory\ntext"
var sell_everything_text : String = "Sold\neverything\ntext"
var talk_text : String = "Talk\ntext"
var sell_options_text : Dictionary = {}
var hide_storage_text : bool = false
var hide_price : bool = false
var hide_world : bool = true
var hide_main_menu_currency : bool = false
var menu_options : Array[Dictionary] = []
var sell_options : Array[Dictionary] = []
var items : Array[Dictionary] = []
var talks : Array[Dictionary] = []
var talk_replacements : Array[Dictionary] = []
var leave_options : Dictionary = {}

var shopkeeper_slide : bool = false
var shopkeeper_talk_sprite : bool = true
var shopkeeper_actor : String = "shopkeepers/seam"
var shopkeeper_sprite_offset : Vector2 = Vector2.ZERO
var voice : String = ""
var background : String = ""
var background_speed : float = 5.0 / 30.0
var shop_music : String = ""

var state : String = "NONE"
var state_reason : Variant = null
var current_selected_item : int = 1
var current_selecting_choice : int = 1
var current_selected_main_option : int = 1
var current_selecting_storage : int = 1
var selected_storage : String = ""
var item_offset : int = 0
var fade_alpha : float = 0.0
var fading_out : bool = false
var expand_box : bool = false

## Set false by tests to advance [method _on_update] manually.
var auto_update : bool = true

var _closed : bool = false
var _skip_input_frame : bool = true
var _time : float = 0.0
var _font_main : Font = null
var _font_mono_engine : EngineFont = null
var _heart_texture : Texture2D = null
var _arrow_texture : Texture2D = null
var _background_texture : Texture2D = null
var _shop_textures : Dictionary = {}
var _shopkeeper_textures : Dictionary = {}
var _ui_hold_texture : Texture2D = null
var _ui_storage_texture : Texture2D = null
var _ui_armor_texture : Texture2D = null
var _ui_weapon_texture : Texture2D = null
var _ui_pocket_texture : Texture2D = null
var _stat_icons : Dictionary = {}

var _large_box_visible : bool = false
var _left_box_visible : bool = true
var _right_box_visible : bool = true
var _info_box_visible : bool = false
var _info_box_height : float = InfoBoxMinHeight
var _dialogue_width : float = DialogueWidth

var _dialogue_typer : TextTyper = null
var _right_typer : TextTyper = null
var _dialogue_pages : Array[String] = []
var _dialogue_page_index : int = 0
var _dialogue_page_no_voice : bool = false
var _right_no_voice : bool = false
var _dialogue_return_state : String = StateMainMenu
var _dialogue_callback : Callable = Callable()

var _shopkeeper_x : float = ScreenWidth * 0.5
var _shopkeeper_y : float = ScreenHeight * 0.5
var _shopkeeper_emote : String = "idle"
var _shopkeeper_time : float = 0.0
var _shopkeeper_frame : int = 0
var _shop_music_path : String = ""
var _previous_bgm : String = ""
var _shop_music_started : bool = false


var is_open : bool:
	get:
		return not _closed and is_inside_tree()


static func open(boot_ : GameBootstrap = null, shop_id_ : String = "seamshop",
		leave_options_ : Dictionary = {}) -> Shop:
	if boot_ == null:
		boot_ = GameBootstrap.instance
	if boot_ == null or boot_.world == null or boot_.world.ui_layer == null:
		return null
	var resolved_id : String = shop_id_ if not shop_id_.is_empty() else "seamshop"
	var existing : Shop = boot_.world.ui_layer.get_node_or_null("Shop") as Shop
	var carry_previous_bgm : String = ""
	var carry_has_previous : bool = false
	if existing != null and is_instance_valid(existing):
		if existing.is_open:
			# Replace an open shop without its exit cleanup stopping the new shop's music.
			carry_previous_bgm = existing._previous_bgm
			carry_has_previous = existing._shop_music_started
			existing._shop_music_started = false
			existing._previous_bgm = ""
			existing.leave_immediate()
		existing.name = "ShopClosing"
	var panel : Shop = SeamShop.new() if resolved_id == "seamshop" else Shop.new()
	panel.name = "Shop"
	panel.shop_id = resolved_id
	panel.leave_options = leave_options_.duplicate(true)
	boot_.world.ui_layer.add_child(panel)
	panel.on_enter()
	if carry_has_previous:
		panel._previous_bgm = carry_previous_bgm
	return panel


func _on_init() -> void:
	_ensure_assets()
	_setup_defaults()
	_create_typers()
	var player : CharPlayer = _find_player()
	if player != null:
		player.moveable_menu = false
	_configure_shop()
	process_replacements()
	_update_background_texture()


func _exit_tree() -> void:
	var player : CharPlayer = _find_player()
	if player != null and not _has_other_open_shop():
		player.moveable_menu = true
		player.swallow_confirm_until_release()
	_cleanup_shop_music()
	super._exit_tree()


func close() -> void:
	if _closed:
		return
	_closed = true
	# Free the "Shop" node name immediately so a shop opened in the same frame is addressable.
	name = "ShopClosing"
	queue_free()


func _has_other_open_shop() -> bool:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.world == null or boot_.world.ui_layer == null:
		return false
	for child : Node in boot_.world.ui_layer.get_children():
		if child != self and child is Shop and (child as Shop).is_open:
			return true
	return false


func _ensure_assets() -> void:
	if _font_main == null:
		_font_main = DrBattleAssets.font(&"main")
	if _font_mono_engine == null:
		var mono_font : Font = DrBattleAssets.font(&"main_mono")
		if mono_font != null:
			_font_mono_engine = EngineFont.make(mono_font, DIALOGUE_FONT_SIZE, false)
	_heart_texture = _load_texture(HEART_PATH)
	_arrow_texture = _load_texture(ARROW_PATH)
	_ui_hold_texture = _load_texture(SHOP_ASSET_ROOT + "ui_hold.png")
	_ui_storage_texture = _load_texture(SHOP_ASSET_ROOT + "ui_storage.png")
	_ui_armor_texture = _load_texture(SHOP_ASSET_ROOT + "ui_armor.png")
	_ui_weapon_texture = _load_texture(SHOP_ASSET_ROOT + "ui_weapon.png")
	_ui_pocket_texture = _load_texture(SHOP_ASSET_ROOT + "ui_pocket.png")
	_stat_icons = {
		"attack": _load_texture(SHOP_ASSET_ROOT + "icon_attack.png"),
		"magic": _load_texture(SHOP_ASSET_ROOT + "icon_magic.png"),
		"defense_1": _load_texture(SHOP_ASSET_ROOT + "icon_defense_1.png"),
		"defense_2": _load_texture(SHOP_ASSET_ROOT + "icon_defense_2.png"),
	}


func _setup_defaults() -> void:
	currency_text = _tr("shop.currency", "$%d")
	menu_options = [
		{"label": _tr("shop.menu.buy", "Buy"), "state": StateBuyMenu},
		{"label": _tr("shop.menu.sell", "Sell"), "state": StateSellMenu},
		{"label": _tr("shop.menu.talk", "Talk"), "state": StateTalkMenu},
		{"label": _tr("shop.menu.exit", "Exit"), "state": StateLeave},
	]
	var has_storage : bool = _inventory() != null and _inventory().is_storage_enabled()
	sell_options = [
		{"label": _tr("shop.sell_items", "Sell Items"), "storage": DarkInventoryService.StorageItems},
		{"label": _tr("shop.sell_weapons", "Sell Weapons"), "storage": DarkInventoryService.StorageWeapons},
		{"label": _tr("shop.sell_armor", "Sell Armor"), "storage": DarkInventoryService.StorageArmors},
	]
	if has_storage:
		sell_options.append({
			"label": _tr("shop.sell_pocket", "Sell Pocket Items"),
			"storage": DarkInventoryService.StorageOverflow,
		})
	sell_options_text = {
		DarkInventoryService.StorageItems: "Item text",
		DarkInventoryService.StorageWeapons: "Weapon\ntext",
		DarkInventoryService.StorageArmors: "Armor text",
		DarkInventoryService.StorageOverflow: "Storage\ntext",
	}


func _create_typers() -> void:
	_dialogue_typer = _make_typer("ShopDialogue", DialoguePosition)
	_right_typer = _make_typer("ShopRightText", RightTextPosition)


func _make_typer(node_name : String, position_ : Vector2) -> TextTyper:
	var typer : TextTyper = TextTyper.new()
	typer.name = node_name
	typer.position = position_
	typer.font_override = _font_mono_engine
	typer.line_height_override = DIALOGUE_LINE_HEIGHT
	typer.speed_frames = 2.0
	typer.shadow = false
	typer.outline = false
	typer.skippable = true
	typer.visible = false
	typer.custom_command.connect(_on_typer_custom_command)
	if _view != null:
		_view.add_child(typer)
	return typer


## Virtual override point for concrete shops (SeamShop etc.).
func _configure_shop() -> void:
	pass


func on_enter() -> void:
	set_state(StateMainMenu)
	set_dialogue_text(encounter_text)
	_start_shop_music()


# ---------------------------------------------------------------------------------------
# Public accessors / registration API (Kristal Shop parity)
# ---------------------------------------------------------------------------------------

func get_state() -> String:
	return state


func get_state_reason() -> Variant:
	return state_reason


func dialogue_text_value() -> String:
	return _dialogue_typer.text_value if _dialogue_typer != null else ""


func right_text_value() -> String:
	return _right_typer.text_value if _right_typer != null else ""


func large_box_visible() -> bool:
	return _large_box_visible


func left_box_visible() -> bool:
	return _left_box_visible


func right_box_visible() -> bool:
	return _right_box_visible


func info_box_visible() -> bool:
	return _info_box_visible


func info_box_height() -> float:
	return _info_box_height


func shopkeeper_x() -> float:
	return _shopkeeper_x


func shopkeeper_emote() -> String:
	return _shopkeeper_emote


func shopkeeper_frame() -> int:
	return _shopkeeper_frame


func shopkeeper_texture_path() -> String:
	var emote : String = _shopkeeper_emote
	var frames : int = _emote_frame_count(emote)
	var file_name : String = "%s.png" % emote if frames <= 1 else "%s_%d.png" % [emote, _shopkeeper_frame + 1]
	return SHOPKEEPER_ROOT + shopkeeper_actor + "/" + file_name


func is_shop_music_playing() -> bool:
	return _shop_music_started


func get_money() -> int:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.player != null:
		return boot_.player.gold
	return 0


func set_money(amount : int) -> void:
	var boot_ : GameBootstrap = boot
	if boot_ != null and boot_.player != null:
		boot_.player.gold = maxi(0, amount)


func add_money(amount : int) -> void:
	set_money(get_money() + amount)


func remove_money(amount : int) -> void:
	set_money(get_money() - amount)


func set_flag(flag_name : String, value : Variant) -> void:
	OverworldBridge.flag_set("shop#" + shop_id + ":" + flag_name, value)


func get_flag(flag_name : String, default_value : Variant = null) -> Variant:
	return OverworldBridge.flag_get("shop#" + shop_id + ":" + flag_name, default_value)


func register_item(item : Variant, options_ : Dictionary = {}) -> bool:
	return replace_item(items.size() + 1, item, options_)


func replace_item(index_1based : int, item : Variant, options_ : Dictionary = {}) -> bool:
	var service : DarkInventoryService = _inventory()
	if service == null or index_1based < 1:
		return false
	var item_def : DarkItemDef = null
	if item is DarkItemDef:
		item_def = item as DarkItemDef
	elif item is String or item is StringName:
		item_def = service.get_item(String(item))
	else:
		return false
	if item_def == null:
		return false
	var options : Dictionary = options_.duplicate(true)
	if not options.has("name") or options["name"] == null:
		options["name"] = item_def.get_name()
	if not options.has("description") or options["description"] == null:
		options["description"] = item_def.get_shop_description()
	if not options.has("price") or options["price"] == null:
		options["price"] = item_def.get_buy_price()
	else:
		options["price"] = int(options["price"])
	if not options.has("bonuses") or options["bonuses"] == null:
		options["bonuses"] = item_def.get_stat_bonuses()
	var color_value : Variant = options.get("color", COL_WHITE)
	options["color"] = color_value as Color if color_value is Color else COL_WHITE
	if not options.has("flag") or options["flag"] == null:
		options["flag"] = "stock_%d_%s" % [index_1based, item_def.item_id]
	else:
		options["flag"] = String(options["flag"])
	if options.has("stock") and options["stock"] != null:
		options["stock"] = get_flag(String(options["flag"]), options["stock"])
	else:
		options.erase("stock")
	while items.size() < index_1based:
		items.append({})
	var entry : Dictionary = {
		"item": item_def,
		"item_id": item_def.item_id,
		"options": options,
	}
	items[index_1based - 1] = entry
	return true


func register_talk(talk : String, color_ : Color = COL_WHITE) -> void:
	talks.append({"text": talk, "color": color_})


func replace_talk(talk : String, index_1based : int, color_ : Color = COL_YELLOW) -> void:
	if index_1based < 1:
		return
	while talks.size() < index_1based:
		talks.append({})
	talks[index_1based - 1] = {"text": talk, "color": color_}


func register_talk_after(talk : String, index_1based : int, flag_name : String = "",
		value : Variant = null, color_ : Color = COL_YELLOW) -> void:
	var resolved_flag : String = flag_name if not flag_name.is_empty() else "talk_%d" % index_1based
	var replacement : Dictionary = {
		"index": index_1based,
		"text": talk,
		"color": color_,
		"flag": resolved_flag,
		"value": value,
	}
	talk_replacements.append(replacement)


func process_replacements() -> void:
	for replacement : Dictionary in talk_replacements:
		var index_1 : int = int(replacement.get("index", 0))
		if index_1 < 1:
			continue
		var flag_name : String = String(replacement.get("flag", ""))
		var expected : Variant = replacement.get("value", null)
		if expected == null:
			expected = true
		if get_flag(flag_name) == expected:
			replace_talk(String(replacement.get("text", "")), index_1,
				replacement.get("color", COL_YELLOW) as Color)


func show_info_box() -> void:
	if _info_box_visible:
		return
	_info_box_visible = true
	_info_box_height = InfoBoxMinHeight
	expand_box = not items.is_empty()


func hide_info_box() -> void:
	_info_box_visible = false


func start_dialogue(text : Variant, callback : Variant = null) -> void:
	var return_state : String = StateTalkMenu if state == StateTalkMenu else StateMainMenu
	set_state(StateDialogue)
	set_dialogue_text(text)
	_dialogue_return_state = return_state
	_dialogue_callback = Callable()
	if callback is String or callback is StringName:
		_dialogue_return_state = String(callback)
	elif callback is Callable:
		_dialogue_callback = callback as Callable


func enter_sell_menu(storage_id : String) -> void:
	var service : DarkInventoryService = _inventory()
	if storage_id.is_empty() or service == null or service.get_storage(storage_id) == null \
			or service.get_item_count(storage_id, false) == 0:
		set_right_text(sell_no_storage_text)
		return
	selected_storage = storage_id
	set_state(StateSelling)


func buy_item(current_item : Variant) -> bool:
	if not (current_item is Dictionary):
		return false
	var entry : Dictionary = current_item as Dictionary
	var entry_options : Dictionary = entry.get("options", {}) as Dictionary
	var item_def : DarkItemDef = entry.get("item", null) as DarkItemDef
	var service : DarkInventoryService = _inventory()
	if item_def == null or service == null:
		return false
	if entry_options.has("stock") and entry_options["stock"] != null and int(entry_options["stock"]) <= 0:
		return false
	var price : int = int(entry_options.get("price", 0))
	if price > get_money():
		set_right_text(buy_too_expensive_text)
		return false
	var default_storage : String = service.get_default_storage_for_type(item_def.type)
	var main_storage_full : bool = service.is_storage_full(default_storage, false)
	if service.add_item(item_def.item_id):
		if entry_options.has("stock") and entry_options["stock"] != null:
			var stock_value : int = int(entry_options["stock"]) - 1
			entry_options["stock"] = stock_value
			set_flag(String(entry_options.get("flag", "")), stock_value)
		remove_money(price)
		_play_sound_path(LOCKER_SOUND_PATH)
		if main_storage_full:
			set_right_text(buy_storage_text)
		else:
			set_right_text(buy_text)
		return true
	set_right_text(buy_no_space_text)
	return false


## Sells the item at [param storage_index] (0-based) from [param storage_id].
func sell_item(storage_id : String, storage_index : int) -> bool:
	var service : DarkInventoryService = _inventory()
	if service == null:
		return false
	var storage : DarkInventoryStorage = service.get_storage(storage_id)
	if storage == null:
		return false
	var item_id : String = storage.get_at(storage_index)
	var item_def : DarkItemDef = service.get_item(item_id)
	if item_def == null or not item_def.is_sellable():
		return false
	var price : int = item_def.get_sell_price()
	storage.remove_at(storage_index)
	add_money(price)
	_play_sound_path(LOCKER_SOUND_PATH)
	return true


## Virtual callbacks for concrete shops.
func start_talk(_talk : String) -> void:
	pass


func on_talk() -> void:
	pass


func on_leave() -> void:
	start_dialogue(leaving_text, StateLeaving)


func on_emote(emote : String) -> void:
	_set_shopkeeper_emote(emote)


func on_state_change(old_state : String, new_state : String) -> void:
	match new_state:
		StateMainMenu:
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			hide_info_box()
			_dialogue_width = DialogueWidth
			set_dialogue_text(shop_text)
			set_right_text("")
		StateBuyMenu:
			set_dialogue_text("")
			set_right_text(buy_menu_text)
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			show_info_box()
			if old_state != StateBuyConfirm:
				current_selected_item = 1
				_adjust_buy_scroll()
		StateBuyConfirm:
			set_dialogue_text("")
			set_right_text("")
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			show_info_box()
		StateSellMenu:
			set_dialogue_text("")
			set_right_text(sell_menu_text)
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			hide_info_box()
		StateSelling:
			set_dialogue_text("")
			var prompt : String = ""
			if not selected_storage.is_empty():
				prompt = String(sell_options_text.get(selected_storage, _tr("shop.invalid_state", "Invalid\nstate\nreason")))
			else:
				prompt = _tr("shop.invalid_state", "Invalid\nstate\nreason")
			set_right_text(prompt)
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			hide_info_box()
			if old_state != StateSellConfirm:
				current_selected_item = 1
				item_offset = 0
				_adjust_sell_scroll()
		StateSellConfirm:
			set_dialogue_text("")
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			hide_info_box()
			current_selecting_choice = 1
			set_right_text("")
		StateTalkMenu:
			set_dialogue_text("")
			set_right_text(talk_text)
			_large_box_visible = false
			_left_box_visible = true
			_right_box_visible = true
			hide_info_box()
			if state_reason != "DIALOGUE":
				current_selected_item = 1
			process_replacements()
			on_talk()
		StateLeave:
			set_right_text("")
			_large_box_visible = true
			_left_box_visible = false
			_right_box_visible = false
			hide_info_box()
			on_leave()
		StateLeaving:
			set_right_text("")
			set_dialogue_text("")
			_large_box_visible = true
			_left_box_visible = false
			_right_box_visible = false
			hide_info_box()
			leave()
		StateDialogue:
			_dialogue_width = DialogueWideWidth
			set_right_text("")
			_large_box_visible = true
			_left_box_visible = false
			_right_box_visible = false
			hide_info_box()
	if old_state == StateDialogue and new_state != StateDialogue:
		_clear_dialogue_callback()


func set_state(new_state : String, reason : Variant = null) -> void:
	var old_state : String = state
	state = new_state
	state_reason = reason
	on_state_change(old_state, new_state)


# ---------------------------------------------------------------------------------------
# Text and dialogue handling
# ---------------------------------------------------------------------------------------

func set_dialogue_text(text : Variant, no_voice : bool = false) -> void:
	_dialogue_pages.clear()
	if text is Array:
		for page : Variant in text as Array:
			_dialogue_pages.append(_wrap_markup(_normalize_markup(String(page)), _dialogue_width))
	else:
		_dialogue_pages.append(_wrap_markup(_normalize_markup(String(text)), _dialogue_width))
	_dialogue_page_index = 0
	_dialogue_page_no_voice = no_voice
	_dialogue_return_state = StateMainMenu
	_dialogue_callback = Callable()
	_show_dialogue_page()


func _show_dialogue_page() -> void:
	if _dialogue_typer == null:
		return
	var page_text : String = _dialogue_pages[_dialogue_page_index] \
		if _dialogue_page_index >= 0 and _dialogue_page_index < _dialogue_pages.size() else ""
	_apply_voice(_dialogue_typer, _dialogue_page_no_voice)
	_dialogue_typer.position = DialoguePosition
	_dialogue_typer.text_value = page_text
	_dialogue_typer.visible = not page_text.is_empty()
	if not page_text.is_empty():
		_dialogue_typer.restart()


func set_right_text(text : String, no_voice : bool = false) -> void:
	if _right_typer == null:
		return
	_right_no_voice = no_voice
	var wrapped : String = _wrap_markup(_normalize_markup(text), RightTextWidth)
	_apply_voice(_right_typer, no_voice)
	_right_typer.position = RightTextPosition
	_right_typer.text_value = wrapped
	_right_typer.visible = not wrapped.is_empty()
	if not wrapped.is_empty():
		_right_typer.restart()


func _apply_voice(typer : TextTyper, no_voice : bool) -> void:
	if typer == null:
		return
	if no_voice or voice == "none":
		typer.voice = -1
		typer.voice_sound = ""
		return
	typer.voice = 0
	var voice_name : String = "default" if voice.is_empty() else voice
	var path : String = "res://assets/dr/audio/voice_%s.wav" % voice_name
	if not ResourceLoader.exists(path):
		path = VOICE_DEFAULT_PATH
	typer.voice_sound = path if ResourceLoader.exists(path) else ""


func _on_typer_custom_command(_typer : TextTyper, command : String, tokens : Array) -> void:
	if command == "emote" and tokens.size() > 1 and tokens[1] is String:
		on_emote(String(tokens[1]))


func _clear_dialogue_callback() -> void:
	_dialogue_callback = Callable()


func _process_dialogue_input(input : InputService) -> void:
	if _dialogue_typer == null:
		return
	if input.is_pressed(UtInput.Cancel) or input.is_pressed(UtInput.Menu):
		_dialogue_typer.finish()
	if not input.is_pressed(UtInput.Confirm):
		return
	if not _dialogue_typer.is_done:
		return
	if _dialogue_page_index + 1 < _dialogue_pages.size():
		_dialogue_page_index += 1
		_show_dialogue_page()
		return
	_finish_dialogue()


func _finish_dialogue() -> void:
	var return_state : String = _dialogue_return_state
	var callback : Callable = _dialogue_callback
	_dialogue_callback = Callable()
	if callback.is_valid():
		var result : Variant = callback.call()
		if result is bool and bool(result):
			return
	set_state(return_state, "DIALOGUE")


func _normalize_markup(markup : String) -> String:
	return markup.replace("\r", "").replace("\n", "&")


func _wrap_markup(markup : String, max_width : float) -> String:
	if markup.is_empty() or _font_mono_engine == null:
		return markup
	var indent_mode : bool = _markup_visible_prefix(markup).begins_with("* ")
	var indent : String = "  " if indent_mode else ""
	var result : String = ""
	var line_tokens : Array[String] = []
	var line_width : float = 0.0
	var last_space_index : int = -1
	var content_started : bool = false
	var i : int = 0
	var length : int = markup.length()
	while i < length:
		var ch : String = markup[i]
		if ch == "{":
			var close : int = markup.find("}", i + 1)
			if close < 0:
				line_tokens.append(markup.substr(i))
				break
			line_tokens.append(markup.substr(i, close - i + 1))
			i = close + 1
			continue
		if ch == "&":
			result += _join_tokens(line_tokens) + "&"
			line_tokens.clear()
			line_width = 0.0
			last_space_index = -1
			content_started = false
			i += 1
			continue
		if ch != " " and ch != "*":
			content_started = true
		var char_width : float = float(FontMetrics.advance(_font_mono_engine, ch))
		if ch == " " and content_started:
			last_space_index = line_tokens.size()
		line_tokens.append(ch)
		line_width += char_width
		i += 1
		if ch == " " or line_width <= max_width:
			continue
		# Width exceeded: wrap at the last breakable space, or before this character.
		if last_space_index >= 0 and last_space_index < line_tokens.size() - 1:
			var before : Array[String] = []
			for k : int in range(last_space_index):
				before.append(line_tokens[k])
			result += _join_tokens(before) + "&"
			var next_tokens : Array[String] = []
			if indent_mode:
				next_tokens.append(indent)
			for k : int in range(last_space_index + 1, line_tokens.size()):
				next_tokens.append(line_tokens[k])
			line_tokens = next_tokens
			line_width = _tokens_width(line_tokens)
			last_space_index = _last_breakable_space(line_tokens)
		elif line_tokens.size() > 1:
			var overflow_char : String = line_tokens[line_tokens.size() - 1]
			line_tokens.remove_at(line_tokens.size() - 1)
			result += _join_tokens(line_tokens) + "&"
			line_tokens.clear()
			if indent_mode:
				line_tokens.append(indent)
			line_tokens.append(overflow_char)
			line_width = _tokens_width(line_tokens)
			last_space_index = -1
	result += _join_tokens(line_tokens)
	return result


func _markup_visible_prefix(markup : String) -> String:
	var i : int = 0
	var length : int = markup.length()
	while i < length:
		if markup[i] == "{":
			var close : int = markup.find("}", i + 1)
			if close < 0:
				break
			i = close + 1
			continue
		break
	return markup.substr(i)


func _tokens_width(tokens : Array[String]) -> float:
	var width : float = 0.0
	for token : String in tokens:
		if token.begins_with("{"):
			continue
		width += float(FontMetrics.advance(_font_mono_engine, token))
	return width


func _last_breakable_space(tokens : Array[String]) -> int:
	var result : int = -1
	var started : bool = false
	for i : int in range(tokens.size()):
		var token : String = tokens[i]
		if token.begins_with("{"):
			continue
		if token.strip_edges().is_empty():
			if started:
				result = i
			continue
		if token != "*":
			started = true
	return result


func _join_tokens(tokens : Array[String]) -> String:
	var text : String = ""
	for token : String in tokens:
		text += token
	return text


# ---------------------------------------------------------------------------------------
# Input processing
# ---------------------------------------------------------------------------------------

func _process(delta : float) -> void:
	if not has_view():
		return
	if auto_update:
		_on_update(delta)
	_view.queue_redraw()


func _on_update(delta : float) -> void:
	if _closed:
		return
	_time += delta
	_update_shopkeeper(delta)
	_update_info_box_animation(delta)
	_update_fade(delta)
	if _closed:
		return
	if _skip_input_frame:
		_skip_input_frame = false
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.input == null:
		return
	var input : InputService = boot_.input
	var current_state : String = state
	match current_state:
		StateMainMenu:
			_process_main_menu_input(input)
		StateBuyMenu:
			_process_buy_menu_input(input)
		StateBuyConfirm:
			_process_buy_confirm_input(input)
		StateSellMenu:
			_process_sell_menu_input(input)
		StateSelling:
			_process_selling_input(input)
		StateSellConfirm:
			_process_sell_confirm_input(input)
		StateTalkMenu:
			_process_talk_menu_input(input)
		StateDialogue:
			_process_dialogue_input(input)


func _process_main_menu_input(input : InputService) -> void:
	if input.is_pressed(UtInput.Confirm):
		if current_selected_main_option < 1 or current_selected_main_option > menu_options.size():
			return
		var option : Dictionary = menu_options[current_selected_main_option - 1]
		var selection : Variant = option.get("state", null)
		if selection is String:
			set_state(String(selection))
		elif selection is Callable:
			(selection as Callable).call()
	elif input.is_pressed(UtInput.Up):
		current_selected_main_option -= 1
		if current_selected_main_option <= 0:
			current_selected_main_option = menu_options.size()
	elif input.is_pressed(UtInput.Down):
		current_selected_main_option += 1
		if current_selected_main_option > menu_options.size():
			current_selected_main_option = 1


func _buy_menu_total() -> int:
	return maxi(items.size(), 4) + 1


func _process_buy_menu_input(input : InputService) -> void:
	var old_selecting : int = current_selected_item
	if input.is_pressed(UtInput.Confirm):
		if current_selected_item == _buy_menu_total():
			set_state(StateMainMenu)
		elif current_selected_item >= 1 and current_selected_item <= items.size():
			var entry : Dictionary = items[current_selected_item - 1]
			if entry.is_empty():
				return
			var options : Dictionary = entry.get("options", {}) as Dictionary
			if options.has("stock") and options["stock"] != null and int(options["stock"]) <= 0:
				return
			set_state(StateBuyConfirm)
			current_selecting_choice = 1
			set_right_text("")
	elif input.is_pressed(UtInput.Cancel):
		set_state(StateMainMenu)
	elif input.is_pressed(UtInput.Up):
		current_selected_item -= 1
		if current_selected_item <= 0:
			current_selected_item = _buy_menu_total()
		_adjust_buy_scroll()
	elif input.is_pressed(UtInput.Down):
		current_selected_item += 1
		if current_selected_item > _buy_menu_total():
			current_selected_item = 1
		_adjust_buy_scroll()
	if old_selecting != current_selected_item:
		if current_selected_item >= items.size() + 1:
			expand_box = false
		elif old_selecting >= items.size() + 1 and current_selected_item <= items.size():
			expand_box = true


func _process_buy_confirm_input(input : InputService) -> void:
	if input.is_pressed(UtInput.Confirm):
		var entry : Variant = items[current_selected_item - 1] \
			if current_selected_item >= 1 and current_selected_item <= items.size() else null
		set_state(StateBuyMenu)
		if current_selecting_choice == 1:
			buy_item(entry)
		else:
			set_right_text(buy_refuse_text)
	elif input.is_pressed(UtInput.Cancel):
		set_state(StateBuyMenu)
		set_right_text(buy_refuse_text)
	elif input.is_pressed(UtInput.Up) or input.is_pressed(UtInput.Down):
		current_selecting_choice = 2 if current_selecting_choice == 1 else 1


func _process_sell_menu_input(input : InputService) -> void:
	var total : int = sell_options.size() + 1
	if input.is_pressed(UtInput.Confirm):
		if current_selecting_storage <= sell_options.size():
			var data : Dictionary = sell_options[current_selecting_storage - 1]
			enter_sell_menu(String(data.get("storage", "")))
		else:
			set_state(StateMainMenu)
	elif input.is_pressed(UtInput.Cancel):
		set_state(StateMainMenu)
	elif input.is_pressed(UtInput.Up):
		current_selecting_storage -= 1
		if current_selecting_storage <= 0:
			current_selecting_storage = total
	elif input.is_pressed(UtInput.Down):
		current_selecting_storage += 1
		if current_selecting_storage > total:
			current_selecting_storage = 1


func _process_selling_input(input : InputService) -> void:
	var service : DarkInventoryService = _inventory()
	var storage : DarkInventoryStorage = service.get_storage(selected_storage) if service != null else null
	if storage == null:
		if input.is_pressed(UtInput.Confirm) or input.is_pressed(UtInput.Cancel):
			set_state(StateMainMenu)
		return
	if input.is_pressed(UtInput.Confirm):
		var index : int = current_selected_item - 1
		var item_id : String = storage.get_at(index) if index >= 0 and index < storage.capacity else ""
		var item_def : DarkItemDef = service.get_item(item_id) if not item_id.is_empty() else null
		if item_def == null:
			set_right_text(sell_nothing_text)
		elif not item_def.is_sellable():
			set_right_text(sell_no_price_text)
		else:
			set_state(StateSellConfirm)
	elif input.is_pressed(UtInput.Cancel):
		set_state(StateSellMenu)
		set_right_text(sell_menu_text)
	elif input.is_pressed(UtInput.Up):
		current_selected_item = maxi(1, current_selected_item - 1)
		_adjust_sell_scroll()
	elif input.is_pressed(UtInput.Down):
		var max_slot : int = storage.get_count() if storage.sorted else storage.capacity
		current_selected_item = mini(maxi(1, max_slot), current_selected_item + 1)
		_adjust_sell_scroll()


func _process_sell_confirm_input(input : InputService) -> void:
	var service : DarkInventoryService = _inventory()
	var storage : DarkInventoryStorage = service.get_storage(selected_storage) if service != null else null
	if storage == null:
		return
	if input.is_pressed(UtInput.Confirm):
		if current_selecting_choice == 1:
			var index : int = current_selected_item - 1
			sell_item(selected_storage, index)
			if storage.sorted and current_selected_item > storage.get_count():
				current_selected_item -= 1
				_adjust_sell_scroll()
			if current_selected_item == 0 or service.get_item_count(selected_storage, false) == 0:
				set_state(StateSellMenu)
				set_right_text(sell_everything_text)
			else:
				set_state(StateSelling)
				set_right_text(sell_text)
		else:
			set_state(StateSelling)
			set_right_text(sell_refuse_text)
	elif input.is_pressed(UtInput.Cancel):
		set_state(StateSelling)
		set_right_text(sell_refuse_text)
	elif input.is_pressed(UtInput.Up) or input.is_pressed(UtInput.Down):
		current_selecting_choice = 2 if current_selecting_choice == 1 else 1


func _process_talk_menu_input(input : InputService) -> void:
	var total : int = maxi(4, talks.size()) + 1
	if input.is_pressed(UtInput.Confirm):
		if current_selected_item >= 1 and current_selected_item <= talks.size():
			var talk : Dictionary = talks[current_selected_item - 1]
			set_flag("talk_%d" % current_selected_item, true)
			start_talk(String(talk.get("text", "")))
		elif current_selected_item == total:
			set_state(StateMainMenu)
	elif input.is_pressed(UtInput.Cancel):
		set_state(StateMainMenu)
	elif input.is_pressed(UtInput.Up):
		current_selected_item -= 1
		if current_selected_item <= 0:
			current_selected_item = total
	elif input.is_pressed(UtInput.Down):
		current_selected_item += 1
		if current_selected_item > total:
			current_selected_item = 1


func _adjust_buy_scroll() -> void:
	var total : int = items.size() + 1
	var visible : int = 5
	item_offset = clampi(item_offset, current_selected_item - visible, current_selected_item - 1)
	item_offset = clampi(item_offset, 0, maxi(0, total - visible))
	if total <= visible:
		item_offset = 0


func _adjust_sell_scroll() -> void:
	if current_selected_item - item_offset > 5:
		item_offset += 1
	if current_selected_item - item_offset < 1:
		item_offset -= 1
	var service : DarkInventoryService = _inventory()
	var storage : DarkInventoryStorage = service.get_storage(selected_storage) if service != null else null
	if storage != null and storage.sorted:
		var count : int = storage.get_count()
		if item_offset + 5 > count:
			if count > 5:
				item_offset -= 1
		if count == 5:
			item_offset = 0
	item_offset = maxi(0, item_offset)


# ---------------------------------------------------------------------------------------
# Shopkeeper / info box / fade / music
# ---------------------------------------------------------------------------------------

func _update_shopkeeper(delta : float) -> void:
	var any_typing : bool = (_dialogue_typer != null and _dialogue_typer.visible
		and not _dialogue_typer.is_done) \
		or (_right_typer != null and _right_typer.visible and not _right_typer.is_done)
	if shopkeeper_talk_sprite:
		if any_typing and _shopkeeper_emote == "idle":
			_set_shopkeeper_emote("talk")
		elif not any_typing and _shopkeeper_emote == "talk":
			_set_shopkeeper_emote("idle")
	_shopkeeper_time += delta
	var frames : int = _emote_frame_count(_shopkeeper_emote)
	if frames <= 1:
		_shopkeeper_frame = 0
	elif _shopkeeper_emote == "idle":
		var cycle : float = 2.0 + 3.0 * (5.0 / 30.0)
		var local_time : float = fmod(_shopkeeper_time, cycle)
		if local_time < 2.0:
			_shopkeeper_frame = 0
		else:
			var idx : int = int((local_time - 2.0) / (5.0 / 30.0))
			_shopkeeper_frame = clampi(idx + 1, 1, 3)
	elif any_typing:
		_shopkeeper_frame = int(_shopkeeper_time / 0.25) % frames
	else:
		# Kristal stops talk-frame animations (keeping frame 1) as soon as typing ends;
		# only the talk sprite returns to the idle animation.
		_shopkeeper_frame = 0
	if _info_box_visible and shopkeeper_slide:
		_slide_shopkeeper(true, delta)
	else:
		_slide_shopkeeper(false, delta)


func _set_shopkeeper_emote(emote : String) -> void:
	var normalized : String = emote.strip_edges().to_lower()
	if normalized.is_empty():
		normalized = "idle"
	if _shopkeeper_emote == normalized and _shopkeeper_time > 0.0:
		return
	_shopkeeper_emote = normalized
	_shopkeeper_time = 0.0
	_shopkeeper_frame = 0


func _emote_frame_count(emote : String) -> int:
	match emote:
		"idle":
			return 4
		"talk":
			return 3
		"laugh":
			return 2
		"impatient":
			return 2
		"oh":
			return 1
		_:
			return 1


func _current_shopkeeper_texture() -> Texture2D:
	var emote : String = _shopkeeper_emote
	var frames : int = _emote_frame_count(emote)
	var file_name : String = "%s.png" % emote if frames <= 1 else "%s_%d.png" % [emote, _shopkeeper_frame + 1]
	var path : String = SHOPKEEPER_ROOT + shopkeeper_actor + "/" + file_name
	var tex : Texture2D = _shopkeeper_textures.get(path, null) as Texture2D
	if tex == null and not _shopkeeper_textures.has(path):
		tex = _load_texture(path)
		_shopkeeper_textures[path] = tex
	if tex == null:
		var fallback_path : String = SHOPKEEPER_ROOT + shopkeeper_actor + "/idle_1.png"
		tex = _shopkeeper_textures.get(fallback_path, null) as Texture2D
		if tex == null and not _shopkeeper_textures.has(fallback_path):
			tex = _load_texture(fallback_path)
			_shopkeeper_textures[fallback_path] = tex
	return tex


func _slide_shopkeeper(away : bool, delta : float) -> void:
	var dt_mult : float = delta * 30.0
	if away:
		var target_x : float = ScreenWidth * 0.5 - 80.0
		if _shopkeeper_x > target_x + 60.0:
			_shopkeeper_x = move_toward(_shopkeeper_x, target_x, 4.0 * dt_mult)
		if _shopkeeper_x > target_x + 40.0:
			_shopkeeper_x = move_toward(_shopkeeper_x, target_x, 4.0 * dt_mult)
		if _shopkeeper_x > target_x:
			_shopkeeper_x = move_toward(_shopkeeper_x, target_x, 4.0 * dt_mult)
	else:
		var target_x : float = ScreenWidth * 0.5
		if _shopkeeper_x < target_x - 50.0:
			_shopkeeper_x = move_toward(_shopkeeper_x, target_x, 4.0 * dt_mult)
		if _shopkeeper_x < target_x - 30.0:
			_shopkeeper_x = move_toward(_shopkeeper_x, target_x, 4.0 * dt_mult)
		if _shopkeeper_x < target_x:
			_shopkeeper_x = move_toward(_shopkeeper_x, target_x, 4.0 * dt_mult)


func _update_info_box_animation(delta : float) -> void:
	var dt_mult : float = delta * 30.0
	if _info_box_visible:
		if expand_box:
			if _info_box_height >= InfoBoxMaxHeight:
				_info_box_height = InfoBoxMaxHeight
			if _info_box_height < InfoBoxMaxHeight:
				_info_box_height += 5.0 * dt_mult
			if _info_box_height < 150.0 - 8.0:
				_info_box_height += 5.0 * dt_mult
			if _info_box_height < 100.0 - 8.0:
				_info_box_height += 8.0 * dt_mult
			if _info_box_height < 50.0 - 8.0:
				_info_box_height += 10.0 * dt_mult
			_info_box_height = minf(_info_box_height, InfoBoxMaxHeight)
		else:
			if _info_box_height > InfoBoxMinHeight:
				_info_box_height -= 40.0 * dt_mult
			if _info_box_height <= InfoBoxMinHeight:
				_info_box_height = InfoBoxMinHeight


func _update_fade(delta : float) -> void:
	if not fading_out:
		return
	fade_alpha += delta * 2.0
	if fade_alpha >= 1.0:
		fade_alpha = 1.0
		leave_immediate()


func leave() -> void:
	if leave_options.get("fade", false) or is_world_hidden():
		fading_out = true
		var boot_ : GameBootstrap = boot
		if boot_ != null and boot_.audio != null:
			boot_.audio.set_bgm_volume(0, 0.0, 20.0 / 30.0)
	else:
		leave_immediate()


func leave_immediate() -> void:
	if _closed:
		return
	var options : Dictionary = leave_options
	close()
	var boot_ : GameBootstrap = boot
	if boot_ == null:
		return
	if bool(options.get("menu", false)):
		boot_.return_to_title()
		return
	var scene_path : String = String(options.get("scene", ""))
	if scene_path.is_empty():
		scene_path = String(options.get("map", ""))
	if not scene_path.is_empty():
		if not scene_path.begins_with("res://"):
			scene_path = "res://src/game/rooms/" + scene_path + ".tscn"
		if ResourceLoader.exists(scene_path) and boot_.world != null:
			boot_.world.change_room(scene_path)
			return
	if boot_.world != null and boot_.world.current_room == null:
		boot_.return_to_title()


func is_world_hidden() -> bool:
	return hide_world


func should_fade() -> bool:
	return bool(leave_options.get("fade", false)) or is_world_hidden()


func _start_shop_music() -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null or shop_music.is_empty():
		return
	var path : String = _resolve_music_path(shop_music)
	if path.is_empty():
		return
	_previous_bgm = boot_.audio.get_bgm(0) if boot_.audio.is_bgm_playing(0) else ""
	_shop_music_path = path
	_shop_music_started = true
	boot_.audio.stop_bgm(0)
	boot_.audio.play_bgm(0, path, true)


func _resolve_music_path(music_name : String) -> String:
	if music_name.begins_with("res://"):
		return music_name if ResourceLoader.exists(music_name) else ""
	for extension : String in ["ogg", "wav"]:
		var path : String = SHOP_MUSIC_ROOT + music_name + "." + extension
		if ResourceLoader.exists(path):
			return path
	return ""


func _cleanup_shop_music() -> void:
	if not _shop_music_started:
		return
	_shop_music_started = false
	if _has_other_open_shop():
		return
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null:
		return
	var resume : bool = bool(leave_options.get("resume_music", leave_options.is_empty()))
	if resume and not _previous_bgm.is_empty() and leave_options.get("scene", "") == "" \
			and leave_options.get("map", "") == "" and not bool(leave_options.get("menu", false)):
		boot_.audio.play_bgm(0, _previous_bgm, true)
	elif boot_.audio.get_bgm(0) == _shop_music_path:
		boot_.audio.stop_bgm(0)


# ---------------------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------------------

func _draw_view(view : UiView) -> void:
	_ensure_assets()
	if hide_world:
		view.draw_rect(Rect2(0.0, 0.0, ScreenWidth, ScreenHeight), COL_BLACK, true)
	_draw_background(view)
	_draw_shopkeeper(view)
	# Background cover (layer 400): always hides the lower half behind the boxes.
	view.draw_rect(Rect2(0.0, 240.0, ScreenWidth, 240.0), COL_BLACK, true)

	if _large_box_visible:
		view.draw_dr_box(LargeBoxInner.grow(BoxBorder), "dark")
	if _left_box_visible:
		view.draw_dr_box(LeftBoxInner.grow(BoxBorder), "dark")
	if _info_box_visible and _info_box_height > 0.0:
		view.draw_dr_box(_info_box_inner().grow(BoxBorder), "dark")
	if _right_box_visible:
		view.draw_dr_box(RightBoxInner.grow(BoxBorder), "dark")

	_draw_state_content(view)
	if fade_alpha > 0.001:
		view.draw_rect(Rect2(0.0, 0.0, ScreenWidth, ScreenHeight),
			Color(0.0, 0.0, 0.0, clampf(fade_alpha, 0.0, 1.0)), true)


func _info_box_inner() -> Rect2:
	return Rect2(InfoBoxX, InfoBoxBottomY - _info_box_height, InfoBoxWidth, _info_box_height)


func _draw_background(view : UiView) -> void:
	if _background_texture != null:
		view.draw_texture_rect(_background_texture, Rect2(0.0, 0.0, ScreenWidth, 240.0), false, COL_WHITE)


func _update_background_texture() -> void:
	_background_texture = null
	if background.is_empty():
		return
	var path : String = background if background.begins_with("res://") \
		else "res://assets/dr/sprites/" + background
	if path.get_extension().is_empty():
		path += ".png"
	_background_texture = _load_texture(path)


func _draw_shopkeeper(view : UiView) -> void:
	var texture : Texture2D = _current_shopkeeper_texture()
	if texture == null:
		return
	var size : Vector2 = texture.get_size() * 2.0
	var bottom_center : Vector2 = Vector2(_shopkeeper_x + shopkeeper_sprite_offset.x,
		_shopkeeper_y + shopkeeper_sprite_offset.y)
	view.draw_texture_rect(texture, Rect2(Vector2(bottom_center.x - size.x * 0.5,
		bottom_center.y - size.y), size), false, COL_WHITE)


func _draw_state_content(view : UiView) -> void:
	match state:
		StateMainMenu:
			_draw_main_menu(view)
			if not hide_main_menu_currency:
				_draw_money(view)
		StateBuyMenu:
			_draw_buy_items(view, true)
			_draw_item_display(view)
			if not hide_storage_text:
				_draw_old_storage_display(view)
			_draw_money(view)
		StateBuyConfirm:
			_draw_buy_items(view, false)
			_draw_buy_confirm(view)
			_draw_item_display(view)
			if not hide_storage_text:
				_draw_old_storage_display(view)
			_draw_money(view)
		StateSellMenu:
			_draw_sell_menu(view)
			_draw_money(view)
		StateSellConfirm:
			_draw_sell_items(view, true)
			_draw_sell_confirm(view)
			_draw_money(view)
		StateSelling:
			_draw_sell_items(view, false)
			_draw_money(view)
		StateTalkMenu:
			_draw_talk_menu(view)
			_draw_money(view)


func _draw_main_menu(view : UiView) -> void:
	for i : int in range(menu_options.size()):
		var option : Dictionary = menu_options[i]
		_draw_text(view, Vector2(MainMenuX, MainMenuY + float(i + 1) * MainMenuRowHeight),
			String(option.get("label", "")), COL_WHITE)
	if _heart_texture != null:
		view.draw_texture_rect(_heart_texture, Rect2(Vector2(HeartMenuX,
			MainMenuY + 10.0 + float(current_selected_main_option) * MainMenuRowHeight),
			_heart_texture.get_size()), false, SOUL_COLOR)


func _draw_buy_items(view : UiView, draw_soul : bool) -> void:
	var total_items : int = items.size() + 1
	var visible_items : int = 5
	var first_item : int = 1 + item_offset
	var last_item : int = item_offset + visible_items
	var return_index : int = maxi(last_item, total_items)
	for i : int in range(first_item, last_item + 1):
		var y : float = 220.0 + float(i - item_offset) * BuyRowHeight
		var entry : Variant = items[i - 1] if i >= 1 and i <= items.size() else null
		if i == return_index:
			_draw_text(view, Vector2(BuyTextX, y), _tr("shop.menu.exit", "Exit"), COL_WHITE)
		elif entry == null:
			_draw_text(view, Vector2(BuyTextX, y), _tr("shop.empty_slot", "--------"), COL_DKGRAY)
		elif (entry as Dictionary).is_empty():
			_draw_text(view, Vector2(BuyTextX, y), _tr("shop.empty_slot", "--------"), COL_DKGRAY)
		else:
			var options : Dictionary = (entry as Dictionary).get("options", {}) as Dictionary
			if options.has("stock") and options["stock"] != null and int(options["stock"]) <= 0:
				_draw_text(view, Vector2(BuyTextX, y), _tr("shop.sold_out", "--SOLD OUT--"), COL_GRAY)
			else:
				var name_color : Color = options.get("color", COL_WHITE) as Color
				_draw_text(view, Vector2(BuyTextX, y), String(options.get("name", "")), name_color)
				if not hide_price:
					_draw_text(view, Vector2(BuyPriceX, y),
						_format_currency(int(options.get("price", 0))), COL_WHITE)
		if draw_soul and i == current_selected_item and _heart_texture != null:
			view.draw_texture_rect(_heart_texture, Rect2(Vector2(BuyHeartX, y + 10.0),
				_heart_texture.get_size()), false, SOUL_COLOR)


func _draw_item_display(view : UiView) -> void:
	if not _info_box_visible or _info_box_height <= 0.0:
		return
	if current_selected_item < 1 or current_selected_item > items.size():
		return
	var entry : Dictionary = items[current_selected_item - 1]
	if entry.is_empty():
		return
	var item_def : DarkItemDef = entry.get("item", null) as DarkItemDef
	var options : Dictionary = entry.get("options", {}) as Dictionary
	if item_def == null:
		return
	var left : float = 408.0
	var top : float = 200.0 - _info_box_height
	var text_left : float = left + 32.0
	var text_top : float = top + 20.0
	var description : String = String(options.get("description", ""))
	var lines : PackedStringArray = description.replace("&", "\n").split("\n", true)
	var line_y : float = text_top
	for line : String in lines:
		if line_y >= InfoBoxBottomY + 24.0:
			break
		_draw_text(view, Vector2(text_left, line_y), line, COL_WHITE, _font_main, FONT_SIZE)
		line_y += 32.0
	if item_def.type == DarkItemDef.TYPE_ARMOR or item_def.type == DarkItemDef.TYPE_WEAPON:
		_draw_party_bonus_info(view, top, item_def, options)


func _draw_party_bonus_info(view : UiView, box_y : float, item_def : DarkItemDef,
		options : Dictionary) -> void:
	var boot_ : GameBootstrap = boot
	var service : DarkInventoryService = _inventory()
	if boot_ == null or boot_.party == null or service == null:
		return
	var party_ids : Array[StringName] = boot_.party.get_party_ids()
	# Kristal scissors the item display to the info box; hide the party grid until its bottom
	# row fits inside the clip so icons never float outside the growing box.
	var rows : int = int(ceil(float(party_ids.size()) / 2.0))
	var grid_bottom : float = box_y + 132.0 + float(maxi(0, rows - 1)) * 45.0 + 24.0
	if grid_bottom > InfoBoxBottomY + 24.0:
		return
	var bonuses : Dictionary = options.get("bonuses", {}) as Dictionary
	for i : int in range(party_ids.size()):
		var transformed_x : float = float(i % 2) * 100.0
		var transformed_y : float = float(i / 2) * 45.0
		var actor_id : String = String(party_ids[i])
		var base_id : String = DarkInventoryService.base_id_for_actor(actor_id)
		var can_equip : bool = item_def.can_equip_character(base_id)
		var icon_name : String = "head" if can_equip else "head_error"
		var head_texture : Texture2D = DrBattleAssets.party_icon(actor_id, icon_name, false)
		if can_equip and head_texture != null:
			var icon_pos : Vector2 = Vector2(transformed_x + 426.0,
				transformed_y + 132.0 + box_y)
			view.draw_texture_rect(head_texture, Rect2(icon_pos, head_texture.get_size()),
				false, COL_WHITE)
			if item_def.type == DarkItemDef.TYPE_ARMOR:
				_draw_stat_icon(view, "defense_1", Vector2(transformed_x + 470.0, transformed_y + 127.0 + box_y))
				_draw_stat_icon(view, "defense_2", Vector2(transformed_x + 470.0, transformed_y + 147.0 + box_y))
				for j : int in range(1, 3):
					var old_armor : DarkItemDef = service.get_equipped_item(base_id, j)
					_draw_bonus(view, old_armor, bonuses, "defense",
						Vector2(transformed_x + 470.0 + 20.0, transformed_y + 127.0 + float(j - 1) * 20.0 + box_y))
			elif item_def.type == DarkItemDef.TYPE_WEAPON:
				_draw_stat_icon(view, "attack", Vector2(transformed_x + 470.0, transformed_y + 127.0 + box_y))
				_draw_stat_icon(view, "magic", Vector2(transformed_x + 470.0, transformed_y + 147.0 + box_y))
				var old_weapon : DarkItemDef = service.get_equipped_item(base_id, 0)
				_draw_bonus(view, old_weapon, bonuses, "attack",
					Vector2(transformed_x + 470.0 + 20.0, transformed_y + 127.0 + box_y))
				_draw_bonus(view, old_weapon, bonuses, "magic",
					Vector2(transformed_x + 470.0 + 20.0, transformed_y + 147.0 + box_y))
		elif not can_equip and head_texture != null:
			var error_pos : Vector2 = Vector2(transformed_x + 426.0, transformed_y + 132.0 + box_y)
			view.draw_texture_rect(head_texture, Rect2(error_pos, head_texture.get_size()),
				false, COL_WHITE)


func _draw_stat_icon(view : UiView, icon_key : String, position_ : Vector2) -> void:
	var texture : Texture2D = _stat_icons.get(icon_key, null) as Texture2D
	if texture != null:
		view.draw_texture_rect(texture, Rect2(position_, texture.get_size()), false, COL_WHITE)


func _draw_bonus(view : UiView, old_item : DarkItemDef, bonuses : Dictionary, stat : String,
		position_ : Vector2) -> void:
	var old_stat : int = old_item.get_stat_bonus(stat) if old_item != null else 0
	var amount : int = int(bonuses.get(stat, 0)) - old_stat
	var text : String = str(amount)
	var color : Color = COL_WHITE
	if amount < 0:
		color = COL_AQUA
	elif amount > 0:
		color = COL_YELLOW
		text = "+" + text
	_draw_text(view, position_, text, color, _font_main, SMALL_FONT_SIZE)


func _draw_old_storage_display(view : UiView) -> void:
	if current_selected_item < 1 or current_selected_item > items.size():
		return
	var entry : Dictionary = items[current_selected_item - 1]
	var item_def : DarkItemDef = entry.get("item", null) as DarkItemDef
	var service : DarkInventoryService = _inventory()
	if item_def == null or service == null:
		return
	var storage_id : String = service.get_default_storage_for_type(item_def.type)
	var space : int = service.get_free_space(storage_id)
	var text : String = _tr("shop.no_space", "NO SPACE") if space <= 0 \
		else (_tr("shop.space", "Space:%d") % space)
	_draw_text(view, OldStorageTextPosition, text, COL_WHITE, _font_main, SMALL_FONT_SIZE)


func _draw_buy_confirm(view : UiView) -> void:
	if _heart_texture != null:
		view.draw_texture_rect(_heart_texture, Rect2(Vector2(450.0,
			320.0 + float(current_selecting_choice) * 30.0), _heart_texture.get_size()),
			false, SOUL_COLOR)
	var price : int = 0
	if current_selected_item >= 1 and current_selected_item <= items.size():
		var options : Dictionary = (items[current_selected_item - 1] as Dictionary).get("options", {}) as Dictionary
		price = int(options.get("price", 0))
	var text : String = buy_confirmation_text.replace("&", "\n") % _format_currency(price)
	var lines : PackedStringArray = text.split("\n", true)
	for i : int in range(lines.size()):
		_draw_text(view, Vector2(ConfirmTextX, ConfirmY + float(i) * 30.0), lines[i], COL_WHITE)
	_draw_text(view, ConfirmYesPosition, _tr("shop.yes", "Yes"), COL_WHITE)
	_draw_text(view, ConfirmNoPosition, _tr("shop.no", "No"), COL_WHITE)


func _draw_sell_menu(view : UiView) -> void:
	if _heart_texture != null:
		view.draw_texture_rect(_heart_texture, Rect2(Vector2(SellHeartX,
			230.0 + float(current_selecting_storage) * 40.0), _heart_texture.get_size()),
			false, SOUL_COLOR)
	for i : int in range(sell_options.size()):
		var option : Dictionary = sell_options[i]
		_draw_text(view, Vector2(SellMenuX, 220.0 + float(i + 1) * 40.0),
			String(option.get("label", "")), COL_WHITE)
	_draw_text(view, Vector2(SellMenuX, 220.0 + float(sell_options.size() + 1) * 40.0),
		_tr("shop.return", "Return"), COL_WHITE)


func _draw_sell_items(view : UiView, confirming : bool) -> void:
	var service : DarkInventoryService = _inventory()
	var storage : DarkInventoryStorage = service.get_storage(selected_storage) if service != null else null
	if storage == null:
		_draw_text(view, Vector2(60.0, 260.0), _tr("shop.invalid_storage", "Invalid storage"), COL_LTGRAY)
		return
	if _heart_texture != null:
		view.draw_texture_rect(_heart_texture, Rect2(Vector2(SellHeartItemX,
			230.0 + float(current_selected_item - item_offset) * 40.0), _heart_texture.get_size()),
			false, SOUL_COLOR)
	var visible_count : int = mini(5, storage.capacity)
	for i : int in range(1 + item_offset, item_offset + visible_count + 1):
		var y : float = 220.0 + float(i - item_offset) * 40.0
		var item_id : String = storage.get_at(i - 1) if i >= 1 and i <= storage.capacity else ""
		var item_def : DarkItemDef = service.get_item(item_id) if not item_id.is_empty() else null
		if item_def != null:
			_draw_text(view, Vector2(SellTextX, y), item_def.get_name(), COL_WHITE)
			if item_def.is_sellable():
				_draw_text(view, Vector2(SellPriceX, y),
					_format_currency(item_def.get_sell_price()), COL_WHITE)
		else:
			_draw_text(view, Vector2(SellTextX, y), _tr("shop.empty_slot", "--------"), COL_DKGRAY)
	var max_items : int = storage.get_count() if storage.sorted else storage.capacity
	if max_items > 5:
		for i : int in range(1, max_items + 1):
			var percentage : float = float(i - 1) / float(maxi(1, max_items - 1))
			var draw_location : float = percentage * 129.0
			var to_check : int = current_selected_item
			if confirming:
				to_check = current_selecting_choice
			if i == to_check:
				view.draw_rect(Rect2(372.0, 292.0 + draw_location, 9.0, 9.0), COL_WHITE, true)
			elif storage.sorted:
				view.draw_rect(Rect2(375.0, 295.0 + draw_location, 3.0, 3.0), COL_WHITE, true)
		if not confirming and _arrow_texture != null:
			var sine_offset : float = sin(_time * 5.0) * 3.0
			if item_offset + 4 < max_items - 1:
				view.draw_texture_rect(_arrow_texture,
					Rect2(Vector2(370.0, 149.0 + sine_offset + 291.0), _arrow_texture.get_size()),
					false, COL_WHITE)
			if item_offset > 0:
				var up_pos : Vector2 = Vector2(370.0, 14.0 - sine_offset + 291.0 - 25.0)
				view.draw_set_transform(Vector2(up_pos.x, up_pos.y + _arrow_texture.get_size().y),
					0.0, Vector2(1.0, -1.0))
				view.draw_texture_rect(_arrow_texture,
					Rect2(Vector2.ZERO, _arrow_texture.get_size()), false, COL_WHITE)
				view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_sell_confirm(view : UiView) -> void:
	var service : DarkInventoryService = _inventory()
	var storage : DarkInventoryStorage = service.get_storage(selected_storage) if service != null else null
	if storage == null:
		return
	if _heart_texture != null:
		view.draw_texture_rect(_heart_texture, Rect2(Vector2(SellConfirmHeartX,
			320.0 + float(current_selecting_choice) * 30.0), _heart_texture.get_size()),
			false, SOUL_COLOR)
	var price : int = 0
	var item_id : String = storage.get_at(current_selected_item - 1)
	var item_def : DarkItemDef = service.get_item(item_id) if not item_id.is_empty() else null
	if item_def != null:
		price = item_def.get_sell_price()
	var text : String = sell_confirmation_text.replace("&", "\n") % _format_currency(price)
	var lines : PackedStringArray = text.split("\n", true)
	for i : int in range(lines.size()):
		_draw_text(view, Vector2(SellConfirmTextX, ConfirmY + float(i) * 30.0), lines[i], COL_WHITE)
	_draw_text(view, ConfirmYesPosition, _tr("shop.yes", "Yes"), COL_WHITE)
	_draw_text(view, ConfirmNoPosition, _tr("shop.no", "No"), COL_WHITE)


func _draw_talk_menu(view : UiView) -> void:
	if _heart_texture != null:
		view.draw_texture_rect(_heart_texture, Rect2(Vector2(SellHeartX,
			230.0 + float(current_selected_item) * 40.0), _heart_texture.get_size()),
			false, SOUL_COLOR)
	var talk_total : int = maxi(4, talks.size())
	for i : int in range(1, talk_total + 1):
		var y : float = 220.0 + float(i) * 40.0
		if i <= talks.size():
			var talk : Dictionary = talks[i - 1]
			var color : Color = talk.get("color", COL_WHITE) as Color
			_draw_text(view, Vector2(SellMenuX, y), String(talk.get("text", "")), color)
		else:
			_draw_text(view, Vector2(SellMenuX, y), _tr("shop.empty_slot", "--------"), COL_DKGRAY)
	_draw_text(view, Vector2(SellMenuX, 220.0 + float(talk_total + 1) * 40.0),
		_tr("shop.menu.exit", "Exit"), COL_WHITE)


func _draw_money(view : UiView) -> void:
	_draw_text(view, MoneyPosition, _format_currency(get_money()), COL_WHITE)


func _format_currency(amount : int) -> String:
	return currency_text % amount


func _inventory() -> DarkInventoryService:
	var boot_ : GameBootstrap = boot
	return boot_.dark_inventory if boot_ != null else null


func _tr(key : String, fallback : String) -> String:
	var value : String = LangService.translate(key, fallback)
	return value if not value.is_empty() else fallback


func _load_texture(path : String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var cached : Variant = _shop_textures.get(path)
	if cached is Texture2D:
		return cached as Texture2D
	var loaded : Texture2D = load(path) as Texture2D
	_shop_textures[path] = loaded
	return loaded


func _play_sound_path(path : String) -> void:
	var boot_ : GameBootstrap = boot
	if boot_ == null or boot_.audio == null or path.is_empty():
		return
	if ResourceLoader.exists(path):
		boot_.audio.play_sound(path)


func _draw_text(view : UiView, top_left : Vector2, text : String, color : Color,
		font : Font = null, font_size : int = FONT_SIZE) -> void:
	if text.is_empty():
		return
	var use_font : Font = font if font != null else _font_main
	if use_font == null:
		return
	var baseline : Vector2 = Vector2(top_left.x, top_left.y + use_font.get_ascent(font_size))
	view.draw_string(use_font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
