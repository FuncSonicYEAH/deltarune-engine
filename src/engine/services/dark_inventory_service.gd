class_name DarkInventoryService
extends GameService
## Independent Deltarune dark-world inventory, equipment and party item-state service.
##
## Port of Kristal's `DarkInventory` (game/common/darkinventory.lua), dark item data files
## (`data/items/{items,key,weapons,armors}/*.lua`) and the party-equipment side used by
## `DarkItemMenu` / `DarkEquipMenu`. It deliberately shares nothing with the GML-ported light-world
## inventory in [ItemService]: different registry, different storage containers, different save
## unit, and item use/equipment changes never mirror into `items` / `phones`.

## Inventory storage ids (Kristal DarkInventory:clear()).
const StorageItems : String = "items"
const StorageKeyItems : String = "key_items"
const StorageWeapons : String = "weapons"
const StorageArmors : String = "armors"
const StorageOverflow : String = "storage"
const StorageIds : Array[String] = [
	StorageItems, StorageKeyItems, StorageWeapons, StorageArmors, StorageOverflow,
]

## Kristal dark inventory storage: items / key items hold 12 entries, equipment storages hold
## 12 slots, and the unsorted `storage` overflow holds 24 slots (Kristal chapter 2/3 default
## `storageSlots`), enabling the save-menu Storage swap screen.
const ItemCapacity : int = 12
const KeyItemCapacity : int = 12
const EquipCapacity : int = 12
const OverflowCapacity : int = 24

## Kristal bundled dvls `mod.json` darkInventory defaults.
const DefaultItemStorage : Array[String] = [
	"glowshard", "darkburger", "darkburger", "darkburger",
]
const DefaultKeyItemStorage : Array[String] = [
	"cell_phone", "shadowcrystal",
]
const DefaultEquipment : Dictionary = {
	"kris": {"weapon": "wood_blade", "armor": ["amber_card", "amber_card"]},
	"susie": {"weapon": "mane_ax", "armor": ["amber_card", "amber_card"]},
	"ralsei": {"weapon": "red_scarf", "armor": ["amber_card", "amber_card"]},
}

## Kristal chapter 1 `data/party/*.lua` base stats (`partyStats = 1`).
const BaseStats : Dictionary = {
	"kris": {"health": 90, "attack": 10, "defense": 2, "magic": 0},
	"susie": {"health": 110, "attack": 14, "defense": 2, "magic": 1},
	"ralsei": {"health": 70, "attack": 8, "defense": 2, "magic": 7},
	"noelle": {"health": 90, "attack": 3, "defense": 1, "magic": 11},
	"frisk": {"health": 20, "attack": 10, "defense": 2, "magic": 0},
}
const DefaultPartyOrder : Array[String] = ["kris", "susie", "ralsei"]

## Optional seam used as a fallback when there is no running GameBootstrap (tests / tools).
## Callable returning an Array of actor ids (String / StringName) or a PartyService.
var party_order_provider : Callable = Callable()

var item_registry : RegisterManager = null

var _storages : Dictionary = {}  # String -> DarkInventoryStorage
var _equipment : Dictionary = {}  # base id -> {weapon: String, armor: [String, String]}
var _party_hp : Dictionary = {}  # base id -> int
var _flags : Dictionary = {}  # String -> Variant (item-specific flags, e.g. shadowcrystal.used_none)


func _init() -> void:
	item_registry = RegisterManager.new()
	_register_default_items()


func init() -> void:
	if item_registry == null:
		item_registry = RegisterManager.new()
		_register_default_items()
	reset()


## Rebuilds the default dark-world inventory, equipment and party HP (New Game / load fallback).
func reset() -> void:
	_build_storages()
	_flags.clear()
	for item_id : String in DefaultItemStorage:
		_add_to_storage(StorageItems, item_id)
	for item_id : String in DefaultKeyItemStorage:
		_add_to_storage(StorageKeyItems, item_id)
	_equipment.clear()
	for base_id : String in DefaultEquipment.keys():
		var source : Dictionary = DefaultEquipment[base_id] as Dictionary
		_equipment[base_id] = {
			"weapon": String(source.get("weapon", "")),
			"armor": _copy_string_array(source.get("armor", []) as Array),
		}
	_party_hp.clear()
	for base_id : String in BaseStats.keys():
		_party_hp[base_id] = int((BaseStats[base_id] as Dictionary).get("health", 0))


func _build_storages() -> void:
	_storages.clear()
	_storages[StorageItems] = DarkInventoryStorage.new(
		StorageItems, ItemCapacity, true, LangService.translate("dark.storage.items"), StorageOverflow)
	_storages[StorageKeyItems] = DarkInventoryStorage.new(
		StorageKeyItems, KeyItemCapacity, true, LangService.translate("dark.storage.key_items"), "")
	_storages[StorageWeapons] = DarkInventoryStorage.new(
		StorageWeapons, EquipCapacity, false, LangService.translate("dark.storage.weapons"), "")
	_storages[StorageArmors] = DarkInventoryStorage.new(
		StorageArmors, EquipCapacity, false, LangService.translate("dark.storage.armors"), "")
	_storages[StorageOverflow] = DarkInventoryStorage.new(
		StorageOverflow, OverflowCapacity, false, LangService.translate("dark.storage.storage"), "")


static func _copy_string_array(source : Array) -> Array[String]:
	var result : Array[String] = []
	for value : Variant in source:
		result.append(str(value))
	return result


# ---------------------------------------------------------------------------------------
# Item registry
# ---------------------------------------------------------------------------------------

func get_type_manager() -> RegisterManager:
	if item_registry == null:
		item_registry = RegisterManager.new()
	return item_registry


