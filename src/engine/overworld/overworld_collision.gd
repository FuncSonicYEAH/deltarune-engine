class_name OverworldCollision
extends RefCounted
## Shared overworld body collision queries for characters and cutscene actors.
##
## Char uses its own instance path (it knows its own body rect and skips itself); NpcEvent and
## scripted actor movement use this static helper with an explicit body rect and ignored node.

const SolidTilemapGroupName : String = Char.SolidTilemapGroupName


## True when [param world_rect] overlaps an enabled Block, a solid tile on a Walls layer,
## another blocking Char, or a solid Interactable. [param ignore_node] is skipped (the moving
## actor itself).
static func rect_blocked(world_rect: Rect2, ignore_node : Node = null) -> bool:
	var tree : SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return false

	for node : Node in tree.get_nodes_in_group(Block.GroupName):
		if node is Block:
			var block : Block = node as Block
			if block.is_inside_tree() and block.block_enabled and world_rect.intersects(block.get_world_rect()):
				return true

	for node : Node in tree.get_nodes_in_group(SolidTilemapGroupName):
		if node is TileMapLayer:
			var layer : TileMapLayer = node as TileMapLayer
			if layer.enabled and layer.collision_enabled and overlaps_solid_tilemap(layer, world_rect):
				return true

	for node : Node in tree.get_nodes_in_group(Char.GroupName):
		if node == ignore_node or not (node is Char):
			continue
		var other : Char = node as Char
		if other.is_inside_tree() and other.block_enabled and world_rect.intersects(other.get_world_body_rect()):
			return true

	for node : Node in tree.get_nodes_in_group(Interactable.GroupName):
		if node == ignore_node or not (node is Interactable):
			continue
		var interactable : Interactable = node as Interactable
		if interactable.is_inside_tree() and interactable.blocks_movement() \
				and world_rect.intersects(interactable.get_world_hitbox_rect()):
			return true

	return false


## True when [param world_rect] overlaps a collision tile on [param layer] (TileSet physics
## layer 0 collision polygons), ignoring tile shape details like Char._overlaps_solid_tilemap.
static func overlaps_solid_tilemap(layer : TileMapLayer, world_rect : Rect2) -> bool:
	var tile_set : TileSet = layer.tile_set
	if tile_set == null or tile_set.get_physics_layers_count() == 0:
		return false

	var tile_size : Vector2 = Vector2(tile_set.tile_size)
	if tile_size.x <= 0.0 or tile_size.y <= 0.0:
		return false

	var inv : Transform2D = layer.global_transform.affine_inverse()
	var a : Vector2 = inv * world_rect.position
	var b : Vector2 = inv * (world_rect.position + world_rect.size)
	var min_p : Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var max_p : Vector2 = Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	if max_p.x - min_p.x <= 0.0001 or max_p.y - min_p.y <= 0.0001:
		return false

	var start_x : int = floori(min_p.x / tile_size.x)
	var end_x : int = floori((max_p.x - 0.0001) / tile_size.x)
	var start_y : int = floori(min_p.y / tile_size.y)
	var end_y : int = floori((max_p.y - 0.0001) / tile_size.y)

	for cy : int in range(start_y, end_y + 1):
		for cx : int in range(start_x, end_x + 1):
			var tile_data : TileData = layer.get_cell_tile_data(Vector2i(cx, cy))
			if tile_data != null and tile_data.get_collision_polygons_count(0) > 0:
				return true

	return false
