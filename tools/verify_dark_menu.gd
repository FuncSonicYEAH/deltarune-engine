extends SceneTree
## Headless check for the Kristal-style dark world pause menu (DarkMenu) UI.
##
## Run: godot --headless --path . --script res://tools/verify_dark_menu.gd
##
## Opens the real menu through the player's Menu key (UiRuntime routing), then drives every
## screen with InputService overrides: main button bar, ITEM tabs/grid/description, EQUIP
## party/slots/items, POWER party/spells, CONFIG rows and sub-states (Auto-Run, volume,
## controls rebind, Simplify VFX, Fullscreen, Return to Title), slide-out close, and the LIGHT
## world fallback to the legacy UiMenu. Rendering itself is not checked headlessly; asset
## presence, fonts, layout constants and state transitions are.

const TICK_SECONDS : float = 1.0 / 60.0

var _boot : GameBootstrap = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _menu : DarkMenu = null
var _items : ItemInventory = null
var _phones : ItemInventory = null
var _items_before : int = 0
var _phones_before : int = 0
var _auto_run_before : bool = false
var _dark_state_before : Dictionary = {}

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null:
		printerr("[verify_dark_menu] GameBootstrap not initialised")
		quit(1)
		return

	await _ticks(1)
	_check_layout_and_assets()
	await _build_room()

	await _physics_tap(UtInput.Menu)
	await _ticks(3)
	_menu = _get_menu()
	_check(_menu != null and _menu.is_open, "Menu key in the dark world should open DarkMenu")
	if _menu == null:
		await _cleanup()
		_finish()
		return

	await _wait_for_bars()
	_check_open_state()
	await _check_item_menu()
	await _check_equip_menu()
	await _check_power_menu()
	await _check_config_menu()
	await _check_config_features()
	await _check_close_and_reopen()
	await _check_light_world_fallback()
	await _check_item_dialog_flow()

	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_dark_menu] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_dark_menu] FAIL: " + failure)
	print("[verify_dark_menu] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


## One-shot press consumed by a physics-tick reader (the player's Menu key).
func _physics_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.remove_state_override(input_id)


## One-shot press consumed by an idle `_process` reader (the menu's own input handling).
## Must be called at the start of an idle frame; processes exactly one frame and returns at the
## start of the next idle frame with the override already released.
func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _get_menu() -> DarkMenu:
	return _boot.world.ui_layer.get_node_or_null("DarkMenu") as DarkMenu


func _wait_for_bars() -> void:
	for _i : int in 40:
		if _menu == null or not is_instance_valid(_menu):
			return
		if _menu.animation_done() and _approx(_menu.top_bar_y(), 0.0) and _approx(_menu.health_bar_y(), 0.0):
			return
		await _ticks(1)


# ---------------------------------------------------------------------------------------
# Layout / assets / placeholder model
# ---------------------------------------------------------------------------------------

func _check_layout_and_assets() -> void:
	# Layout constants copied from Kristal's dark menu boxes.
	_check(DarkMenu.BUTTON_COUNT == 4, "main bar should have four buttons (ITEM/EQUIP/POWER/CONFIG)")
	_check(_approx(DarkMenu.BUTTON_X, 120.0) and _approx(DarkMenu.BUTTON_SPACING, 100.0)
		and _approx(DarkMenu.BUTTON_Y, 20.0), "main bar button layout mismatch")
	_check(_approx(DarkMenu.TOP_BAR_HEIGHT, 80.0), "top bar should be 80 px tall")
	_check(_approx(DarkMenu.HEALTH_BAR_Y, 417.0) and _approx(DarkMenu.HEALTH_CARD_WIDTH, 213.0),
		"health bar should sit at y=417 with 213 px cards")
	_check(_approx(DarkMenu.HEALTH_BAR_Y - DarkMenu.HEALTH_BAR_HIDDEN, 480.0),
		"hidden health strip top (417 - (-63)) should be at screen y=480, below the screen")
	_check(DarkMenu.ITEM_ORIGIN == Vector2(92.0, 112.0) and DarkMenu.ITEM_SIZE == Vector2(457.0, 227.0),
		"ITEM box should be at (92,112) size 457x227")
	_check(DarkMenu.EQUIP_ORIGIN == Vector2(82.0, 112.0) and DarkMenu.EQUIP_SIZE == Vector2(477.0, 277.0),
		"EQUIP box should be at (82,112) size 477x277")
	_check(DarkMenu.POWER_ORIGIN == Vector2(82.0, 112.0) and DarkMenu.POWER_SIZE == Vector2(477.0, 277.0),
		"POWER box should be at (82,112) size 477x277")
	_check(DarkMenu.CONFIG_ORIGIN == Vector2(82.0, 112.0) and DarkMenu.CONFIG_SIZE == Vector2(477.0, 277.0),
		"CONFIG box should be at (82,112) size 477x277")

	# Every imported texture path used by the menu exists.
	var textures : Array[String] = [
		"ui/menu/btn/item.png", "ui/menu/btn/item_h.png", "ui/menu/btn/equip.png", "ui/menu/btn/equip_h.png",
		"ui/menu/btn/power.png", "ui/menu/btn/power_h.png", "ui/menu/btn/config.png", "ui/menu/btn/config_h.png",
		"ui/menu/desc/item.png", "ui/menu/desc/equip.png", "ui/menu/desc/power.png", "ui/menu/desc/config.png",
		"ui/menu/caption_char.png", "ui/menu/caption_equipped.png", "ui/menu/caption_stats.png",
		"ui/menu/caption_weapons.png", "ui/menu/caption_armors.png", "ui/menu/caption_spells.png",
		"ui/menu/caption_tp.png", "ui/menu/icon/sword.png", "ui/menu/icon/armor.png", "ui/menu/icon/magic.png",
		"ui/menu/icon/axe.png", "ui/menu/icon/scarf.png", "ui/menu/icon/up.png",
		"ui/menu/equip/armor_1.png", "ui/menu/equip/armor_2.png", "ui/menu/equip/axe.png",
		"ui/menu/equip/scarf.png", "ui/menu/equip/sword.png",
		"player/heart.png", "player/heart_menu_small.png", "player/heart_harrows_1.png",
		"player/heart_harrows_2.png", "player/heart_harrows_3.png", "player/heart_harrows_4.png",
		"party/kris/icon/head.png", "party/susie/icon/head.png", "party/ralsei/icon/head.png",
		"party/kris/head.png", "party/susie/head.png", "party/ralsei/head.png", "party/ralsei/head_ch1.png",
		"party/kris/name.png", "party/susie/name.png", "party/ralsei/name.png",
		"ui/hp.png", "ui/page_arrow_down.png",
	]
	for relative_path : String in textures:
		_check(ResourceLoader.exists(DarkMenu.SPRITE_ROOT + relative_path),
			"missing dark menu texture " + relative_path)
	_check(ResourceLoader.exists(DarkMenu.FONT_MAIN_PATH), "missing DR main font")
	_check(ResourceLoader.exists(DarkMenu.FONT_SMALL_PATH), "missing DR small font")
	_check(ResourceLoader.exists(DarkMenu.FONT_HP_PATH), "missing DR HP image font strip (smallnumbers_imf.png)")
	_check(DarkMenu.FONT_HP_PATH.ends_with("smallnumbers_imf.png"), "HP font should use the repacked uniform strip")
	_check(FileAccess.file_exists("res://assets/dr/fonts/smallnumbers.png"), "original Kristal smallnumbers.png should stay available as source art")
	_check(FileAccess.file_exists("res://assets/dr/sprites/ui/box/dark/left.png"), "DR dark box border should be available")

	# smallnumbers.png must be imported as Font Data (Image Font), not as a texture.
	var hp_font : Variant = load(DarkMenu.FONT_HP_PATH)
	_check(hp_font is FontFile, "smallnumbers.png should import as a FontFile")
	if hp_font is FontFile:
		var hp_font_file : FontFile = hp_font as FontFile
		_check(hp_font_file.fixed_size == 10, "HP image font fixed size should be 10 px")
		_check(hp_font_file.get_string_size("90", HORIZONTAL_ALIGNMENT_LEFT, -1, 10) == Vector2(16.0, 10.0),
			"HP image font '90' should be 16x10 px (8 px advance per digit)")
		_check(hp_font_file.get_string_size("110", HORIZONTAL_ALIGNMENT_LEFT, -1, 10) == Vector2(24.0, 10.0),
			"HP image font '110' should be 24 px wide")
		# The repacked strip uses 14 px cells; the .import character_ranges restore Kristal's
		# variable advances: 8 px for digits/letters, 14 px for "/", 4 px for ".".
		_check(hp_font_file.get_string_size("/", HORIZONTAL_ALIGNMENT_LEFT, -1, 10) == Vector2(14.0, 10.0),
			"HP image font '/' should advance 14 px (got %s)" % str(hp_font_file.get_string_size("/", HORIZONTAL_ALIGNMENT_LEFT, -1, 10)))
		_check(hp_font_file.get_string_size(".", HORIZONTAL_ALIGNMENT_LEFT, -1, 10) == Vector2(4.0, 10.0),
			"HP image font '.' should advance 4 px")
		_check(hp_font_file.get_string_size("90/90", HORIZONTAL_ALIGNMENT_LEFT, -1, 10) == Vector2(46.0, 10.0),
			"HP image font '90/90' should be 46 px wide (16 + 14 + 16)")
		_check(hp_font_file.get_string_size("110/110", HORIZONTAL_ALIGNMENT_LEFT, -1, 10) == Vector2(62.0, 10.0),
			"HP image font '110/110' should be 62 px wide (24 + 14 + 24)")
		_check(_approx(hp_font_file.get_ascent(10), 5.0) and _approx(hp_font_file.get_descent(10), 5.0),
			"HP image font should be 5 px ascent + 5 px descent")
		_check(hp_font_file.get_string_size("%", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x == 8.0
			and hp_font_file.get_string_size("+", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x == 8.0,
			"HP image font should include % and +")

	# Kristal slide animation curves (dt_mult = 1 reference tick at 30 Hz).
	var opening_expected : Array[float] = [-50.0, -20.0, -12.0, -7.0, -4.0, -2.0, -1.0, 0.0]
	var opening : float = -80.0
	for i : int in range(opening_expected.size()):
		opening = DarkMenu.advance_slide_open(opening, 1.0)
		_check(_approx(opening, opening_expected[i]), "top-bar opening step %d should be %.1f, got %.2f" % [i, opening_expected[i], opening])
	opening = -63.0
	for _i : int in range(7):
		opening = DarkMenu.advance_slide_open(opening, 1.0)
	_check(_approx(opening, 0.0), "health-strip opening should settle at 0 (got %.2f)" % opening)
	opening = DarkMenu.advance_slide_open(0.0, 1.0)
	_check(_approx(opening, 0.0), "opening step at 0 should stay 0")

	var closing_top_expected : Array[float] = [-30.0, -60.0, -90.0, -80.0]
	var closing : float = 0.0
	for i : int in range(closing_top_expected.size()):
		closing = DarkMenu.advance_slide_closed(closing, DarkMenu.TOP_BAR_HIDDEN, 1.0)
		_check(_approx(closing, closing_top_expected[i]), "top-bar closing step %d should be %.1f, got %.2f" % [i, closing_top_expected[i], closing])
	var closing_health_expected : Array[float] = [-30.0, -60.0, -90.0, -63.0]
	closing = 0.0
	for i : int in range(closing_health_expected.size()):
		closing = DarkMenu.advance_slide_closed(closing, DarkMenu.HEALTH_BAR_HIDDEN, 1.0)
		_check(_approx(closing, closing_health_expected[i]), "health-strip closing step %d should be %.1f, got %.2f" % [i, closing_health_expected[i], closing])

	# Party view data backed by DarkInventoryService (Kristal chapter 1 base stats + equipment).
	var party : Array[Dictionary] = DarkMenuModel.build_party(_boot)
	_check(party.size() == 3, "model should build three party members from PartyService")
	if party.size() == 3:
		_check(party[0].name == "Kris" and party[1].name == "Susie" and party[2].name == "Ralsei",
			"party view names should be Kris, Susie, Ralsei")
		_check(party[0].hp == 90 and party[1].hp == 110 and party[2].hp == 70,
			"party max HP should be 90 / 110 / 70")
		_check(party[0].attack == 10 and party[1].attack == 14 and party[2].attack == 8,
			"party attack stats should use base + weapon bonuses")
		_check(party[0].defense == 4 and party[1].defense == 4 and party[2].defense == 4,
			"party defense should include the two equipped Amber Cards (+2 DEF)")
		_check(party[0].magic == 0 and party[1].magic == 1 and party[2].magic == 7,
			"party magic stats mismatch")
		_check(party[0].weapon == "Wood Blade" and party[1].weapon == "Mane Ax" and party[2].weapon == "Red Scarf",
			"equipment names should come from DarkItemDef (got %s / %s / %s)"
				% [party[0].weapon, party[1].weapon, party[2].weapon])
		_check(party[0].armor == ["Amber Card", "Amber Card"]
			and party[0].weapon_item_icon == "ui/menu/icon/sword.png",
			"equipped armor/weapon icons should be exposed by the model")
		_check(party[0].title.begins_with("Leader") and party[1].title.begins_with("Dark Knight")
			and party[2].title.begins_with("Lonely Prince"), "party titles mismatch")
		_check(party[0].spells.size() == 1 and party[0].spells[0].name == "ACT", "Kris should list ACT (0%)")
		_check(party[1].spells.size() == 1 and party[1].spells[0].name == "Rude Buster", "Susie should list Rude Buster")
		_check(party[2].spells.size() == 2 and party[2].spells[0].name == "Pacify"
			and party[2].spells[1].name == "Heal Prayer", "Ralsei should list Pacify and Heal Prayer")
		_check(party[1].icon_dir == "susie" and party[2].menu_icon == "party/ralsei/head.png",
			"default non-chapter-1 Ralsei menu icon should use head.png")
		_check(party[2].id == String(OverworldActors.RALSEI_DARK),
			"default party should use ralsei_dark instead of ralsei_dark_ch1")
		_check(party[0].soul_color is Color and party[0].soul_color == Color(1.0, 0.0, 0.0),
			"leader soul colour should be red")

	_check(DarkMenuModel.get_money(_boot) == _boot.player.gold, "menu money should read PlayerService.gold")
	var config : Array[Dictionary] = DarkMenuModel.build_config_options(_boot)
	_check(config.size() == 7, "CONFIG should list seven rows")
	if config.size() == 7:
		var ids : Array[String] = []
		for option : Dictionary in config:
			ids.append(String(option.id))
		_check(ids == ["volume", "controls", "vfx", "fullscreen", "autorun", "title", "back"],
			"CONFIG option order mismatch: " + str(ids))
		_check(config[0].value == "%d%%" % _boot.settings.get_master_volume_percent()
			and config[2].value == ("ON" if _boot.settings.simplify_vfx else "OFF")
			and config[3].value == ("ON" if _boot.settings.fullscreen else "OFF"),
			"CONFIG values should mirror the live SettingsService (got %s / %s / %s)"
				% [config[0].value, config[2].value, config[3].value])


# ---------------------------------------------------------------------------------------
# Room + inventory setup
# ---------------------------------------------------------------------------------------

func _build_room() -> void:
	_boot.party.reset()
	_clear_inputs()
	_room = OverworldRoom.new()
	_room.name = "DarkMenuTestRoom"
	_room.room_name = "dark_menu_test_room"
	_room.room_size = Vector2(640.0, 480.0)
	_room.player_path = ^"char_player"
	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 160.0)
	_room.add_child(_player)
	root.add_child(_room)
	current_scene = _room
	await _ticks(4)
	_auto_run_before = _player.auto_run
	_dark_state_before = _boot.dark_inventory.to_save_data()
	# Keep deliberately different light-world inventory contents to prove the dark menu never
	# reads or mutates them.
	_items = _boot.items.get_inventory_items()
	_items_before = _items.get_count()
	_check(_items.add(ItemService.ItemToyKnife), "test setup: could not add toy_knife to the items inventory")
	_check(_items.add(ItemService.ItemFadedRibbon), "test setup: could not add faded_ribbon to the items inventory")
	_phones = _boot.items.get_inventory_phones()
	_phones_before = _phones.get_count()
	_check(_phones.add(ItemService.ItemPhoneTml), "test setup: could not add phone_tml to the phones inventory")


func _cleanup() -> void:
	_clear_inputs()
	if _player != null and is_instance_valid(_player):
		_player.auto_run = _auto_run_before
	if _items != null:
		while _items.get_count() > _items_before:
			_items.remove(_items.get_count() - 1)
	if _phones != null:
		while _phones.get_count() > _phones_before:
			_phones.remove(_phones.get_count() - 1)
	if _boot.dark_inventory != null and not _dark_state_before.is_empty():
		_boot.dark_inventory.load_save_data(_dark_state_before)
	if _boot.world.ui_layer.get_node_or_null("DarkMenu") != null:
		_boot.world.ui_layer.get_node("DarkMenu").queue_free()
	if _boot.world.ui_layer.get_node_or_null("UiMenu") != null:
		_boot.world.ui_layer.get_node("UiMenu").queue_free()
	current_scene = null
	for child : Node in root.get_children():
		if child is OverworldRoom:
			child.queue_free()
	await _ticks(3)
	_boot.party.reset()
	if _boot.world.overworld != null:
		_boot.world.overworld.reset()
	_clear_inputs()


# ---------------------------------------------------------------------------------------
# Open state
# ---------------------------------------------------------------------------------------

func _check_open_state() -> void:
	_check(_menu != null, "DarkMenu should exist after pressing Menu")
	if _menu == null:
		return
	_check(_menu.is_open, "DarkMenu should report open")
	_check(_menu.is_inside_tree() and _menu.get_parent() == _boot.world.ui_layer, "DarkMenu should live on the UI layer")
	_check(_menu._view != null and is_instance_valid(_menu._view), "DarkMenu should own its UiView")
	_check(_boot.world.ui_layer.get_node_or_null("UiMenu") == null, "dark world should not open the legacy UiMenu")
	_check(_boot.player.is_in_battle == false, "menu should not open in battle (precondition)")
	_check(_player.moveable_menu == false and _player.can_move() == false, "opening the menu should lock player movement")
	_check(_menu.submenu() == DarkMenu.Submenu.NONE, "menu should open on the main bar")
	_check(_menu.selected_button() == 0, "main bar should start on ITEM")
	_check(_menu.description_visible() == false and _menu.description_text() == "",
		"description strip should start hidden")
	_check(_menu.animation_done() and _approx(_menu.animation_timer(), 9.0),
		"opening animation should finish after 8+1 reference ticks (timer %.2f, done=%s)" % [_menu.animation_timer(), str(_menu.animation_done())])
	_check(_approx(_menu.top_bar_y(), 0.0) and _approx(_menu.health_bar_y(), 0.0),
		"top and bottom bars should slide into place (got %.1f / %.1f)" % [_menu.top_bar_y(), _menu.health_bar_y()])
	_check(_approx(_menu.health_bar_top(), DarkMenu.HEALTH_BAR_Y),
		"opened health strip should sit at screen y=417 (got %.2f)" % _menu.health_bar_top())
	_check(_menu.party_view().size() == 3, "menu should present three party cards")
	_check(_menu._font_main != null and _menu._font_small != null, "menu should load the DR fonts")
	_check(_menu._font_hp is FontFile and (_menu._font_hp as FontFile).fixed_size == 10,
		"menu HP numbers should use the 10 px smallnumbers image font")
	_check(_menu._texture("ui/menu/btn/item.png") != null and _menu._texture("party/kris/head.png") != null,
		"menu should resolve imported textures")
	_check(_menu.selected_party() == 0 and _menu.item_state() == DarkMenu.ItemState.TABS
		and _menu.equip_state() == DarkMenu.EquipState.PARTY
		and _menu.power_state() == DarkMenu.PowerState.PARTY,
		"submenu states should start at their first page")


# ---------------------------------------------------------------------------------------
# ITEM box
# ---------------------------------------------------------------------------------------

func _check_item_menu() -> void:
	# Main bar navigation (wrap around both ways).
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_button() == 1, "Right on the main bar should select EQUIP")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_button() == 0, "Left on the main bar should select ITEM")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_button() == 3, "Left from ITEM should wrap to CONFIG")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_button() == 0, "Right from CONFIG should wrap to ITEM")

	# Open ITEM box.
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.ITEM, "Confirm on ITEM should open the ITEM box")
	_check(_menu.item_state() == DarkMenu.ItemState.TABS and _menu.item_tab() == 0,
		"ITEM box should start on the USE tab")
	_check(_menu.description_visible() == false, "ITEM tabs should not show a description")

	# Tabs wrap: USE -> TOSS -> KEY -> USE.
	await _ui_tap(UtInput.Right)
	_check(_menu.item_tab() == 1, "Right should move to the TOSS tab")
	await _ui_tap(UtInput.Right)
	_check(_menu.item_tab() == 2, "Right should move to the KEY tab")
	await _ui_tap(UtInput.Right)
	_check(_menu.item_tab() == 0, "Right on KEY should wrap to USE")
	await _ui_tap(UtInput.Left)
	_check(_menu.item_tab() == 2, "Left on USE should wrap to KEY")

	# KEY tab lists the independent dark key items (not the light-world phone inventory).
	var key_ids : Array[String] = DarkMenuModel.get_item_ids(_boot, 2)
	_check(key_ids == ["cell_phone", "shadowcrystal"],
		"KEY tab should list dark key items cell_phone + shadowcrystal (got %s)" % str(key_ids))
	_check(not key_ids.has(ItemService.ItemPhoneTml),
		"KEY tab must not include the light-world phone_tml item")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST and _menu.selected_item_index() == 0,
		"Confirm on a non-empty tab should open the item grid at slot 0")
	_check(_menu.description_visible() and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, "cell_phone")
		and _menu.description_text() == "It can be used to make calls.",
		"item grid should show the Cell Phone description in the top strip (got '%s')" % _menu.description_text())
	await _ui_tap(UtInput.Cancel)
	_check(_menu.item_state() == DarkMenu.ItemState.TABS and _menu.description_visible() == false,
		"Cancel in the grid should return to tabs and hide the description")

	# USE tab lists the dark `items` storage; deliberately added light items never appear.
	await _ui_tap(UtInput.Left)
	_check(_menu.item_tab() == 1, "Left from KEY should move to TOSS")
	await _ui_tap(UtInput.Left)
	_check(_menu.item_tab() == 0, "Left from TOSS should move to USE")
	var item_ids : Array[String] = DarkMenuModel.get_item_ids(_boot, 0)
	_check(item_ids == ["glowshard", "darkburger", "darkburger", "darkburger"],
		"USE tab should list the dark defaults (got %s)" % str(item_ids))
	_check(not item_ids.has(ItemService.ItemToyKnife) and not item_ids.has(ItemService.ItemFadedRibbon),
		"USE tab must not list light-world items added to ItemService")
	var first_id : String = item_ids[0]
	var second_id : String = item_ids[1]
	var third_id : String = item_ids[2]
	var fourth_id : String = item_ids[3]

	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST, "Confirm on USE should open the item grid")
	_check(_menu.description_visible() and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, first_id)
		and _menu.description_text() == "A shimmering shard.\nIts use is unknown.",
		"grid should start on Glowshard and describe it")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_item_index() == 1 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, second_id),
		"Right should move to Darkburger and update the description")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_item_index() == 3 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, fourth_id),
		"Down should move one row down in the same column and update the description")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_item_index() == 2 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, third_id),
		"Left should move to the first column and update the description")
	await _ui_tap(UtInput.Up)
	_check(_menu.selected_item_index() == 0 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, first_id),
		"Up should return to the top row and update the description")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_item_index() == 2,
		"Down from the top-left item should move to the second-row left item")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_item_index() == 3 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, fourth_id),
		"Right should select the fourth item and describe it")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_item_index() == 3, "Down on the last row should stay put")
	# Kristal DarkItemMenu toggles columns on either Left or Right, then clamps an odd tail.
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_item_index() == 2, "Right should toggle from the right column to the left")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_item_index() == 3, "Right again should toggle back to the right column")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_item_index() == 2, "Left should toggle to the left column")
	await _ui_tap(UtInput.Up)
	_check(_menu.selected_item_index() == 0, "Up from the second-row left item should return to slot 0")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_item_index() == 2, "Down should return to the second-row left item")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_item_index() == 3, "Right should select the fourth item")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_item_index() == 2, "Left should toggle back to the third item")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_item_index() == 3, "Left on the right column should toggle to it")
	await _ui_tap(UtInput.Up)
	_check(_menu.selected_item_index() == 1, "Up from the last right item should stay in its column")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_item_index() == 0, "Left should toggle back to the first item")

	# Glowshard in the USE grid does nothing and is not consumed (Kristal onWorldUse false).
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST
		and _menu.selected_item_index() == 0
		and DarkMenuModel.get_item_ids(_boot, 0).size() == 4,
		"Confirm on Glowshard should keep the grid state and item count")
	_check(_menu.description_text() == DarkMenuModel.get_item_description(_boot, first_id),
		"Glowshard should keep its description after the no-effect use")

	# Darkburger on Susie: TARGET selection, heal, reaction, consumption and refresh.
	_boot.dark_inventory.set_party_hp("susie", 20)
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_item_index() == 1, "Right should select Darkburger")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.TARGET
		and _menu.item_action() == "use" and not _menu.item_target_all(),
		"Confirm on Darkburger should enter single-ally target selection")
	_check(_menu.description_text() == DarkMenuModel.get_item_description(_boot, "darkburger"),
		"target selection should keep the item description visible")
	_check(_menu.selected_party() == 0 and _menu._is_card_selected(0) and not _menu._is_card_selected(1),
		"target selection should start on Kris and highlight only his card")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_party() == 1 and _menu._is_card_selected(1) and not _menu._is_card_selected(0),
		"Right should move the target highlight to Susie")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST,
		"confirming the target should return to the item grid")
	_check(DarkMenuModel.get_item_ids(_boot, 0) == ["glowshard", "darkburger", "darkburger"],
		"using Darkburger should consume one dark item")
	_check(_menu.party_view()[1].hp == 90,
		"using Darkburger on Susie should heal her 20 -> 90 (got %d)" % _menu.party_view()[1].hp)
	_check(_menu.reaction_text("susie") == "Cooked to perfection!",
		"using Darkburger should show Susie's reaction in the health strip")
	_check(_menu.selected_item_index() == 1
		and _menu.description_text() == DarkMenuModel.get_item_description(_boot, "darkburger"),
		"after consumption the cursor/description should clamp to a valid dark item")

	await _ui_tap(UtInput.Cancel)
	_check(_menu.item_state() == DarkMenu.ItemState.TABS and _menu.description_visible() == false,
		"Cancel from the grid returns to tabs and hides the description")

	# TOSS tab uses the same items storage, asks for ALL-party confirmation and removes the item.
	await _ui_tap(UtInput.Right)
	_check(_menu.item_tab() == 1, "Right should enter TOSS")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST
		and _menu.description_text() == "A shimmering shard.\nIts use is unknown.",
		"TOSS grid should show the selected item description")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.TARGET
		and _menu.item_action() == "toss" and _menu.item_target_all(),
		"TOSS confirm should ask for ALL-party confirmation")
	_check(_menu.description_text() == "Really throw away the\nGlowshard?",
		"TOSS confirmation should use Kristal's Really throw away text")
	_check(_menu._is_card_selected(0) and _menu._is_card_selected(1) and _menu._is_card_selected(2),
		"ALL-party confirmation should highlight every health card")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST
		and _menu.description_text() == "A shimmering shard.\nIts use is unknown.",
		"Cancel in TOSS confirmation should return to the grid")
	await _ui_tap(UtInput.Confirm)
	await _ui_tap(UtInput.Confirm)
	_check(_menu.item_state() == DarkMenu.ItemState.LIST
		and DarkMenuModel.get_item_ids(_boot, 0) == ["darkburger", "darkburger"],
		"confirming TOSS should remove Glowshard from the dark inventory")
	_check(_menu.description_text() == DarkMenuModel.get_item_description(_boot, "darkburger"),
		"after tossing Glowshard the cursor should describe the next item")
	await _ui_tap(UtInput.Cancel)
	await _ui_tap(UtInput.Cancel)
	_check(_menu.submenu() == DarkMenu.Submenu.NONE and _menu.description_visible() == false,
		"Cancel from ITEM tabs closes the box back to the main bar")

