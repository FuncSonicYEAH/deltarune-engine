class_name DarkMenuModel
extends RefCounted
## View data for the Deltarune dark world pause menu (recreated from Kristal's DarkMenu).
##
## Party stats, equipment and the ITEM / KEY lists are backed by the independent
## [DarkInventoryService] (`GameBootstrap.dark_inventory`), which is completely separate from the
## light-world `ItemService` inventories. Display text is resolved from the locale string tables
## (party names/titles, spell names/descriptions, dark item data and CONFIG labels).

const SPELL_COST_PERCENT : Dictionary = {
	"act": 0,
	"rude_buster": 50,
	"pacify": 16,
	"heal_prayer": 32,
	"ice_shock": 32,
}

## Non-text view data for each party member (Kristal chapter 1 data/party/*.lua).
const PARTY_DISPLAY : Dictionary = {
	"kris": {
		"icon_dir": "kris",
		"head_icon": "party/kris/icon/head.png",
		"menu_icon": "party/kris/head.png",
		"name_sprite": "party/kris/name.png",
		"color": Color(0.0, 1.0, 1.0),
		"soul_color": Color(1.0, 0.0, 0.0),
		"weapon_icon": "ui/menu/equip/sword.png",
		"spell_ids": ["act"],
	},
	"susie": {
		"icon_dir": "susie",
		"head_icon": "party/susie/icon/head.png",
		"menu_icon": "party/susie/head.png",
		"name_sprite": "party/susie/name.png",
		"color": Color(1.0, 0.0, 1.0),
		"soul_color": Color(1.0, 0.0, 0.0),
		"weapon_icon": "ui/menu/equip/axe.png",
		"spell_ids": ["rude_buster"],
	},
	"ralsei": {
		"icon_dir": "ralsei",
		"head_icon": "party/ralsei/icon/head.png",
		# Default non-chapter-1 Ralsei uses head.png; chapter 1 uses head_ch1.png (see _member_for).
		"menu_icon": "party/ralsei/head.png",
		"name_sprite": "party/ralsei/name.png",
		"color": Color(0.0, 1.0, 0.0),
		"soul_color": Color(1.0, 0.0, 0.0),
		"weapon_icon": "ui/menu/equip/scarf.png",
		"spell_ids": ["pacify", "heal_prayer"],
	},
	"noelle": {
		"icon_dir": "noelle",
		"head_icon": "party/noelle/icon/head.png",
		"menu_icon": "party/noelle/head.png",
		"name_sprite": "party/noelle/name.png",
		"color": Color(1.0, 1.0, 0.0),
		"soul_color": Color(1.0, 0.0, 0.0),
		"weapon_icon": "ui/menu/equip/ring.png",
		"spell_ids": [],
	},
	"frisk": {
		"icon_dir": "frisk",
		"head_icon": "party/frisk/icon/head.png",
		"menu_icon": "party/frisk/head.png",
		"name_sprite": "party/frisk/name.png",
		"color": Color(1.0, 1.0, 1.0),
		"soul_color": Color(1.0, 0.0, 0.0),
		"weapon_icon": "ui/menu/equip/sword.png",
		"spell_ids": [],
	},
}


## Localized spell view data (fresh dictionary so callers can mutate freely).
static func get_spell_definition(spell_id : String) -> Dictionary:
	var cost_percent : int = int(SPELL_COST_PERCENT.get(spell_id, 0))
	return {
		"id": spell_id,
		"name": LangService.translate("battle.spell." + spell_id + ".name"),
		"cost": "%d%%" % cost_percent,
		"description": LangService.translate("battle.spell." + spell_id + ".description"),
		"effect": LangService.translate("battle.spell." + spell_id + ".effect"),
	}


static func get_currency_short() -> String:
	return LangService.translate("ui.dark.currency", "D$")


## Party members in PartyService roster order, as view dictionaries.
static func build_party(boot : GameBootstrap) -> Array[Dictionary]:
	var members : Array[Dictionary] = []
	if boot == null or boot.party == null:
		return members
	for actor_id : StringName in boot.party.get_party_ids():
		members.append(_member_for(actor_id, members.size(), boot))
	return members


