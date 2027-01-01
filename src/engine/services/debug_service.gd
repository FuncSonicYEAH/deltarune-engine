class_name DebugService
extends GameService
## Runtime-only developer/debug mode.
##
## F9 toggles Debug Mode, F10 opens the debug panel while Debug Mode is on. Debug state is never
## written to settings.json or save files and has no entries in any Settings/CONFIG/Controls UI.

signal changed

const ToggleKey : Key = KEY_F9
const PanelKey : Key = KEY_F10
const LaunchArg : String = "--debug"
const GoldStep : int = 1000
const LightSource : String = "light"
const DarkSource : String = "dark"

const WarpRoomScenes : Array[String] = [
	"res://src/game/rooms/room_area_0.tscn",
	"res://src/game/rooms/room_dark_demo.tscn",
	"res://src/game/rooms/room_dark_demo_inner.tscn",
	"res://src/game/rooms/room_battle.tscn",
	"res://src/game/rooms/room_shop.tscn",
	"res://src/game/rooms/room_menu.tscn",
	"res://src/game/rooms/room_chapter_select.tscn",
	"res://src/game/rooms/room_gameover.tscn",
	"res://src/game/rooms/room_settings.tscn",
]

## Master switch (F9 / --debug).
var enabled : bool = false
## God-mode damage blocking; automatically enabled when Debug Mode is enabled.
var invincible : bool = false
## Debug HUD/panel overlay attached to World.
var overlay : DebugOverlay = null


func init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(true)
	if command_line_requests_debug(OS.get_cmdline_args()) \
			or command_line_requests_debug(OS.get_cmdline_user_args()):
		enabled = true
		invincible = true
	else:
		enabled = false
		invincible = false


## True when one of the raw command-line argument arrays requests Debug Mode.
static func command_line_requests_debug(args : PackedStringArray) -> bool:
	for arg : String in args:
		if arg == LaunchArg:
			return true
	return false


## Called on GameBootstrap.reset()/return-to-title. Keeps Debug Mode runtime state, closes the
## panel and restores pause state.
func reset() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.on_service_reset()


func uninit() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.close_panel()
		overlay.queue_free()
	overlay = null


## Called once by GameBootstrap after World.init(). Creates the persistent HUD/panel layer.
func attach_world(world : Node) -> void:
	if world == null:
		return
	if overlay != null and is_instance_valid(overlay):
		if overlay.get_parent() == world:
			overlay.on_debug_changed()
			return
		overlay.close_panel()
		overlay.queue_free()
		overlay = null
	overlay = DebugOverlay.new()
	overlay.name = "DebugOverlay"
	overlay.debug_service = self
	world.add_child(overlay)
	overlay.on_debug_changed()


static func damage_blocked() -> bool:
	var boot : GameBootstrap = GameBootstrap.instance
	return boot != null and boot.debug != null and boot.debug.is_invincible()


func is_invincible() -> bool:
	return enabled and invincible


func set_enabled(value : bool) -> void:
	if enabled == value:
		return
	enabled = value
	invincible = value
	if not enabled and overlay != null and is_instance_valid(overlay):
		overlay.close_panel()
	if overlay != null and is_instance_valid(overlay):
		overlay.on_debug_changed()
	changed.emit()


func set_invincible(value : bool) -> void:
	if invincible == value:
		return
	invincible = value
	if overlay != null and is_instance_valid(overlay):
		overlay.on_debug_changed()
	changed.emit()


func toggle_invincible() -> bool:
	set_invincible(not invincible)
	return invincible


func toggle_panel() -> void:
	if not enabled or overlay == null or not is_instance_valid(overlay):
		return
	overlay.toggle_panel()


func close_panel() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.close_panel()


func is_panel_open() -> bool:
	return overlay != null and is_instance_valid(overlay) and overlay.panel_open


## Raw key handling shared by _input and headless tests.
func handle_key_event(event : InputEvent) -> bool:
	var key : InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return false
	var code : int = key.keycode if key.keycode != 0 else key.physical_keycode
	if code == int(ToggleKey):
		set_enabled(not enabled)
		return true
	if code == int(PanelKey) and enabled:
		toggle_panel()
		return true
	return false


func _input(event : InputEvent) -> void:
	if handle_key_event(event):
		if is_inside_tree():
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------------------
# Debug commands
# ---------------------------------------------------------------------------------------

func get_active_battle() -> Battle:
	if not is_inside_tree():
		return null
	var tree : SceneTree = get_tree()
	if tree == null:
		return null
	var node : Node = tree.get_first_node_in_group(Battle.BattleGroupName)
	if node is Battle and is_instance_valid(node):
		return node as Battle
	return null


## Restores current party HP in both the dark inventory and the active battle, reviving downed
## party members. Light-world PlayerService HP is restored too.
func heal_party() -> bool:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null:
		return false
	if boot_.dark_inventory != null and boot_.party != null:
		for actor_id : StringName in boot_.party.get_party_ids():
			var base_id : String = DarkInventoryService.base_id_for_actor(actor_id)
			if base_id.is_empty() or not DarkInventoryService.BaseStats.has(base_id):
				continue
			boot_.dark_inventory.set_party_hp(base_id, boot_.dark_inventory.get_party_hp_max(base_id))
	if boot_.player != null:
		if boot_.player.hp_max > 0:
			boot_.player.hp = boot_.player.hp_max
		else:
			boot_.player.hp = maxi(1, boot_.player.hp)
	var battle : Battle = get_active_battle()
	if battle != null:
		for member : BattlePartyMember in battle.party_members:
			if member == null:
				continue
			member.hp = maxi(member.hp_max, 1)
			member.down = false
			member.sleeping = false
			member.defending = false
			member.hurt_timer = 0.0
			member.hurt_flash = 0.0
			member.reset_head_icon()
			if member.base_id == "kris" and boot_.player != null:
				boot_.player.hp = member.hp
	return true