## Registers one dark item definition under [param item_id].
func register_item(item_id : String, item_def : DarkItemDef) -> bool:
	if item_def == null:
		return false
	if item_def.item_id.is_empty():
		item_def.item_id = item_id
	return get_type_manager().register(item_id, item_def)


func register_item_data(item_id : String, data : Dictionary) -> bool:
	return register_item(item_id, DarkItemDef.new(item_id, data))


func get_item(item_id : String) -> DarkItemDef:
	if item_id.is_empty():
		return null
	return get_type_manager().get_or_undefined(item_id) as DarkItemDef


func has_item_type(item_id : String) -> bool:
	return get_item(item_id) != null


func get_item_ids_registered() -> Array[String]:
	return get_type_manager().get_ids()


func get_name_or_fallback(item_id : String) -> String:
	if item_id.is_empty():
		return "!EMPTY!"
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return "!UNDEFINED!"
	return item_def.get_name()


func get_item_name(item_id : String) -> String:
	var item_def : DarkItemDef = get_item(item_id)
	return item_def.get_name() if item_def != null else get_name_or_fallback(item_id)


## Localized item name from the dark item registry; used by static menu fallbacks.
static func item_name_from_locale(item_id : String) -> String:
	return LangService.translate("dark.item." + item_id + ".name", item_id)


func get_item_description(item_id : String) -> String:
	var item_def : DarkItemDef = get_item(item_id)
	return item_def.get_description() if item_def != null else ""


func get_item_battle_description(item_id : String) -> String:
	var item_def : DarkItemDef = get_item(item_id)
	return item_def.get_battle_description() if item_def != null else ""


func _valid_id_set() -> Dictionary:
	var valid : Dictionary = {}
	for item_id : String in get_type_manager().get_ids():
		valid[item_id] = true
	return valid


