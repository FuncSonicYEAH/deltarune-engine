class_name EncounterService
extends GameService
## Port of scripts/Encounter_*: the encounter registry (global._encounter in the reference) and
## Encounter_Start, which hands the chosen encounter to the battle room.
## The reference ends Encounter_Start with <c>room_goto(room_battle)</c>; a service must not change the
## scene itself, so start() raises <c>battle_requested</c> and the overworld performs the change to
## <c>BattleScenePath</c>. The encounter id that the battle room used to read from
## FLAG_TEMP_ENCOUNTER is exposed as <c>pending_encounter_id</c>.

## Port of the reference <c>room_battle</c> target used by Encounter_Start.
const BattleScenePath : String = "res://src/game/rooms/room_battle.tscn"

## Port of the reference's three enemy slots (enemy_0 .. enemy_2).
const EnemySlotCount : int = 3

## Port of the enemy object registered by Encounter_Custom (<c>battle_enemy</c>).
const DefaultEnemyId : String = "battle_enemy"

## Built-in overworld dummy encounter (id 1, registered alongside the fallback encounter 0).
const DummyEncounterId : int = 1
const DefaultOverworldEncounter : int = DummyEncounterId

## Kristal-style encounter names accepted by OverworldEnemy.encounter / resolve_encounter_id().
const EncounterAliases : Dictionary = {
	"default": 0,
	"dummy": DummyEncounterId,
	"training_dummy": DummyEncounterId,
}

## Locale key (and legacy fallback) for the menu dialog text registered by Encounter_Custom.
const DefaultMenuDialogKey : String = "battle.encounter.default"
const DefaultMenuDialog : String = "* You encountered nothing!"

static func default_menu_dialog() -> String:
	return LangService.translate(DefaultMenuDialogKey, DefaultMenuDialog)

## Port of the default soul X written by Encounter_Set (48).
const DefaultSoulX : float = 48.0

## Port of the default soul Y written by Encounter_Set (454).
const DefaultSoulY : float = 454.0

## Raised instead of the reference's <c>room_goto(room_battle)</c>: (encounter_id : int, return_scene : String, pause_bgm : bool).
## The overworld listens, changes the scene to <c>BattleScenePath</c> and lets the battle room read
## <c>pending_encounter_id</c>.
signal battle_requested(encounter_id : int, return_scene : String, pause_bgm : bool)

## Legacy GML encounter_anim handoff (retained for API compatibility only). Kristal starts the
## battle directly after ChaserEnemy:onCollide; the TRANSITION slide-in now happens inside Battle,
## so start() no longer emits this signal.
signal encounter_animation_requested(request : EncounterAnimationRequest)

## Raised when Battle_End finishes an encounter, so overworld encounter contexts (ChaserEnemy)
## can remove/hide themselves once the preserved room is restored.
signal battle_ended(won : bool)

var _encounters : Dictionary = {}  # int -> EncounterDefinition (keeps insertion order)
var _player : PlayerService = null
var _audio : AudioService = null

## Encounter id handed to the battle scene. Port of FLAG_TEMP_ENCOUNTER, which objects/battle/Create_0.gml
## reads with a default of 0 (the "encountered nothing" entry).
var pending_encounter_id : int = 0

## Scene that Battle_End returns to. Port of FLAG_TEMP_BATTLE_ROOM_RETURN, written by Encounter_Start
## only while the player is outside a battle. "" when unset (C# null).
var battle_return_scene : String = ""

## Kristal battle entry transition handoff: when request_battle() starts a battle from outside a
## battle, the party / world enemy screen positions are captured before the room changes and
## consumed by Battle._ready to replay the TRANSITION -> INTRO animation.
var pending_battle_entry_enabled : bool = false
var pending_battle_entry_party_positions : Array[Vector2] = []
var pending_battle_entry_enemy_position : Vector2 = Vector2.ZERO
var pending_battle_entry_has_enemy_position : bool = false
## Optional frozen overworld frame (captured before the room detaches) shown behind the battle
## background during TRANSITION so the overworld dims as the battle backdrop fades in.
var pending_battle_entry_snapshot : Texture2D = null
## Overworld enemy that triggered the pending encounter (captured before the room detaches).
var _pending_entry_world_enemy : Node2D = null

