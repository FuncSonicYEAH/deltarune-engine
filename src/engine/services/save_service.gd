class_name SaveService
extends GameService
## Port of scripts/Storage_InitUninit, scripts/Storage_Custom and the Storage_Custom_* zone scripts:
## the zone/unit save system (static, dynamic, settings, temp, info) persisted as JSON files under
## user://saves/<GameSaveName>/.
##
## GML addresses data through a global manager (global._storage_manager) and global._save_slot. The port
## owns the same five storages, exposes the cached "general" zones the GML cached in globals, and keeps
## the current slot in save_slot. All disk access stays inside save_root_path (default SaveRoot).
## The reference only ever calls Storage_SaveGame/LoadGame/Storage_SaveDynamic; the settings storage is
## loaded at init() here because the ported settings room needs persistent options.

static var instance : SaveService = null

## Port of scripts/Storage_Custom/Storage_Custom.gml's GAME_SAVE_NAME folder.
const SaveRoot : String = "user://saves/" + GameMacros.GameSaveName

## File name registered by scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
const StaticFileName : String = "static.json"

## File name registered by scripts/Storage_Custom_Dynamic/Storage_Custom_Dynamic.gml.
const DynamicFileName : String = "dynamic.json"

## File name registered by scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
const InfoFileName : String = "info.json"

## File name registered by scripts/Storage_Custom_Settings/Storage_Custom_Settings.gml.
const SettingsFileName : String = "settings.json"

## Unit id "general" used by every Storage_Custom_* zone script.
const UnitGeneral : String = "general"

## Unit id "inventories" registered by scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
const UnitInventories : String = "inventories"

## Unit id "dark_inventory" for the independent Deltarune dark-world inventory/equipment state.
const UnitDarkInventory : String = "dark_inventory"

## Unit id "flag_compat" registered by scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
const UnitFlagCompat : String = "flag_compat"

## Deltarune overworld snapshot unit added alongside the ported static units.
const UnitOverworld : String = "overworld"

## Settings key holding the language id (port extension; the reference settings room is empty).
const SettingsKeyLanguage : String = "language"

## Settings key holding the frame skip amount, equivalent to world._frame_skip in objects/world/Create_0.gml.
const SettingsKeyFrameSkip : String = "frame_skip"

## Settings key holding the game speed multiplier (port extension for the settings room).
const SettingsKeyGameSpeed : String = "game_speed"

## Global settings keys (Kristal config equivalents: masterVolume/simplifyVFX/fullscreen/autoRun).
const SettingsKeyMasterVolume : String = "master_volume"
const SettingsKeySimplifyVfx : String = "simplify_vfx"
const SettingsKeyFullscreen : String = "fullscreen"
const SettingsKeyAutoRun : String = "auto_run"
const SettingsKeyKeybinds : String = "keybinds"
## Hidden global frame cap (0 = uncapped / display refresh). Not shown in the CONFIG screens.
const SettingsKeyMaxFps : String = "max_fps"

## Default language id, matching assets/locale/list.txt in the reference project.
const DefaultLanguage : String = "english"

## Default game speed multiplier.
const DefaultGameSpeed : float = 1.0

## Kristal config defaults (getDefaultConfig): masterVolume 0.6, simplifyVFX/fullscreen/autoRun OFF.
const DefaultMasterVolume : float = 0.6
const DefaultSimplifyVfx : bool = false
const DefaultFullscreen : bool = false
const DefaultAutoRun : bool = false
## Default global frame cap (30 FPS). 0 still means uncapped when set explicitly.
const DefaultMaxFps : int = 30

## Number of player-visible save files (Deltarune / Kristal SaveMenu slots 1..3, stored as
## directories file0..file2 so existing slot "0" saves keep working).
const SlotCount : int = 3

## Slot key used when none was chosen yet (legacy single-slot API default).
const DefaultSlot : String = "0"

var _current_room_name : String = ""
var _has_current_room_name : bool = false

## Save folder used for every path this service builds. Defaults to SaveRoot; tests point it at a
## throwaway folder so their saves never touch the player's data.
var save_root_path : String = SaveRoot

