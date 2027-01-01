class_name OverworldBattleArea
extends Node2D
## Kristal map `battleareas` equivalent: an invisible rectangle centred on this node. While the
## player's overworld body overlaps an active area, World.in_battle_area is true, overworld bullets
## and the soul fade in and bullets can damage the party.

const GroupName : String = "overworld_battle_area"

@export var area_size : Vector2 = Vector2(100.0, 100.0)
@export var active : bool = true


func _enter_tree() -> void:
	add_to_group(GroupName)


## World-space battle rectangle (centred on global_position, scaled by the node scale).
func get_world_rect() -> Rect2:
	var node_scale : Vector2 = global_scale.abs()
	var world_size : Vector2 = area_size * node_scale
	return Rect2(global_position - world_size * 0.5, world_size)