# ---------------------------------------------------------------------------------------
# EQUIP box
# ---------------------------------------------------------------------------------------

func _check_equip_menu() -> void:
	# Make sure the dark equipment storages have a compatible and an incompatible item.
	var dark : DarkInventoryService = _boot.dark_inventory
	_check(dark.add_item("spookysword") and dark.add_item("daintyscarf") and dark.add_item("glowwrist"),
		"test setup: could not add dark equipment to weapons/armors storages")

	await _ui_tap(UtInput.Right)
	_check(_menu.selected_button() == 1, "main bar should select EQUIP")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.EQUIP, "Confirm on EQUIP should open the EQUIP box")
	_check(_menu.equip_state() == DarkMenu.EquipState.PARTY and _menu.selected_party() == 0,
		"EQUIP box should start on the party selector with Kris selected")
	_check(_menu.description_visible() == false, "EQUIP party state should hide the description strip")
	_check(_menu._is_card_selected(0) and not _menu._is_card_selected(1),
		"bottom health bar should highlight the selected party card")

	await _ui_tap(UtInput.Right)
	_check(_menu.selected_party() == 1, "Right should select Susie")
	_check(_menu._is_card_selected(1) and not _menu._is_card_selected(0),
		"health bar highlight should follow the party selection")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_party() == 2, "Right should select Ralsei")
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_party() == 0, "Right on the last party member should wrap to Kris")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_party() == 2, "Left on Kris should wrap to Ralsei")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_party() == 1, "Left should move back to Susie")

	# Enter slots: weapon -> armor 1 -> armor 2.
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.SLOTS and _menu.equip_slot() == 0,
		"Confirm in party state should open the equipment slots on the weapon")
	_check(_menu.description_visible() and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, "mane_ax"),
		"weapon slot should describe Susie's Mane Ax (got '%s')" % _menu.description_text())
	await _ui_tap(UtInput.Down)
	_check(_menu.equip_slot() == 1
		and _menu.description_text() == DarkMenuModel.get_item_description(_boot, "amber_card"),
		"Down should move to armor slot 1 and describe Amber Card")
	await _ui_tap(UtInput.Down)
	_check(_menu.equip_slot() == 2 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, "amber_card"),
		"Down should move to armor slot 2")
	await _ui_tap(UtInput.Down)
	_check(_menu.equip_slot() == 2, "Down on the last slot should stay put")
	await _ui_tap(UtInput.Up)
	_check(_menu.equip_slot() == 1, "Up should move back to armor slot 1")

	# Open the armors list (GlowWrist is in slot 0) and exercise 6-row scrolling over 12 slots.
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.ITEMS and _menu.equip_index() == 0,
		"Confirm on a slot should open the equipment list at row 0")
	_check(_menu.description_visible() and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, "glowwrist"),
		"equipment list should describe the selected GlowWrist (got '%s')" % _menu.description_text())
	await _ui_tap(UtInput.Down)
	_check(_menu.equip_index() == 1 and _menu.description_text() == "",
		"moving to an empty equipment slot should show a blank description")
	for _i : int in 10:
		await _ui_tap(UtInput.Down)
	_check(_menu.equip_index() == 11,
		"equipment cursor should clamp to the last of 12 slots (got %d)" % _menu.equip_index())
	_check(_menu.equip_scroll() == 6,
		"12-slot equipment list should scroll to offset 6 at the last slot (got %d)" % _menu.equip_scroll())
	for _i : int in 11:
		await _ui_tap(UtInput.Up)
	_check(_menu.equip_index() == 0 and _menu.equip_scroll() == 0,
		"moving back to slot 0 should reset the equipment scroll")
	_check(_menu.description_text() == DarkMenuModel.get_item_description(_boot, "glowwrist"),
		"returning to slot 0 should restore the GlowWrist description")

	# Equip GlowWrist on Susie: swaps Amber Card into slot 0 and updates defense.
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.SLOTS and _menu.equip_slot() == 1,
		"confirming an armor should equip it and return to SLOTS on the same armor slot")
	_check(_menu.description_text() == DarkMenuModel.get_item_description(_boot, "glowwrist"),
		"after equipping, the slot description should show the new armor")
	_check(dark.get_equipped_item_id("susie", 1) == "glowwrist"
		and dark.get_storage("armors").get_at(0) == "amber_card",
		"equipping should swap Susie's Amber Card into the GlowWrist storage slot")
	_check(_menu.party_view()[1].armor == ["GlowWrist", "Amber Card"]
		and _menu.party_view()[1].defense == 5,
		"Susie's view data should refresh with GlowWrist and defense 5 (got %s / %d)"
			% [str(_menu.party_view()[1].armor), _menu.party_view()[1].defense])

	# Susie cannot equip Kris's Spookysword; the reject keeps the items list state.
	await _ui_tap(UtInput.Up)
	_check(_menu.equip_slot() == 0, "Up should move back to the weapon slot")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.ITEMS
		and _menu.description_text() == DarkMenuModel.get_item_description(_boot, "spookysword"),
		"weapon list should open on Spookysword")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.ITEMS and _menu.equip_index() == 0,
		"equipping an incompatible weapon should keep the list state and cursor")
	_check(dark.get_equipped_item_id("susie", 0) == "mane_ax",
		"Susie's Mane Ax should remain equipped after the rejected swap")
	_check(_menu.reaction_text("susie") == "Ugh, it's too small!",
		"confirming Spookysword should still show Susie's rejection reaction")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.equip_state() == DarkMenu.EquipState.SLOTS and _menu.equip_slot() == 0,
		"Cancel should return to the SLOTS state")

	# Back to the party selector, switch to Kris and equip Spookysword successfully.
	await _ui_tap(UtInput.Cancel)
	_check(_menu.equip_state() == DarkMenu.EquipState.PARTY and _menu.description_visible() == false,
		"Cancel from slots should return to party selection and hide the description")
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_party() == 0, "Left should select Kris")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_slot() == 0 and _menu.description_text()
		== DarkMenuModel.get_item_description(_boot, "wood_blade"),
		"Kris weapon slot should describe Wood Blade")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.ITEMS
		and _menu.description_text() == DarkMenuModel.get_item_description(_boot, "spookysword"),
		"weapon list should initially select Spookysword")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.equip_state() == DarkMenu.EquipState.SLOTS,
		"confirming Spookysword on Kris should equip it and return to SLOTS")
	_check(dark.get_equipped_item_id("kris", 0) == "spookysword"
		and dark.get_storage("weapons").get_at(0) == "wood_blade",
		"Kris's Wood Blade should be swapped into the Spookysword storage slot")
	_check(_menu.party_view()[0].weapon == "Spookysword" and _menu.party_view()[0].attack == 12,
		"Kris's view data should show Spookysword and attack 12 (got %s / %d)"
			% [_menu.party_view()[0].weapon, _menu.party_view()[0].attack])
	_check(_menu.description_text() == DarkMenuModel.get_item_description(_boot, "spookysword"),
		"equipped weapon description should refresh after the swap")

	await _ui_tap(UtInput.Cancel)
	_check(_menu.equip_state() == DarkMenu.EquipState.PARTY and _menu.description_visible() == false,
		"Cancel from slots should return to party selection")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.submenu() == DarkMenu.Submenu.NONE, "Cancel from party selection should close the EQUIP box")