func _register_default_items() -> void:
	# Consumables (data/items/items/*.lua).
	register_item_data("cd_bagel", {
		"name_key": "dark.item.cd_bagel.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.cd_bagel.effect",
		"description_key": "dark.item.cd_bagel.description",
		"heal_amount": 80,
		"target": DarkItemDef.TARGET_ALLY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 100,
		"behavior": DarkItemDef.BEHAVIOR_HEAL,
		"shop_no_type": true,
		"reactions": {},
	})
	register_item_data("darkburger", {
		"name_key": "dark.item.darkburger.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.darkburger.effect",
		"description_key": "dark.item.darkburger.description",
		"heal_amount": 70,
		"world_heal_amounts": {"noelle": 20},
		"target": DarkItemDef.TARGET_ALLY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 70,
		"behavior": DarkItemDef.BEHAVIOR_HEAL,
		"reactions": {"susie": "dark.item.darkburger.reaction.susie", "ralsei": "dark.item.darkburger.reaction.ralsei", "noelle": "dark.item.darkburger.reaction.noelle"},
	})
	register_item_data("dark_candy", {
		"name_key": "dark.item.dark_candy.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.dark_candy.effect",
		"description_key": "dark.item.dark_candy.description",
		"heal_amount": 40,
		"target": DarkItemDef.TARGET_ALLY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 25,
		"behavior": DarkItemDef.BEHAVIOR_HEAL,
		"reactions": {"susie": "dark.item.dark_candy.reaction.susie", "ralsei": {"ralsei": "dark.item.dark_candy.reaction.ralsei.ralsei", "susie": "dark.item.dark_candy.reaction.ralsei.susie"}, "noelle": "dark.item.dark_candy.reaction.noelle"},
	})
	register_item_data("glowshard", {
		"name_key": "dark.item.glowshard.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.glowshard.effect",
		"description_key": "dark.item.glowshard.description",
		"target": DarkItemDef.TARGET_NONE,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 200,
		"behavior": DarkItemDef.BEHAVIOR_GLOWSHARD,
		"reactions": {},
	})
	register_item_data("revivebrite", {
		"name_key": "dark.item.revivebrite.name",
		"use_name_key": "dark.item.revivebrite.use_name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.revivebrite.effect",
		"description_key": "dark.item.revivebrite.description",
		"target": DarkItemDef.TARGET_PARTY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 4000,
		"behavior": DarkItemDef.BEHAVIOR_REVIVE,
		"reactions": {"susie": "dark.item.revivebrite.reaction.susie", "ralsei": "dark.item.revivebrite.reaction.ralsei", "noelle": "dark.item.revivebrite.reaction.noelle"},
	})
	register_item_data("revivedust", {
		"name_key": "dark.item.revivedust.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.revivedust.effect",
		"description_key": "dark.item.revivedust.description",
		"target": DarkItemDef.TARGET_PARTY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 100,
		"behavior": DarkItemDef.BEHAVIOR_REVIVE,
		"reactions": {"susie": "dark.item.revivedust.reaction.susie", "ralsei": "dark.item.revivedust.reaction.ralsei", "noelle": "dark.item.revivedust.reaction.noelle"},
	})
	register_item_data("tensionbit", {
		"name_key": "dark.item.tensionbit.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.tensionbit.effect",
		"description_key": "dark.item.tensionbit.description",
		"tp_amount": 32,
		"target": DarkItemDef.TARGET_PARTY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 100,
		"behavior": DarkItemDef.BEHAVIOR_TENSION,
		"reactions": {},
	})
	register_item_data("tensiongem", {
		"name_key": "dark.item.tensiongem.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.tensiongem.effect",
		"description_key": "dark.item.tensiongem.description",
		"tp_amount": 50,
		"target": DarkItemDef.TARGET_PARTY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 300,
		"behavior": DarkItemDef.BEHAVIOR_TENSION,
		"reactions": {},
	})
	register_item_data("tensionmax", {
		"name_key": "dark.item.tensionmax.name",
		"type": DarkItemDef.TYPE_ITEM,
		"effect_key": "dark.item.tensionmax.effect",
		"description_key": "dark.item.tensionmax.description",
		"tp_amount": 100,
		"target": DarkItemDef.TARGET_PARTY,
		"usable_in": DarkItemDef.USE_ALL,
		"price": 1000,
		"behavior": DarkItemDef.BEHAVIOR_TENSION,
		"reactions": {},
	})

	# Key items (data/items/key/*.lua).
	register_item_data("cell_phone", {
		"name_key": "dark.item.cell_phone.name",
		"type": DarkItemDef.TYPE_KEY,
		"description_key": "dark.item.cell_phone.description",
		"target": DarkItemDef.TARGET_NONE,
		"usable_in": DarkItemDef.USE_WORLD,
		"can_sell": false,
		"behavior": DarkItemDef.BEHAVIOR_CELL_PHONE,
		"use_sound": "snd_phone_call",
		"reactions": {},
	})
	register_item_data("shadowcrystal", {
		"name_key": "dark.item.shadowcrystal.name",
		"type": DarkItemDef.TYPE_KEY,
		"description_key": "dark.item.shadowcrystal.description",
		"target": DarkItemDef.TARGET_NONE,
		"usable_in": DarkItemDef.USE_WORLD,
		"can_sell": false,
		"behavior": DarkItemDef.BEHAVIOR_SHADOW_CRYSTAL,
		"reactions": {},
	})

	# Weapons (data/items/weapons/*.lua).
	register_item_data("wood_blade", {
		"name_key": "dark.item.wood_blade.name",
		"type": DarkItemDef.TYPE_WEAPON,
		"icon": "ui/menu/icon/sword.png",
		"description_key": "dark.item.wood_blade.description",
		"price": 60,
		"bonuses": {"attack": 0},
		"can_equip": {"kris": true},
		"reactions": {"susie": "dark.item.wood_blade.reaction.susie", "ralsei": "dark.item.wood_blade.reaction.ralsei", "noelle": "dark.item.wood_blade.reaction.noelle"},
	})
	register_item_data("mane_ax", {
		"name_key": "dark.item.mane_ax.name",
		"type": DarkItemDef.TYPE_WEAPON,
		"icon": "ui/menu/icon/axe.png",
		"description_key": "dark.item.mane_ax.description",
		"price": 80,
		"bonuses": {"attack": 0},
		"can_equip": {"susie": true},
		"reactions": {"susie": "dark.item.mane_ax.reaction.susie", "ralsei": "dark.item.mane_ax.reaction.ralsei", "noelle": "dark.item.mane_ax.reaction.noelle"},
	})
	register_item_data("red_scarf", {
		"name_key": "dark.item.red_scarf.name",
		"type": DarkItemDef.TYPE_WEAPON,
		"icon": "ui/menu/icon/scarf.png",
		"description_key": "dark.item.red_scarf.description",
		"price": 100,
		"bonuses": {"attack": 0},
		"can_equip": {"ralsei": true},
		"reactions": {"susie": "dark.item.red_scarf.reaction.susie", "ralsei": "dark.item.red_scarf.reaction.ralsei", "noelle": "dark.item.red_scarf.reaction.noelle"},
	})
	register_item_data("spookysword", {
		"name_key": "dark.item.spookysword.name",
		"type": DarkItemDef.TYPE_WEAPON,
		"icon": "ui/menu/icon/sword.png",
		"description_key": "dark.item.spookysword.description",
		"price": 200,
		"bonuses": {"attack": 2},
		"bonus_name_key": "dark.item.spookysword.bonus_name",
		"bonus_icon": "ui/menu/icon/up.png",
		"can_equip": {"kris": true},
		"reactions": {"susie": "dark.item.spookysword.reaction.susie", "ralsei": "dark.item.spookysword.reaction.ralsei", "noelle": "dark.item.spookysword.reaction.noelle"},
	})
	register_item_data("ragger", {
		"name_key": "dark.item.ragger.name",
		"type": DarkItemDef.TYPE_WEAPON,
		"icon": "ui/menu/icon/scarf.png",
		"description_key": "dark.item.ragger.description",
		"price": 200,
		"bonuses": {"attack": 2},
		"can_equip": {"ralsei": true},
		"reactions": {"susie": "dark.item.ragger.reaction.susie", "ralsei": "dark.item.ragger.reaction.ralsei", "noelle": "dark.item.ragger.reaction.noelle"},
	})
	register_item_data("daintyscarf", {
		"name_key": "dark.item.daintyscarf.name",
		"type": DarkItemDef.TYPE_WEAPON,
		"icon": "ui/menu/icon/scarf.png",
		"description_key": "dark.item.daintyscarf.description",
		"price": 200,
		"bonuses": {"magic": 2},
		"bonus_name_key": "dark.item.daintyscarf.bonus_name",
		"bonus_icon": "ui/menu/icon/up.png",
		"can_equip": {"ralsei": true},
		"reactions": {"susie": "dark.item.daintyscarf.reaction.susie", "ralsei": "dark.item.daintyscarf.reaction.ralsei", "noelle": "dark.item.daintyscarf.reaction.noelle"},
	})

	# Armors (data/items/armors/*.lua).
	register_item_data("amber_card", {
		"name_key": "dark.item.amber_card.name",
		"type": DarkItemDef.TYPE_ARMOR,
		"icon": "ui/menu/icon/armor.png",
		"description_key": "dark.item.amber_card.description",
		"price": 100,
		"bonuses": {"defense": 1},
		"can_equip": {},
		"reactions": {"susie": "dark.item.amber_card.reaction.susie", "ralsei": "dark.item.amber_card.reaction.ralsei", "noelle": "dark.item.amber_card.reaction.noelle"},
	})
	register_item_data("silver_card", {
		"name_key": "dark.item.silver_card.name",
		"type": DarkItemDef.TYPE_ARMOR,
		"icon": "ui/menu/icon/armor.png",
		"description_key": "dark.item.silver_card.description",
		"price": 200,
		"bonuses": {"defense": 2},
		"bonus_name_key": "dark.item.silver_card.bonus_name",
		"bonus_icon": "ui/menu/icon/up.png",
		"can_equip": {},
		"reactions": {"susie": "dark.item.silver_card.reaction.susie", "ralsei": "dark.item.silver_card.reaction.ralsei", "noelle": "dark.item.silver_card.reaction.noelle"},
	})
	register_item_data("white_ribbon", {
		"name_key": "dark.item.white_ribbon.name",
		"type": DarkItemDef.TYPE_ARMOR,
		"icon": "ui/menu/icon/armor.png",
		"description_key": "dark.item.white_ribbon.description",
		"price": 90,
		"bonuses": {"defense": 2},
		"bonus_name_key": "dark.item.white_ribbon.bonus_name",
		"bonus_icon": "ui/menu/icon/up.png",
		"can_equip": {},
		"reactions": {"susie": "dark.item.white_ribbon.reaction.susie", "ralsei": "dark.item.white_ribbon.reaction.ralsei", "noelle": "dark.item.white_ribbon.reaction.noelle"},
	})
	register_item_data("redribbon", {
		"name_key": "dark.item.redribbon.name",
		"type": DarkItemDef.TYPE_ARMOR,
		"icon": "ui/menu/icon/armor.png",
		"description_key": "dark.item.redribbon.description",
		"price": 555,
		"bonuses": {"defense": 4, "magic": 1},
		"can_equip": {},
		"reactions": {"susie": "dark.item.redribbon.reaction.susie", "ralsei": "dark.item.redribbon.reaction.ralsei", "noelle": "dark.item.redribbon.reaction.noelle"},
	})
	register_item_data("glowwrist", {
		"name_key": "dark.item.glowwrist.name",
		"type": DarkItemDef.TYPE_ARMOR,
		"icon": "ui/menu/icon/armor.png",
		"description_key": "dark.item.glowwrist.description",
		"price": 200,
		"bonuses": {"defense": 2},
		"can_equip": {},
		"reactions": {"susie": "dark.item.glowwrist.reaction.susie", "ralsei": "dark.item.glowwrist.reaction.ralsei", "noelle": "dark.item.glowwrist.reaction.noelle"},
	})