## Player record consulted for the "already in battle" check (Player_IsInBattle).
var player : PlayerService:
	get:
		if _player == null or not is_instance_valid(_player):
			_player = _resolve_player()
		return _player

## Audio service used by Encounter_Start to pause slot 0 (BGM_Pause(0)).
var audio : AudioService:
	get:
		if _audio == null or not is_instance_valid(_audio):
			_audio = _resolve_audio()
		return _audio

## Number of registered encounters (ds_map_size of global._encounter).
var count : int:
	get:
		return _encounters.size()

## Registered encounters, keyed by id (read-only view of global._encounter).
var encounters : Dictionary:
	get:
		return _encounters


## Port of scripts/Encounter_Init/Encounter_Init.gml: create the registry, then run Encounter_Custom.
func init() -> void:
	reset()


## Port of scripts/Encounter_Init/Encounter_Init.gml + Encounter_Uninit: drop the registry, register the
## custom encounters again and clear the pending handoff flags.
func reset() -> void:
	_encounters.clear()
	pending_encounter_id = 0
	battle_return_scene = ""
	_clear_pending_battle_entry()
	custom()


## Port of scripts/Encounter_Uninit/Encounter_Uninit.gml: destroy every registered encounter.
func uninit() -> void:
	_encounters.clear()
	_clear_pending_battle_entry()


## Port of scripts/Encounter_Custom/Encounter_Custom.gml: registers encounter 0,
## <c>Encounter_Set(0, -1, battle_enemy, -1, "* You encountered nothing!", -1)</c>, plus the
## built-in overworld dummy encounter (id 1) used by OverworldEnemy scenes.
func custom() -> void:
	set_encounter(0, "", DefaultEnemyId, "", default_menu_dialog(), "")
	set_encounter(DummyEncounterId, "", DefaultEnemyId, "",
		LangService.translate("battle.encounter.dummy", "* The tutorial begins...?"), "")


## Port of scripts/Encounter_Set/Encounter_Set.gml: replaces (or creates) the entry for
## <paramref name="id"/> with all ten fields. The reference passes -1 for "no enemy"/"no bgm";
## "" plays that role here. Returns false for a negative id.
func set_encounter(id : int, enemy0 : String, enemy1 : String, enemy2 : String, menu_dialog : String, bgm : String = "",
		menu_mercy_flee_enabled : bool = true, pause_bgm : bool = true, quick : bool = false,
		soul_x : float = DefaultSoulX, soul_y : float = DefaultSoulY,
		menu_dialog_speaker : Dictionary = {}, grow_stronger : bool = true) -> bool:
	if id < 0:
		return false

	var definition : EncounterDefinition = EncounterDefinition.new()
	definition.id = id
	definition.enemy0 = enemy0
	definition.enemy1 = enemy1
	definition.enemy2 = enemy2
	definition.menu_dialog = menu_dialog
	definition.menu_dialog_speaker = menu_dialog_speaker.duplicate(true) if menu_dialog_speaker != null else {}
	definition.grow_stronger = grow_stronger
	definition.bgm = bgm
	definition.menu_mercy_flee_enabled = menu_mercy_flee_enabled
	definition.pause_bgm = pause_bgm
	definition.quick = quick
	definition.soul_x = soul_x
	definition.soul_y = soul_y
	_encounters[id] = definition
	return true


## Port of scripts/Encounter_IsExists/Encounter_IsExists.gml (ds_map_exists).
func is_exists(id : int) -> bool:
	return _encounters.has(id)


## Port of the ds_map lookup behind every Encounter_Get* script.
func get_encounter(id : int) -> EncounterDefinition:
	if _encounters.has(id):
		return _encounters[id] as EncounterDefinition
	return null