# ---------------------------------------------------------------------------------------
# POWER box
# ---------------------------------------------------------------------------------------

func _check_power_menu() -> void:
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_button() == 2, "main bar should select POWER")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.POWER, "Confirm on POWER should open the POWER box")
	_check(_menu.power_state() == DarkMenu.PowerState.PARTY and _menu.selected_party() == 0,
		"POWER box should start on the party selector with Kris selected")
	_check(_menu.description_visible() == false, "POWER party state should hide the description strip")
	_check(_menu._is_card_selected(0) and not _menu._is_card_selected(2),
		"POWER party state should highlight the selected health card")

	# Susie: single spell (Rude Buster).
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_party() == 1, "Right should select Susie in POWER")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.power_state() == DarkMenu.PowerState.SPELLS and _menu.selected_spell_index() == 0,
		"Confirm should open Susie's spell list")
	_check(_menu.description_visible() and _menu.description_text()
		== DarkMenuModel.get_spell_definition("rude_buster").description,
		"Susie's spell description should appear in the top strip")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_spell_index() == 0, "Down on the only spell should stay on it")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.power_state() == DarkMenu.PowerState.SPELLS, "Confirm on a spell is deferred and keeps the UI state")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.power_state() == DarkMenu.PowerState.PARTY and _menu.description_visible() == false,
		"Cancel in the spell list should return to party selection")

	# Kris: ACT (0%).
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_party() == 0, "Left should select Kris")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.power_state() == DarkMenu.PowerState.SPELLS
		and _menu.description_text() == DarkMenuModel.get_spell_definition("act").description,
		"Kris's spell list should show the ACT pseudo-spell description")
	await _ui_tap(UtInput.Cancel)

	# Ralsei: Pacify -> Heal Prayer.
	await _ui_tap(UtInput.Right)
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_party() == 2, "two Rights should select Ralsei")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.description_text() == DarkMenuModel.get_spell_definition("pacify").description,
		"Ralsei's spell list should start on Pacify")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_spell_index() == 1 and _menu.description_text()
		== DarkMenuModel.get_spell_definition("heal_prayer").description,
		"Down should select Heal Prayer and update the description")
	await _ui_tap(UtInput.Down)
	_check(_menu.selected_spell_index() == 1, "Down on the last spell should clamp")
	await _ui_tap(UtInput.Up)
	_check(_menu.selected_spell_index() == 0 and _menu.description_text()
		== DarkMenuModel.get_spell_definition("pacify").description, "Up should return to Pacify")
	await _ui_tap(UtInput.Cancel)
	await _ui_tap(UtInput.Left)
	await _ui_tap(UtInput.Left)
	_check(_menu.selected_party() == 0, "two Lefts should wrap back to Kris")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.submenu() == DarkMenu.Submenu.NONE and _menu.description_visible() == false,
		"Cancel from POWER party selection should close the POWER box")