static func _member_for(actor_id : StringName, index : int, boot : GameBootstrap = null) -> Dictionary:
	var base_id : String = DarkInventoryService.base_id_for_actor(actor_id)
	var display : Dictionary = PARTY_DISPLAY.get(base_id, {}) as Dictionary
	var base_stats : Dictionary = DarkInventoryService.BaseStats.get(base_id, {}) as Dictionary
	var display_name : String = LangService.translate("ui.party." + base_id + ".name")
	var title : String = LangService.translate("ui.party." + base_id + ".title")
	if display_name.is_empty():
		var actor_def : OverworldActorDef = OverworldActors.get_def(actor_id)
		display_name = actor_def.display_name if actor_def != null else base_id.capitalize()
		title = LangService.translate("ui.party.fallback.title")
	if base_stats.is_empty():
		base_stats = {"health": 100, "attack": 10, "defense": 2, "magic": 0}
		display_name = display_name if not display_name.is_empty() \
			else LangService.translate("ui.party.fallback.name")
		title = title if not title.is_empty() else LangService.translate("ui.party.fallback.title")

	var stats : Dictionary = base_stats.duplicate(true)
	var hp : int = int(base_stats.get("health", 100))
	var hp_max : int = hp
	var weapon_id : String = ""
	var armor_ids : Array[String] = ["", ""]
	var weapon_name : String = ""
	var armor_names : Array[String] = ["", ""]
	var weapon_item_icon : String = ""
	var armor_item_icons : Array[String] = ["", ""]
	var abilities : Array[Dictionary] = []

	var service : DarkInventoryService = boot.dark_inventory if boot != null else null
	if service != null:
		var equipment : Dictionary = service.get_equipment(base_id)
		weapon_id = String(equipment.get("weapon", ""))
		var service_armor : Array = equipment.get("armor", []) as Array
		for armor_index : int in range(2):
			armor_ids[armor_index] = String(service_armor[armor_index]) if armor_index < service_armor.size() else ""
		stats = service.get_stats(base_id)
		hp_max = int(stats.get("health", hp))
		hp = service.get_party_hp(base_id)
		var weapon_def : DarkItemDef = service.get_item(weapon_id)
		if weapon_def != null:
			weapon_name = weapon_def.get_name()
			weapon_item_icon = weapon_def.get_equip_icon()
			if weapon_def.has_bonus_name():
				abilities.append({
					"name": weapon_def.get_bonus_name(),
					"icon": weapon_def.bonus_icon,
				})
		for armor_index : int in range(2):
			var armor_def : DarkItemDef = service.get_item(armor_ids[armor_index])
			if armor_def == null:
				continue
			armor_names[armor_index] = armor_def.get_name()
			armor_item_icons[armor_index] = armor_def.get_equip_icon()
			if armor_def.has_bonus_name() and abilities.size() < 3:
				abilities.append({
					"name": armor_def.get_bonus_name(),
					"icon": armor_def.bonus_icon,
				})
	else:
		# Fallback when called without a live dark inventory service (view-only tools).
		weapon_name = _fallback_weapon_name(base_id)
		armor_ids = ["amber_card", "amber_card"]
		armor_names = [
			DarkInventoryService.item_name_from_locale("amber_card"),
			DarkInventoryService.item_name_from_locale("amber_card"),
		]

	var spells : Array[Dictionary] = []
	for spell_id_value : Variant in (display.get("spell_ids", []) as Array):
		spells.append(get_spell_definition(String(spell_id_value)))

	var menu_icon : String = String(display.get("menu_icon", ""))
	if actor_id == OverworldActors.RALSEI_DARK_CH1:
		# Kristal ralsei.lua uses head_ch1.png only for ralseiStyle == 1.
		menu_icon = "party/ralsei/head_ch1.png"

	var display_color : Color = display.get("color", Color.WHITE) as Color
	var soul_color : Color = display.get("soul_color", Color(1.0, 0.0, 0.0)) as Color
	return {
		"id": actor_id,
		"base_id": base_id,
		"index": index,
		"name": display_name,
		"title": title,
		"icon_dir": String(display.get("icon_dir", "")),
		"head_icon": String(display.get("head_icon", "")),
		"menu_icon": menu_icon,
		"name_sprite": String(display.get("name_sprite", "")),
		"color": display_color,
		"soul_color": soul_color,
		"hp": hp,
		"hp_max": hp_max,
		"level": 1,
		"attack": int(stats.get("attack", 0)),
		"defense": int(stats.get("defense", 0)),
		"magic": int(stats.get("magic", 0)),
		"weapon": weapon_name,
		"weapon_id": weapon_id,
		"weapon_icon": String(display.get("weapon_icon", "")),
		"weapon_item_icon": weapon_item_icon,
		"armor": armor_names,
		"armor_ids": armor_ids,
		"armor_icons": ["ui/menu/equip/armor_1.png", "ui/menu/equip/armor_2.png"],
		"armor_item_icons": armor_item_icons,
		"abilities": abilities,
		"spells": spells,
	}


