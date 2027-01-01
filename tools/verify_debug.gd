extends SceneTree
## Headless acceptance checks for the hidden runtime Debug Mode.
##
## Run: godot --headless --path . --script res://tools/verify_debug.gd
##
## Covers F9/F10 hidden toggles, CLI --debug parsing, absence from Settings/CONFIG/Controls,
## runtime-only persistence, battle/overworld invincibility, the debug panel commands
## (heal/revive, TP, gold, room warp/reload, world mode, dummy encounter), Give Item, pause/reset
## cleanup, and the Battle dummy encounter integration.

const ROOM_FIXTURE : String = "res://tools/fixtures/m4_room_a.tscn"
const ROOM_FIXTURE_2 : String = "res://tools/fixtures/m2_room_b.tscn"

var _boot : GameBootstrap = null
var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.debug == null:
		printerr("[verify_debug] GameBootstrap/DebugService not initialised")
		quit(1)
		return
	_clear_inputs()
	await _check_hidden_surface()
	await _check_toggle_and_panel()
	_check_commands()
	await _check_battle_invincibility()
	await _check_overworld_invincibility()
	await _check_panel_give_item()
	await _check_room_commands_and_encounter()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_debug] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_debug] FAIL: " + failure)
	print("[verify_debug] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _key_event(code : int) -> InputEventKey:
	var event : InputEventKey = InputEventKey.new()
	event.keycode = code as Key
	event.pressed = true
	return event


func _key(code : int) -> void:
	_boot.debug.handle_key_event(_key_event(code))


func _disable_debug() -> void:
	if _boot.debug.enabled:
		_boot.debug.set_enabled(false)
	_boot.debug.close_panel()
	paused = false
	_boot.world.invulnerable_frames = -1.0
	_boot.world.in_battle = false
	_boot.world.clear_bullets()


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in range(180):
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(2)
			return scene as MapRoom
	return null


func _option_ids(options : Array[Dictionary]) -> Array[String]:
	var ids : Array[String] = []
	for option : Dictionary in options:
		ids.append(String(option.get("id", "")))
	return ids


func _check_hidden_surface() -> void:
	_check(not _boot.debug.enabled and not _boot.debug.invincible
		and not _boot.debug.is_invincible(),
		"Debug Mode should default to disabled and non-invincible")
	_check(DebugService.command_line_requests_debug(PackedStringArray(["--debug"]))
		and not DebugService.command_line_requests_debug(PackedStringArray(["--other"]))
		and not DebugService.command_line_requests_debug(PackedStringArray([])),
		"--debug should parse as the hidden launch switch")
	_check(not InputMap.has_action("debug") and not InputMap.has_action("debug_panel"),
		"Debug keys must not register InputMap actions")
	var rebind_keys : Array = []
	for input_id : int in _boot.settings.get_control_order():
		rebind_keys.append(input_id)
	var control_events_ok : bool = true
	for action : String in ["up", "down", "left", "right", "confirm", "cancel", "menu"]:
		for event : InputEvent in InputMap.action_get_events(action):
			var key : InputEventKey = event as InputEventKey
			if key != null and (key.keycode == KEY_F9 or key.keycode == KEY_F10
					or key.physical_keycode == KEY_F9 or key.physical_keycode == KEY_F10):
				control_events_ok = false
	_check(control_events_ok, "Controls bindings must never include F9/F10")
	var dark_ids : Array[String] = _option_ids(DarkMenuModel.build_config_options(_boot))
	_check(not dark_ids.has("debug") and not dark_ids.has("debug_mode"),
		"DarkMenu CONFIG options must not expose Debug Mode")
	var settings_menu : SettingsMenu = SettingsMenu.open(_boot)
	_check(settings_menu != null, "setup: SettingsMenu should open for the hidden-surface check")
	if settings_menu != null:
		var settings_ids : Array[String] = _option_ids(settings_menu.options())
		_check(not settings_ids.has("debug") and not settings_ids.has("debug_mode"),
			"SettingsMenu options must not expose Debug Mode")
		settings_menu.close()
	await _ticks(2)
	var settings_before : Array[String] = _boot.save.settings_general.keys()
	settings_before.sort()
	_boot.debug.set_enabled(true)
	_boot.debug.set_enabled(false)
	var settings_after : Array[String] = _boot.save.settings_general.keys()
	settings_after.sort()
	_check(settings_before == settings_after,
		"toggling Debug Mode must not write settings.json keys")
	for key : String in settings_after:
		_check(not key.to_lower().contains("debug"),
			"settings zone must not contain a debug key (%s)" % key)
	_check(rebind_keys.size() == 7, "setup: controls order should have 7 core actions")


func _check_toggle_and_panel() -> void:
	_disable_debug()
	_key(KEY_F9)
	_check(_boot.debug.enabled and _boot.debug.invincible and _boot.debug.is_invincible(),
		"F9 should enable Debug Mode with invincibility on")
	_check(_boot.debug.overlay != null and is_instance_valid(_boot.debug.overlay)
		and _boot.debug.overlay.layer == 500 and _boot.debug.overlay.process_mode == Node.PROCESS_MODE_ALWAYS,
		"Debug overlay should live on layer 500 with PROCESS_MODE_ALWAYS")
	_key(KEY_F10)
	_check(_boot.debug.is_panel_open() and paused,
		"F10 should open the debug panel and pause the SceneTree")
	_key(KEY_F10)
	_check(not _boot.debug.is_panel_open() and not paused,
		"F10 again should close the panel and restore pause")
	_key(KEY_F10)
	_boot.debug.overlay.handle_key_code(KEY_ESCAPE)
	_check(not _boot.debug.is_panel_open() and not paused,
		"Escape in the panel should close it and unpause")
	_key(KEY_F9)
	_check(not _boot.debug.enabled and not _boot.debug.is_invincible(),
		"F9 again should disable Debug Mode and invincibility")
	_key(KEY_F10)
	_check(not _boot.debug.is_panel_open(),
		"F10 must not open the panel while Debug Mode is off")
	_key(KEY_F9)
	_boot.debug.toggle_invincible()
	_check(_boot.debug.enabled and not _boot.debug.invincible and not _boot.debug.is_invincible(),
		"invincibility should be independently toggleable inside Debug Mode")
	_boot.debug.toggle_invincible()
	_check(_boot.debug.is_invincible(), "invincibility toggle should restore ON")
	_disable_debug()


func _check_commands() -> void:
	_disable_debug()
	_boot.reset()
	_boot.debug.set_enabled(true)
	_boot.player.hp = 1
	_boot.dark_inventory.set_party_hp("kris", 1)
	_boot.dark_inventory.set_party_hp("susie", 1)
	_boot.dark_inventory.set_party_hp("ralsei", 1)
	_check(_boot.debug.heal_party(), "heal_party should report success")
	_check(_boot.player.hp == _boot.player.hp_max
		and _boot.dark_inventory.get_party_hp("kris") == _boot.dark_inventory.get_party_hp_max("kris")
		and _boot.dark_inventory.get_party_hp("susie") == _boot.dark_inventory.get_party_hp_max("susie")
		and _boot.dark_inventory.get_party_hp("ralsei") == _boot.dark_inventory.get_party_hp_max("ralsei"),
		"heal_party should restore light HP and all dark party HP")
	_check(not _boot.debug.max_tension(), "max_tension should be a no-op outside battle")
	var gold_before : int = _boot.player.gold
	_check(_boot.debug.add_gold(1000) == gold_before + 1000 and _boot.player.gold == gold_before + 1000,
		"add_gold should add D$")
	var mode_before : int = _boot.party.get_world_mode()
	var new_mode : int = _boot.debug.toggle_world_mode()
	_check(new_mode != mode_before and _boot.party.get_world_mode() == new_mode,
		"toggle_world_mode should switch LIGHT/DARK")
	_boot.debug.toggle_world_mode()
	_check(_boot.party.get_world_mode() == mode_before, "toggle_world_mode should switch back")
	var dark_before : int = _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems)
	var dark_result : Dictionary = _boot.debug.give_item("darkburger", DebugService.DarkSource)
	_check(bool(dark_result.success)
		and _boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) == dark_before + 1
		and String(dark_result.message).contains("Darkburger"),
		"Give Item should add a dark item to the dark inventory")
	var light_before : int = _boot.items.get_inventory_items().get_count()
	var light_result : Dictionary = _boot.debug.give_item("stick", DebugService.LightSource)
	_check(bool(light_result.success)
		and _boot.items.get_inventory_items().get_count() == light_before + 1,
		"Give Item should add a light item to the light inventory")
	var invalid_result : Dictionary = _boot.debug.give_item("not_a_real_item")
	_check(not bool(invalid_result.success) and String(invalid_result.message).contains("Unknown"),
		"Give Item should fail cleanly for an unknown item")
	var entries : Array[Dictionary] = _boot.debug.get_debug_items()
	var has_light : bool = false
	var has_dark : bool = false
	for entry : Dictionary in entries:
		if String(entry.get("id", "")) == "stick" and String(entry.get("source", "")) == DebugService.LightSource:
			has_light = true
		if String(entry.get("id", "")) == "darkburger" and String(entry.get("source", "")) == DebugService.DarkSource:
			has_dark = true
	_check(has_light and has_dark, "Give Item list should include both light and dark items")
	_disable_debug()