## Port of global._save_slot in scripts/Storage_Custom/Storage_Custom.gml (a string here, "0" by default).
var save_slot : String = "0"

## Port of Storage_GetStatic() in scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
var static_res : SaveStorage = null

## Port of Storage_GetDynamic() in scripts/Storage_Custom_Dynamic/Storage_Custom_Dynamic.gml.
var dynamic_res : SaveStorage = null

## Port of Storage_GetSettings() in scripts/Storage_Custom_Settings/Storage_Custom_Settings.gml.
var settings_res : SaveStorage = null

## Port of Storage_GetTemp() in scripts/Storage_Custom_Temp/Storage_Custom_Temp.gml (memory only, no file).
var temp_res : SaveStorage = null

## Port of Storage_GetInfo() in scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
var info_res : SaveStorage = null

## Port of global._storage_cache_static_general in scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
var static_general : SaveZone = SaveZone.new()

## Port of the "flag_compat" StorageZoneStruct in scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
var static_flag_compat : SaveZone = SaveZone.new()

## Deltarune overworld snapshot (world mode, room scene, savepoint marker, facing, party ids).
var overworld_save : SaveOverworldUnit = null

## Independent dark-world inventory/equipment save unit (static.json unit "dark_inventory").
var dark_inventory_save : SaveDarkInventoryUnit = null

## Save-point location handed over by [SavePointEvent] until the next save attempt/panel close.
var _overworld_save_request : Dictionary = {}
var _has_overworld_save_request : bool = false

## Port of global._storage_cache_dynamic_general in scripts/Storage_Custom_Dynamic/Storage_Custom_Dynamic.gml.
var dynamic_general : SaveZone = SaveZone.new()

## Port of global._storage_cache_settings_general in scripts/Storage_Custom_Settings/Storage_Custom_Settings.gml.
var settings_general : SaveZone = SaveZone.new()

## Port of global._storage_cache_temp_general in scripts/Storage_Custom_Temp/Storage_Custom_Temp.gml.
var temp_general : SaveZone = SaveZone.new()

## Port of global._storage_cache_info_general in scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
var info_general : SaveZone = SaveZone.new()

## Port hook for the Player_CustomInitialData() call at the end of the New Game branch in
## objects/menu/Alarm_0.gml; PlayerService installs its defaults here (a Callable).
var initial_data_factory : Callable = Callable()

## Port of room_get_name(room) usage in Storage_SaveGame of scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
var current_room_name : String:
	get:
		if _has_current_room_name:
			return _current_room_name
		var tree : SceneTree = get_tree() if is_inside_tree() else null
		var scene : Node = tree.current_scene if tree != null else null
		return "" if scene == null else String(scene.name)

## Language id stored in the settings zone; default "english" (port extension for the settings room).
var language : String:
	get:
		return settings_general.get_string(SettingsKeyLanguage, DefaultLanguage)
	set(value):
		settings_general.set_value(SettingsKeyLanguage, DefaultLanguage if value.is_empty() else value)

## Game speed multiplier stored in the settings zone (port extension for the settings room).
var game_speed : float:
	get:
		return settings_general.get_double(SettingsKeyGameSpeed, DefaultGameSpeed)
	set(value):
		settings_general.set_value(SettingsKeyGameSpeed, value)

var _active_save_root : String:
	get:
		return SaveRoot if save_root_path.is_empty() else save_root_path


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


## Port of Storage_Init() in scripts/Storage_InitUninit/Storage_InitUninit.gml plus the settings load extension.
func init() -> void:
	_build_storages()
	load_settings()


## Replacement for the GML delete of global._storage_manager in Storage_Uninit: rebuild every zone and reload settings.
func reset() -> void:
	save_slot = "0"
	clear_overworld_save_request()
	_build_storages()
	load_settings()


## Port of Storage_Uninit() in scripts/Storage_InitUninit/Storage_InitUninit.gml.
func uninit() -> void:
	if instance == self:
		instance = null