# ---------------------------------------------------------------------------------------
# Inventory storage access
# ---------------------------------------------------------------------------------------

func get_storage(storage_id : String) -> DarkInventoryStorage:
	return _storages.get(storage_id, null) as DarkInventoryStorage


func get_storages() -> Dictionary:
	return _storages


func is_storage_enabled() -> bool:
	return OverflowCapacity > 0


func get_storage_ids(storage_id : String) -> Array[String]:
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return []
	return storage.get_items()


func get_storage_count(storage_id : String) -> int:
	var storage : DarkInventoryStorage = get_storage(storage_id)
	return storage.get_count() if storage != null else 0


## Kristal Inventory:getItemCount(storage, allow_fallback): items in a storage, optionally
## including its fallback storage. Passing null (default) follows storage_enabled.
func get_item_count(storage_id : String, allow_fallback : Variant = null) -> int:
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return 0
	var use_fallback : bool = is_storage_enabled() if allow_fallback == null else bool(allow_fallback)
	var count : int = storage.get_count()
	if use_fallback and not storage.fallback.is_empty():
		count += get_item_count(storage.fallback, true)
	return count


## Kristal Inventory:getFreeSpace(storage, allow_fallback). Null (default) follows storage_enabled.
func get_free_space(storage_id : String, allow_fallback : Variant = null) -> int:
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return 0
	var use_fallback : bool = is_storage_enabled() if allow_fallback == null else bool(allow_fallback)
	var free : int = maxi(0, storage.capacity - storage.get_count())
	if use_fallback and not storage.fallback.is_empty():
		free += get_free_space(storage.fallback, true)
	return free


## Kristal Inventory:isFull(storage, allow_fallback). Null (default) follows storage_enabled.
func is_storage_full(storage_id : String, allow_fallback : Variant = null) -> bool:
	return get_free_space(storage_id, allow_fallback) <= 0


func get_item_at(storage_id : String, index : int) -> String:
	var storage : DarkInventoryStorage = get_storage(storage_id)
	return storage.get_at(index) if storage != null else ""


func get_item_def_at(storage_id : String, index : int) -> DarkItemDef:
	return get_item(get_item_at(storage_id, index))


func get_default_storage_for_type(item_type : String) -> String:
	match item_type:
		DarkItemDef.TYPE_ITEM:
			return StorageItems
		DarkItemDef.TYPE_KEY:
			return StorageKeyItems
		DarkItemDef.TYPE_WEAPON:
			return StorageWeapons
		DarkItemDef.TYPE_ARMOR:
			return StorageArmors
		_:
			return ""


func get_default_storage_for_item(item_id : String) -> DarkInventoryStorage:
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return null
	return get_storage(get_default_storage_for_type(item_def.type))