# ---------------------------------------------------------------------------------------
# CONFIG box
# ---------------------------------------------------------------------------------------

func _check_config_menu() -> void:
	await _ui_tap(UtInput.Right)
	_check(_menu.selected_button() == 3, "main bar should select CONFIG")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.CONFIG, "Confirm on CONFIG should open the CONFIG box")
	_check(_menu.config_index() == 0 and _menu.description_visible() == false,
		"CONFIG box should start on Master Volume with no description strip")
	_check(_menu._config_options.size() == 7, "CONFIG box should hold seven rows")

	await _ui_tap(UtInput.Up)
	_check(_menu.config_index() == 0, "Up on the first CONFIG row should stay put")
	for _i : int in 4:
		await _ui_tap(UtInput.Down)
	_check(_menu.config_index() == 4, "four Downs should select Auto-Run (got %d)" % _menu.config_index())
	var auto_before : bool = _player.auto_run
	var option_before : Dictionary = _menu._config_options[4]
	_check(String(option_before.id) == "autorun" and String(option_before.value) == ("ON" if auto_before else "OFF"),
		"Auto-Run row should mirror CharPlayer.auto_run")
	await _ui_tap(UtInput.Confirm)
	_check(_player.auto_run == (not auto_before), "Confirm on Auto-Run should toggle CharPlayer.auto_run")
	_check(_menu.config_index() == 4, "toggling Auto-Run should keep the cursor on its row")
	_check(String(_menu._config_options[4].value) == ("ON" if _player.auto_run else "OFF"),
		"Auto-Run row value should refresh after toggling")
	await _ui_tap(UtInput.Confirm)
	_check(_player.auto_run == auto_before, "Confirming Auto-Run again should restore the original value")

	for _i : int in 2:
		await _ui_tap(UtInput.Down)
	_check(_menu.config_index() == 6 and String(_menu._config_options[6].id) == "back",
		"two more Downs should select Back")
	await _ui_tap(UtInput.Down)
	_check(_menu.config_index() == 6, "Down on the last CONFIG row should stay put")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.NONE, "Confirm on Back should close the CONFIG box")

	# Reopen resets the cursor; Cancel closes the box as well.
	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.CONFIG and _menu.config_index() == 0,
		"reopening CONFIG should start on the first row again")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.submenu() == DarkMenu.Submenu.NONE, "Cancel should close the CONFIG box")


