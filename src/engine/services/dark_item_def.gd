class_name DarkItemDef
extends RefCounted
## Data definition for one Deltarune dark-world item (Kristal `data/items/**`).
##
## The light world keeps its GML-ported [ItemType] registry in [ItemService]. Dark-world items
## use their own independent registry and storage in [DarkInventoryService], so changing or
## consuming a dark item never touches the light-world `items` / `phones` inventories.

const TYPE_ITEM : String = "item"
const TYPE_KEY : String = "key"
const TYPE_WEAPON : String = "weapon"
const TYPE_ARMOR : String = "armor"

const USE_WORLD : String = "world"
const USE_BATTLE : String = "battle"
const USE_ALL : String = "all"
const USE_NONE : String = "none"

const TARGET_ALLY : String = "ally"
const TARGET_PARTY : String = "party"
const TARGET_ENEMY : String = "enemy"
const TARGET_ENEMIES : String = "enemies"
const TARGET_NONE : String = "none"

## Behaviour ids handled by [DarkInventoryService] / [DrBattleFlow].
const BEHAVIOR_NONE : String = "none"
const BEHAVIOR_HEAL : String = "heal"
const BEHAVIOR_REVIVE : String = "revive"
const BEHAVIOR_GLOWSHARD : String = "glowshard"
const BEHAVIOR_CELL_PHONE : String = "cell_phone"
const BEHAVIOR_SHADOW_CRYSTAL : String = "shadow_crystal"
const BEHAVIOR_TENSION : String = "tension"

var item_id : String = ""
var item_name : String = ""
var name_key : String = ""
var use_name : String = ""
var use_name_key : String = ""
var type : String = TYPE_ITEM
var icon : String = ""
var description : String = ""
var description_key : String = ""
var effect : String = ""
var effect_key : String = ""
var usable_in : String = USE_ALL
var target : String = TARGET_NONE
var heal_amount : int = 0
var world_heal_amount : int = -1
var battle_heal_amount : int = -1
var world_heal_amounts : Dictionary = {}
var battle_heal_amounts : Dictionary = {}
var result_item : String = ""
var tp_amount : int = 0
var price : int = 0
var buy_price : int = -1
var sell_price : int = -1
var can_sell : bool = true
var shop_no_type : bool = false
var bonuses : Dictionary = {}
var can_equip : Dictionary = {}
var reactions : Dictionary = {}
var bonus_name : String = ""
var bonus_name_key : String = ""
var bonus_icon : String = ""
var behavior : String = BEHAVIOR_NONE
var use_sound : String = ""


func _init(item_id_value : String = "", data : Dictionary = {}) -> void:
	item_id = item_id_value
	item_name = item_id_value
	apply_data(data)


## Copies Kristal-style item fields from a definition dictionary. Unknown keys are ignored.
func apply_data(data : Dictionary) -> void:
	item_name = String(data.get("name", item_id))
	name_key = String(data.get("name_key", ""))
	use_name = String(data.get("use_name", ""))
	use_name_key = String(data.get("use_name_key", ""))
	type = String(data.get("type", TYPE_ITEM))
	icon = String(data.get("icon", ""))
	description = String(data.get("description", ""))
	description_key = String(data.get("description_key", ""))
	effect = String(data.get("effect", ""))
	effect_key = String(data.get("effect_key", ""))
	usable_in = String(data.get("usable_in", USE_ALL))
	target = String(data.get("target", TARGET_NONE))
	heal_amount = int(data.get("heal_amount", 0))
	world_heal_amount = int(data.get("world_heal_amount", -1))
	battle_heal_amount = int(data.get("battle_heal_amount", -1))
	world_heal_amounts = _copy_dictionary(data.get("world_heal_amounts", {}))
	battle_heal_amounts = _copy_dictionary(data.get("battle_heal_amounts", {}))
	result_item = String(data.get("result_item", ""))
	tp_amount = int(data.get("tp_amount", 0))
	price = int(data.get("price", 0))
	buy_price = int(data.get("buy_price", -1))
	sell_price = int(data.get("sell_price", -1))
	can_sell = bool(data.get("can_sell", true))
	shop_no_type = bool(data.get("shop_no_type", false))
	bonuses = _copy_dictionary(data.get("bonuses", {}))
	can_equip = _copy_dictionary(data.get("can_equip", {}))
	reactions = _copy_dictionary(data.get("reactions", {}))
	bonus_name = String(data.get("bonus_name", ""))
	bonus_name_key = String(data.get("bonus_name_key", ""))
	bonus_icon = String(data.get("bonus_icon", ""))
	behavior = String(data.get("behavior", _default_behavior()))
	use_sound = String(data.get("use_sound", _default_sound()))


