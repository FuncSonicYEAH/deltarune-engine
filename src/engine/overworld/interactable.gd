class_name Interactable
extends Node2D
## Base class for Deltarune overworld interaction events (signs, NPCs, save points, chests...).
##
## A node's position is its world anchor. By convention events whose artwork stands on the
## ground (signs, chests, save points, NPCs) put that anchor at their feet, so depth sorting
## and solid collision line up with the player; [member interact_offset] then lifts the
## interaction box to the visible body. Warp triggers can instead keep the box centred.
##
## CharPlayer scans the "interactable" group for the nearest target whose hitbox overlaps its
## facing interaction box (see CharPlayer.find_interactable). Enabled interactables with
## [member solid] also block player and follower movement through Char._overlaps_enabled_block.

## Group every interactable registers into.
const GroupName : String = "interactable"

## Base of the depth-sort band shared with Chars (z = 2000 + y).
const DepthBase : int = 2000

## Emitted after a successful interaction, with the interacting player.
signal interacted(player: Node2D)

## When false the player cannot target this node (it can still be solid).
@export var interact_enabled : bool = true

## When true the hitbox blocks player and follower movement.
@export var solid : bool = true

## Size of the interaction / collision box in world pixels, before node scale.
@export var interact_size : Vector2 = Vector2(20.0, 20.0)

## Centre of the interaction box relative to this node's position (e.g. (0,-9) for a prop whose
## anchor is at its feet and whose body is above it).
@export var interact_offset : Vector2 = Vector2.ZERO

## Sort by world y like chars (z = 2000 + round(y)). Turn off for triggers with no visual.
@export var update_depth_from_y : bool = true

## Optional overworld cutscene scene (a PackedScene whose root script extends OverworldCutscene)
## played instead of the default interaction text when this event is interacted with. Interactable
## subclasses opt in by calling try_play_cutscene().
@export var cutscene_scene : PackedScene = null


func _enter_tree() -> void:
	add_to_group(GroupName)


func _ready() -> void:
	_update_depth()


func _process(_delta : float) -> void:
	if update_depth_from_y:
		_update_depth()


func _update_depth() -> void:
	if update_depth_from_y:
		z_index = clampi(DepthBase + roundi(global_position.y), -4096, 4096)


## World-space interaction / solid box (box centre = position + interact_offset * scale).
func get_world_hitbox_rect() -> Rect2:
	var world_scale : Vector2 = global_scale.abs()
	var world_size : Vector2 = interact_size * world_scale
	var world_center : Vector2 = global_position + interact_offset * global_scale
	return Rect2(world_center - world_size * 0.5, world_size)


## Point used by the player to rank overlapping interactables by distance.
func get_interaction_center() -> Vector2:
	return get_world_hitbox_rect().get_center()


## True while the player may select this node with Confirm.
func is_interactable() -> bool:
	return interact_enabled and is_inside_tree()


## True while the node blocks player/follower movement.
func blocks_movement() -> bool:
	return solid


## Called by CharPlayer when Confirm targets this node.
func interact(_player : Node2D, _facing : int) -> void:
	pass


## Hands [param text] to the overworld text presenter (dialog box). Empty strings are ignored.
## [param speaker] optionally carries Deltarune dialog face metadata (portrait_path/face/offset).
func show_text(text : String, speaker : Dictionary = {}) -> void:
	if not text.is_empty():
		TextPresenterHook.show(text, speaker)


## Starts [member cutscene_scene] through the persistent World cutscene service when one is
## configured and can start. Returns true when a cutscene was launched (the caller should skip its
## default text/reward handling).
func try_play_cutscene(player : Node2D = null, facing : int = Dir.Down) -> bool:
	if cutscene_scene == null:
		return false
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null or boot.world.cutscenes == null:
		return false
	var args : Dictionary = {"facing": facing}
	if player != null:
		args["player"] = player
	return boot.world.cutscenes.play(cutscene_scene, self, args) != null
