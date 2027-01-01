extends SceneTree
## Headless acceptance checks for the Deltarune dark-world shop system (Kristal Shop port).
##
## Run: godot --headless --path . --script res://tools/verify_shop.gd
##
## Covers:
## - imported shop assets, Seam shopkeeper animation frames, item data and shop locale;
## - MAINMENU / BUYMENU / BUYCONFIRM / SELLMENU / SELLING / SELLCONFIRM / TALKMENU / DIALOGUE /
##   LEAVE / LEAVING state machine, input navigation, info box growth and shopkeeper slide;
## - D$ buy/sell math, stock flags and sold-out rows, ITEM storage fallback and both-full refusal,
##   sorted/unsorted storage selling, unsellable items and empty slots;
## - Seam's four items, shop descriptions, party equip preview, talk pages, emote commands,
##   `&` line wrapping/indentation, lantern music and locker sound;
## - room_shop.tscn (ShopRoom), returning to room_dark_demo, debug warp list and BGM restore.

const ROOM_A : String = "res://tools/fixtures/m4_room_a.tscn"
const ROOM_SHOP : String = "res://src/game/rooms/room_shop.tscn"
const ROOM_DEMO : String = "res://src/game/rooms/room_dark_demo.tscn"
const LANTERN_PATH : String = "res://assets/dr/audio/lantern.ogg"
const LOCKER_PATH : String = "res://assets/dr/audio/locker.wav"
const PREV_BGM_PATH : String = "res://assets/dr/audio/AUDIO_DEFEAT.ogg"
const STOCK_FLAG : String = "shop#seamshop:test_stock_glowshard"
const TALK_FLAG : String = "shop#seamshop:secret_talk_flag"