func _make_battle() -> Battle:
	_boot.party.reset()
	_boot.dialog.clear()
	_boot.encounters.pending_encounter_id = 1
	var battle : Battle = Battle.new()
	battle.name = "VerifyDebugBattle"
	root.add_child(battle)
	battle.set_process(false)
	var ui : BattleUi = battle.ui
	if ui != null:
		ui.auto_update = false
		if ui.background != null:
			ui.background.auto_update = false
		if ui.darkener != null:
			ui.darkener.auto_update = false
		if ui.tension_bar != null:
			ui.tension_bar.auto_update = false
		if ui.menu_layer != null:
			ui.menu_layer.auto_update = false
	await _ticks(1)
	return battle


func _free_battle(battle : Battle) -> void:
	if battle != null and is_instance_valid(battle):
		battle.queue_free()
	await _ticks(2)
	if _boot.player != null:
		_boot.player.set_battle_active(false)


func _check_battle_invincibility() -> void:
	_disable_debug()
	_boot.reset()
	var battle : Battle = await _make_battle()
	_check(battle != null and battle.soul != null and not battle.party_members.is_empty(),
		"setup: real Battle should have a soul and party members")
	if battle == null or battle.soul == null:
		return
	_boot.debug.set_enabled(true)
	var hp_before : Array[int] = []
	for member : BattlePartyMember in battle.party_members:
		hp_before.append(member.hp if member != null else -1)
	var player_hp : int = _boot.player.hp
	var hit : Array[BattlePartyMember] = battle.hurt_party(999, "ALL")
	_check(hit.is_empty(), "debug invincibility should make hurt_party return no damaged members")
	var hp_same : bool = true
	for i : int in range(battle.party_members.size()):
		var member : BattlePartyMember = battle.party_members[i]
		if member != null and member.hp != hp_before[i]:
			hp_same = false
	_check(hp_same and _boot.player.hp == player_hp,
		"debug invincibility should stop all battle party damage")
	var soul_inv_before : int = battle.soul.inv
	battle.call_soul_event_hurt()
	_check(battle.soul.inv == soul_inv_before,
		"debug invincibility should skip soul hurt/invulnerability and shake effects")
	var bullet : BattleBullet = BattleBullet.new()
	bullet.battle = battle
	bullet.damage = 50
	bullet.target_mode = "ALL"
	bullet.destroy_on_hit = true
	battle.bullets.append(bullet)
	bullet.on_soul_collision()
	_check(bullet.destroyed and hp_same,
		"debug invincibility should still consume destroy_on_hit bullets without damage")
	_boot.debug.set_invincible(false)
	var hit_again : Array[BattlePartyMember] = battle.hurt_party(10, "ALL")
	_check(not hit_again.is_empty()
		and battle.party_members[0] != null and battle.party_members[0].hp < hp_before[0],
		"turning invincibility off should restore normal battle damage")
	battle.set_tension(0.0)
	_check(_boot.debug.max_tension() and is_equal_approx(battle.get_tension(), battle.get_max_tension()),
		"Max TP debug command should fill battle TP")
	battle.party_members[0].take_damage(9999)
	_check(battle.party_members[0].hp <= 0 and battle.party_members[0].down,
		"setup: party member should be down before debug revive")
	_check(_boot.debug.heal_party()
		and battle.party_members[0].hp == battle.party_members[0].hp_max
		and not battle.party_members[0].down,
		"heal_party should revive and fully heal battle party members")
	_disable_debug()
	await _free_battle(battle)