## Canonical slot directory key for a 0-based file index (0 -> "0", 1 -> "1", 2 -> "2").
static func slot_key(index : int) -> String:
	return str(index)


## 0-based file index for a slot key, or -1 when the key is not one of the three save files.
static func slot_index(slot : String) -> int:
	if not slot.is_valid_int():
		return -1
	var index : int = slot.to_int()
	if index < 0 or index >= SlotCount or slot != str(index):
		return -1
	return index


## True when [param slot] is one of the canonical save slot keys "0".."2".
static func is_valid_slot(slot : String) -> bool:
	return slot_index(slot) >= 0


## All canonical save slot keys in file order.
static func get_slot_keys() -> Array[String]:
	var keys : Array[String] = []
	for index : int in range(SlotCount):
		keys.append(slot_key(index))
	return keys


## Path of a file inside a specific slot directory, independent of the current save_slot.
func _slot_file_path(slot : String, file_name : String) -> String:
	return _active_save_root.trim_suffix("/") + "/file" + slot + "/" + file_name


## Port of Storage_MakeGetFilePathFunc(useSlots, fileName) in scripts/Storage_Custom/Storage_Custom.gml.
## use_slots: true for per-slot files (static/dynamic/info), false for settings.
## file_name: file name inside the save folder.
func make_get_file_path(use_slots : bool, file_name : String) -> String:
	if use_slots:
		return _slot_file_path(save_slot, file_name)
	return _active_save_root.trim_suffix("/") + "/" + file_name


## Port of Storage_SetSaveSlot(slot) in scripts/Storage_Custom/Storage_Custom.gml.
func set_save_slot(slot : String) -> bool:
	if slot.is_empty():
		push_warning("Save slot cannot be empty!")
		return false

	save_slot = slot
	return true


## Port of Storage_GetSaveSlot() in scripts/Storage_Custom/Storage_Custom.gml.
func get_save_slot() -> String:
	return save_slot


## Overrides the room name reported to the info zone (tests and scenes without a current scene).
func set_current_room_name(room_name : Variant) -> void:
	if room_name == null:
		_current_room_name = ""
		_has_current_room_name = false
	else:
		_current_room_name = str(room_name)
		_has_current_room_name = true


## Port of Storage_SaveGame() in scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
## GML reads Player_GetLv()/Player_GetName(); those are the static zone's "lv"/"name" flags, read here
## directly with the same defaults (1 and "???").
func save_game(slot : String = "0") -> bool:
	if not set_save_slot(slot):
		return false

	# Reference: every Player_Set* writes Storage_GetStaticGeneral() directly and Storage_SaveGame
	# reads Player_GetLv()/Player_GetName() from that same zone. The port caches the record in
	# PlayerService, so flush it into the zone before building info.json.
	sync_player_to_static()
	_write_overworld_save_snapshot()

	var room_name_value : String = current_room_name
	static_general.set_value(Flags.StaticRoom, room_name_value)
	info_general.set_value(Flags.InfoName, static_general.get_value(Flags.StaticName, "???"))
	info_general.set_value(Flags.InfoLv, static_general.get_value(Flags.StaticLv, 1))
	info_general.set_value(Flags.InfoTime, static_general.get_value(Flags.StaticTime, 0))
	info_general.set_value(Flags.InfoRoom, room_name_value)

	var static_saved : bool = static_res.save_to_file()
	var info_saved : bool = info_res.save_to_file()
	return static_saved and info_saved


## Port of Storage_LoadGame() in scripts/Storage_InitUninit/Storage_InitUninit.gml (static then dynamic only).
## GML ignores both LoadFromFile results. The port returns the static result, because that file is the save
## itself, and treats dynamic.json as best effort: Storage_SaveGame only writes static/info, so a freshly
## saved slot legitimately has no dynamic.json.
func load_game(slot : String = "0") -> bool:
	if not set_save_slot(slot):
		return false

	clear_overworld_save_request()
	var static_loaded : bool = static_res.load_from_file()
	dynamic_res.load_from_file()
	if static_loaded:
		_restore_player_from_static()
		_apply_overworld_save_to_game()
		# FLAG_STATIC_TIME comes back with the static zone; the persistent world object reads the
		# new value (reference objects/menu + objects/world keep counting from the loaded time).
		if GameBootstrap.instance != null and GameBootstrap.instance.world != null:
			GameBootstrap.instance.world.sync_seconds()

	return static_loaded