static func _fallback_weapon_name(base_id : String) -> String:
	match base_id:
		"kris":
			return DarkInventoryService.item_name_from_locale("wood_blade")
		"susie":
			return DarkInventoryService.item_name_from_locale("mane_ax")
		"ralsei":
			return DarkInventoryService.item_name_from_locale("red_scarf")
		_:
			return ""


## Dark-world money (D$), read from the live player record.
static func get_money(boot : GameBootstrap) -> int:
	if boot != null and boot.player != null:
		return boot.player.gold
	return 0


## Raw item ids shown on the ITEM submenu tab: 0 USE and 1 TOSS show the dark `items` storage,
## 2 KEY shows dark `key_items`. The light-world ItemService inventories are never consulted.
static func get_item_ids(boot : GameBootstrap, tab : int) -> Array[String]:
	var ids : Array[String] = []
	if boot == null or boot.dark_inventory == null:
		return ids
	var storage_id : String = DarkInventoryService.StorageKeyItems if tab == 2 else DarkInventoryService.StorageItems
	var storage : DarkInventoryStorage = boot.dark_inventory.get_storage(storage_id)
	if storage == null:
		return ids
	for item_id : String in storage.get_items():
		if not item_id.is_empty():
			ids.append(item_id)
	return ids


static func get_item_name(boot : GameBootstrap, item_id : String) -> String:
	if boot == null or boot.dark_inventory == null:
		return item_id
	return boot.dark_inventory.get_name_or_fallback(item_id)


static func get_item_description(boot : GameBootstrap, item_id : String) -> String:
	if boot == null or boot.dark_inventory == null:
		return ""
	return boot.dark_inventory.get_item_description(item_id)


static func get_item(boot : GameBootstrap, item_id : String) -> DarkItemDef:
	if boot == null or boot.dark_inventory == null:
		return null
	return boot.dark_inventory.get_item(item_id)


## Config submenu rows. The global SettingsService backs every value (master volume, VFX,
## fullscreen, auto-run, keybinds); Return to Title/Back are handled by the menu screens.
## [param main_menu] labels the last row "Exit" for the main-menu SETTINGS overlay.
static func build_config_options(boot : GameBootstrap, main_menu : bool = false) -> Array[Dictionary]:
	var settings : SettingsService = boot.settings if boot != null else null
	var volume_percent : int = settings.get_master_volume_percent() if settings != null else 100
	var simplify_vfx : bool = settings.simplify_vfx if settings != null else false
	var fullscreen : bool = settings.fullscreen if settings != null else false
	var auto_run : bool = false
	if settings != null:
		auto_run = settings.auto_run
	else:
		var player : Char = Char.find_player()
		if player is CharPlayer:
			auto_run = (player as CharPlayer).auto_run
	var on_text : String = LangService.translate("ui.dark.config.on")
	var off_text : String = LangService.translate("ui.dark.config.off")
	return [
		{"id": "volume", "name": LangService.translate("ui.dark.config.volume"),
			"value": str(volume_percent) + "%"},
		{"id": "controls", "name": LangService.translate("ui.dark.config.controls"), "value": ""},
		{"id": "vfx", "name": LangService.translate("ui.dark.config.vfx"),
			"value": on_text if simplify_vfx else off_text},
		{"id": "fullscreen", "name": LangService.translate("ui.dark.config.fullscreen"),
			"value": on_text if fullscreen else off_text},
		{"id": "autorun", "name": LangService.translate("ui.dark.config.autorun"),
			"value": on_text if auto_run else off_text},
		{"id": "title", "name": LangService.translate("ui.dark.config.title"), "value": ""},
		{"id": "back",
			"name": LangService.translate("ui.dark.config.exit" if main_menu else "ui.dark.config.back"),
			"value": ""},
	]