func _add_to_storage(storage_id : String, item_id : String) -> bool:
	var item_def : DarkItemDef = get_item(item_id)
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if item_def == null or storage == null:
		return false
	if not storage.add(item_id):
		# Chapter 1 has storageSlots = 0; fall back to the overflow storage only when enabled.
		var fallback_id : String = storage.fallback
		if is_storage_enabled() and not fallback_id.is_empty():
			var fallback : DarkInventoryStorage = get_storage(fallback_id)
			return fallback != null and fallback.add(item_id)
		return false
	return true


## Adds an item to its default dark-world storage (Kristal `Inventory:addItem`).
## Returns true when stored.
func add_item(item_id : String) -> bool:
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return false
	return _add_to_storage(get_default_storage_for_type(item_def.type), item_id)


## Adds an item directly to a storage (used by storage/overworld events and tests).
func add_item_to(storage_id : String, item_id : String, index : int = -1) -> bool:
	if get_item(item_id) == null:
		return false
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return false
	if index < 0:
		return _add_to_storage(storage_id, item_id)
	return storage.insert_at(index, item_id)


func remove_item_at(storage_id : String, index : int) -> String:
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return ""
	var removed : String = storage.remove_at(index)
	if removed.is_empty():
		return ""
	return removed


func insert_item_at(storage_id : String, index : int, item_id : String) -> bool:
	if get_item(item_id) == null:
		return false
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return false
	return storage.insert_at(index, item_id)


func replace_item_at(storage_id : String, index : int, item_id : String) -> bool:
	if get_item(item_id) == null:
		return false
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return false
	return storage.set_at(index, item_id)


## Kristal `Inventory:tryGiveItem`: returns {"success": bool, "text": String, "storage": String}.
func try_give_item(item_id : String) -> Dictionary:
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return {"success": false, "text": "", "storage": ""}
	var destination : String = get_default_storage_for_type(item_def.type)
	var storage : DarkInventoryStorage = get_storage(destination)
	var counts_before : Dictionary = {}
	for storage_id : String in StorageIds:
		counts_before[storage_id] = get_storage_count(storage_id)
	if storage != null and add_item(item_id):
		var actual_destination : String = destination
		for storage_id : String in StorageIds:
			if get_storage_count(storage_id) > int(counts_before[storage_id]):
				actual_destination = storage_id
				break
		var actual_storage : DarkInventoryStorage = get_storage(actual_destination)
		var destination_name : String = LangService.translate(
			"dark.storage." + actual_destination,
			actual_storage.display_name if actual_storage != null else "")
		return {
			"success": true,
			"text": LangService.translate("dark.inventory.give.success") % [
				item_def.get_name(), destination_name],
			"storage": actual_destination,
		}
	var fallback_name : String = LangService.translate(
		"dark.storage." + destination, storage.display_name if storage != null else "")
	return {
		"success": false,
		"text": LangService.translate("dark.inventory.give.full") % [
			fallback_name, item_def.get_name()],
		"storage": destination,
	}


## Kristal `Inventory:swapItems`: swaps two slots across storages (0-based indices). Sorted
## storages clamp the target slot to their tail; unsorted storages keep fixed slot positions.
func swap_items(storage_id_a : String, index_a : int, storage_id_b : String, index_b : int) -> bool:
	var storage_a : DarkInventoryStorage = get_storage(storage_id_a)
	var storage_b : DarkInventoryStorage = get_storage(storage_id_b)
	if storage_a == null or storage_b == null:
		return false
	if index_a < 0 or index_b < 0:
		return false
	if index_a >= storage_a.capacity or index_b >= storage_b.capacity:
		return false
	if storage_id_a == storage_id_b:
		return _swap_same_storage(storage_a, index_a, index_b)
	var count_a : int = storage_a.get_count()
	var count_b : int = storage_b.get_count()
	var pos_a : int = mini(index_a, count_a) if storage_a.sorted else index_a
	var pos_b : int = mini(index_b, count_b) if storage_b.sorted else index_b
	var item_a : String = storage_a.get_at(pos_a) if storage_a.sorted else storage_a.get_at(index_a)
	var item_b : String = storage_b.get_at(pos_b) if storage_b.sorted else storage_b.get_at(index_b)
	if storage_a.sorted:
		if pos_a < count_a:
			storage_a.remove_at(pos_a)
		if not item_b.is_empty():
			storage_a.insert_at(pos_a, item_b)
	else:
		storage_a.set_at(index_a, item_b)
	if storage_b.sorted:
		if pos_b < count_b:
			storage_b.remove_at(pos_b)
		if not item_a.is_empty():
			storage_b.insert_at(pos_b, item_a)
	else:
		storage_b.set_at(index_b, item_a)
	return true


func _swap_same_storage(storage : DarkInventoryStorage, index_a : int, index_b : int) -> bool:
	if not storage.sorted:
		var item_a : String = storage.get_at(index_a)
		var item_b : String = storage.get_at(index_b)
		return storage.set_at(index_a, item_b) and storage.set_at(index_b, item_a)
	var items : Array[String] = storage.get_items()
	var count : int = items.size()
	var pos_a : int = mini(index_a, count)
	var pos_b : int = mini(index_b, count)
	if pos_a == pos_b:
		return true
	var item_a : String = items[pos_a] if pos_a < count else ""
	var item_b : String = items[pos_b] if pos_b < count else ""
	var result : Array[String] = items.duplicate()
	if pos_a < count and pos_b < count:
		result[pos_a] = item_b
		result[pos_b] = item_a
	elif pos_a < count and pos_b == count:
		result.remove_at(pos_a)
		result.append(item_a)
	elif pos_a == count and pos_b < count:
		result.remove_at(pos_b)
		result.append(item_b)
	storage.clear()
	for item_id : String in result:
		storage.add(item_id)
	return true