## Port of Storage_GetInfo() reading its file (the reference only writes info.json inside Storage_SaveGame).
## objects/menu/Other_10.gml:17-18 and objects/ui_save/Other_10.gml:4-5 call
## s.ClearData(); s.LoadFromFile(); before reading the info zone. Clearing first matters when the
## file is missing or corrupt after an earlier successful read: the summary must fall back to the
## zone defaults (EMPTY / LV 0 / 0:00 / --) instead of showing the previously loaded slot.
## With a non-empty [param slot] the current slot is switched first (multi-save UI); empty keeps
## the legacy behaviour of reading the current save_slot.
func load_info(slot : String = "") -> bool:
	if not slot.is_empty():
		if not set_save_slot(slot):
			return false
	info_res.clear_data()
	return info_res.load_from_file()


## Reads one slot's info.json into a fresh SaveZone without changing the active save_slot or
## the info_general cache. Empty / missing files return an empty zone. Used by the multi-file
## save/load list to render every slot's name, LV, playtime and room.
func read_slot_info(slot : String) -> SaveZone:
	var zone : SaveZone = SaveZone.new()
	if slot.is_empty() or not has_save(slot):
		return zone
	var text : Variant = SaveStorage.read_all_text(_slot_file_path(slot, InfoFileName))
	if not (text is String):
		return zone
	var root : SaveZone = SaveZone.new()
	if not root.from_json(text as String):
		return zone
	var general : Variant = root.get_value(UnitGeneral)
	if general is Dictionary:
		zone.on_read(general)
	return zone


## Port of Storage_SaveDynamic() in scripts/Storage_Custom_Dynamic/Storage_Custom_Dynamic.gml.
func save_dynamic() -> bool:
	return dynamic_res.save_to_file()


## Loads the dynamic zone only, mirroring the Dynamic.LoadFromFile() call of Storage_LoadGame.
func load_dynamic() -> bool:
	return dynamic_res.load_from_file()


## Loads the static zone only, mirroring the Static.LoadFromFile() call of Storage_LoadGame.
func load_static() -> bool:
	return static_res.load_from_file()


## Port of the New Game branch in objects/menu/Alarm_0.gml.
## GML clears static and dynamic, reloads dynamic, then calls Player_CustomInitialData();
## the last step runs through <c>initial_data_factory</c> because the player lives in PlayerService.
func new_game(slot : String = "0") -> bool:
	if not set_save_slot(slot):
		return false

	clear_overworld_save_request()
	static_res.clear_data()
	dynamic_res.clear_data()
	var dynamic_loaded : bool = dynamic_res.load_from_file()
	# Reference objects/menu/Alarm_0.gml calls Player_CustomInitialData() directly after clearing
	# the static zone. GameBootstrap binds the factory at startup; the GameBootstrap fallback keeps
	# SaveService.new_game working when called directly on a freshly built service.
	var factory : Callable = initial_data_factory
	if not factory.is_valid() and GameBootstrap.instance != null and GameBootstrap.instance.player != null:
		factory = Callable(GameBootstrap.instance.player, "custom_initial_data")
	if factory.is_valid():
		factory.call()
	# Player_CustomInitialData writes the eleven initial flags straight into the static zone in
	# the reference; mirror that so the zone holds them right after New Game.
	sync_player_to_static()
	if GameBootstrap.instance != null and GameBootstrap.instance.world != null:
		GameBootstrap.instance.world.sync_seconds()
	return dynamic_loaded


## True when file<slot>/info.json exists, i.e. a Storage_SaveGame ran for that slot.
func has_save(slot : String = "0") -> bool:
	if slot.is_empty():
		return false

	return FileAccess.file_exists(_slot_file_path(slot, InfoFileName))