var _boot : GameBootstrap = null
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_shop] GameBootstrap not initialised")
		quit(1)
		return
	_reset_state()
	_check_assets()
	await _check_buy_flow()
	await _check_stock_and_overflow()
	await _check_sell_flow()
	await _check_talk_and_leave()
	await _check_room_scene()
	await _check_music_restore()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_shop] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_shop] FAIL: " + failure)
	print("[verify_shop] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(a : float, b : float, tolerance : float = 0.01) -> bool:
	return absf(a - b) <= tolerance


func _reset_state() -> void:
	_boot.input.reset()
	_boot.party.reset()
	_boot.dark_inventory.reset()
	_boot.player.gold = 0
	_boot.audio.stop_all_sounds()
	OverworldBridge.flag_erase(STOCK_FLAG)
	OverworldBridge.flag_erase(TALK_FLAG)
	for i : int in range(1, 5):
		OverworldBridge.flag_erase("shop#seamshop:talk_%d" % i)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in range(180):
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(2)
			return scene as MapRoom
	return null


func _ensure_fixture_room() -> MapRoom:
	if current_scene is MapRoom and current_scene.scene_file_path == ROOM_A:
		return current_scene as MapRoom
	return await _change_room(ROOM_A)


func _shop_panel() -> Shop:
	return _boot.world.ui_layer.get_node_or_null("Shop") as Shop


func _step(shop : Shop, count : int = 1) -> void:
	for _i : int in count:
		if shop == null or not is_instance_valid(shop) or shop._closed:
			return
		shop._on_update(1.0 / 60.0)


func _tap(shop : Shop, input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	_step(shop, 1)
	_boot.input.remove_state_override(input_id)


func _open_manual(leave_options : Dictionary = {}) -> Shop:
	var shop : Shop = Shop.open(_boot, "seamshop", leave_options)
	if shop == null:
		return null
	shop.auto_update = false
	_step(shop, 1)  # consume the skip-input frame
	return shop


func _close_shop_now(shop : Shop, restore_music : bool = false) -> void:
	if shop != null and is_instance_valid(shop) and not shop._closed:
		shop.leave_options["scene"] = ""
		shop.leave_options["map"] = ""
		shop.leave_options["menu"] = false
		shop.leave_options["fade"] = false
		shop.leave_options["resume_music"] = restore_music
		shop.close()
	await _ticks(3)


func _finish_dialogue(shop : Shop) -> void:
	if shop != null and shop._dialogue_typer != null:
		shop._dialogue_typer.finish()


func _finish_right(shop : Shop) -> void:
	if shop != null and shop._right_typer != null:
		shop._right_typer.finish()


func _line_widths_ok(text : String, max_width : float, font : EngineFont) -> bool:
	for line : String in text.replace("\r", "").replace("\n", "&").split("&"):
		var visible : String = _strip_markup(line)
		if float(FontMetrics.advance(font, visible)) > max_width + 0.01:
			return false
	return true


func _strip_markup(text : String) -> String:
	var result : String = ""
	var i : int = 0
	while i < text.length():
		if text[i] == "{":
			var close : int = text.find("}", i + 1)
			if close < 0:
				break
			i = close + 1
			continue
		result += text[i]
		i += 1
	return result


func _check_assets() -> void:
	for path : String in [
		"res://assets/dr/sprites/ui/shop/bg_seam.png",
		"res://assets/dr/sprites/ui/shop/icon_attack.png",
		"res://assets/dr/sprites/ui/shop/icon_magic.png",
		"res://assets/dr/sprites/ui/shop/icon_defense_1.png",
		"res://assets/dr/sprites/ui/shop/icon_defense_2.png",
		"res://assets/dr/sprites/ui/shop/ui_hold.png",
		"res://assets/dr/sprites/ui/shop/ui_storage.png",
		"res://assets/dr/sprites/ui/shop/ui_armor.png",
		"res://assets/dr/sprites/ui/shop/ui_weapon.png",
		"res://assets/dr/sprites/ui/shop/ui_pocket.png",
		"res://assets/dr/sprites/shopkeepers/seam/idle_1.png",
		"res://assets/dr/sprites/shopkeepers/seam/idle_2.png",
		"res://assets/dr/sprites/shopkeepers/seam/idle_3.png",
		"res://assets/dr/sprites/shopkeepers/seam/idle_4.png",
		"res://assets/dr/sprites/shopkeepers/seam/talk_1.png",
		"res://assets/dr/sprites/shopkeepers/seam/talk_3.png",
		"res://assets/dr/sprites/shopkeepers/seam/laugh_1.png",
		"res://assets/dr/sprites/shopkeepers/seam/laugh_2.png",
		"res://assets/dr/sprites/shopkeepers/seam/impatient_1.png",
		"res://assets/dr/sprites/shopkeepers/seam/impatient_2.png",
		"res://assets/dr/sprites/shopkeepers/seam/oh.png",
		"res://assets/dr/audio/lantern.ogg",
		"res://assets/dr/audio/locker.wav",
		"res://assets/dr/audio/voice_default.wav",
	]:
		_check(ResourceLoader.exists(path), "missing shop asset " + path)
	_check(ResourceLoader.exists(ROOM_SHOP), "room_shop scene should exist")
	_check(ResourceLoader.exists(ROOM_DEMO), "room_dark_demo scene should exist")

	var inv : DarkInventoryService = _boot.dark_inventory
	var bagel : DarkItemDef = inv.get_item("cd_bagel")
	var burger : DarkItemDef = inv.get_item("darkburger")
	var card : DarkItemDef = inv.get_item("amber_card")
	var sword : DarkItemDef = inv.get_item("spookysword")
	var phone : DarkItemDef = inv.get_item("cell_phone")
	_check(bagel != null and burger != null and card != null and sword != null and phone != null,
		"Seam shop items should exist in the dark item registry")
	if bagel != null and burger != null and card != null and sword != null and phone != null:
		_check(bagel.get_name() == "CD Bagel" and bagel.heal_amount == 80
			and bagel.get_buy_price() == 100 and bagel.get_sell_price() == 50
			and bagel.is_sellable(),
			"CD Bagel should be registered with heal 80, price 100 and sell 50")
		_check(bagel.get_shop_description() == "Musical food\nwith a\ncrunch\nHeals 80HP"
			and not bagel.get_shop_description().begins_with("ITEM"),
			"CD Bagel should omit the automatic ITEM type prefix")
		_check(burger.get_buy_price() == 70 and burger.get_sell_price() == 35,
			"Darkburger buy 70 / sell 35 should follow Kristal pricing")
		_check(card.get_buy_price() == 100 and card.get_sell_price() == 50
			and card.get_shop_description() == "ARMOR\nDefensive\ncharm",
			"Amber Card should be ARMOR with buy 100 / sell 50 and its shop description")
		_check(sword.get_buy_price() == 200 and sword.get_sell_price() == 100
			and sword.get_shop_description() == "WEAPON\nBlack-and\norange",
			"Spookysword should be WEAPON with buy 200 / sell 100 and its shop description")
		_check(not phone.is_sellable() and phone.get_sell_price() == 0,
			"key items like cell_phone should not be sellable")

	var encounter : String = LangService.translate("shop.seam.encounter", "")
	_check(encounter == "* Hee hee...{sleep 10}&* Welcome, travellers.",
		"Seam encounter text should use template tags")
	_check(LangService.translate("shop.seam.main", "").contains("&  better spent."),
		"Seam main dialogue should keep the two-space continuation indent")
	_check(LangService.translate("shop.seam.about.5", "")
		== "* Around here, you learn to find&  ways to pass the time...&* ... or go mad like everyone else.",
		"Seam about 5 should indent wrapped lines with two spaces")
	_check(LangService.translate("shop.seam.kingdom.1", "").contains("&  {color_text `yellow`}CARD CASTLE{color_text `white`}"),
		"Seam kingdom 1 should indent the card castle line after a color command")
	_check(LangService.translate("shop.menu.buy", "") == "Buy"
		and LangService.translate("shop.menu.sell", "") == "Sell"
		and LangService.translate("shop.menu.talk", "") == "Talk"
		and LangService.translate("shop.menu.exit", "") == "Exit"
		and LangService.translate("shop.sell_items", "") == "Sell Items"
		and LangService.translate("shop.sell_weapons", "") == "Sell Weapons"
		and LangService.translate("shop.sell_armor", "") == "Sell Armor"
		and LangService.translate("shop.sell_pocket", "") == "Sell Pocket Items"
		and LangService.translate("shop.return", "") == "Return",
		"shop menu and sell option labels should come from locale")
	for key : String in [
		"shop.seam.buy", "shop.seam.buy_storage", "shop.seam.buy_too_expensive",
		"shop.seam.buy_no_space", "shop.seam.sell_no_price", "shop.seam.sell_no_storage",
		"shop.seam.talk_menu", "shop.seam.about.1", "shop.seam.lightners.1",
		"shop.seam.kingdom.1", "shop.seam.legendary.1",
	]:
		var value : String = LangService.translate(key, "")
		_check(not value.contains("[") and not value.contains("\n"),
			"shop locale %s should use template markup with no raw brackets/newlines" % key)
	_check(_boot.audio.has_sound(LANTERN_PATH) and _boot.audio.has_sound(LOCKER_PATH),
		"Shop music and locker sound should resolve")


func _check_buy_flow() -> void:
	_reset_state()
	var room : MapRoom = await _ensure_fixture_room()
	_check(room != null, "setup: fixture room should load for shop flow")
	if room == null:
		return
	var player : CharPlayer = Char.find_player() as CharPlayer
	_boot.player.gold = 500
	var shop : Shop = _open_manual()
	_check(shop != null and shop is SeamShop and shop.is_open,
		"Shop.open should create a SeamShop overlay")
	if shop == null:
		return
	_check(player != null and not player.moveable_menu,
		"opening the shop should lock overworld movement")
	_check(shop.get_state() == Shop.StateMainMenu and shop.get_state_reason() == null,
		"shop should enter MAINMENU on enter")
	_check(shop.menu_options.size() == 4
		and String(shop.menu_options[0]["label"]) == "Buy"
		and String(shop.menu_options[1]["label"]) == "Sell"
		and String(shop.menu_options[2]["label"]) == "Talk"
		and String(shop.menu_options[3]["label"]) == "Exit",
		"main menu should offer Buy / Sell / Talk / Exit")
	_check(shop.sell_options.size() == 4
		and String(shop.sell_options[0]["label"]) == "Sell Items"
		and String(shop.sell_options[3]["label"]) == "Sell Pocket Items"
		and String(shop.sell_options[3]["storage"]) == DarkInventoryService.StorageOverflow,
		"sell menu should expose Items / Weapons / Armor / Pocket Items (storage enabled)")
	_check(shop.dialogue_text_value().contains("Hee hee")
		and shop.dialogue_text_value().contains("Welcome, travellers.")
		and shop.right_text_value().is_empty()
		and not shop.large_box_visible() and shop.left_box_visible()
		and shop.right_box_visible() and not shop.info_box_visible(),
		"MAINMENU should show the encounter dialogue, left/right boxes and no info box")
	_check(shop.get_money() == 500, "shop money should read PlayerService gold")
	var inv_helpers : DarkInventoryService = _boot.dark_inventory
	_check(inv_helpers.get_free_space(DarkInventoryService.StorageItems, false) == 8
		and inv_helpers.get_free_space(DarkInventoryService.StorageItems) == 32
		and inv_helpers.get_item_count(DarkInventoryService.StorageItems) == 4
		and inv_helpers.get_item_count(DarkInventoryService.StorageItems, true) == 4
		and not inv_helpers.is_storage_full(DarkInventoryService.StorageItems),
		"inventory space/count helpers should default allow_fallback to storage_enabled")
	inv_helpers.add_item_to(DarkInventoryService.StorageOverflow, "darkburger")
	_check(inv_helpers.get_item_count(DarkInventoryService.StorageItems) == 5
		and inv_helpers.get_item_count(DarkInventoryService.StorageItems, false) == 4
		and inv_helpers.get_free_space(DarkInventoryService.StorageItems) == 31
		and inv_helpers.get_free_space(DarkInventoryService.StorageItems, false) == 8,
		"inventory helpers with fallback should include STORAGE counts/space")
	inv_helpers.reset()
	_check(shop._background_texture != null
		and shop._background_texture.resource_path.ends_with("bg_seam.png")
		and shop._current_shopkeeper_texture() != null,
		"Seam background (320x120 -> 640x240) and idle shopkeeper texture should load")
	_check(shop._ui_hold_texture != null and shop._ui_storage_texture != null
		and shop._ui_armor_texture != null and shop._ui_weapon_texture != null
		and shop._ui_pocket_texture != null and shop._stat_icons.size() == 4,
		"shop space and stat icon textures should load")
	_check(shop._shop_music_started and _boot.audio.get_bgm(0) == LANTERN_PATH
		and _boot.audio.is_bgm_playing(0),
		"Seam shop should start its lantern music")
	_check(shop.shopkeeper_emote() == "talk",
		"an idle shopkeeper should switch to the talk animation while encounter text types")
	_finish_dialogue(shop)
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "idle",
		"shopkeeper should return to idle after the talk animation ends")
	_step(shop, 125)
	_check(shop.shopkeeper_frame() >= 1 or shop.shopkeeper_texture_path().ends_with("idle_2.png"),
		"idle animation should wait 2 s on frame 1 and then advance through frames 2..4")

	# Wrapping helpers are exercised against the actual main_mono 32 px engine font.
	var wrapped_buy_storage : String = shop._wrap_markup(
		shop._normalize_markup(shop.buy_storage_text), Shop.RightTextWidth)
	_check(wrapped_buy_storage.contains("Thanks,&it'll&be in your&STORAGE."),
		"right text should word-wrap 'Thanks, it'll' at 176 px without dropping the line break")
	_check(_line_widths_ok(wrapped_buy_storage, Shop.RightTextWidth, shop._font_mono_engine),
		"wrapped right text lines should fit the 176 px dialogue width")
	var wrapped_dialogue : String = shop._wrap_markup(
		shop._normalize_markup(shop.shop_text), Shop.DialogueWidth)
	_check(wrapped_dialogue.contains("&* Ain't like it's&  better spent."),
		"372 px shop dialogue should keep Seam's manual two-space continuation")
	_check(shop._wrap_markup("* AAAA BBBB CCCC DDDD", 100.0).begins_with("* AAAA&  B"),
		"auto-wrapped lines after a '* ' line should receive two-space indentation")

	# MAINMENU navigation and Cancel no-op.
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateMainMenu and shop.current_selected_main_option == 1,
		"Cancel in MAINMENU should do nothing")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_main_option == 4,
		"Up from Buy should wrap to Exit")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_main_option == 1,
		"Down from Exit should wrap back to Buy")

	# MAINMENU -> BUYMENU.
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu,
		"Confirm on Buy should enter BUYMENU")
	_check(shop.current_selected_item == 1 and shop.items.size() == 4
		and String((shop.items[0]["options"] as Dictionary)["name"]) == "CD Bagel"
		and int((shop.items[0]["options"] as Dictionary)["price"]) == 100
		and String((shop.items[1]["options"] as Dictionary)["name"]) == "Darkburger"
		and int((shop.items[1]["options"] as Dictionary)["price"]) == 70
		and String((shop.items[2]["options"] as Dictionary)["name"]) == "Amber Card"
		and int((shop.items[2]["options"] as Dictionary)["price"]) == 100
		and String((shop.items[3]["options"] as Dictionary)["name"]) == "Spookysword"
		and int((shop.items[3]["options"] as Dictionary)["price"]) == 200,
		"BUYMENU should list Seam's four items with Kristal prices")
	_check(String((shop.items[0]["options"] as Dictionary)["description"]).begins_with("Musical food")
		and String((shop.items[2]["options"] as Dictionary)["description"]).begins_with("ARMOR\n")
		and String((shop.items[3]["options"] as Dictionary)["description"]).begins_with("WEAPON\n"),
		"shop options should carry item shop descriptions")
	_check(shop.left_box_visible() and shop.right_box_visible()
		and shop.info_box_visible() and shop.expand_box,
		"BUYMENU should show the left/right boxes and expand the item info box")
	_check(shop.right_text_value().contains("What do") and shop.right_text_value().contains("to buy?"),
		"BUYMENU should show Seam's buy prompt on the right")
	_finish_right(shop)
	_step(shop, 1)
	_step(shop, 35)
	_check(_approx(shop.info_box_height(), Shop.InfoBoxMaxHeight),
		"info box should grow from -8 to 172 px during BUYMENU")
	_check(_approx(shop.shopkeeper_x(), Shop.ScreenWidth * 0.5 - 80.0),
		"shopkeeper should slide 80 px left while the info box is visible")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 5 and not shop.expand_box,
		"Up from the first item should wrap to Exit and collapse the info box")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 1 and shop.expand_box,
		"Down from Exit should wrap back to CD Bagel and expand the info box")

	# Buy the Darkburger (row 2).
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 2, "Down should select Darkburger")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyConfirm and shop.current_selecting_choice == 1,
		"Confirm on an item should enter BUYCONFIRM on Yes")
	_check(shop.right_text_value().is_empty() and shop.info_box_visible()
		and shop.left_box_visible() and shop.right_box_visible() and not shop.large_box_visible(),
		"BUYCONFIRM should clear right text and keep boxes/info visible")
	_tap(shop, UtInput.Up)
	_check(shop.current_selecting_choice == 2,
		"Up/Down in BUYCONFIRM should toggle to No")
	_tap(shop, UtInput.Down)
	_check(shop.current_selecting_choice == 1,
		"Up/Down in BUYCONFIRM should toggle back to Yes")
	var burger_before : int = _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems)
	var locker_before : int = _boot.audio.sfx_count(LOCKER_PATH)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) == burger_before + 1
		and _boot.player.gold == 430,
		"Confirm on Yes should buy the Darkburger, add it to ITEMs and remove $70")
	_check(_boot.audio.sfx_count(LOCKER_PATH) == locker_before + 1,
		"buying should play the locker sound")
	_check(shop.right_text_value().contains("Thanks for") and shop.right_text_value().contains("that."),
		"buying should show the buy feedback text on the right")
	_check(shop.current_selected_item == 2,
		"returning from BUYCONFIRM should keep the item selected")
	_finish_right(shop)
	_check(shop.shopkeeper_emote() == "laugh",
		"buy feedback [emote:laugh] should change the shopkeeper to laugh")
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "laugh"
		and shop.shopkeeper_texture_path().ends_with("laugh_1.png"),
		"laugh emote should remain on frame 1 after typing finishes (onTalkEnd only resets talk)")

	# Refuse a purchase (No) and Cancel.
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Down)
	_check(shop.get_state() == Shop.StateBuyConfirm and shop.current_selecting_choice == 2,
		"BUYCONFIRM should toggle to No")
	var gold_before : int = _boot.player.gold
	var items_before : int = _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu and _boot.player.gold == gold_before
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) == items_before
		and shop.right_text_value().contains("What,"),
		"Confirm on No should refuse the purchase without changing money or items")
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateBuyMenu and _boot.player.gold == gold_before
		and shop.right_text_value().contains("What,"),
		"Cancel in BUYCONFIRM should refuse the purchase")
	_finish_right(shop)
	_step(shop, 1)

	# Too expensive.
	_boot.player.gold = 0
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu and _boot.player.gold == 0
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) == items_before,
		"buying without enough money should not add the item or change money")
	_check(shop.right_text_value().contains("enough") and shop.right_text_value().contains("money."),
		"buying without enough money should show the too-expensive text")
	_finish_right(shop)
	_check(shop.shopkeeper_emote() == "impatient",
		"[emote:impatient] too-expensive text should change the shopkeeper emote")
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "impatient",
		"impatient emote should remain after typing ends")
	_boot.player.gold = 500

	# Cancel -> MAINMENU, play shop_text then return to encounter? MAINMENU uses shop_text.
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateMainMenu
		and shop.current_selected_main_option == 1
		and shop.dialogue_text_value().contains("Take your time")
		and shop.dialogue_text_value().contains("better spent.")
		and shop.right_text_value().is_empty()
		and not shop.info_box_visible() and shop.left_box_visible()
		and shop.right_box_visible() and not shop.large_box_visible(),
		"Cancel in BUYMENU should return to MAINMENU and show the shop text")
	_finish_dialogue(shop)
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateMainMenu, "Cancel should stay in MAINMENU")
	await _close_shop_now(shop)
	_check(player != null and player.moveable_menu,
		"closing the shop should restore overworld movement")
	_check(not _boot.audio.is_bgm_playing(0),
		"closing the shop should stop the lantern shop music")
	_clear_inputs()