## Removes one matching item from any storage (used by events/tests). Returns storage id or "".
func remove_item_by_id(item_id : String) -> String:
	for storage_id : String in StorageIds:
		var storage : DarkInventoryStorage = get_storage(storage_id)
		if storage == null:
			continue
		for i : int in range(storage.get_capacity()):
			if storage.get_at(i) == item_id:
				storage.remove_at(i)
				return storage_id
	return ""


# ---------------------------------------------------------------------------------------
# Party roster / equipment / stats
# ---------------------------------------------------------------------------------------

## Maps an actor id (`kris_dark`, `susie_light`, ...) to its base party-member id.
static func base_id_for_actor(actor_id : Variant) -> String:
	var text : String = String(actor_id)
	for base_id : String in BaseStats.keys():
		if text == base_id or text.begins_with(base_id + "_"):
			return base_id
	return text


func get_party_base_ids() -> Array[String]:
	var actors : Array = []
	if party_order_provider.is_valid():
		var provided : Variant = party_order_provider.call()
		if provided is Array:
			actors = provided as Array
		else:
			actors = []
	if actors.is_empty() and boot != null and boot.party != null:
		actors = []
		for actor_id : StringName in boot.party.get_party_ids():
			actors.append(actor_id)
	if actors.is_empty():
		return DefaultPartyOrder.duplicate()
	var result : Array[String] = []
	for actor : Variant in actors:
		var base_id : String = base_id_for_actor(actor)
		if not base_id.is_empty():
			result.append(base_id)
	return result


func ensure_member(base_id : String) -> void:
	if not BaseStats.has(base_id):
		return
	if not _equipment.has(base_id):
		_equipment[base_id] = {"weapon": "", "armor": ["", ""]}
	if not _party_hp.has(base_id):
		_party_hp[base_id] = int((BaseStats[base_id] as Dictionary).get("health", 1))


func get_equipment(base_id : String) -> Dictionary:
	ensure_member(base_id)
	if not _equipment.has(base_id):
		return {"weapon": "", "armor": ["", ""]}
	var source : Dictionary = _equipment[base_id] as Dictionary
	var armor_source : Array = source.get("armor", []) as Array
	var armor : Array[String] = ["", ""]
	for i : int in range(mini(2, armor_source.size())):
		armor[i] = String(armor_source[i])
	return {
		"weapon": String(source.get("weapon", "")),
		"armor": armor,
	}


func get_equipped_item_id(base_id : String, slot_index : int) -> String:
	var equipment : Dictionary = get_equipment(base_id)
	if slot_index == 0:
		return String(equipment.get("weapon", ""))
	var armor : Array = equipment.get("armor", []) as Array
	var armor_index : int = slot_index - 1
	if armor_index >= 0 and armor_index < armor.size():
		return String(armor[armor_index])
	return ""


func get_equipped_item(base_id : String, slot_index : int) -> DarkItemDef:
	return get_item(get_equipped_item_id(base_id, slot_index))


func is_slot_weapon(slot_index : int) -> bool:
	return slot_index == 0


static func get_storage_for_slot(slot_index : int) -> String:
	return StorageWeapons if slot_index == 0 else StorageArmors


func can_equip(slot_index : int, base_id : String, item_id : String) -> bool:
	if slot_index < 0 or slot_index > 2:
		return false
	if item_id.is_empty():
		# Kristal PartyMember:canEquip(item=nil, "weapon") rejects unequipping a weapon; empty
		# armor slots can be selected to move the current armor out.
		return slot_index != 0
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return false
	var expected_type : String = DarkItemDef.TYPE_WEAPON if slot_index == 0 else DarkItemDef.TYPE_ARMOR
	if item_def.type != expected_type:
		return false
	return item_def.can_equip_character(base_id, expected_type)


## Equips the item currently in [param storage_index] of the slot's storage, swapping the
## previously equipped item back into that exact inventory slot (Kristal DarkEquipMenu).
func equip_from_storage(base_id : String, slot_index : int, storage_index : int) -> bool:
	if slot_index < 0 or slot_index > 2:
		return false
	ensure_member(base_id)
	if not BaseStats.has(base_id):
		return false
	var storage_id : String = get_storage_for_slot(slot_index)
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return false
	var new_id : String = storage.get_at(storage_index)
	if not can_equip(slot_index, base_id, new_id):
		return false
	var previous_id : String = get_equipped_item_id(base_id, slot_index)
	if slot_index == 0:
		(_equipment[base_id] as Dictionary)["weapon"] = new_id
	else:
		var armor : Array = (_equipment[base_id] as Dictionary).get("armor", []) as Array
		while armor.size() < 2:
			armor.append("")
		armor[slot_index - 1] = new_id
		(_equipment[base_id] as Dictionary)["armor"] = armor
	if not storage.set_at(storage_index, previous_id):
		# Roll back if the storage rejected the swap (should only happen for invalid indices).
		if slot_index == 0:
			(_equipment[base_id] as Dictionary)["weapon"] = previous_id
		else:
			((_equipment[base_id] as Dictionary)["armor"] as Array)[slot_index - 1] = previous_id
		return false
	return true


func get_base_stats(base_id : String) -> Dictionary:
	if BaseStats.has(base_id):
		return (BaseStats[base_id] as Dictionary).duplicate(true)
	return {"health": 0, "attack": 0, "defense": 0, "magic": 0}