## Directory holding one save file ("file0".."file2").
func _slot_dir_path(slot : String) -> String:
	return _active_save_root.trim_suffix("/") + "/file" + slot


func _remove_dir_recursive(path : String) -> bool:
	if not DirAccess.dir_exists_absolute(path):
		return true
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return false
	var ok : bool = true
	dir.list_dir_begin()
	var entry : String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child : String = path.path_join(entry)
			if dir.current_is_dir():
				ok = _remove_dir_recursive(child) and ok
			else:
				ok = DirAccess.remove_absolute(child) == OK and ok
		entry = dir.get_next()
	dir.list_dir_end()
	return DirAccess.remove_absolute(path) == OK and ok


func _copy_dir_recursive(source_path : String, target_path : String) -> bool:
	var make_error : Error = DirAccess.make_dir_recursive_absolute(target_path)
	if make_error != OK and make_error != ERR_ALREADY_EXISTS:
		return false
	var dir : DirAccess = DirAccess.open(source_path)
	if dir == null:
		return false
	var ok : bool = true
	dir.list_dir_begin()
	var entry : String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var source_child : String = source_path.path_join(entry)
			var target_child : String = target_path.path_join(entry)
			if dir.current_is_dir():
				ok = _copy_dir_recursive(source_child, target_child) and ok
			else:
				ok = DirAccess.copy_absolute(source_child, target_child) == OK and ok
		entry = dir.get_next()
	dir.list_dir_end()
	return ok


## Erases one of the three save files (Kristal eraseData("file_N")). The active save_slot is not
## changed, but stale cached info is cleared when it pointed at the erased file.
func erase_slot(slot : String = "0") -> bool:
	if not is_valid_slot(slot) or not has_save(slot):
		return false
	var ok : bool = _remove_dir_recursive(_slot_dir_path(slot))
	if ok and save_slot == slot:
		info_general.on_clear()
	return ok


## Copies one complete save file to another slot (Kristal copy function): every file in the
## slot directory is duplicated and the destination is replaced. The source slot is untouched.
func copy_slot(source_slot : String, target_slot : String) -> bool:
	if not is_valid_slot(source_slot) or not is_valid_slot(target_slot):
		return false
	if source_slot == target_slot or not has_save(source_slot):
		return false
	var target_path : String = _slot_dir_path(target_slot)
	if DirAccess.dir_exists_absolute(target_path) and not _remove_dir_recursive(target_path):
		return false
	return _copy_dir_recursive(_slot_dir_path(source_slot), target_path) and has_save(target_slot)




## True when at least one of the three player-visible save files exists.
func has_any_save() -> bool:
	for index : int in range(SlotCount):
		if has_save(slot_key(index)):
			return true
	return false


## First empty canonical save slot ("0".."2"), or "0" when all three are occupied. New Game
## uses this so starting a fresh file does not target an already-used slot by default.
func first_empty_slot() -> String:
	for index : int in range(SlotCount):
		var key : String = slot_key(index)
		if not has_save(key):
			return key
	return DefaultSlot


## Slot with the most recently modified info.json among the existing save files, or "" when
## no save exists. Ties keep the lower slot index. Used by the main menu header and the load
## file list's initial cursor.
func get_latest_save_slot() -> String:
	var best_slot : String = ""
	var best_time : int = -1
	for index : int in range(SlotCount):
		var key : String = slot_key(index)
		if not has_save(key):
			continue
		var modified : int = FileAccess.get_modified_time(_slot_file_path(key, InfoFileName))
		if modified > best_time:
			best_time = modified
			best_slot = key
	return best_slot


## Port of Storage_GetStaticGeneral() in scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
func get_static_general() -> SaveZone:
	return static_general


# ---------------------------------------------------------------------------------------
# Deltarune overworld snapshot (M4)
# ---------------------------------------------------------------------------------------