func _check_stock_and_overflow() -> void:
	_reset_state()
	var room : MapRoom = await _ensure_fixture_room()
	_check(room != null, "setup: fixture room should load for stock/overflow checks")
	if room == null:
		return
	var shop : Shop = _open_manual()
	if shop == null:
		_check(false, "setup: shop should open for stock/overflow checks")
		return
	_boot.player.gold = 1000
	_tap(shop, UtInput.Confirm)  # Buy
	_check(shop.get_state() == Shop.StateBuyMenu and shop.items.size() == 4,
		"setup: BUYMENU should be open with Seam's four items")
	_check(shop.register_item("glowshard", {
		"stock": 2, "price": 10, "flag": "test_stock_glowshard",
		"name": "Test Shard", "color": Color(1.0, 0.5, 0.25, 1.0),
	}),
		"register_item should accept item options and defaults")
	_check(shop.items.size() == 5
		and String((shop.items[4]["options"] as Dictionary)["name"]) == "Test Shard"
		and int((shop.items[4]["options"] as Dictionary)["price"]) == 10
		and int((shop.items[4]["options"] as Dictionary)["stock"]) == 2
		and String((shop.items[4]["options"] as Dictionary)["flag"]) == "test_stock_glowshard"
		and (shop.items[4]["options"] as Dictionary)["color"] is Color
		and (shop.items[4]["item"] as DarkItemDef).item_id == "glowshard",
		"register_item should apply overrides for name/price/stock/flag/color")
	_check(shop._buy_menu_total() == 6,
		"five items plus Exit should produce six BUYMENU rows")
	for _i : int in 4:
		_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 5 and shop.expand_box,
		"Down should reach the fifth item inside the visible window")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 6 and shop.item_offset == 1 and not shop.expand_box,
		"Down to Exit should scroll the list and collapse the info box")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 1 and shop.item_offset == 0 and shop.expand_box,
		"Down from Exit should wrap to item 1 and reset scroll")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 6 and shop.item_offset == 1 and not shop.expand_box,
		"Up from item 1 should wrap to Exit at the scrolled row")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 5 and shop.item_offset == 1 and shop.expand_box,
		"Up from Exit should select the fifth item")

	# Buy the limited-stock item twice; stock persists to flags.
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Confirm)
	var entry : Dictionary = shop.items[4]
	var entry_options : Dictionary = entry["options"] as Dictionary
	_check(shop.get_state() == Shop.StateBuyMenu
		and int(entry_options["stock"]) == 1
		and OverworldBridge.flag_get(STOCK_FLAG, -1) == 1
		and shop.get_money() == 990,
		"first stock purchase should decrement stock, write the flag and deduct $10")
	_check(shop.right_text_value().contains("Thanks for"), "stock purchase should show buy text")
	_finish_right(shop)
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "laugh", "stock purchase emote should be laugh")
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Confirm)
	_check(int(entry_options["stock"]) == 0
		and OverworldBridge.flag_get(STOCK_FLAG, -1) == 0
		and shop.get_money() == 980,
		"second stock purchase should exhaust stock and persist 0")
	_finish_right(shop)
	_step(shop, 1)
	var gold_at_sold_out : int = shop.get_money()
	var storage_count : int = _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu and shop.get_money() == gold_at_sold_out
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) == storage_count,
		"Confirm on a sold-out row should do nothing")
	# Loading stock from the saved flag should read 0 rather than the default 2.
	shop.replace_item(5, "glowshard", {"stock": 2, "flag": "test_stock_glowshard"})
	_check(int((shop.items[4]["options"] as Dictionary)["stock"]) == 0,
		"replace_item should read existing stock flags instead of resetting to the default")
	shop.items.resize(4)
	shop.current_selected_item = 1
	shop.item_offset = 0
	shop.expand_box = true
	OverworldBridge.flag_erase(STOCK_FLAG)

	# Buy into STORAGE fallback when ITEMs is full.
	_boot.dark_inventory.reset()
	for _i : int in range(DarkInventoryService.ItemCapacity - 4):
		_add_or_fail("darkburger")
	_check(_boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems)
		== DarkInventoryService.ItemCapacity
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageOverflow) == 0,
		"setup: ITEM storage should be filled to capacity for fallback checks")
	_boot.player.gold = 1000
	shop.current_selected_item = 1
	shop.expand_box = true
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyConfirm, "Confirm on full-storage purchase should ask first")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu
		and _boot.player.gold == 900
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) == 12
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageOverflow) == 1
		and _boot.dark_inventory.get_item_at(DarkInventoryService.StorageOverflow, 0) == "cd_bagel",
		"buying with full ITEM storage should fall back to STORAGE")
	_check(shop.right_text_value().contains("be in your") and shop.right_text_value().contains("STORAGE."),
		"buying into STORAGE should show buy_storage_text")
	_finish_right(shop)
	_check(shop.shopkeeper_emote() == "laugh", "storage buy feedback emote should be laugh")

	# Both ITEM and STORAGE full -> buy_no_space_text.
	for _i : int in range(DarkInventoryService.OverflowCapacity - 1):
		_add_or_fail_to(DarkInventoryService.StorageOverflow, "darkburger")
	_check(_boot.dark_inventory.is_storage_full(DarkInventoryService.StorageItems, false)
		and _boot.dark_inventory.is_storage_full(DarkInventoryService.StorageOverflow, false),
		"setup: ITEM and STORAGE should both be full")
	_boot.player.gold = 1000
	shop.current_selected_item = 1
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateBuyMenu and _boot.player.gold == 1000
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageOverflow) == 24,
		"buying with ITEM and STORAGE full should fail without changing money/items")
	_check(shop.right_text_value().contains("carrying") and shop.right_text_value().contains("too much."),
		"buying with no space should show buy_no_space_text")
	_finish_right(shop)
	_check(shop.shopkeeper_emote() == "impatient"
		and shop.shopkeeper_texture_path().ends_with("impatient_1.png"),
		"no-space text should set the impatient emote")
	await _close_shop_now(shop)
	_clear_inputs()


