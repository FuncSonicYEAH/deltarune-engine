class_name OverworldCutsceneService
extends Node
## Persistent overworld cutscene runner owned by World (World.cutscenes).
##
## Starts one OverworldCutscene scene at a time, locks player control with
## CharPlayer.moveable_cutscene, and guarantees cleanup on completion, cancellation, F2 reset or
## scene teardown. Cutscene scripts are normal Godot scenes whose root script extends
## OverworldCutscene; triggers drag them into an exported PackedScene property.

signal cutscene_started(cutscene : OverworldCutscene)
signal cutscene_finished(cutscene : OverworldCutscene, completed : bool)

var _active : OverworldCutscene = null
var _previous_moveable_cutscene : bool = true
var _locked_player : CharPlayer = null


func is_playing() -> bool:
	return _active != null and is_instance_valid(_active)


func active_cutscene() -> OverworldCutscene:
	return _active if is_playing() else null


## Starts [param cutscene_scene] (root script must extend OverworldCutscene) at [param trigger].
## Returns the running cutscene, or null when rejected (already playing/busy/invalid scene).
func play(cutscene_scene : PackedScene, trigger : Node = null, args : Dictionary = {}) -> OverworldCutscene:
	if cutscene_scene == null or not is_inside_tree():
		return null
	if is_playing():
		return null
	if not _can_start():
		return null

	var instance : Node = cutscene_scene.instantiate()
	var cutscene : OverworldCutscene = instance as OverworldCutscene
	if cutscene == null:
		if instance != null:
			instance.queue_free()
		push_warning("[OverworldCutsceneService] cutscene scene root must extend OverworldCutscene")
		return null

	_active = cutscene
	cutscene.name = "OverworldCutscene"
	add_child(cutscene)
	_locked_player = null
	_previous_moveable_cutscene = true
	capture_player_lock(_player())
	cutscene_started.emit(cutscene)
	cutscene._begin(self, trigger, args.duplicate(true) if args != null else {})
	return cutscene


## Locks [param player] for the active cutscene, remembering its original value. Also called when
## a room transition replaces the player mid-cutscene (World keeps the cutscene service alive).
func capture_player_lock(player : CharPlayer) -> void:
	if player == null or not is_instance_valid(player):
		return
	if _locked_player == player:
		player.moveable_cutscene = false
		return
	if _locked_player != null and is_instance_valid(_locked_player):
		_locked_player.moveable_cutscene = _previous_moveable_cutscene
	_locked_player = player
	_previous_moveable_cutscene = player.moveable_cutscene
	player.moveable_cutscene = false


func _process(_delta : float) -> void:
	if is_playing():
		capture_player_lock(_player())


## Cancels the active cutscene (F2 restart / room teardown / tools).
func cancel() -> void:
	if _active == null or not is_instance_valid(_active):
		_active = null
		_restore_lock()
		return
	var current : OverworldCutscene = _active
	if current._finished:
		_on_cutscene_finished(current, false)
		return
	current._cancel()


## Cleans up on F2/reload; safe to call when idle.
func reset() -> void:
	cancel()
	if _active != null and is_instance_valid(_active):
		_active._cancel()
	_active = null
	_restore_lock()


func _can_start() -> bool:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null or boot.player == null or boot.player.is_in_battle:
		return false
	if boot.world.overworld != null and boot.world.overworld.is_transitioning():
		return false
	if UiDialog.active != null and is_instance_valid(UiDialog.active) and UiDialog.active.is_open:
		return false
	if boot.dialog != null and boot.dialog.count > 0:
		return false
	var ui_layer : CanvasLayer = boot.world.ui_layer
	if ui_layer != null:
		for node_name : String in ["UiSave", "DarkMenu", "SettingsMenu", "UiBox", "UiMenu"]:
			var node : CanvasItem = ui_layer.get_node_or_null(node_name) as CanvasItem
			if node != null and is_instance_valid(node) and node.visible:
				return false
	return true


static func _player() -> CharPlayer:
	var found : Char = Char.find_player()
	return found as CharPlayer if found is CharPlayer else null


func _restore_lock() -> void:
	if _locked_player != null and is_instance_valid(_locked_player):
		_locked_player.moveable_cutscene = _previous_moveable_cutscene
		_locked_player = null


func _on_cutscene_finished(cutscene : OverworldCutscene, completed : bool) -> void:
	if _active != cutscene:
		return
	_active = null
	_restore_lock()
	cutscene_finished.emit(cutscene, completed)
	if cutscene != null and is_instance_valid(cutscene):
		cutscene.queue_free()
