class_name CutsceneTrigger
extends Trigger
## Invisible trigger that starts an overworld cutscene when a character walks into its mask.
## Mirrors Kristal's script event cutscene trigger in a Godot-native way: assign a PackedScene
## (root extends OverworldCutscene) and optional flag conditions directly in the inspector.

## Cutscene scene to start (root script extends OverworldCutscene).
@export var cutscene_scene : PackedScene = null

## When non-empty, the cutscene only starts if this persistent flag is truthy.
@export var condition_flag : String = ""

## When non-empty, written to true when the cutscene completes normally.
@export var once_flag : String = ""

var _started : bool = false


func on_trigger_enter() -> void:
	if cutscene_scene == null or _started:
		return
	if not condition_flag.is_empty() and not bool(OverworldBridge.flag_get(condition_flag, false)):
		return
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null or boot.world.cutscenes == null:
		return
	var played : OverworldCutscene = boot.world.cutscenes.play(cutscene_scene, self, {
		"player": Char.find_player(),
	})
	if played == null:
		return
	_started = true
	if not once_flag.is_empty():
		var flag_key : String = once_flag
		if played._finished:
			OverworldBridge.flag_set(flag_key, true)
		else:
			played.finished.connect(func(completed : bool) -> void:
				if completed:
					OverworldBridge.flag_set(flag_key, true))