## Volume, Controls/rebind, Simplify VFX, Fullscreen live settings through the DarkMenu CONFIG box.
func _check_config_features() -> void:
	var settings : SettingsService = _boot.settings
	_check(settings != null, "GameBootstrap should expose the SettingsService")
	if settings == null:
		return
	var old_volume : float = settings.master_volume
	var old_vfx : bool = settings.simplify_vfx
	var old_fullscreen : bool = settings.fullscreen
	var old_autorun : bool = settings.auto_run

	await _ui_tap(UtInput.Confirm)
	_check(_menu.submenu() == DarkMenu.Submenu.CONFIG and _menu.config_index() == 0,
		"CONFIG should reopen on Master Volume for the feature checks")

	# --- VOLUME state ---------------------------------------------------------------
	var volume_before : float = settings.master_volume
	await _ui_tap(UtInput.Confirm)
	_check(_menu.config_state() == DarkMenu.ConfigState.VOLUME,
		"Confirm on Master Volume should enter the VOLUME state")
	var bus_before : float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master"))
	_boot.input.set_state_override(UtInput.Right, UtInputState.Held)
	await _ticks(4)
	_boot.input.remove_state_override(UtInput.Right)
	_check(settings.master_volume > volume_before,
		"holding Right in VOLUME should raise the live master volume (got %.3f)" % settings.master_volume)
	_check(_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Master")),
		linear_to_db(settings.master_volume), 0.05) and bus_before != linear_to_db(settings.master_volume),
		"Master audio bus volume should follow the live master volume")
	_check(String(_menu._config_options[0].value) == "%d%%" % settings.get_master_volume_percent(),
		"Master Volume row value should refresh while adjusting")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.config_state() == DarkMenu.ConfigState.MAIN,
		"Confirm in VOLUME should return to the CONFIG main state")
	_check(_approx(settings.master_volume, roundf(settings.master_volume * 100.0) / 100.0, 0.0001),
		"leaving VOLUME should round the volume to whole percent")
	_check(_approx(settings._zone().get_double(SaveService.SettingsKeyMasterVolume, -1.0),
		settings.master_volume, 0.0001),
		"leaving VOLUME should save the rounded volume into the settings zone")
	settings.set_master_volume(old_volume)

	# --- CONTROLS / REBIND state ----------------------------------------------------
	await _ui_tap(UtInput.Down)
	await _ui_tap(UtInput.Confirm)
	_check(_menu.config_state() == DarkMenu.ConfigState.REBIND and _menu.rebind_index() == 0,
		"Confirm on Controls should enter the REBIND state on DOWN")
	_check(settings.get_control_key_label(UtInput.Confirm) == "Z"
		and settings.get_control_key_label(UtInput.Cancel) == "X"
		and settings.get_control_key_label(UtInput.Menu) == "C",
		"default primary keys should show Z / X / C")
	for _i : int in 4:
		await _ui_tap(UtInput.Down)
	_check(_menu.rebind_index() == 4, "four Downs in REBIND should select CONFIRM (got %d)" % _menu.rebind_index())
	await _ui_tap(UtInput.Confirm)
	_check(_menu.is_rebinding(), "Confirm on a control row should wait for a key")
	_check(_menu.apply_rebind_key(KEY_Q), "Q should be accepted as the new Confirm key")
	_check(not _menu.is_rebinding(), "rebinding should finish after capturing a key")
	_check(settings.get_control_key_label(UtInput.Confirm) == "Q",
		"Controls row should display Q after rebinding Confirm")
	_check(_boot.input.get_control_keys(UtInput.Confirm) == [KEY_Q, KEY_ENTER],
		"Confirm should keep Enter as its secondary key")
	var confirm_event_key : bool = false
	for event : InputEvent in InputMap.action_get_events("confirm"):
		if event is InputEventKey and (event as InputEventKey).keycode == KEY_Q:
			confirm_event_key = true
	_check(confirm_event_key, "InputMap confirm action should contain the new Q key")
	_check(settings._zone().get_value(SaveService.SettingsKeyKeybinds, {}).has("confirm"),
		"rebind should persist keybinds in the settings zone")

	# Conflict swap: binding Confirm to X swaps old primary Q into Cancel's slot.
	_check(settings.rebind_key(UtInput.Confirm, KEY_X), "rebind to an in-use key should succeed by swapping")
	_check(_boot.input.get_control_keys(UtInput.Confirm) == [KEY_X, KEY_ENTER]
		and _boot.input.get_control_keys(UtInput.Cancel) == [KEY_Q, KEY_SHIFT],
		"conflicting rebind should swap old key Q into the other action's slot")

	# Reset to default row (index 7) + Finish (index 8).
	for _i : int in 3:
		await _ui_tap(UtInput.Down)
	_check(_menu.rebind_index() == 7, "three Downs from CONFIRM should reach Reset to default")
	await _ui_tap(UtInput.Confirm)
	_check(_boot.input.get_control_keys(UtInput.Confirm) == [KEY_Z, KEY_ENTER]
		and _boot.input.get_control_keys(UtInput.Cancel) == [KEY_X, KEY_SHIFT],
		"Reset to default should restore Z/Enter and X/Shift")
	_check(settings.get_control_key_label(UtInput.Menu) == "C", "Reset should restore Menu primary C")
	await _ui_tap(UtInput.Down)
	_check(_menu.rebind_index() == 8, "Down from Reset should reach Finish")
	await _ui_tap(UtInput.Confirm)
	_check(_menu.config_state() == DarkMenu.ConfigState.MAIN and _menu.config_index() == 1,
		"Finish should return to CONFIG with Controls selected")

	# --- Simplify VFX / Fullscreen toggles ------------------------------------------
	await _ui_tap(UtInput.Down)
	_check(_menu.config_index() == 2, "Down from Controls should select Simplify VFX")
	var vfx_before : bool = settings.simplify_vfx
	await _ui_tap(UtInput.Confirm)
	_check(settings.simplify_vfx == (not vfx_before),
		"Confirm on Simplify VFX should toggle the global setting")
	_check(String(_menu._config_options[2].value) == ("ON" if settings.simplify_vfx else "OFF"),
		"Simplify VFX row value should refresh")
	_check(UiView._simplify_vfx_enabled() == settings.simplify_vfx,
		"UiView should see the live Simplify VFX setting")
	await _ui_tap(UtInput.Confirm)
	_check(settings.simplify_vfx == vfx_before, "second Confirm should restore Simplify VFX")

	await _ui_tap(UtInput.Down)
	_check(_menu.config_index() == 3, "Down from VFX should select Fullscreen")
	var full_before : bool = settings.fullscreen
	await _ui_tap(UtInput.Confirm)
	_check(settings.fullscreen == (not full_before),
		"Confirm on Fullscreen should toggle the persisted fullscreen setting")
	_check(String(_menu._config_options[3].value) == ("ON" if settings.fullscreen else "OFF"),
		"Fullscreen row value should refresh")
	await _ui_tap(UtInput.Confirm)
	_check(settings.fullscreen == full_before, "second Confirm should restore Fullscreen")

	# Restore test settings and close CONFIG with Cancel.
	settings.set_master_volume(old_volume)
	settings.set_simplify_vfx(old_vfx)
	settings.set_fullscreen(old_fullscreen)
	settings.set_auto_run(old_autorun)
	await _ui_tap(UtInput.Cancel)
	_check(_menu.submenu() == DarkMenu.Submenu.NONE, "Cancel should close CONFIG after feature checks")