func _check_overworld_invincibility() -> void:
	_disable_debug()
	_boot.reset()
	_boot.world.in_battle = true
	_boot.world.invulnerable_frames = -1.0
	var kris_before : int = _boot.dark_inventory.get_party_hp("kris")
	_boot.debug.set_enabled(true)
	var blocked : bool = _boot.world.hurt_party(10, "ALL")
	_check(not blocked and _boot.dark_inventory.get_party_hp("kris") == kris_before
		and _boot.world.invulnerable_frames == -1.0,
		"debug invincibility should block overworld party damage and invulnerability frames")
	var bullet : WorldBullet = _boot.world.spawn_bullet(null, 0.0, 0.0, {"damage": 10})
	bullet.destroy_on_hit = true
	var hp_before_bullet : int = _boot.dark_inventory.get_party_hp("kris")
	bullet.on_collide(_boot.world.soul)
	_check(bullet.finished and _boot.dark_inventory.get_party_hp("kris") == hp_before_bullet,
		"debug invincibility should block overworld bullet damage and consume destroy_on_hit bullets")
	_boot.debug.set_invincible(false)
	var bullet2 : WorldBullet = _boot.world.spawn_bullet(null, 0.0, 0.0, {"damage": 10})
	bullet2.destroy_on_hit = true
	var hp_before_hit : int = _boot.dark_inventory.get_party_hp("kris")
	bullet2.on_collide(_boot.world.soul)
	_check(_boot.dark_inventory.get_party_hp("kris") < hp_before_hit
		and _boot.world.invulnerable_frames >= 0.0,
		"turning invincibility off should restore overworld bullet damage and invulnerability")
	_disable_debug()