## Resolves a numeric id string or a Kristal-style encounter name ("dummy", "training_dummy",
## "default") to a registered encounter id. Returns -1 when unknown.
func resolve_encounter_id(value : String) -> int:
	var key : String = value.strip_edges().to_lower()
	if key.is_empty():
		return -1
	if key.is_valid_int():
		return int(key)
	if EncounterAliases.has(key):
		return int(EncounterAliases[key])
	return -1


## Registers the built-in overworld dummy encounter again (helper for custom content/tests).
func register_dummy_encounter(menu_dialog : String = "") -> int:
	var text : String = menu_dialog if not menu_dialog.is_empty() \
		else LangService.translate("battle.encounter.dummy", "* The tutorial begins...?")
	set_encounter(DummyEncounterId, "", DefaultEnemyId, "", text, "")
	return DummyEncounterId


## Port of scripts/Encounter_GetBGM/Encounter_GetBGM.gml: the registered bgm when it is a sound that
## exists, otherwise "" (the reference -1).
func get_bgm(id : int) -> String:
	var definition : EncounterDefinition = get_encounter(id)
	if definition == null or definition.bgm.is_empty():
		return ""
	var bgm : String = definition.bgm
	var audio_service : AudioService = audio
	return bgm if audio_service == null or audio_service.has_sound(bgm) else ""


## Port of scripts/Encounter_GetEnemy/Encounter_GetEnemy.gml: the enemy id in a valid slot, otherwise
## "" (the reference -1). The reference also requires <c>object_exists(enemy)</c>; here a known
## enemy id is the base battle_enemy or a registered enemy script class.
func get_enemy(id : int, slot : int) -> String:
	if slot < 0 or slot >= EnemySlotCount:
		return ""
	var definition : EncounterDefinition = get_encounter(id)
	if definition == null:
		return ""
	var enemy : String = definition.get_enemy(slot)
	return enemy if is_enemy_object_known(enemy) else ""


## The port's equivalent of <c>object_exists(enemy)</c> for an encounter enemy id: the base
## battle_enemy id (the default dummy) or a class deriving from BattleEnemy (global script classes
## whose class_name is the PascalCase of the enemy id, e.g. "froggit" -> "Froggit").
static func is_enemy_object_known(enemy_id : String) -> bool:
	if enemy_id.is_empty():
		return false
	if enemy_id == DefaultEnemyId:
		return true
	if enemy_id.contains("."):
		return false  # C# namespace.Type names have no GDScript equivalent
	var pascal : String = _to_pascal_case(enemy_id)
	for entry : Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) != pascal:
			continue
		var path : String = String(entry.get("path", ""))
		var probe : Variant = (load(path) as Script).new()
		return probe is BattleEnemy
	return false


static func _to_pascal_case(snake : String) -> String:
	var builder : String = ""
	for part : String in snake.split("_", false):
		builder += part.substr(0, 1).to_upper() + part.substr(1)
	return builder


## Port of scripts/Encounter_GetMenuDialog/Encounter_GetMenuDialog.gml (is_string check -> "").
func get_menu_dialog(id : int) -> String:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.menu_dialog if definition != null else ""


## Optional encounter menu-dialog speaker metadata (portrait/actor/face/offset); {} if unset.
func get_menu_dialog_speaker(id : int) -> Dictionary:
	var definition : EncounterDefinition = get_encounter(id)
	if definition == null or definition.menu_dialog_speaker == null:
		return {}
	return definition.menu_dialog_speaker.duplicate(true)


## Kristal Encounter:shouldGrowStronger() default; true when unset/unknown.
func get_grow_stronger(id : int) -> bool:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.grow_stronger if definition != null else true


## Port of scripts/Encounter_GetSoulX/Encounter_GetSoulX.gml (non-number -> 48).
func get_soul_x(id : int) -> float:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.soul_x if definition != null else DefaultSoulX


## Port of scripts/Encounter_GetSoulY/Encounter_GetSoulY.gml (non-number -> 454).
func get_soul_y(id : int) -> float:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.soul_y if definition != null else DefaultSoulY