# ---------------------------------------------------------------------------------------
# Close animation / reopen
# ---------------------------------------------------------------------------------------

func _check_close_and_reopen() -> void:
	_check(_menu.submenu() == DarkMenu.Submenu.NONE, "close test should start on the main bar")
	await _ui_tap(UtInput.Menu)
	_check(_menu.is_closing(), "Menu key on the main bar should start the slide-out")
	_check(_menu.is_open == false, "closing menu should no longer report open")
	_check(_player.moveable_menu == false, "player stays locked while the menu slides out")
	_check(_approx(_menu.animation_timer(), 0.0) and _menu.animation_done() == false,
		"closing should reset animation_timer to 0 and animation_done to false")
	await _ticks(1)
	_check(is_instance_valid(_menu) and _menu.top_bar_y() < 0.0,
		"top bar should start moving up on the first closing update")
	_check(is_instance_valid(_menu) and _menu.health_bar_y() < 0.0,
		"health strip animation_y should move toward -63 on the first closing update")
	_check(is_instance_valid(_menu) and _menu.health_bar_top() > DarkMenu.HEALTH_BAR_Y,
		"health strip should move DOWN toward y=480 when closing")
	await _ticks(40)
	_check(_get_menu() == null, "DarkMenu should free itself after sliding out")
	_check(_player.moveable_menu == true and _player.can_move() == true,
		"player movement should be restored after the menu closes")
	await _ticks(2)

	# Reopen with the Menu key, then close with Cancel on the main bar.
	await _physics_tap(UtInput.Menu)
	await _ticks(4)
	_menu = _get_menu()
	_check(_menu != null and _menu.is_open, "Menu key should reopen DarkMenu after it closed")
	if _menu == null:
		return
	await _wait_for_bars()
	_check(_menu.selected_button() == 0 and _menu.submenu() == DarkMenu.Submenu.NONE,
		"reopened menu should reset to ITEM on the main bar")
	await _ui_tap(UtInput.Cancel)
	_check(_menu.is_closing(), "Cancel on the main bar should close the menu")
	await _ticks(40)
	_check(_get_menu() == null, "DarkMenu should free itself after Cancel")
	_check(_player.moveable_menu == true and _player.can_move() == true,
		"player movement should be restored after Cancel closes the menu")
	await _ticks(2)
	_menu = null