func _add_or_fail(item_id : String) -> bool:
	return _boot.dark_inventory.add_item(item_id)


func _add_or_fail_to(storage_id : String, item_id : String) -> bool:
	return _boot.dark_inventory.add_item_to(storage_id, item_id)


func _check_sell_flow() -> void:
	_reset_state()
	var room : MapRoom = await _ensure_fixture_room()
	_check(room != null, "setup: fixture room should load for selling checks")
	if room == null:
		return
	var inv : DarkInventoryService = _boot.dark_inventory
	var shop : Shop = _open_manual()
	if shop == null:
		_check(false, "setup: shop should open for sell checks")
		return
	_boot.player.gold = 0
	_tap(shop, UtInput.Down)  # Sell
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSellMenu and shop.current_selecting_storage == 1,
		"Confirm on Sell should enter SELLMENU on Sell Items")
	_check(shop.right_text_value().contains("What kind") and shop.right_text_value().contains("you got?"),
		"SELLMENU should show Seam's sell prompt on the right")
	_check(not shop.large_box_visible() and shop.left_box_visible()
		and shop.right_box_visible() and not shop.info_box_visible(),
		"SELLMENU should show the left/right boxes only")
	_finish_right(shop)
	_check(shop.shopkeeper_emote() == "talk", "sell prompt emote should be talk")
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "idle", "talk emote should return to idle after typing")

	# SELLMENU navigation wraps around the four storages plus Return.
	_tap(shop, UtInput.Up)
	_check(shop.current_selecting_storage == 5,
		"Up from the first sell option should wrap to Return")
	_tap(shop, UtInput.Down)
	_check(shop.current_selecting_storage == 1,
		"Down from Return should wrap back to Sell Items")
	for _i : int in 3:
		_tap(shop, UtInput.Down)
	_check(shop.current_selecting_storage == 4,
		"Down should reach Sell Pocket Items")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSellMenu
		and shop.right_text_value().contains("You don't") and shop.right_text_value().contains("anything!"),
		"choosing an empty storage should show sell_no_storage_text and stay in SELLMENU")
	_finish_right(shop)
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "impatient",
		"sell_no_storage_text emote should be impatient")
	for _i : int in 3:
		_tap(shop, UtInput.Up)
	_check(shop.current_selecting_storage == 1,
		"Up should return from Sell Pocket Items to Sell Items")

	# Enter ITEM storage.
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSelling and shop.selected_storage == "items"
		and shop.current_selected_item == 1 and shop.item_offset == 0,
		"Confirm on Sell Items should enter SELLING on the items storage")
	_check(shop.right_text_value().contains("What") and shop.right_text_value().contains("I sell?"),
		"SELLING should show the items storage prompt")
	_check(not shop.large_box_visible() and shop.left_box_visible()
		and shop.right_box_visible() and not shop.info_box_visible(),
		"SELLING should show the left/right boxes only")
	_finish_right(shop)
	_step(shop, 1)

	# SELLING item navigation (sorted storage).
	var initial_items : int = inv.get_storage_count("items")
	_check(initial_items == 4 and inv.get_item_at("items", 0) == "glowshard",
		"setup: default items storage should hold glowshard + three darkburgers")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 1, "Up at the first selling item should stay on item 1")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 2, "Down in SELLING should move to item 2")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 1, "Up in SELLING should move back to item 1")
	for _i : int in 3:
		_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 4, "Down should reach the fourth item")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 4, "Down past the sorted end should clamp to the last item")
	for _i : int in 3:
		_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 1, "Up should return to item 1")

	# SELLCONFIRM: toggle, Cancel, refusal, then actual sale.
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSellConfirm and shop.current_selecting_choice == 1
		and shop.right_text_value().is_empty() and shop.left_box_visible()
		and shop.right_box_visible() and not shop.large_box_visible(),
		"Confirm on a sellable item should enter SELLCONFIRM on Yes")
	_tap(shop, UtInput.Down)
	_check(shop.current_selecting_choice == 2, "SELLCONFIRM Down should switch to No")
	_tap(shop, UtInput.Up)
	_check(shop.current_selecting_choice == 1, "SELLCONFIRM Up should switch back to Yes")
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateSelling and _boot.player.gold == 0
		and inv.get_storage_count("items") == 4
		and shop.right_text_value().contains("No?"),
		"Cancel in SELLCONFIRM should refuse the sale without changing money/items")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSellConfirm, "Confirm should reopen SELLCONFIRM")
	_tap(shop, UtInput.Down)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSelling and _boot.player.gold == 0
		and inv.get_storage_count("items") == 4
		and shop.right_text_value().contains("No?"),
		"Confirm on No should refuse the sale")
	_finish_right(shop)
	_step(shop, 1)
	var locker_before : int = _boot.audio.sfx_count(LOCKER_PATH)
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSelling and _boot.player.gold == 100
		and inv.get_storage_count("items") == 3 and inv.get_item_at("items", 0) == "darkburger",
		"Confirm on Yes should sell glowshard for $100 and remove it from items")
	_check(shop.right_text_value().contains("That's it") and shop.right_text_value().contains("for that."),
		"successful sale should show sell_text on the right")
	_check(_boot.audio.sfx_count(LOCKER_PATH) == locker_before + 1,
		"selling should play the locker sound")
	_finish_right(shop)
	_step(shop, 1)

	# Sell the remaining three Darkburgers -> sell_everything_text.
	for _i : int in 3:
		_tap(shop, UtInput.Confirm)
		_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSellMenu and _boot.player.gold == 205
		and inv.get_storage_count("items") == 0,
		"selling the last item should return to SELLMENU with 205 D$")
	_check(shop.right_text_value().contains("That's it") and shop.right_text_value().contains("for that."),
		"selling the last item should show sell_everything_text")

	# Unsellable key item.
	shop.enter_sell_menu(DarkInventoryService.StorageKeyItems)
	_check(shop.get_state() == Shop.StateSelling
		and shop.selected_storage == DarkInventoryService.StorageKeyItems
		and shop.current_selected_item == 1,
		"enter_sell_menu should accept a non-empty storage such as key_items")
	var gold_before : int = _boot.player.gold
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSelling and _boot.player.gold == gold_before
		and inv.get_storage_count(DarkInventoryService.StorageKeyItems) == 2,
		"Confirm on an unsellable item should not sell it")
	_check(shop.right_text_value().contains("Why would") and shop.right_text_value().contains("this?"),
		"unsellable item should show sell_no_price_text")
	_finish_right(shop)
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "impatient",
		"sell_no_price_text emote should be impatient")
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateSellMenu
		and shop.right_text_value().contains("What kind"),
		"Cancel in SELLING (key items) should return to SELLMENU with sell prompt")

	# Unsorted STORAGE: empty slots give sell_nothing_text.
	inv.add_item_to(DarkInventoryService.StorageOverflow, "glowshard")
	shop.enter_sell_menu(DarkInventoryService.StorageOverflow)
	_check(shop.get_state() == Shop.StateSelling
		and shop.selected_storage == DarkInventoryService.StorageOverflow,
		"enter_sell_menu should open the unsorted STORAGE")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 2, "Down in unsorted STORAGE should move to slot 2")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSelling and _boot.player.gold == gold_before
		and shop.right_text_value().contains("nothing."),
		"Confirm on an empty STORAGE slot should show sell_nothing_text")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 1, "Up should move back to STORAGE slot 1")
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateSelling and _boot.player.gold == gold_before
		and shop.right_text_value().contains("No?"),
		"Cancel in unsorted STORAGE SELLCONFIRM should refuse the sale")
	_finish_right(shop)
	_tap(shop, UtInput.Confirm)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateSellMenu and _boot.player.gold == gold_before + 100
		and inv.get_storage_count(DarkInventoryService.StorageOverflow) == 0
		and shop.right_text_value().contains("That's it"),
		"selling the only STORAGE item should add $100, clear the slot and show sell_everything_text")
	_finish_right(shop)

	# SELLMENU -> Return -> MAINMENU.
	_tap(shop, UtInput.Up)
	_check(shop.current_selecting_storage == 5,
		"Up from the first sell option should select Return")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateMainMenu
		and shop.current_selected_main_option == 2
		and not shop.info_box_visible(),
		"Confirm on Return should return to MAINMENU")
	await _close_shop_now(shop)
	_clear_inputs()


