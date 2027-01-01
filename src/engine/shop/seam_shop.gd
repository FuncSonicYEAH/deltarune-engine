class_name SeamShop
extends Shop
## Deltarune dark-world Seam shop, ported from Kristal's dvls `seamshop.lua`.

var _talk_dialogues : Dictionary = {}


func _init() -> void:
	shop_id = "seamshop"


func _configure_shop() -> void:
	shop_id = "seamshop"
	encounter_text = _tr("shop.seam.encounter", "* Hee hee...{sleep 10}&* Welcome, travellers.")
	shop_text = _tr("shop.seam.main",
		"{emote `talk`}* Take your time...{sleep 10}&* Ain't like it's&  better spent.")
	leaving_text = _tr("shop.seam.leaving",
		"* See you again...{sleep 10}&* Or not.{sleep 10}&* Ha ha ha ha...")
	buy_menu_text = _tr("shop.seam.buy_menu", "{emote `talk`}What do&you like&to buy?")
	buy_confirmation_text = _tr("shop.seam.buy_confirmation", "Buy it for&%s ?")
	buy_refuse_text = _tr("shop.seam.buy_refuse", "What,&not good&enough?")
	buy_text = _tr("shop.seam.buy", "{emote `laugh`}Thanks for&that.")
	buy_storage_text = _tr("shop.seam.buy_storage",
		"{emote `laugh`}Thanks, it'll&be in your&STORAGE.")
	buy_too_expensive_text = _tr("shop.seam.buy_too_expensive",
		"{emote `impatient`}Not&enough&money.")
	buy_no_space_text = _tr("shop.seam.buy_no_space",
		"{emote `impatient`}You're&carrying&too much.")
	sell_no_price_text = _tr("shop.seam.sell_no_price",
		"{emote `impatient`}Why would&You sell&this?")
	sell_menu_text = _tr("shop.seam.sell_menu",
		"{emote `talk`}What kind&of junk&you got?")
	sell_nothing_text = _tr("shop.seam.sell_nothing", "That's&nothing.")
	sell_confirmation_text = _tr("shop.seam.sell_confirmation", "Sell it for&%s ?")
	sell_refuse_text = _tr("shop.seam.sell_refuse", "No?")
	sell_text = _tr("shop.seam.sell", "That's it&for that.")
	sell_no_storage_text = _tr("shop.seam.sell_no_storage",
		"{emote `impatient`}You don't&have&anything!")
	sell_everything_text = _tr("shop.seam.sell_everything", "That's it&for that.")
	talk_text = _tr("shop.seam.talk_menu",
		"{emote `talk`}Don't have&anything&better&to do.")

	var sell_items_text : String = _tr("shop.seam.sell_items_prompt",
		"{emote `talk`}What&should&I sell?")
	var sell_weapons_text : String = _tr("shop.seam.sell_weapons_prompt",
		"{emote `talk`}What&should&I sell?")
	var sell_armors_text : String = _tr("shop.seam.sell_armors_prompt",
		"{emote `talk`}What&should&I sell?")
	var sell_storage_text : String = _tr("shop.seam.sell_storage_prompt",
		"{emote `talk`}What&should&I sell?")
	sell_options_text[DarkInventoryService.StorageItems] = sell_items_text
	sell_options_text[DarkInventoryService.StorageWeapons] = sell_weapons_text
	sell_options_text[DarkInventoryService.StorageArmors] = sell_armors_text
	sell_options_text[DarkInventoryService.StorageOverflow] = sell_storage_text
	sell_options_text["item"] = sell_items_text
	sell_options_text["weapon"] = sell_weapons_text
	sell_options_text["armor"] = sell_armors_text
	sell_options_text["pocket"] = sell_storage_text

	register_item("cd_bagel")
	register_item("darkburger")
	register_item("amber_card")
	register_item("spookysword")

	_talk_dialogues.clear()
	var talk_about : String = _tr("shop.seam.talk_about", "About yourself")
	var talk_lightners : String = _tr("shop.seam.talk_lightners", "Lightners")
	var talk_kingdom : String = _tr("shop.seam.talk_kingdom", "Kingdom")
	var talk_legendary : String = _tr("shop.seam.talk_legendary", "We're legendary")
	register_talk(talk_about)
	register_talk(talk_lightners)
	register_talk(talk_kingdom)
	register_talk(talk_legendary)
	_talk_dialogues[talk_about] = _pages("shop.seam.about", 5)
	_talk_dialogues[talk_lightners] = _pages("shop.seam.lightners", 5)
	_talk_dialogues[talk_kingdom] = _pages("shop.seam.kingdom", 5)
	_talk_dialogues[talk_legendary] = _pages("shop.seam.legendary", 3)

	shopkeeper_actor = "shopkeepers/seam"
	shopkeeper_sprite_offset = Vector2(-24.0, 12.0)
	shopkeeper_slide = true
	background = "ui/shop/bg_seam"
	shop_music = "lantern"


func _pages(prefix : String, count : int) -> Array[String]:
	var pages : Array[String] = []
	for i : int in range(1, count + 1):
		pages.append(_tr("%s.%d" % [prefix, i], "*"))
	return pages


func start_talk(talk : String) -> void:
	# Reference Shop.startTalk resolves localized talk keys back to the registered labels.
	var pages : Variant = _talk_dialogues.get(talk, null)
	if pages == null:
		for key : String in _talk_dialogues.keys():
			if _tr("shop.seam.talk_" + key.to_lower().replace(" ", "_"), key) == talk:
				pages = _talk_dialogues[key]
				break
	if pages is Array:
		start_dialogue(pages as Array[String])