## Remembers which save point is about to save. [param room_scene], [param room_name] and
## [param marker_id] describe where the party respawns; [param facing] is the leader's facing
## at save time (-1 falls back to the marker's authored facing).
func request_overworld_save(room_scene : String, room_name : String, marker_id : String, facing : int) -> bool:
	_overworld_save_request = {}
	_has_overworld_save_request = false
	if room_scene.is_empty() or marker_id.is_empty():
		return false
	_overworld_save_request = {
		"room_scene": room_scene,
		"room_name": room_name,
		"marker_id": marker_id,
		"facing": facing if OverworldRules.is_facing(facing) else -1,
	}
	_has_overworld_save_request = true
	return true


## True while a save point is waiting for the save panel to write (or close).
func has_overworld_save_request() -> bool:
	return _has_overworld_save_request


## Copy of the pending save-point location, or an empty dictionary.
func get_overworld_save_request() -> Dictionary:
	return _overworld_save_request.duplicate()


## Drops any pending save-point location (save panel closed without saving, reset/load).
func clear_overworld_save_request() -> void:
	_overworld_save_request = {}
	_has_overworld_save_request = false


## Scene path of the Deltarune overworld snapshot, or "" when this save is a legacy UT slot.
func get_saved_room_scene() -> String:
	if overworld_save != null and overworld_save.has_state():
		return overworld_save.room_scene
	return ""


## Writes the save-point context into the "overworld" static unit, or clears it when the save
## is a non-savepoint/legacy save. The request is consumed so a stale marker cannot leak into
## a later save in the same session.
func _write_overworld_save_snapshot() -> void:
	var request : Dictionary = _overworld_save_request.duplicate()
	var had_request : bool = _has_overworld_save_request
	clear_overworld_save_request()
	if overworld_save == null:
		return

	if not had_request:
		_write_legacy_party_snapshot()
		return

	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.party == null:
		overworld_save.on_clear()
		return

	var wrote : bool = overworld_save.set_state(
		boot.party.get_world_mode(),
		String(request.get("room_scene", "")),
		String(request.get("room_name", "")),
		String(request.get("marker_id", "")),
		int(request.get("facing", -1)),
		boot.party.get_party_ids())
	if not wrote:
		overworld_save.on_clear()


## Legacy saves (CharSave in room_area_0 and other UT-style rooms) still record the current
## party roster (and world mode/room/facing) in the "overworld" unit, without a marker so load
## keeps using the legacy room change path instead of a DR RoomArrival.
func _write_legacy_party_snapshot() -> void:
	if overworld_save == null:
		return
	overworld_save.on_clear()
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.party == null:
		return

	var facing : int = -1
	var player : Char = Char.find_player()
	if player != null:
		facing = player.dir
	var wrote : bool = overworld_save.set_party_snapshot(
		boot.party.get_world_mode(),
		_current_room_scene_path(),
		current_room_name,
		facing,
		boot.party.get_party_ids())
	if not wrote:
		overworld_save.on_clear()


## Scene path of the current scene (room_area_0 etc.) for legacy party snapshots.
func _current_room_scene_path() -> String:
	if is_inside_tree():
		var tree : SceneTree = get_tree()
		if tree != null and tree.current_scene != null:
			var path : String = tree.current_scene.scene_file_path
			if not path.is_empty():
				return path
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.world != null and boot.world.current_room != null:
		return boot.world.current_room.scene_file_path
	return ""


## Restores PartyService's world mode/roster from the saved "overworld" unit. Full Deltarune
## snapshots also queue the saved RoomArrival for the next OverworldRoom (the same path warps
## use); legacy party-only saves restore the roster but leave the legacy room-name mapping in
## charge of the scene change. Older saves without the unit are left untouched.
func _apply_overworld_save_to_game() -> void:
	clear_overworld_save_request()
	if overworld_save == null or not overworld_save.has_party():
		return

	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.party == null:
		return

	var roster : Array[StringName] = overworld_save.party_ids.duplicate()
	if not boot.party.set_party(roster):
		boot.party.reset()
	boot.party.set_world_mode(overworld_save.world_mode)
	boot.party.clear_pending_arrival()

	if not overworld_save.has_state():
		return
	if ResourceLoader.exists(overworld_save.room_scene):
		boot.party.queue_arrival(RoomArrival.to_marker(
			overworld_save.room_scene, overworld_save.marker_id, overworld_save.facing))
	else:
		push_warning("SaveService: saved overworld room scene does not exist: " + overworld_save.room_scene)