func _check_talk_and_leave() -> void:
	_reset_state()
	var room : MapRoom = await _ensure_fixture_room()
	_check(room != null, "setup: fixture room should load for talk/leave checks")
	if room == null:
		return
	var shop : Shop = _open_manual()
	if shop == null:
		_check(false, "setup: shop should open for talk/leave checks")
		return
	_check(shop.shopkeeper_emote() == "talk",
		"setup: encounter text auto-talk emote should start")
	_finish_dialogue(shop)
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "idle", "setup: shopkeeper should return to idle")

	# TALKMENU.
	_tap(shop, UtInput.Down)
	_tap(shop, UtInput.Down)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateTalkMenu and shop.current_selected_item == 1,
		"Confirm on Talk should enter TALKMENU on the first topic")
	_check(shop.talks.size() == 4
		and String(shop.talks[0]["text"]) == "About yourself"
		and String(shop.talks[1]["text"]) == "Lightners"
		and String(shop.talks[2]["text"]) == "Kingdom"
		and String(shop.talks[3]["text"]) == "We're legendary",
		"TALKMENU should list Seam's four talk topics")
	_check(shop.right_text_value().contains("Don't have") and shop.right_text_value().contains("to do."),
		"TALKMENU should show Seam's talk prompt on the right")
	_check(not shop.large_box_visible() and shop.left_box_visible()
		and shop.right_box_visible() and not shop.info_box_visible(),
		"TALKMENU should show the left/right boxes only")
	_finish_right(shop)
	_step(shop, 1)

	# TALKMENU navigation wraps around four topics + Exit.
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 5,
		"Up from the first talk topic should wrap to Exit")
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 4,
		"Up from Exit should move to the fourth talk topic")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 5,
		"Down from the fourth topic should move to Exit")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 1,
		"Down from Exit should wrap back to the first topic")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_item == 2, "Down should select Lightners")

	# Talk topic -> multi-page DIALOGUE -> returns to TALKMENU preserving selection.
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateDialogue
		and shop._dialogue_pages.size() == 5,
		"Confirm on Lightners should enter a five-page DIALOGUE")
	_check(shop.large_box_visible() and not shop.left_box_visible()
		and not shop.right_box_visible() and not shop.info_box_visible()
		and shop.right_text_value().is_empty(),
		"DIALOGUE should show only the large box")
	_check(shop.dialogue_text_value().contains("Long ago") and shop.dialogue_text_value().contains("Lightners"),
		"Lightners page 1 should show Seam's first dialogue line")
	_finish_dialogue(shop)
	_check(shop.shopkeeper_emote() == "oh"
		and shop.shopkeeper_texture_path().ends_with("/oh.png"),
		"[emote:oh] on dialogue page 1 should switch to the oh image")
	_step(shop, 1)
	_check(shop.shopkeeper_emote() == "oh",
		"oh emote should persist after typing ends")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateDialogue
		and shop.dialogue_text_value().contains("like Gods to us"),
		"Confirm after page 1 should advance to page 2")
	_finish_dialogue(shop)
	_check(shop.shopkeeper_emote() == "talk",
		"page 2 [emote:talk] should change the emote when revealed")
	_step(shop, 1)
	for _page : int in range(3, 6):
		_tap(shop, UtInput.Confirm)
		_check(shop.get_state() == Shop.StateDialogue,
			"Confirm should advance through dialogue pages")
		_finish_dialogue(shop)
		_step(shop, 2)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateTalkMenu
		and shop.get_state_reason() == "DIALOGUE"
		and shop.current_selected_item == 2,
		"finishing the last page should return to TALKMENU preserving the selected topic")
	_check(OverworldBridge.flag_get("shop#seamshop:talk_2", false) == true,
		"choosing a talk topic should set its talk_N flag")
	_finish_right(shop)
	_step(shop, 1)

	# About yourself: Cancel finishes typing; Cancel alone must not advance pages.
	_tap(shop, UtInput.Up)
	_check(shop.current_selected_item == 1, "Up should select About yourself")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateDialogue and shop._dialogue_pages.size() == 5,
		"Confirm on About yourself should start a five-page dialogue")
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateDialogue and shop._dialogue_typer.is_done,
		"Cancel while dialogue text is typing should reveal the page without advancing")
	_check(shop.dialogue_text_value().contains("The name's Seam."),
		"About yourself page 1 should show Seam's name")
	_finish_dialogue(shop)
	_check(shop.dialogue_text_value().contains("Pronounced") and shop.dialogue_text_value().contains("Shawm"),
		"About yourself page 1 should include the pronunciation line")
	for _page : int in range(2, 6):
		_tap(shop, UtInput.Confirm)
		_check(shop.get_state() == Shop.StateDialogue,
			"Confirm should advance About yourself dialogue pages")
		_finish_dialogue(shop)
		_step(shop, 2)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateTalkMenu and shop.current_selected_item == 1,
		"finishing About yourself should return to TALKMENU on topic 1")

	# Talk replacement API.
	shop.register_talk_after("Secret Topic", 4, "secret_talk_flag", true, Shop.COL_YELLOW)
	OverworldBridge.flag_set(TALK_FLAG, true)
	shop.process_replacements()
	_check(shop.talks.size() == 4
		and String(shop.talks[3]["text"]) == "Secret Topic"
		and (shop.talks[3]["color"] as Color) == Shop.COL_YELLOW,
		"register_talk_after / process_replacements should replace a topic and use yellow by default")
	OverworldBridge.flag_erase(TALK_FLAG)

	# Return to MAINMENU, then Exit -> leaving dialogue -> LEAVING fade -> close.
	_tap(shop, UtInput.Cancel)
	_check(shop.get_state() == Shop.StateMainMenu,
		"Cancel in TALKMENU should return to MAINMENU")
	var player : CharPlayer = Char.find_player() as CharPlayer
	_check(player != null and not player.moveable_menu,
		"player should remain locked during the shop")
	_tap(shop, UtInput.Down)
	_check(shop.current_selected_main_option == 4, "Down should select Exit in MAINMENU")
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateDialogue
		and shop._dialogue_return_state == Shop.StateLeaving
		and shop.dialogue_text_value().contains("See you again")
		and shop.dialogue_text_value().contains("Or not")
		and shop.dialogue_text_value().contains("Ha ha ha ha"),
		"Confirm on Exit should start the leaving dialogue returning to LEAVING")
	_check(shop.large_box_visible() and not shop.left_box_visible()
		and not shop.right_box_visible() and shop.right_text_value().is_empty()
		and not shop.fading_out,
		"leaving dialogue should show only the large box and not fade yet")
	_finish_dialogue(shop)
	_tap(shop, UtInput.Confirm)
	_check(shop.get_state() == Shop.StateLeaving and shop.fading_out
		and _approx(shop.fade_alpha, 0.0) and shop._dialogue_typer.visible == false
		and shop.right_text_value().is_empty(),
		"finishing the leaving dialogue should enter LEAVING and start the fade")
	_step(shop, 14)
	_check(not shop._closed and shop.fade_alpha > 0.0 and shop.fade_alpha < 1.0,
		"LEAVING fade should be in progress before ~0.5 s")
	_step(shop, 17)
	_check(shop._closed, "LEAVING fade should close the shop after about 0.5 s")
	await _ticks(3)
	_check(_shop_panel() == null, "closing should free the shop overlay")
	_check(player != null and player.moveable_menu,
		"closing via the leaving fade should restore overworld movement")
	_check(not _boot.audio.is_bgm_playing(0),
		"closing via the leaving fade should stop the lantern music")
	_clear_inputs()