func get_stats(base_id : String) -> Dictionary:
	var stats : Dictionary = get_base_stats(base_id)
	for slot_index : int in range(3):
		var item_def : DarkItemDef = get_equipped_item(base_id, slot_index)
		if item_def == null:
			continue
		var bonuses : Dictionary = item_def.get_stat_bonuses(base_id)
		for stat : Variant in bonuses.keys():
			var key : String = String(stat)
			if key == "health":
				key = "health"
			stats[key] = int(stats.get(key, 0)) + int(bonuses[stat])
	return stats


func get_equipment_bonus(base_id : String, stat : String) -> int:
	var total : int = 0
	for slot_index : int in range(3):
		var item_def : DarkItemDef = get_equipped_item(base_id, slot_index)
		if item_def != null:
			total += item_def.get_stat_bonus(stat, base_id)
	return total


func get_party_hp_max(base_id : String) -> int:
	return maxi(1, int(get_stats(base_id).get("health", 1)))


func get_party_hp(base_id : String) -> int:
	ensure_member(base_id)
	return int(_party_hp.get(base_id, get_party_hp_max(base_id)))


func set_party_hp(base_id : String, value : int) -> bool:
	if not BaseStats.has(base_id):
		return false
	ensure_member(base_id)
	var max_hp : int = get_party_hp_max(base_id)
	_party_hp[base_id] = clampi(value, 0, max_hp)
	return true


## Heals one dark-world party member, clamped to their equipped max HP. Returns
## {"before": int, "after": int, "restored": int, "maxed": bool}.
func heal_party_member(base_id : String, amount : int) -> Dictionary:
	if not BaseStats.has(base_id):
		return {"before": 0, "after": 0, "restored": 0, "maxed": false}
	ensure_member(base_id)
	var before : int = get_party_hp(base_id)
	var max_hp : int = get_party_hp_max(base_id)
	var after : int = clampi(before + maxi(0, amount), 0, max_hp)
	_party_hp[base_id] = after
	return {
		"before": before,
		"after": after,
		"restored": after - before,
		"maxed": after >= max_hp,
	}


func get_party_view_value(base_id : String) -> Dictionary:
	var stats : Dictionary = get_stats(base_id)
	return {
		"hp": get_party_hp(base_id),
		"hp_max": int(stats.get("health", 1)),
		"attack": int(stats.get("attack", 0)),
		"defense": int(stats.get("defense", 0)),
		"magic": int(stats.get("magic", 0)),
	}


# ---------------------------------------------------------------------------------------
# World actions (DarkItemMenu)
# ---------------------------------------------------------------------------------------

func _reactions_for(item_def : DarkItemDef, user_ids : Array[String]) -> Dictionary:
	var reactions : Dictionary = {}
	if item_def == null:
		return reactions
	for reactor_id : String in get_party_base_ids():
		for user_id : String in user_ids:
			var reaction : String = item_def.get_reaction(user_id, reactor_id)
			if not reaction.is_empty():
				reactions[reactor_id] = reaction
	return reactions


## Reactions shown by DarkEquipMenu when previewing/equipping [param item_id] on
## [param selected_base_id]. Keyed by reacting party member base id.
func get_equip_reactions(item_id : String, selected_base_id : String) -> Dictionary:
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return {}
	return _reactions_for(item_def, [selected_base_id])


## Uses the item at [param storage_id] / [param index] in the overworld.
##
## Returns:
##   item_id: String
##   used: bool                 (the action had a usable effect / started its cutscene)
##   consumed: bool             (the item was removed or replaced)
##   messages: Array[String]    (dialog pages to show; close_menu is true when non-empty)
##   close_menu: bool           (Kristal onWorldUse -> WorldCutscene closes the dark menu)
##   reactions: Dictionary      (reactor base id -> reaction text)
##   heals: Dictionary          (target base id -> {before, after, restored, maxed})
##   sound: String              (logical sound to play before/with the action)
##   reason: String             ("ok", "unusable", "no_effect", "empty")
func use_world_item(storage_id : String, index : int, target_base_ids : Array[String] = []) -> Dictionary:
	var result : Dictionary = {
		"item_id": "",
		"used": false,
		"consumed": false,
		"messages": [] as Array[String],
		"close_menu": false,
		"reactions": {},
		"heals": {},
		"sound": "",
		"reason": "empty",
	}
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return result
	var item_id : String = storage.get_at(index)
	if item_id.is_empty():
		return result
	var item_def : DarkItemDef = get_item(item_id)
	if item_def == null:
		return result
	result["item_id"] = item_id
	if not item_def.is_usable_in_world():
		result["reason"] = "unusable"
		return result

	var party_ids : Array[String] = get_party_base_ids()
	var switch_targets : Array[String] = target_base_ids.duplicate()
	if switch_targets.is_empty():
		switch_targets = party_ids.duplicate()
	if item_def.target == DarkItemDef.TARGET_ALLY and switch_targets.size() > 1:
		switch_targets = [switch_targets[0]]
	result["reactions"] = _reactions_for(item_def, switch_targets)

	var messages : Array[String] = []
	var consumed : bool = false
	var used : bool = true
	var close_menu : bool = false
	var sound : String = item_def.get_use_sound()

	match item_def.behavior:
		DarkItemDef.BEHAVIOR_HEAL:
			var heals : Dictionary = {}
			for target_id : String in switch_targets:
				if not BaseStats.has(target_id):
					continue
				var amount : int = item_def.get_world_heal_amount(target_id)
				heals[target_id] = heal_party_member(target_id, amount)
			result["heals"] = heals
			consumed = true
		DarkItemDef.BEHAVIOR_REVIVE:
			var heals : Dictionary = {}
			var amount : int = 50 if item_id == "revivebrite" else 10
			for target_id : String in party_ids:
				heals[target_id] = heal_party_member(target_id, amount)
			result["heals"] = heals
			consumed = true
		DarkItemDef.BEHAVIOR_GLOWSHARD:
			used = false
			consumed = false
			result["reason"] = "no_effect"
		DarkItemDef.BEHAVIOR_CELL_PHONE:
			messages = [
				LangService.translate("dark.dialog.cell_phone.0"),
				LangService.translate("dark.dialog.cell_phone.1"),
			]
			close_menu = true
			consumed = false
		DarkItemDef.BEHAVIOR_SHADOW_CRYSTAL:
			if not bool(_flags.get("shadowcrystal.used_none", false)):
				_flags["shadowcrystal.used_none"] = true
				messages = [
					LangService.translate("dark.dialog.shadowcrystal.0"),
					LangService.translate("dark.dialog.shadowcrystal.1"),
				]
			else:
				messages = [LangService.translate("dark.dialog.shadowcrystal.2")]
			close_menu = true
			consumed = false
		DarkItemDef.BEHAVIOR_TENSION:
			messages = [
				LangService.translate("dark.dialog.tension.0"),
				LangService.translate("dark.dialog.tension.1"),
			]
			close_menu = true
			consumed = false
		_:
			used = false
			consumed = false
			result["reason"] = "no_effect"

	if consumed:
		if not item_def.result_item.is_empty() and get_item(item_def.result_item) != null:
			storage.set_at(index, item_def.result_item)
		else:
			storage.remove_at(index)
		result["consumed"] = true
	result["used"] = used
	result["messages"] = messages
	result["close_menu"] = close_menu
	result["sound"] = sound if used else ""
	if used and result["reason"] == "empty":
		result["reason"] = "ok"
	return result