## Port of Storage_GetDynamic() in scripts/Storage_Custom_Dynamic/Storage_Custom_Dynamic.gml.
func get_dynamic() -> SaveStorage:
	return dynamic_res


## Port of Storage_GetDynamicGeneral() in scripts/Storage_Custom_Dynamic/Storage_Custom_Dynamic.gml.
func get_dynamic_general() -> SaveZone:
	return dynamic_general


## Port of Storage_GetSettings() in scripts/Storage_Custom_Settings/Storage_Custom_Settings.gml.
func get_settings() -> SaveStorage:
	return settings_res


## Port of Storage_GetSettingsGeneral() in scripts/Storage_Custom_Settings/Storage_Custom_Settings.gml.
func get_settings_general() -> SaveZone:
	return settings_general


## Port of Storage_GetTemp() in scripts/Storage_Custom_Temp/Storage_Custom_Temp.gml.
func get_temp() -> SaveStorage:
	return temp_res


## Port of Storage_GetTempGeneral() in scripts/Storage_Custom_Temp/Storage_Custom_Temp.gml.
func get_temp_general() -> SaveZone:
	return temp_general


## Port of Storage_GetInfo() in scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
func get_info() -> SaveStorage:
	return info_res


## Port of Storage_GetInfoGeneral() in scripts/Storage_Custom_Info/Storage_Custom_Info.gml.
func get_info_general() -> SaveZone:
	return info_general


## Port of Storage_GetStatic() in scripts/Storage_Custom_Static/Storage_Custom_Static.gml.
func get_static() -> SaveStorage:
	return static_res


## Copies the player record's present keys into the static general zone (equivalent to the reference's
## Player_Set* calls writing Storage_GetStaticGeneral() as they happen).
func sync_player_to_static() -> void:
	if GameBootstrap.instance == null or GameBootstrap.instance.player == null:
		return

	var player : PlayerService = GameBootstrap.instance.player
	var record : Dictionary = player.to_static_general()
	for key : Variant in record.keys():
		var value : Variant = record[key]
		if value != null:
			static_general.set_value(String(key), value)


func _restore_player_from_static() -> void:
	if GameBootstrap.instance == null or GameBootstrap.instance.player == null:
		return

	var record : Dictionary = {}
	for key : Variant in static_general.data.keys():
		record[String(key)] = static_general.data[key]

	GameBootstrap.instance.player.from_static_general(record)


## Value accessor over the static general zone, matching StorageZoneStruct.Get(key, defaultValue) in scripts/Storage/Storage.gml.
## (C# SaveService.Get; named get_value here because Object.get is built-in.)
func get_value(key : String, default_value : Variant = null) -> Variant:
	return static_general.get_value(key, default_value)


## Value setter over the static general zone, matching StorageZoneStruct.Set(key, value).
## (C# SaveService.Set; named set_value here because Object.set is built-in.)
func set_value(key : String, value : Variant) -> bool:
	return static_general.set_value(key, value)


## Presence check over the static general zone.
func has(key : String) -> bool:
	return static_general.has(key)


## Removal over the static general zone (counterpart of StorageZoneStruct.Set).
func remove(key : String) -> bool:
	return static_general.remove(key)


## Typed int accessor over the static general zone.
func get_int(key : String, default_value : int = 0) -> int:
	return static_general.get_int(key, default_value)


## Typed double accessor over the static general zone.
func get_double(key : String, default_value : float = 0.0) -> float:
	return static_general.get_double(key, default_value)


## Typed string accessor over the static general zone.
func get_string(key : String, default_value : String = "") -> String:
	return static_general.get_string(key, default_value)


## Typed bool accessor over the static general zone.
func get_bool(key : String, default_value : bool = false) -> bool:
	return static_general.get_bool(key, default_value)