func max_tension() -> bool:
	var battle : Battle = get_active_battle()
	if battle == null:
		return false
	battle.set_tension(battle.get_max_tension())
	return true


## Adds D$ and returns the new total, or -1 when there is no player.
func add_gold(amount : int = GoldStep) -> int:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or boot_.player == null:
		return -1
	boot_.player.gold = maxi(0, boot_.player.gold + amount)
	return boot_.player.gold


## All item ids registered in the light and dark item registries for the Give Item list.
func get_debug_items() -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	var boot_ : GameBootstrap = _boot()
	if boot_ == null:
		return result
	if boot_.items != null and boot_.items.get_type_manager() != null:
		for item_id : String in boot_.items.get_type_manager().get_ids():
			result.append({
				"id": item_id,
				"name": boot_.items.get_name_or_fallback(item_id),
				"source": LightSource,
			})
	if boot_.dark_inventory != null:
		for item_id : String in boot_.dark_inventory.get_item_ids_registered():
			result.append({
				"id": item_id,
				"name": boot_.dark_inventory.get_item_name(item_id),
				"source": DarkSource,
			})
	return result


## Gives one item to the matching inventory. Returns {success, message, item_id, source, name}.
func give_item(item_id : String, source : String = "") -> Dictionary:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null:
		return _item_result(false, item_id, source, "", "No game")
	var chosen : String = source.to_lower()
	if chosen.is_empty():
		if boot_.dark_inventory != null and boot_.dark_inventory.has_item_type(item_id):
			chosen = DarkSource
		elif boot_.items != null and boot_.items.get_type_manager() != null \
				and boot_.items.get_type_manager().contains(item_id):
			chosen = LightSource
		else:
			return _item_result(false, item_id, "", "", "Unknown item: " + item_id)
	if chosen == DarkSource:
		if boot_.dark_inventory == null:
			return _item_result(false, item_id, chosen, "", "Dark inventory unavailable")
		var dark_def : DarkItemDef = boot_.dark_inventory.get_item(item_id)
		if dark_def == null:
			return _item_result(false, item_id, chosen, "", "Unknown dark item: " + item_id)
		var dark_name : String = dark_def.get_name()
		if boot_.dark_inventory.add_item(item_id):
			return _item_result(true, item_id, chosen, dark_name, "Gave %s [dark]" % dark_name)
		return _item_result(false, item_id, chosen, dark_name, "Dark storage full: " + dark_name)
	if chosen == LightSource:
		if boot_.items == null:
			return _item_result(false, item_id, chosen, "", "Light inventory unavailable")
		var light_def : ItemType = boot_.items.get_item(item_id)
		if light_def == null:
			return _item_result(false, item_id, chosen, "", "Unknown light item: " + item_id)
		var light_name : String = light_def.get_name()
		var inventory : ItemInventory = boot_.items.get_inventory_items()
		if inventory != null and inventory.add(item_id):
			return _item_result(true, item_id, chosen, light_name, "Gave %s [light]" % light_name)
		return _item_result(false, item_id, chosen, light_name, "Light items full: " + light_name)
	return _item_result(false, item_id, chosen, "", "Unknown item source: " + chosen)


static func _item_result(success : bool, item_id : String, source : String, item_name : String,
		message : String) -> Dictionary:
	return {
		"success": success,
		"item_id": item_id,
		"source": source,
		"name": item_name,
		"message": message,
	}


## Starts the built-in overworld dummy encounter (id 1) through EncounterService.
func trigger_dummy_encounter() -> bool:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or boot_.encounters == null:
		return false
	if boot_.player != null and boot_.player.is_in_battle:
		return false
	if boot_.world != null and boot_.world.current_room == null:
		return false
	if not boot_.encounters.is_exists(EncounterService.DummyEncounterId):
		return false
	return boot_.encounters.start(EncounterService.DummyEncounterId)


func get_warp_rooms() -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	for path : String in WarpRoomScenes:
		if ResourceLoader.exists(path):
			result.append({
				"path": path,
				"name": path.get_file().get_basename(),
			})
	return result


func get_current_room_path() -> String:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or not is_inside_tree():
		return ""
	var tree : SceneTree = get_tree()
	if tree != null and tree.current_scene != null \
			and not tree.current_scene.scene_file_path.is_empty():
		return tree.current_scene.scene_file_path
	if boot_.world != null and boot_.world.current_room != null:
		return boot_.world.current_room.scene_file_path
	return ""


func warp_room(scene_path : String) -> bool:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or boot_.world == null:
		return false
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return false
	boot_.world.change_room(scene_path)
	return true


func reload_current_room() -> bool:
	var current : String = get_current_room_path()
	if current.is_empty():
		return false
	return warp_room(current)


func toggle_world_mode() -> int:
	var boot_ : GameBootstrap = _boot()
	if boot_ == null or boot_.party == null:
		return -1
	var current : int = boot_.party.get_world_mode()
	var next : int = OverworldRules.WorldMode.LIGHT \
		if current == OverworldRules.WorldMode.DARK else OverworldRules.WorldMode.DARK
	boot_.party.set_world_mode(next)
	return next


func _boot() -> GameBootstrap:
	return boot if boot != null else GameBootstrap.instance