func _check_room_scene() -> void:
	_reset_state()
	var warp_has_shop : bool = false
	for entry : Dictionary in _boot.debug.get_warp_rooms():
		if String(entry.get("path", "")) == ROOM_SHOP:
			warp_has_shop = true
			break
	_check(warp_has_shop and ResourceLoader.exists(ROOM_SHOP),
		"Debug Mode warp rooms should include the existing room_shop scene")
	var scene : MapRoom = await _change_room(ROOM_SHOP)
	_check(scene is ShopRoom, "room_shop.tscn should load ShopRoom instead of the old RoomHost")
	if not (scene is ShopRoom):
		return
	var room : ShopRoom = scene as ShopRoom
	var shop : Shop = _shop_panel()
	_check(shop != null and room.shop == shop and shop is SeamShop and shop.is_open
		and shop.get_state() == Shop.StateMainMenu,
		"ShopRoom should open the Seam shop in MAINMENU")
	if shop == null:
		return
	_check(room.return_scene_path == ROOM_DEMO
		and String(shop.leave_options.get("scene", "")) == ROOM_DEMO
		and bool(shop.leave_options.get("fade", false))
		and _boot.save.current_room_name == "room_shop",
		"ShopRoom should default its leave scene to room_dark_demo with a fade and stamp room_shop")
	_check(shop != null and shop._background_texture != null
		and shop._current_shopkeeper_texture() != null,
		"ShopRoom should load the Seam background and shopkeeper")
	_check(shop != null and _boot.audio.get_bgm(0) == LANTERN_PATH and _boot.audio.is_bgm_playing(0),
		"ShopRoom shop should play lantern music")
	shop.auto_update = false
	shop.leave_immediate()
	for _i : int in range(180):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == ROOM_DEMO:
			break
	_check(current_scene != null and current_scene.scene_file_path == ROOM_DEMO,
		"leaving room_shop should return to room_dark_demo")
	await _ticks(3)
	_check(_shop_panel() == null, "leaving room_shop should free the shop overlay")
	_check(_shop_panel() == null and not _boot.audio.is_bgm_playing(0),
		"leaving room_shop should stop the lantern shop music")
	_clear_inputs()