## Port of scripts/Encounter_IsMenuMercyFleeEnabled/Encounter_IsMenuMercyFleeEnabled.gml (non-bool -> true).
func is_menu_mercy_flee_enabled(id : int) -> bool:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.menu_mercy_flee_enabled if definition != null else true


## Port of scripts/Encounter_IsPauseBGM/Encounter_IsPauseBGM.gml (non-bool -> true).
func is_pause_bgm(id : int) -> bool:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.pause_bgm if definition != null else true


## Port of scripts/Encounter_IsQuick/Encounter_IsQuick.gml: an unknown id (or a missing/non-bool
## quick value, which the registry models as a null entry) falls back to true, i.e. a quick
## transition without the opening animation.
func is_quick(id : int) -> bool:
	var definition : EncounterDefinition = get_encounter(id)
	return definition.quick if definition != null else true


## Registers the overworld enemy whose screen position should seed the next battle's enemy slide-in.
func register_pending_entry_enemy(enemy : Node2D) -> void:
	_pending_entry_world_enemy = enemy


func _clear_pending_battle_entry() -> void:
	pending_battle_entry_enabled = false
	pending_battle_entry_party_positions.clear()
	pending_battle_entry_enemy_position = Vector2.ZERO
	pending_battle_entry_has_enemy_position = false
	pending_battle_entry_snapshot = null
	_pending_entry_world_enemy = null


## Maps a world position into the 640x480 battle screen using the overworld camera transform
## (the same 2x camera mapping the overworld uses).
func _world_to_battle_screen(world_position : Vector2, camera : UtCamera) -> Vector2:
	if camera == null:
		return world_position
	return (world_position - camera.top_left) * Vector2(camera.view_scale_x, camera.view_scale_y)


## Captures the overworld party/enemy screen positions for Battle's entry transition. Called from
## request_battle() while the overworld room and its camera are still attached.
func _capture_pending_battle_entry_positions(room : Node, camera : UtCamera) -> void:
	pending_battle_entry_enabled = true
	pending_battle_entry_party_positions.clear()
	var player : Char = Char.find_player()
	if player != null and is_instance_valid(player):
		pending_battle_entry_party_positions.append(
			_world_to_battle_screen(player.global_position, camera))
		if room != null and room.has_method("get_party_followers"):
			var followers : Array = room.call("get_party_followers") as Array
			for follower_value : Variant in followers:
				var follower : Node2D = follower_value as Node2D
				if follower != null and is_instance_valid(follower):
					pending_battle_entry_party_positions.append(
						_world_to_battle_screen(follower.global_position, camera))
	if _pending_entry_world_enemy != null and is_instance_valid(_pending_entry_world_enemy) \
			and _pending_entry_world_enemy.is_inside_tree():
		pending_battle_entry_enemy_position = _world_to_battle_screen(
			_pending_entry_world_enemy.global_position, camera)
		pending_battle_entry_has_enemy_position = true
	_pending_entry_world_enemy = null


## Battle consumes the entry handoff once at creation; returns an empty dictionary when the
## battle should start directly in its menu (direct Battle.new() / instant entry).
func consume_pending_battle_entry() -> Dictionary:
	var result : Dictionary = {}
	if pending_battle_entry_enabled:
		result = {
			"party_positions": pending_battle_entry_party_positions.duplicate(),
			"has_enemy_position": pending_battle_entry_has_enemy_position,
			"enemy_position": pending_battle_entry_enemy_position,
			"world_snapshot": pending_battle_entry_snapshot,
		}
	_clear_pending_battle_entry()
	return result


## Port of World encounter start following Kristal's ChaserEnemy:onCollide -> Game:encounter().
## Kristal has no UT overworld encounter animation: after the contact sequence the battle is
## entered directly and its TRANSITION state performs the battle-background fade-in, the party's
## slide-in from the overworld screen positions with AfterImages and the enemy slide-in, followed
## by the INTRO weapon-draw pose. <paramref name="animate"/> / <paramref name="exclam"/> are kept
## only for call-site/API compatibility and are ignored.
## Never changes the scene itself; <c>battle_requested</c> asks the World to do so.
func start(encounter_id : int, _animate : bool = true, _exclam : bool = true) -> bool:
	if not is_exists(encounter_id):
		push_warning("EncounterService: encounter id %d doesn't exist." % encounter_id)
		return false
	request_battle(encounter_id)
	return true