## Loads settings.json and fills any missing option with its default value.
## Returns true when settings.json was found and parsed.
func load_settings() -> bool:
	var loaded : bool = settings_res.load_from_file()
	_apply_setting_defaults()
	return loaded


## Writes the settings zone to settings.json (no slot, per Storage_Custom_Settings).
func save_settings() -> bool:
	return settings_res.save_to_file()


## Port of scripts/Game_GetFrameSkip: <c>return world._frame_skip</c>. A plain runtime field of the
## world, not a persisted setting: it reads 0 before the world exists and again after every restart.
func get_frame_skip() -> int:
	if GameBootstrap.instance != null and GameBootstrap.instance.world != null:
		return GameBootstrap.instance.world.frame_skip
	return 0


## Port of scripts/Game_SetFrameSkip: negative amounts are rejected, otherwise <c>world._frame_skip = amount</c>.
## Returns true when the amount was stored.
func set_frame_skip(amount : int) -> bool:
	if amount < 0:
		return false

	if GameBootstrap.instance == null or GameBootstrap.instance.world == null:
		return false

	GameBootstrap.instance.world.frame_skip = amount
	return true


func _apply_setting_defaults() -> void:
	if not settings_general.has(SettingsKeyLanguage):
		settings_general.set_value(SettingsKeyLanguage, DefaultLanguage)

	# scripts/Game_GetFrameSkip/Game_SetFrameSkip read and write world._frame_skip (Create_0: 0),
	# so frame_skip is a runtime field of the world and gets no persistent settings default.
	settings_general.remove(SettingsKeyFrameSkip)

	if not settings_general.has(SettingsKeyGameSpeed):
		settings_general.set_value(SettingsKeyGameSpeed, DefaultGameSpeed)

	if not settings_general.has(SettingsKeyMasterVolume):
		settings_general.set_value(SettingsKeyMasterVolume, DefaultMasterVolume)
	if not settings_general.has(SettingsKeySimplifyVfx):
		settings_general.set_value(SettingsKeySimplifyVfx, DefaultSimplifyVfx)
	if not settings_general.has(SettingsKeyFullscreen):
		settings_general.set_value(SettingsKeyFullscreen, DefaultFullscreen)
	if not settings_general.has(SettingsKeyAutoRun):
		settings_general.set_value(SettingsKeyAutoRun, DefaultAutoRun)
	if not settings_general.has(SettingsKeyMaxFps):
		settings_general.set_value(SettingsKeyMaxFps, DefaultMaxFps)


func _build_storages() -> void:
	static_general = SaveZone.new()
	static_flag_compat = SaveZone.new()
	overworld_save = SaveOverworldUnit.new()
	dark_inventory_save = SaveDarkInventoryUnit.new(func() -> DarkInventoryService:
		if GameBootstrap.instance != null:
			return GameBootstrap.instance.dark_inventory
		return null)
	dynamic_general = SaveZone.new()
	settings_general = SaveZone.new()
	temp_general = SaveZone.new()
	info_general = SaveZone.new()

	static_res = SaveStorage.new(func() -> String: return make_get_file_path(true, StaticFileName))
	static_res.register(UnitGeneral, static_general)
	static_res.register(UnitInventories, SaveInventoryZone.new(func() -> ItemInventoryManager:
		if ItemService.instance != null:
			return ItemService.instance.inventories
		return null))
	static_res.register(UnitDarkInventory, dark_inventory_save)
	static_res.register(UnitFlagCompat, static_flag_compat)
	static_res.register(UnitOverworld, overworld_save)

	dynamic_res = SaveStorage.new(func() -> String: return make_get_file_path(true, DynamicFileName))
	dynamic_res.register(UnitGeneral, dynamic_general)

	settings_res = SaveStorage.new(func() -> String: return make_get_file_path(false, SettingsFileName))
	settings_res.register(UnitGeneral, settings_general)

	temp_res = SaveStorage.new()
	temp_res.register(UnitGeneral, temp_general)

	info_res = SaveStorage.new(func() -> String: return make_get_file_path(true, InfoFileName))
	info_res.register(UnitGeneral, info_general)