func _check_panel_give_item() -> void:
	_disable_debug()
	_boot.reset()
	_boot.debug.set_enabled(true)
	_key(KEY_F10)
	var overlay : DebugOverlay = _boot.debug.overlay
	_check(overlay != null and overlay.panel_open and paused,
		"setup: panel should open for interaction checks")
	if overlay == null:
		return
	var item_row : int = DebugOverlay.MAIN_ROW_IDS.find("item")
	for _i : int in range(item_row):
		overlay.handle_key_code(KEY_DOWN)
	_check(overlay.selected_index == item_row, "Down should move selection to Give Item")
	overlay.handle_key_code(KEY_ENTER)
	_check(overlay.panel_mode == DebugOverlay.PanelMode.GIVE_ITEM and not overlay._items.is_empty(),
		"Confirm on Give Item should open the item list")
	var before_count : int = _boot.items.get_inventory_items().get_count()
	overlay.handle_key_code(KEY_ENTER)
	_check(_boot.items.get_inventory_items().get_count() == before_count + 1
		and overlay.status_ok,
		"Confirm in Give Item should give the selected light item")
	overlay.handle_key_code(KEY_X)
	_check(overlay.panel_mode == DebugOverlay.PanelMode.MAIN,
		"Cancel in Give Item should return to the main debug panel")
	var gold_row : int = DebugOverlay.MAIN_ROW_IDS.find("gold")
	for _i : int in range(overlay.selected_index):
		overlay.handle_key_code(KEY_UP)
	for _i : int in range(gold_row):
		overlay.handle_key_code(KEY_DOWN)
	_check(overlay.selected_index == gold_row, "Down should move selection to Add D$")
	var gold_before : int = _boot.player.gold
	overlay.handle_key_code(KEY_ENTER)
	_check(_boot.player.gold == gold_before + DebugService.GoldStep,
		"Confirm on Add D$ should add gold through the panel")
	overlay.handle_key_code(KEY_ESCAPE)
	_check(not overlay.panel_open and not paused,
		"Escape should close the panel and unpause from interaction checks")
	_boot.debug.reset()
	_check(not paused and _boot.debug.enabled and not _boot.debug.is_panel_open(),
		"Debug reset should unpause/close panel while keeping Debug Mode enabled")
	_disable_debug()


func _check_room_commands_and_encounter() -> void:
	_disable_debug()
	_boot.reset()
	var room : MapRoom = await _change_room(ROOM_FIXTURE)
	_check(room != null, "setup: fixture room should load for debug room commands")
	if room == null:
		return
	_boot.debug.set_enabled(true)
	var targets : Array[Dictionary] = _boot.debug.get_warp_rooms()
	_check(targets.size() >= 5 and _boot.debug.get_current_room_path() == ROOM_FIXTURE,
		"warp target list should contain the built-in rooms")
	_check(_boot.debug.warp_room(ROOM_FIXTURE_2), "warp_room should accept an existing scene path")
	for _i : int in range(180):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE_2:
			break
	_check(current_scene != null and current_scene.scene_file_path == ROOM_FIXTURE_2,
		"warp_room should change to the requested scene")
	room = await _change_room(ROOM_FIXTURE)
	_check(room != null, "setup: fixture room should reload before dummy encounter")
	if room == null:
		return
	_check(_boot.debug.trigger_dummy_encounter(),
		"Debug command should trigger the built-in dummy encounter")
	_check(_boot.encounters.pending_encounter_id == EncounterService.DummyEncounterId,
		"dummy encounter request should set pending encounter id 1")
	for _i : int in range(180):
		await _ticks(1)
		if current_scene != null and current_scene.scene_file_path == EncounterService.BattleScenePath:
			break
	_check(current_scene != null and current_scene.scene_file_path == EncounterService.BattleScenePath,
		"debug dummy encounter should enter room_battle")
	var battle : Battle = _boot.debug.get_active_battle()
	_check(battle != null and battle.encounter_id == EncounterService.DummyEncounterId
		and battle.menu_dialog == LangService.translate("battle.encounter.dummy", "* The tutorial begins...?"),
		"debug dummy encounter should start encounter 1 with the dummy encounter text")
	_disable_debug()


func _cleanup() -> void:
	_disable_debug()
	_boot.debug.close_panel()
	paused = false
	_clear_inputs()
	if _boot != null and _boot.world != null and _boot.world.ui_layer != null:
		for child : Node in _boot.world.ui_layer.get_children():
			if child is SettingsMenu or child is DarkMenu:
				child.queue_free()
	await _ticks(2)