## Port of the non-animated branch of scripts/Encounter_Start/Encounter_Start.gml: BGM_Pause(0) when
## requested, FLAG_TEMP_ENCOUNTER + FLAG_TEMP_BATTLE_ROOM_RETURN writes, then room_goto(room_battle)
## (raised as battle_requested). Also used by the animation's alarm[3] replay.
func request_battle(encounter_id : int) -> void:
	var pause_bgm : bool = is_pause_bgm(encounter_id)
	if pause_bgm:
		var audio_service : AudioService = audio
		if audio_service != null:
			audio_service.pause_bgm(0)

	pending_encounter_id = encounter_id

	var player_service : PlayerService = player
	if player_service == null or not player_service.is_in_battle:
		pending_battle_entry_enabled = true
		pending_battle_entry_party_positions.clear()
		pending_battle_entry_enemy_position = Vector2.ZERO
		pending_battle_entry_has_enemy_position = false
		pending_battle_entry_snapshot = null
		var return_scene : String = ""
		if is_inside_tree() and get_tree().current_scene != null:
			return_scene = get_tree().current_scene.scene_file_path
		if not return_scene.is_empty():
			battle_return_scene = return_scene

		# Encounter_Start also writes FLAG_TEMP_BATTLE_ROOM_RETURN and sets room_persistent=true,
		# which keeps the overworld room instance (the player's position/facing, opened state, ...)
		# alive in the reference. World keeps that RoomHost instance detached from the tree for the
		# battle and reattaches it on return; the flag is the reference-visible return room name.
		if is_inside_tree():
			var room_host : MapRoom = get_tree().current_scene as MapRoom
			if room_host != null and GameBootstrap.instance != null and GameBootstrap.instance.save != null:
				var temp : SaveZone = GameBootstrap.instance.save.temp_general
				if temp != null:
					temp.set_value(Flags.TempBattleRoomReturn, room_host.room_name)
					var found_player : Char = Char.find_player()
					if found_player != null:
						temp.set_value(Flags.TempBattlePlayerX, found_player.global_position.x)
						temp.set_value(Flags.TempBattlePlayerY, found_player.global_position.y)
						temp.set_value(Flags.TempBattlePlayerDir, found_player.dir)
			var world : World = GameBootstrap.instance.world if GameBootstrap.instance != null else null
			if world != null:
				world.encountering_enemy = false
				_capture_pending_battle_entry_positions(room_host, world.camera)
		_pending_entry_world_enemy = null

	battle_requested.emit(encounter_id, battle_return_scene, pause_bgm)


## Called by Battle.end_battle() to notify overworld ChaserEnemy contexts that the encounter is over.
func notify_battle_ended(won : bool) -> void:
	battle_ended.emit(won)


func _resolve_player() -> PlayerService:
	var sibling : PlayerService = _find_sibling_player()
	if sibling != null:
		return sibling
	if GameBootstrap.instance != null and GameBootstrap.instance.is_initialised:
		return GameBootstrap.instance.player
	return null


func _resolve_audio() -> AudioService:
	var sibling : AudioService = _find_sibling_audio()
	if sibling != null:
		return sibling
	if GameBootstrap.instance != null and GameBootstrap.instance.is_initialised:
		return GameBootstrap.instance.audio
	return null


func _find_sibling_player() -> PlayerService:
	var parent : Node = get_parent()
	if parent == null:
		return null
	for child : Node in parent.get_children():
		if child is PlayerService:
			return child as PlayerService
	return null


func _find_sibling_audio() -> AudioService:
	var parent : Node = get_parent()
	if parent == null:
		return null
	for child : Node in parent.get_children():
		if child is AudioService:
			return child as AudioService
	return null