## Kristal dark-world `Item:onToss` path: removes the selected item from the `items` storage.
## Key items live in another storage and are never offered by the TOSS tab.
func toss_item(storage_id : String, index : int) -> bool:
	if storage_id != StorageItems:
		return false
	var storage : DarkInventoryStorage = get_storage(storage_id)
	if storage == null:
		return false
	if storage.get_at(index).is_empty():
		return false
	return not storage.remove_at(index).is_empty()


# ---------------------------------------------------------------------------------------
# Save / load state (SaveDarkInventoryUnit)
# ---------------------------------------------------------------------------------------

func to_save_data() -> Dictionary:
	var storages : Dictionary = {}
	for storage_id : String in StorageIds:
		var storage : DarkInventoryStorage = get_storage(storage_id)
		storages[storage_id] = storage.to_save_array() if storage != null else [] as Array[String]
	return {
		"storage_enabled": is_storage_enabled(),
		"storages": storages,
		"equipment": get_equipment_save_data(),
		"party_hp": _party_hp.duplicate(true),
		"flags": _flags.duplicate(true),
	}


func get_equipment_save_data() -> Dictionary:
	var result : Dictionary = {}
	for base_id : String in _equipment.keys():
		result[base_id] = get_equipment(base_id)
	return result


## Restores a saved dark-inventory unit. Always starts from the defaults so legacy saves
## without a dark unit keep a usable initial inventory; invalid/unknown entries are dropped.
func load_save_data(from : Variant) -> bool:
	reset()
	if not (from is Dictionary):
		return false
	var source : Dictionary = from as Dictionary
	var raw_storages : Variant = source.get("storages")
	if raw_storages is Dictionary:
		var valid : Dictionary = _valid_id_set()
		for storage_id : String in StorageIds:
			var storage : DarkInventoryStorage = get_storage(storage_id)
			if storage == null:
				continue
			var raw : Variant = (raw_storages as Dictionary).get(storage_id)
			if raw is Array:
				storage.load_raw_array(raw as Array, valid)
	var raw_equipment : Variant = source.get("equipment")
	if raw_equipment is Dictionary:
		for base_id : String in BaseStats.keys():
			if not (raw_equipment as Dictionary).has(base_id):
				continue
			var entry : Variant = (raw_equipment as Dictionary).get(base_id)
			if not (entry is Dictionary):
				continue
			var entry_dict : Dictionary = entry as Dictionary
			var weapon_id : String = String(entry_dict.get("weapon", ""))
			var weapon_def : DarkItemDef = get_item(weapon_id)
			if weapon_def == null or weapon_def.type != DarkItemDef.TYPE_WEAPON:
				weapon_id = ""
			var armor_ids : Array[String] = ["", ""]
			var raw_armor : Variant = entry_dict.get("armor")
			if raw_armor is Array:
				var armor_array : Array = raw_armor as Array
				for i : int in range(mini(2, armor_array.size())):
					var armor_id : String = String(armor_array[i])
					var armor_def : DarkItemDef = get_item(armor_id)
					if armor_def != null and armor_def.type == DarkItemDef.TYPE_ARMOR:
						armor_ids[i] = armor_id
			_equipment[base_id] = {"weapon": weapon_id, "armor": armor_ids}
	var raw_hp : Variant = source.get("party_hp")
	if raw_hp is Dictionary:
		for base_id : String in BaseStats.keys():
			if not (raw_hp as Dictionary).has(base_id):
				continue
			var value : Variant = (raw_hp as Dictionary).get(base_id)
			if value is int or value is float:
				var max_hp : int = get_party_hp_max(base_id)
				_party_hp[base_id] = clampi(int(round(float(value))), 0, max_hp)
	var raw_flags : Variant = source.get("flags")
	if raw_flags is Dictionary:
		_flags = (raw_flags as Dictionary).duplicate(true)
	return true