# ---------------------------------------------------------------------------------------
# LIGHT world routing
# ---------------------------------------------------------------------------------------

func _check_light_world_fallback() -> void:
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	await _ticks(1)
	await _physics_tap(UtInput.Menu)
	await _ticks(4)
	var legacy : UiMenu = _boot.world.ui_layer.get_node_or_null("UiMenu") as UiMenu
	_check(legacy != null and legacy.is_open, "LIGHT world should still open the legacy UiMenu")
	_check(_boot.world.ui_layer.get_node_or_null("DarkMenu") == null, "LIGHT world must not open DarkMenu")
	if legacy != null:
		await _ui_tap(UtInput.Cancel)
		await _ticks(4)
		_check(_boot.world.ui_layer.get_node_or_null("UiMenu") == null, "legacy UiMenu should close on Cancel")
		_check(_player.moveable_menu == true, "player movement should be restored after UiMenu closes")
	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	await _ticks(2)


# ---------------------------------------------------------------------------------------
# Dark key item use -> world dialog (Cell Phone)
# ---------------------------------------------------------------------------------------

func _wait_for_dialog_typer() -> UiDialog:
	for _i : int in 30:
		var dialog : UiDialog = UiDialog.active
		if dialog != null and is_instance_valid(dialog) and dialog.is_open and dialog.has_typer():
			return dialog
		await _ticks(1)
	return null