func _default_behavior() -> String:
	if tp_amount > 0:
		return BEHAVIOR_TENSION
	if heal_amount > 0:
		return BEHAVIOR_HEAL
	return BEHAVIOR_NONE


func _default_sound() -> String:
	if type == TYPE_ITEM and heal_amount > 0:
		return "snd_item_heal"
	return ""


static func _copy_dictionary(value : Variant) -> Dictionary:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	return {}


func get_id() -> String:
	return item_id


func get_name() -> String:
	if not name_key.is_empty():
		return LangService.translate(name_key, item_name)
	return item_name


func get_use_name() -> String:
	if not use_name_key.is_empty():
		return LangService.translate(use_name_key, use_name)
	return use_name if not use_name.is_empty() else get_name().to_upper()


func get_description() -> String:
	if not description_key.is_empty():
		return LangService.translate(description_key, description)
	return description


## Kristal Item:getShopDescription(): type name + "\n" + shop description, unless the item
## explicitly overrides (cd_bagel sets shop_no_type).
func get_shop_description() -> String:
	var key : String = "dark.item." + item_id + ".shop"
	var shop_text : String = LangService.translate(key, "")
	if shop_text.is_empty():
		shop_text = get_description()
	if shop_no_type:
		return shop_text
	return get_type_name() + "\n" + shop_text


func get_battle_description() -> String:
	if not effect_key.is_empty():
		return LangService.translate(effect_key, effect)
	return effect


func get_bonus_name() -> String:
	if not bonus_name_key.is_empty():
		return LangService.translate(bonus_name_key, bonus_name)
	return bonus_name


func has_bonus_name() -> bool:
	return not get_bonus_name().is_empty()


func get_type_name() -> String:
	var key : String = "dark.item_type." + type
	var fallback : String = type.to_upper()
	if type == TYPE_KEY:
		fallback = "KEYITEM"
	return LangService.translate(key, fallback)


func get_equip_icon() -> String:
	return icon


func get_use_sound() -> String:
	return use_sound


func is_equipment() -> bool:
	return type == TYPE_WEAPON or type == TYPE_ARMOR


func is_usable_in_world() -> bool:
	return usable_in == USE_WORLD or usable_in == USE_ALL


func is_usable_in_battle() -> bool:
	return usable_in == USE_BATTLE or usable_in == USE_ALL


## Kristal `Item:canEquip`: armor defaults to allowed for every party member unless explicitly
## disabled, while weapons need an explicit `can_equip[character] = true` entry.
func can_equip_character(base_id : String, slot_type : String = "") -> bool:
	var equip_type : String = slot_type if not slot_type.is_empty() else type
	if equip_type == TYPE_ARMOR or type == TYPE_ARMOR:
		return bool(can_equip.get(base_id, true))
	if equip_type == TYPE_WEAPON or type == TYPE_WEAPON:
		return bool(can_equip.get(base_id, false))
	return false


func get_stat_bonuses(_base_id : String = "") -> Dictionary:
	return bonuses.duplicate(true)


func get_stat_bonus(stat : String, base_id : String = "") -> int:
	return int(get_stat_bonuses(base_id).get(stat, 0))


func get_buy_price() -> int:
	return maxi(0, buy_price if buy_price >= 0 else price)


func get_sell_price() -> int:
	if sell_price >= 0:
		return sell_price
	if price <= 0:
		return 0
	return int(ceili(float(price) / 2.0))


func is_sellable() -> bool:
	return can_sell


func get_world_heal_amount(base_id : String) -> int:
	if world_heal_amounts.has(base_id):
		return int(world_heal_amounts[base_id])
	if world_heal_amount >= 0:
		return world_heal_amount
	return heal_amount


func get_battle_heal_amount(base_id : String) -> int:
	if battle_heal_amounts.has(base_id):
		return int(battle_heal_amounts[base_id])
	if battle_heal_amount >= 0:
		return battle_heal_amount
	return heal_amount


## Kristal `Item:getReaction(user_id, reactor_id)`: a string reaction only applies when the
## reactor is the user; nested dictionaries allow specific user -> reactor combinations.
func get_reaction(user_id : String, reactor_id : String) -> String:
	if not reactions.has(user_id):
		return ""
	var value : Variant = reactions[user_id]
	if value is Dictionary:
		var key_value : Variant = (value as Dictionary).get(reactor_id, "")
		if key_value is String or key_value is StringName:
			return LangService.translate(String(key_value), "")
		return ""
	if value is String or value is StringName:
		return LangService.translate(String(value), "") if reactor_id == user_id else ""
	return ""
