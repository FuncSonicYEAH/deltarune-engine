extends SceneTree
## Headless acceptance checks for the independent Deltarune dark-world inventory system.
##
## Run: godot --headless --path . --script res://tools/verify_dark_inventory.gd
##
## Covers Kristal DarkInventory storages (sorted items / key items, unsorted equipment slots),
## the bundled dark item definitions, equipment swaps and stat bonuses, overworld use/toss/dialog
## actions, save persistence through the separate `dark_inventory` static unit, and strict
## isolation from the legacy light-world ItemService `items` / `phones` inventories.

const TEST_SAVE_DIR : String = "dark_inventory_verify"

var _boot : GameBootstrap = null
var _dark : DarkInventoryService = null
var _original_save_root : String = ""
var _test_save_root : String = ""
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.dark_inventory == null:
		printerr("[verify_dark_inventory] GameBootstrap/DarkInventoryService not initialised")
		quit(1)
		return
	_dark = _boot.dark_inventory
	await _ticks(1)

	_check_locale_management()
	_check_defaults_and_isolation()
	_check_storage_semantics()
	_check_equipment_and_stats()
	_check_world_use_toss_and_dialogs()
	await _check_save_persistence_and_isolation()

	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_dark_inventory] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_dark_inventory] FAIL: " + failure)
	print("[verify_dark_inventory] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _ids(storage_id : String) -> Array[String]:
	return _dark.get_storage_ids(storage_id)


func _index_of(storage_id : String, item_id : String) -> int:
	var ids : Array[String] = _ids(storage_id)
	for i : int in range(ids.size()):
		if ids[i] == item_id:
			return i
	return -1


# ---------------------------------------------------------------------------------------
# Locale-managed game text
# ---------------------------------------------------------------------------------------

func _check_locale_management() -> void:
	var lang : LangService = _boot.lang
	_check(lang != null, "GameBootstrap should expose the LangService")
	if lang == null:
		return
	var required_keys : Array[String] = [
		"dark.item.darkburger.name", "dark.item.darkburger.description",
		"dark.item.darkburger.effect", "dark.item.darkburger.reaction.susie",
		"dark.item.dark_candy.reaction.ralsei.ralsei", "dark.item.cell_phone.description",
		"dark.item.spookysword.bonus_name", "dark.item.amber_card.description",
		"dark.dialog.cell_phone.0", "dark.dialog.cell_phone.1",
		"dark.dialog.shadowcrystal.0", "dark.inventory.give.full",
		"dark.storage.items",
		"ui.party.kris.name", "ui.party.kris.title", "ui.party.ralsei.title",
		"ui.dark.item.use", "ui.dark.equip.no_ability", "ui.dark.stats.attack",
		"ui.dark.toss.confirm", "ui.dark.config.volume", "ui.dark.config.on",
		"battle.spell.rude_buster.name", "battle.spell.rude_buster.description",
		"battle.spell.heal_prayer.effect", "battle.enemy.dummy.name",
		"battle.enemy.dummy.act.smile.name", "battle.enemy.dummy.act.smile.description",
		"battle.enemy.dummy.check", "battle.enemy.dummy.act.smile.text",
		"battle.flow.no_target", "battle.flow.item.heal", "battle.flow.item.glowshard",
		"battle.flow.item.cannot_use",
	]
	for key : String in required_keys:
		_check(lang.is_string_exists(key), "locale should contain key '%s'" % key)
	for item_id : String in _dark.get_item_ids_registered():
		_check(lang.is_string_exists("dark.item." + item_id + ".name")
			and lang.is_string_exists("dark.item." + item_id + ".description"),
			"dark item '%s' name/description should be locale keys" % item_id)
		_check(_dark.get_item(item_id) != null and not _dark.get_item(item_id).get_name().is_empty(),
			"dark item '%s' should resolve its localized name" % item_id)

	# Display lookups go through LangService each time, so changing the locale table refreshes
	# item/menu/spell/ACT text without code-side indirection.
	var name_key : String = "dark.item.darkburger.name"
	var desc_key : String = "dark.item.darkburger.description"
	var smile_key : String = "battle.enemy.dummy.act.smile.name"
	var spell_key : String = "battle.spell.rude_buster.name"
	var original_name : String = lang._strings[name_key]
	var original_desc : String = lang._strings[desc_key]
	var original_smile : String = lang._strings[smile_key]
	var original_spell : String = lang._strings[spell_key]
	lang._strings[name_key] = "Locale Burger"
	lang._strings[desc_key] = "Localized description."
	lang._strings[smile_key] = "Grin"
	lang._strings[spell_key] = "Localized Buster"
	_check(_dark.get_item_name("darkburger") == "Locale Burger"
		and _dark.get_item_description("darkburger") == "Localized description.",
		"dark item name/description should resolve from the locale table")
	_check(DarkMenuModel.get_item_name(_boot, "darkburger") == "Locale Burger"
		and DarkMenuModel.get_item_description(_boot, "darkburger") == "Localized description.",
		"DarkMenuModel item text should resolve from the locale table")
	_check(DarkMenuModel.get_spell_definition("rude_buster").name == "Localized Buster",
		"DarkMenuModel spell text should resolve from the locale table")
	var battle_spell : Dictionary = BattlePartyMember._make_spell("rude_buster", 50.0, "enemy", [])
	_check(String(battle_spell.get("name", "")) == "Localized Buster",
		"battle spell text should resolve from the locale table")
	var dummy : BattleEnemyDummy = BattleEnemyDummy.new()
	var acts : Array[Dictionary] = dummy.get_act_list()
	_check(acts.size() == 3 and String(acts[1].get("name", "")) == "Grin",
		"enemy ACT names should resolve from the locale table")
	dummy.free()
	lang._strings[name_key] = original_name
	lang._strings[desc_key] = original_desc
	lang._strings[smile_key] = original_smile
	lang._strings[spell_key] = original_spell


# ---------------------------------------------------------------------------------------
# Defaults / light-world isolation
# ---------------------------------------------------------------------------------------

func _check_defaults_and_isolation() -> void:
	_dark.reset()
	_boot.items.reset()
	# ItemService.reset() rebuilds empty inventories; trigger the player's light-world defaults.
	_boot.player.reset()

	_check(_ids("items") == [
		"glowshard", "darkburger", "darkburger", "darkburger",
	], "dark `items` should seed the dvls darkInventory defaults (got %s)" % str(_ids("items")))
	_check(_ids("key_items") == ["cell_phone", "shadowcrystal"],
		"dark `key_items` should seed Cell Phone + ShadowCrystal")
	_check(_ids("weapons").is_empty() and _ids("armors").is_empty(),
		"dark weapons/armors start empty (equipped gear is not in the storage)")
	_check(_ids("storage").is_empty() and _dark.get_storage("storage").get_capacity() == 24
		and _dark.is_storage_enabled(),
		"dark storage should be enabled with the 24-slot unsorted overflow storage")

	var light_items : ItemInventory = _boot.items.get_inventory_items()
	var light_phones : ItemInventory = _boot.items.get_inventory_phones()
	var light_before : Array[String] = light_items.get_raw_array().duplicate()
	var dark_before : Array[String] = _ids("items")
	_check(light_before == ["toy_knife", "faded_ribbon", "dice"],
		"light items should stay on the legacy ItemService defaults (got %s)" % str(light_before))
	_check(light_phones.get_raw_array() == ["phone_tml"], "light phones should still hold phone_tml")

	# Light-world mutation must not leak into the dark inventory/menu.
	_check(light_items.add(ItemService.ItemBandage), "setup: light inventory should accept a Bandage")
	_check(_ids("items") == dark_before, "adding a light item must not change the dark items storage")
	_check(DarkMenuModel.get_item_ids(_boot, 0) == dark_before,
		"DarkMenu USE tab must read dark items, not the light ItemService inventory")
	_check(DarkMenuModel.get_item_ids(_boot, 2) == ["cell_phone", "shadowcrystal"],
		"DarkMenu KEY tab must read dark key items, not the light phones inventory")
	_check(light_items.get_raw_array().has(ItemService.ItemBandage), "light inventory should keep its own Bandage")

	# Dark mutation must not leak into the light inventory.
	var light_after_add : Array[String] = light_items.get_raw_array().duplicate()
	_check(_dark.add_item("dark_candy"), "adding dark_candy to the dark inventory should succeed")
	_check(_ids("items").back() == "dark_candy", "sorted dark items append new entries")
	_check(light_items.get_raw_array() == light_after_add,
		"adding a dark item must not change the light items inventory")
	_check(not light_items.get_raw_array().has("dark_candy"),
		"dark items must never appear in the light inventory")

	# DARK-world treasure chests route known dark item ids to the dark inventory; the existing
	# light-item fallback keeps legacy demo chests (e.g. toy_knife) working.
	var light_before_chest : Array[String] = light_items.get_raw_array().duplicate()
	var dark_before_chest : int = _dark.get_storage_count("items")
	var chest : ChestEvent = ChestEvent.new()
	chest.item_id = "dark_candy"
	chest._grant_rewards()
	_check(_dark.get_storage_count("items") == dark_before_chest + 1
		and _ids("items").back() == "dark_candy",
		"a DARK-world chest with a dark item id should grant it to the dark inventory")
	_check(light_items.get_raw_array() == light_before_chest,
		"a dark chest reward must not alter the light inventory")
	chest.free()

	# Menu names/descriptions come from the dark registry with actual Kristal text.
	_check(DarkMenuModel.get_item_name(_boot, "darkburger") == "Darkburger",
		"dark item display name should come from DarkItemDef")
	_check(DarkMenuModel.get_item_description(_boot, "darkburger")
		== "A mysterious black burger made of...\nHey, this is just burnt! +70HP",
		"darkburger description should match Kristal data")
	_check(DarkMenuModel.get_item_description(_boot, "cell_phone") == "It can be used to make calls.",
		"cell phone description should match Kristal data")

	# Restore pristine defaults for the following checks.
	_dark.reset()
	_boot.items.reset()
	_boot.player.reset()


# ---------------------------------------------------------------------------------------
# Storage semantics
# ---------------------------------------------------------------------------------------

func _check_storage_semantics() -> void:
	_dark.reset()
	_check(_dark.get_storage("items").get_capacity() == DarkInventoryService.ItemCapacity
		and DarkInventoryService.ItemCapacity == 12, "dark item storage capacity should be 12")
	_check(_dark.get_storage("key_items").get_capacity() == 12, "key item storage capacity should be 12")
	_check(_dark.get_storage("weapons").get_capacity() == 12
		and not _dark.get_storage("weapons").sorted, "weapon storage should be 12 unsorted slots")
	_check(_dark.get_storage("armors").get_capacity() == 12
		and not _dark.get_storage("armors").sorted, "armor storage should be 12 unsorted slots")

	# Sorted items: remove compacts the list, add appends and capacity is enforced.
	_check(_dark.remove_item_at("items", 1) == "darkburger", "removing slot 1 should return darkburger")
	_check(_ids("items") == ["glowshard", "darkburger", "darkburger"],
		"sorted item removal should compact the storage (got %s)" % str(_ids("items")))
	_check(_dark.insert_item_at("items", 1, "darkburger"), "inserting back at slot 1 should succeed")
	_check(_ids("items") == ["glowshard", "darkburger", "darkburger", "darkburger"],
		"sorted item insertion should restore the original order")
	for _i : int in range(8):
		_dark.add_item("darkburger")
	_check(_ids("items").size() == 12, "dark item storage should hold 12 entries")
	_check(_dark.add_item("dark_candy"),
		"adding a 13th item should fall back to the 24-slot overflow storage")
	_check(_ids("items").size() == 12
		and _dark.get_storage("storage").get_at(0) == "dark_candy"
		and _dark.get_storage_count("storage") == 1,
		"overflow item should go into the first STORAGE slot")
	var give_overflow : Dictionary = _dark.try_give_item("darkburger")
	_check(bool(give_overflow.success)
		and String(give_overflow.storage) == DarkInventoryService.StorageOverflow,
		"tryGiveItem should report the STORAGE overflow destination")
	for _i : int in range(23):
		_dark.add_item("darkburger")
	_check(_dark.get_storage_count("storage") == 24, "storage should hold 24 overflow items")
	_check(not _dark.add_item("dark_candy"), "adding past both capacities must fail")
	var give_full : Dictionary = _dark.try_give_item("dark_candy")
	_check(give_full.success == false, "tryGiveItem should report the full ITEMs destination")
	_check(String(give_full.text).contains("too many"),
		"tryGiveItem failure text should match the inventory-give fallback")

	# Kristal Inventory:swapItems across sorted ITEMs and unsorted STORAGE slots.
	_dark.reset()
	_check(_dark.swap_items("items", 0, "storage", 5),
		"swap_items should move an item from ITEMs into storage slot 5")
	_check(_ids("items") == ["darkburger", "darkburger", "darkburger"]
		and _dark.get_storage("storage").get_at(5) == "glowshard",
		"swapping into STORAGE should compact ITEMs and place the item in the exact slot")
	_check(_dark.swap_items("storage", 5, "items", 3),
		"swap_items should move the storage item back into the ITEMs tail")
	_check(_ids("items") == ["darkburger", "darkburger", "darkburger", "glowshard"]
		and _dark.get_storage_count("storage") == 0,
		"swapping an item out of STORAGE should clear its fixed slot")
	_check(_dark.add_item_to("storage", "dark_candy"), "setup: place dark_candy in storage slot 0")
	_check(_dark.swap_items("items", 0, "storage", 0),
		"swap_items should swap two occupied slots")
	_check(_dark.get_storage("items").get_at(0) == "dark_candy"
		and _dark.get_storage("storage").get_at(0) == "darkburger",
		"occupied swap should exchange both item ids")
	_check(not _dark.swap_items("items", -1, "storage", 0)
		and not _dark.swap_items("items", 12, "storage", 0)
		and not _dark.swap_items("storage", 0, "storage", 24),
		"swap_items should reject out-of-capacity indices")

	# Unsorted equipment slots: removal leaves holes, adding uses the first free slot.
	_dark.reset()
	_check(_dark.add_item("wood_blade"), "add wood_blade should route to weapons storage")
	_check(_dark.add_item("spookysword"), "add spookysword should route to weapons storage")
	_check(_ids("weapons") == ["wood_blade", "spookysword"],
		"unsorted weapons should fill slots 0 then 1 (got %s)" % str(_ids("weapons")))
	_check(_dark.remove_item_at("weapons", 0) == "wood_blade", "removing weapon slot 0 returns wood_blade")
	_check(_dark.get_storage("weapons").get_at(0) == "" and _dark.get_storage("weapons").get_at(1) == "spookysword",
		"unsorted removal should leave the other slot in place")
	_check(_dark.add_item("red_scarf") and _ids("weapons") == ["red_scarf", "spookysword"],
		"adding into an unsorted storage should fill the first hole")
	_check(_dark.add_item("amber_card"), "add amber_card should route to armors storage")
	var armor_slots : Array[String] = _dark.get_storage("armors").to_save_array()
	_check(armor_slots.size() == 12 and armor_slots[0] == "amber_card" and armor_slots[1] == "",
		"unsorted armors should serialize their full 12-slot layout")

	# Unknown ids are rejected.
	_check(not _dark.add_item("not_a_real_dark_item"), "unknown dark item ids must not be added")
	_check(not _dark.insert_item_at("items", 0, "not_a_real_dark_item"),
		"unknown ids must not be inserted directly either")
	_dark.reset()


# ---------------------------------------------------------------------------------------
# Equipment and stats
# ---------------------------------------------------------------------------------------

func _check_equipment_and_stats() -> void:
	_dark.reset()
	var kris_equipment : Dictionary = _dark.get_equipment("kris")
	_check(String(kris_equipment.weapon) == "wood_blade"
		and (kris_equipment.armor as Array) == ["amber_card", "amber_card"],
		"Kris should start with Wood Blade + two Amber Cards")
	var stats : Dictionary = _dark.get_stats("kris")
	_check(int(stats.health) == 90 and int(stats.attack) == 10 and int(stats.defense) == 4
		and int(stats.magic) == 0,
		"equipment bonuses should apply on top of chapter 1 base stats (got %s)" % str(stats))
	_check(_dark.get_party_hp("kris") == 90 and _dark.get_party_hp_max("kris") == 90,
		"Kris default dark HP should be 90/90")
	_check(_dark.get_party_hp_max("susie") == 110 and _dark.get_party_hp_max("ralsei") == 70,
		"Susie/Ralsei default dark HP should be 110 / 70")

	# Equip a compatible weapon: old weapon is swapped into the same storage slot.
	_dark.add_item("spookysword")
	var sword_index : int = _index_of("weapons", "spookysword")
	_check(sword_index >= 0, "setup: spookysword should be in the weapons storage")
	_check(_dark.equip_from_storage("kris", 0, sword_index), "Kris should equip Spookysword")
	_check(_dark.get_equipped_item_id("kris", 0) == "spookysword",
		"Kris weapon should now be Spookysword")
	_check(_dark.get_storage("weapons").get_at(sword_index) == "wood_blade",
		"Wood Blade should be swapped into the exact slot Spookysword came from")
	var stats_after : Dictionary = _dark.get_stats("kris")
	_check(int(stats_after.attack) == 12, "Spookysword +2 ATK should raise Kris attack to 12 (got %d)" % int(stats_after.attack))

	# Incompatible weapon for Kris is rejected without mutating anything.
	_dark.add_item("daintyscarf")
	var scarf_index : int = _index_of("weapons", "daintyscarf")
	_check(not _dark.can_equip(0, "kris", "daintyscarf"), "Kris cannot equip Ralsei's DaintyScarf")
	_check(not _dark.equip_from_storage("kris", 0, scarf_index),
		"equipping an incompatible weapon should fail")
	_check(_dark.get_equipped_item_id("kris", 0) == "spookysword"
		and _dark.get_storage("weapons").get_at(scarf_index) == "daintyscarf",
		"failed equip should leave equipment and storage untouched")

	# Armor swap changes defense bonus.
	_dark.add_item("glowwrist")
	var wrist_index : int = _index_of("armors", "glowwrist")
	_check(_dark.equip_from_storage("kris", 1, wrist_index), "Kris should equip GlowWrist in armor slot 1")
	_check(_dark.get_equipped_item_id("kris", 1) == "glowwrist"
		and _dark.get_storage("armors").get_at(wrist_index) == "amber_card",
		"Amber Card should be swapped back into GlowWrist's slot")
	_check(int(_dark.get_stats("kris").defense) == 5,
		"GlowWrist (+2 DEF) replacing Amber Card (+1 DEF) should yield DEF 5")
	# Empty armor slot can unequip the current armor into that empty slot.
	var empty_armor_slot : int = -1
	for i : int in range(_dark.get_storage("armors").get_capacity()):
		if _dark.get_storage("armors").get_at(i).is_empty():
			empty_armor_slot = i
			break
	_check(empty_armor_slot >= 0, "setup: armors storage should have an empty slot")
	_check(_dark.equip_from_storage("kris", 2, empty_armor_slot),
		"selecting an empty armor slot should unequip the current armor into that slot")
	_check(_dark.get_equipped_item_id("kris", 2) == ""
		and _dark.get_storage("armors").get_at(empty_armor_slot) == "amber_card",
		"unequipped Amber Card should move into the selected empty storage slot")
	_check(not _dark.equip_from_storage("kris", 0, -1),
		"invalid storage indices must fail cleanly")

	# Round-trip the inventory/equipment/HP through the service save representation.
	_dark.set_party_hp("kris", 42)
	var saved : Dictionary = _dark.to_save_data()
	_dark.reset()
	var loaded : bool = _dark.load_save_data(saved)
	_check(loaded, "load_save_data should accept its own saved state")
	_check(_dark.get_equipped_item_id("kris", 0) == "spookysword"
		and _dark.get_equipped_item_id("kris", 1) == "glowwrist"
		and _dark.get_equipped_item_id("kris", 2) == "",
		"equipment should round-trip through save data")
	_check(_dark.get_party_hp("kris") == 42, "party HP should round-trip through save data")
	_check(_dark.get_storage("weapons").get_at(sword_index) == "wood_blade",
		"unsorted weapon slot contents should round-trip through save data")
	_dark.reset()


# ---------------------------------------------------------------------------------------
# World use / toss / dialog actions
# ---------------------------------------------------------------------------------------

func _check_world_use_toss_and_dialogs() -> void:
	_dark.reset()
	var light_items : ItemInventory = _boot.items.get_inventory_items()
	var light_before : Array[String] = light_items.get_raw_array().duplicate()
	_dark.set_party_hp("kris", 50)
	_dark.set_party_hp("susie", 20)
	_dark.set_party_hp("ralsei", 69)

	# Darkburger on Susie heals 70, consumes one item, reports reaction & heal.
	var burger_index : int = _index_of("items", "darkburger")
	var before_count : int = _dark.get_storage_count("items")
	var result : Dictionary = _dark.use_world_item("items", burger_index, ["susie"])
	_check(bool(result.used) and bool(result.consumed), "Darkburger should be used and consumed")
	_check(String(result.item_id) == "darkburger", "result should report the consumed item id")
	_check(_dark.get_party_hp("susie") == 90, "Darkburger should heal Susie 20 -> 90 (got %d)" % _dark.get_party_hp("susie"))
	_check(_dark.get_storage_count("items") == before_count - 1, "using Darkburger should remove one item")
	var heals : Dictionary = result.heals as Dictionary
	_check(heals.has("susie") and int((heals["susie"] as Dictionary).restored) == 70,
		"result heals should record restored HP 70 for Susie")
	var reactions : Dictionary = result.reactions as Dictionary
	_check(String(reactions.get("susie", "")) == "Cooked to perfection!",
		"Darkburger should trigger Susie's reaction")
	_check(result.sound == "snd_item_heal", "healing items should expose the heal sound")

	# Darkburger on Kris uses the world heal clamp; consumed even when full like Kristal.
	_dark.set_party_hp("kris", 90)
	burger_index = _index_of("items", "darkburger")
	result = _dark.use_world_item("items", burger_index, ["kris"])
	_check(bool(result.consumed) and _dark.get_party_hp("kris") == 90,
		"Darkburger on full-HP Kris should clamp HP and still be consumed")
	_check((result.reactions as Dictionary).is_empty(),
		"Darkburger has no reaction keyed by Kris")

	# Glowshard does nothing and is not consumed.
	var glow_index : int = _index_of("items", "glowshard")
	var count_before_glow : int = _dark.get_storage_count("items")
	var glow_result : Dictionary = _dark.use_world_item("items", glow_index, ["kris"])
	_check(not bool(glow_result.used) and not bool(glow_result.consumed),
		"Glowshard overworld use should return false without consuming")
	_check(_dark.get_storage_count("items") == count_before_glow,
		"Glowshard must remain after being inspected in the ITEM menu")

	# TOSS removes the selected item from `items`.
	_check(_dark.toss_item("items", glow_index), "toss_item should remove Glowshard")
	_check(_index_of("items", "glowshard") < 0, "Glowshard should be gone after tossing")
	_check(not _dark.toss_item("key_items", 0), "key items cannot be tossed through the items storage path")

	# Key items: Cell Phone opens a dialog and is never consumed.
	var key_count : int = _dark.get_storage_count("key_items")
	var phone_index : int = _index_of("key_items", "cell_phone")
	var phone_result : Dictionary = _dark.use_world_item("key_items", phone_index, [])
	_check(bool(phone_result.used) and not bool(phone_result.consumed),
		"Cell Phone should be used without being consumed")
	_check(bool(phone_result.close_menu), "Cell Phone should close the dark menu for its cutscene text")
	var phone_pages : Array = phone_result.messages as Array
	_check(phone_pages.size() == 2
		and String(phone_pages[0]) == "* (You tried to call on the Cell&  Phone.)"
		and String(phone_pages[1]) == "* But it doesn't seem to be&  working."
		and not String(phone_pages[0]).contains("\n")
		and not String(phone_pages[1]).contains("\n"),
		"Cell Phone should queue chapter 1 pages with explicit & line breaks")
	_check(phone_result.sound == "snd_phone_call", "Cell Phone should use the phone call sound")
	_check(_dark.get_storage_count("key_items") == key_count, "Cell Phone usage should not change key item count")

	# ShadowCrystal tracks its used_none flag and changes the second message.
	var crystal_index : int = _index_of("key_items", "shadowcrystal")
	var crystal_first : Dictionary = _dark.use_world_item("key_items", crystal_index, [])
	_check(bool(crystal_first.close_menu) and not bool(crystal_first.consumed),
		"ShadowCrystal should open a dialog without being consumed")
	_check((crystal_first.messages as Array).size() == 2
		and String((crystal_first.messages as Array)[0]) == "* You held the crystal up to&  your eye.",
		"first ShadowCrystal use should show the crystal text with an explicit & line break")
	_check(bool((_dark.to_save_data().flags as Dictionary).get("shadowcrystal.used_none", false)),
		"ShadowCrystal used_none flag should be saved")
	var crystal_second : Dictionary = _dark.use_world_item("key_items", crystal_index, [])
	_check((crystal_second.messages as Array).size() == 1
		and String((crystal_second.messages as Array)[0]) == "* It doesn't seem very useful.",
		"second ShadowCrystal use should show the shorter line")

	# Tension items display the overworld-only dialog and are not consumed.
	_dark.add_item("tensionbit")
	var tension_index : int = _index_of("items", "tensionbit")
	var tension_result : Dictionary = _dark.use_world_item("items", tension_index, [])
	_check(bool(tension_result.close_menu) and not bool(tension_result.consumed)
		and (tension_result.messages as Array).size() == 2,
		"TensionBit in the overworld should show the try-in-battle dialog without consuming")

	_check(light_items.get_raw_array() == light_before,
		"dark item use/toss must not alter the light inventory")
	_dark.reset()


# ---------------------------------------------------------------------------------------
# Save persistence and light/dark independence
# ---------------------------------------------------------------------------------------

func _check_save_persistence_and_isolation() -> void:
	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.reset()
	await _ticks(1)

	_dark = _boot.dark_inventory
	# Customize both worlds differently.
	_dark.toss_item("items", _index_of("items", "glowshard"))
	_dark.add_item("dark_candy")
	_dark.add_item("spookysword")
	var sword_index : int = _index_of("weapons", "spookysword")
	_check(_dark.equip_from_storage("kris", 0, sword_index), "setup: Kris should equip Spookysword before saving")
	_dark.set_party_hp("susie", 37)
	_dark.use_world_item("key_items", _index_of("key_items", "shadowcrystal"), [])
	_check(_dark.swap_items("items", 0, "storage", 2), "setup: swap glowshard into storage slot 2")
	var dark_saved_items : Array[String] = _ids("items").duplicate()
	var dark_saved_storage : Array[String] = _dark.get_storage("storage").to_save_array()
	var dark_saved_equipment : Dictionary = _dark.get_equipment("kris")
	var dark_saved_hp : int = _dark.get_party_hp("susie")

	var light_items : ItemInventory = _boot.items.get_inventory_items()
	var light_phones : ItemInventory = _boot.items.get_inventory_phones()
	light_items.add(ItemService.ItemBandage)
	light_phones.clear()
	var light_saved_items : Array[String] = light_items.get_raw_array().duplicate()
	var light_saved_phones : Array[String] = light_phones.get_raw_array().duplicate()

	_check(_boot.save.save_game("0"), "saving slot 0 should succeed")
	var static_path : String = _test_save_root.path_join("file0").path_join("static.json")
	_check(FileAccess.file_exists(static_path), "static.json should be written")
	var parsed : Variant = JSON.parse_string(FileAccess.get_file_as_string(static_path))
	_check(parsed is Dictionary, "static.json should parse as an object")
	if parsed is Dictionary:
		var units : Dictionary = parsed as Dictionary
		_check(units.has("dark_inventory"), "static.json should contain a separate dark_inventory unit")
		_check(units.has("inventories"), "static.json should still contain the light inventories unit")
		var dark_unit : Variant = units.get("dark_inventory")
		_check(dark_unit is Dictionary and (dark_unit as Dictionary).has("storages")
			and (dark_unit as Dictionary).has("equipment"),
			"dark_inventory unit should persist storages and equipment")
		if dark_unit is Dictionary:
			var dark_storages : Dictionary = (dark_unit as Dictionary).get("storages", {}) as Dictionary
			_check(dark_storages.has("items") and dark_storages.has("key_items")
				and dark_storages.has("weapons") and dark_storages.has("armors")
				and dark_storages.has("storage"),
				"dark_inventory save should serialize all dark storages including storage")
			var stored_storage : Variant = dark_storages.get("storage")
			_check(stored_storage is Array and (stored_storage as Array).size() == 24
				and String((stored_storage as Array)[2]) == "darkburger",
				"dark_inventory save should keep the 24 fixed STORAGE slots")
		var light_unit : Variant = units.get("inventories")
		if dark_unit is Dictionary and light_unit is Dictionary:
			_check(str((light_unit as Dictionary).get("items", [])) != str((dark_unit as Dictionary).get("storages", {})),
				"light and dark inventories should have distinct saved data")

	# Mutate both worlds, including cross-world operations, before loading.
	_dark.reset()
	light_items.clear()
	light_phones.add(ItemService.ItemPhoneTml)
	_check(_boot.save.load_game("0"), "loading slot 0 should succeed")
	_dark = _boot.dark_inventory
	_check(_ids("items") == dark_saved_items,
		"load should restore dark items exactly (got %s)" % str(_ids("items")))
	_check(_dark.get_storage("storage").to_save_array() == dark_saved_storage,
		"load should restore the STORAGE overflow slots exactly")
	_check(_dark.get_equipment("kris") == dark_saved_equipment,
		"load should restore dark equipment")
	_check(_dark.get_party_hp("susie") == dark_saved_hp,
		"load should restore dark party HP")
	_check(bool((_dark.to_save_data().flags as Dictionary).get("shadowcrystal.used_none", false)),
		"load should restore dark item flags")
	_check(_boot.items.get_inventory_items().get_raw_array() == light_saved_items,
		"load should restore light items independently")
	_check(_boot.items.get_inventory_phones().get_raw_array() == light_saved_phones,
		"load should restore light phones independently")

	# Post-load mutations remain independent in both directions.
	var dark_snapshot : Array[String] = _ids("items").duplicate()
	_boot.items.get_inventory_items().add(ItemService.ItemDice)
	_check(_ids("items") == dark_snapshot, "light item changes after load must not touch dark inventory")
	var light_snapshot : Array[String] = _boot.items.get_inventory_items().get_raw_array().duplicate()
	_dark.add_item("darkburger")
	_check(_boot.items.get_inventory_items().get_raw_array() == light_snapshot,
		"dark item changes after load must not touch light inventory")

	# New Game clears both save units and reseeds their independent defaults.
	_boot.save.new_game("1")
	_check(_ids("items") == ["glowshard", "darkburger", "darkburger", "darkburger"],
		"new game should restore the default dark item storage")
	_check(_ids("key_items") == ["cell_phone", "shadowcrystal"],
		"new game should restore default dark key items")
	_check(_ids("storage").is_empty(),
		"new game should clear the STORAGE overflow slots")
	var new_kris_equipment : Dictionary = _dark.get_equipment("kris")
	_check(String(new_kris_equipment.weapon) == "wood_blade"
		and (new_kris_equipment.armor as Array) == ["amber_card", "amber_card"],
		"new game should restore default dark equipment")
	_check(_boot.items.get_inventory_items().get_raw_array()
		== [ItemService.ItemToyKnife, ItemService.ItemFadedRibbon, ItemService.ItemDice],
		"new game should restore the legacy light item defaults")
	_check(_boot.items.get_inventory_phones().get_raw_array() == [ItemService.ItemPhoneTml],
		"new game should restore the legacy light phone defaults")


func _remove_dir_recursive(path : String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return
	for entry : String in dir.get_files():
		dir.remove(entry)
	for entry : String in dir.get_directories():
		_remove_dir_recursive(path.path_join(entry))
	DirAccess.remove_absolute(path)


func _cleanup() -> void:
	if _boot != null:
		if not _original_save_root.is_empty() and _boot.save != null:
			_boot.save.save_root_path = _original_save_root
			_boot.save.reset()
		if _boot.dark_inventory != null:
			_boot.dark_inventory.reset()
		if _boot.items != null:
			_boot.items.reset()
		if _boot.player != null:
			_boot.player.reset()
	if not _test_save_root.is_empty():
		_remove_dir_recursive(_test_save_root)
	await _ticks(2)