func _check_item_dialog_flow() -> void:
	_clear_inputs()
	if UiDialog.active != null and is_instance_valid(UiDialog.active) and UiDialog.active.is_open:
		UiDialog.active.close()
		await _ticks(3)
	await _physics_tap(UtInput.Menu)
	await _ticks(4)
	_menu = _get_menu()
	_check(_menu != null and _menu.is_open, "Menu key should reopen DarkMenu for the key-item dialog test")
	if _menu == null:
		return
	await _wait_for_bars()

	var light_before : Array[String] = _boot.items.get_inventory_items().get_raw_array().duplicate()
	var phone_before : Array[String] = _boot.items.get_inventory_phones().get_raw_array().duplicate()
	var key_before : Array[String] = DarkMenuModel.get_item_ids(_boot, 2)
	await _ui_tap(UtInput.Confirm)  # ITEM box
	await _ui_tap(UtInput.Right)    # TOSS
	await _ui_tap(UtInput.Right)    # KEY
	_check(_menu.item_tab() == 2, "KEY tab should be selected for the Cell Phone test")
	await _ui_tap(UtInput.Confirm)  # grid: Cell Phone
	_check(_menu.item_state() == DarkMenu.ItemState.LIST
		and _menu.description_text() == "It can be used to make calls.",
		"KEY grid should start on Cell Phone with its description")
	await _ui_tap(UtInput.Confirm)  # use Cell Phone
	_check(_menu.is_closing(), "using Cell Phone should start closing the DarkMenu for its cutscene")
	_check(_boot.dialog.count >= 1, "Cell Phone should queue its dialog pages")
	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.is_open, "Cell Phone use should open UiDialog")
	if dialog != null:
		_check(dialog.current_text().contains("tried to call on the Cell"),
			"first Cell Phone dialog page should match Kristal text (got '%s')" % dialog.current_text())
		if dialog.has_typer():
			dialog._typer.finish()
			var available_width : float = dialog.box_inner_rect().end.x - dialog._typer.position.x
			_check(dialog._typer.text_width <= available_width,
				"Cell Phone dialog lines should stay inside the box (%.1f <= %.1f)"
					% [dialog._typer.text_width, available_width])
		_boot.dialog.clear()
		dialog.close()
	await _ticks(45)
	_check(_get_menu() == null, "DarkMenu should finish sliding out after Cell Phone use")
	_check(_player.moveable_menu == true and _player.moveable_dialog == true and _player.can_move() == true,
		"closing the Cell Phone menu/dialog should restore player movement")
	_check(DarkMenuModel.get_item_ids(_boot, 2) == key_before,
		"Cell Phone should remain in the dark key item storage")
	_check(_boot.items.get_inventory_items().get_raw_array() == light_before
		and _boot.items.get_inventory_phones().get_raw_array() == phone_before,
		"using a dark key item must not alter the light-world inventories")
	_menu = null