func _check_music_restore() -> void:
	_reset_state()
	var room : MapRoom = await _ensure_fixture_room()
	_check(room != null, "setup: fixture room should load for music checks")
	if room == null:
		return
	_boot.audio.stop_all_bgm()
	_boot.audio.play_bgm(0, PREV_BGM_PATH, true)
	_check(_boot.audio.get_bgm(0) == PREV_BGM_PATH and _boot.audio.is_bgm_playing(0),
		"setup: previous BGM should be playing before opening the shop")
	var shop : Shop = _open_manual()
	if shop == null:
		_check(false, "setup: shop should open for music checks")
		return
	_check(_boot.audio.get_bgm(0) == LANTERN_PATH and _boot.audio.is_bgm_playing(0)
		and shop._shop_music_started,
		"opening the shop should replace the previous BGM with lantern")
	shop.leave_immediate()
	await _ticks(3)
	_check(_boot.audio.get_bgm(0) == PREV_BGM_PATH and _boot.audio.is_bgm_playing(0),
		"closing an overlay shop with no transition should restore the previous BGM")
	# A scene transition leave option stops the shop music instead of restoring.
	_boot.audio.stop_all_bgm()
	_boot.audio.play_bgm(0, PREV_BGM_PATH, true)
	var shop2 : Shop = _open_manual({"scene": ROOM_DEMO, "fade": false})
	_check(shop2 != null and _boot.audio.get_bgm(0) == LANTERN_PATH,
		"second shop open should play lantern over previous BGM")
	if shop2 != null:
		shop2.leave_options["scene"] = ""
		shop2.leave_options["resume_music"] = false
		shop2.leave_immediate()
		await _ticks(3)
		_check(not _boot.audio.is_bgm_playing(0),
			"closing with resume_music disabled should stop the shop music")
	_boot.audio.stop_all_sounds()
	_clear_inputs()


func _cleanup() -> void:
	_clear_inputs()
	if _boot != null and _boot.world != null and _boot.world.ui_layer != null:
		for child : Node in _boot.world.ui_layer.get_children():
			if child is Shop:
				child.queue_free()
	await _ticks(3)
	_boot.audio.stop_all_sounds()
	_boot.party.reset()
	_boot.dark_inventory.reset()
	_boot.player.gold = 0
	OverworldBridge.flag_erase(STOCK_FLAG)
	OverworldBridge.flag_erase(TALK_FLAG)
	for i : int in range(1, 5):
		OverworldBridge.flag_erase("shop#seamshop:talk_%d" % i)
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(3)
