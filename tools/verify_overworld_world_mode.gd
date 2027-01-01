extends SceneTree
## Headless check for the overworld room world-type variable (OverworldRoom.world_mode).
##
## Run: godot --headless --path . --script res://tools/verify_overworld_world_mode.gd
##
## - Inherit (-1) preserves the current PartyService world mode and continues following changes.
## - Light (0) / Dark (1) override PartyService on room entry before player/follower sync.
## - Invalid values behave like inherit.
## - The real room_area_0.tscn is authored as Light world and sets PartyService to LIGHT on entry.

const ROOM_AREA0 : String = "res://src/game/rooms/room_area_0.tscn"

var _boot : GameBootstrap = null
var _room : OverworldRoom = null

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_overworld_world_mode] GameBootstrap not initialised")
		quit(1)
		return
	await _ticks(2)

	_check_defaults()
	await _check_inherit()
	await _check_override(OverworldRules.WorldMode.LIGHT, OverworldRules.WorldMode.DARK)
	await _check_override(OverworldRules.WorldMode.DARK, OverworldRules.WorldMode.LIGHT)
	await _check_invalid_override()
	await _check_room_area0_is_light()

	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_overworld_world_mode] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_world_mode] FAIL: " + failure)
	print("[verify_overworld_world_mode] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _build_room(mode_override : int, starting_mode : int) -> CharPlayer:
	_boot.party.reset()
	_boot.party.set_world_mode(starting_mode)
	_room = OverworldRoom.new()
	_room.name = "WorldTypeTestRoom"
	_room.room_name = "world_type_test_room"
	_room.room_size = Vector2(640.0, 480.0)
	_room.player_path = ^"char_player"
	_room.world_mode = mode_override
	var player : CharPlayer = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	player.name = "char_player"
	player.position = Vector2(160.0, 160.0)
	_room.add_child(player)
	root.add_child(_room)
	current_scene = _room
	return player


func _free_test_room() -> void:
	current_scene = null
	if _room != null and is_instance_valid(_room):
		_room.queue_free()
	_room = null
	await _ticks(3)
	_boot.party.reset()
	if _boot.world != null and _boot.world.overworld != null:
		_boot.world.overworld.reset()


func _check_defaults() -> void:
	_check(OverworldRoom.WorldModeInherit == -1, "inherit sentinel should be -1")
	var fresh : OverworldRoom = OverworldRoom.new()
	_check(fresh.world_mode == OverworldRoom.WorldModeInherit,
		"a fresh OverworldRoom should default to Inherit (-1)")
	fresh.free()
	# The authored room_area_0 root selects Light even before it enters the tree.
	var packed : PackedScene = load(ROOM_AREA0) as PackedScene
	_check(packed != null, "room_area_0.tscn should load")
	if packed != null:
		var authored : OverworldRoom = packed.instantiate() as OverworldRoom
		_check(authored != null and authored.world_mode == OverworldRules.WorldMode.LIGHT,
			"room_area_0.tscn root should be authored with world_mode = LIGHT (0)")
		if authored != null:
			authored.free()


func _check_inherit() -> void:
	var player : CharPlayer = _build_room(OverworldRoom.WorldModeInherit, OverworldRules.WorldMode.LIGHT)
	await _ticks(4)
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"inherit room should keep the starting LIGHT mode")
	_check(player.world_mode == OverworldRules.WorldMode.LIGHT,
		"inherit room player should use the current LIGHT mode")
	_check(not _room.apply_world_mode(_boot.party),
		"apply_world_mode should report false for inherit")
	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	await _ticks(2)
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK
		and player.world_mode == OverworldRules.WorldMode.DARK,
		"inherit room should keep following PartyService mode changes after entry")
	await _free_test_room()


func _check_override(override_mode : int, starting_mode : int) -> void:
	var label : String = "LIGHT" if override_mode == OverworldRules.WorldMode.LIGHT else "DARK"
	var player : CharPlayer = _build_room(override_mode, starting_mode)
	await _ticks(4)
	_check(_boot.party.get_world_mode() == override_mode,
		"%s override should set PartyService to %s on room entry" % [label, label])
	_check(player.world_mode == override_mode,
		"%s override should set the player to %s on room entry" % [label, label])
	_check(player.get_current_speed() == OverworldRules.pixels_per_second(override_mode, false),
		"%s override should drive the player's walk speed" % label)
	# apply_world_mode is reusable to re-apply the room's type after external changes.
	_boot.party.set_world_mode(starting_mode)
	_check(_room.apply_world_mode(_boot.party), "apply_world_mode should report true for %s" % label)
	_check(_boot.party.get_world_mode() == override_mode,
		"apply_world_mode should restore %s" % label)
	await _free_test_room()


func _check_invalid_override() -> void:
	var player : CharPlayer = _build_room(99, OverworldRules.WorldMode.LIGHT)
	await _ticks(4)
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"invalid world_mode should behave like inherit and keep LIGHT")
	_check(player.world_mode == OverworldRules.WorldMode.LIGHT,
		"invalid world_mode player should keep the inherited LIGHT mode")
	_check(not _room.apply_world_mode(_boot.party),
		"apply_world_mode should reject an invalid world_mode")
	await _free_test_room()


func _check_room_area0_is_light() -> void:
	_boot.party.reset()
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK,
		"precondition: PartyService should start DARK before entering room_area_0")
	_boot.party.clear_pending_arrival()
	_boot.world.change_room(ROOM_AREA0)
	var loaded : OverworldRoom = null
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is OverworldRoom and scene.scene_file_path == ROOM_AREA0:
			loaded = scene as OverworldRoom
			break
	_check(loaded != null, "room_area_0 should load")
	if loaded == null:
		return
	await _ticks(3)
	var player : CharPlayer = loaded.find_follow_target() as CharPlayer
	_check(loaded.world_mode == OverworldRules.WorldMode.LIGHT,
		"room_area_0 root should carry world_mode = LIGHT")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT,
		"entering room_area_0 from DARK should switch PartyService to LIGHT")
	_check(player != null and player.world_mode == OverworldRules.WorldMode.LIGHT,
		"room_area_0 player should run in LIGHT mode")


func _cleanup() -> void:
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(4)
	_boot.party.reset()
	if _boot.world != null and _boot.world.overworld != null:
		_boot.world.overworld.reset()
