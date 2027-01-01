class_name DrBattleEntryWorldSnapshot
extends Node2D
## Frozen overworld frame drawn under the battle background during the Kristal TRANSITION.
## DrBattleBackground (z=100) fades its black overlay from alpha 0 -> 1 over this frame (overworld
## dims) while its purple grid fades in 0 -> 1 (battle background brightens); Battle frees this
## node once the 10-tick transition completes.

const SCREEN_RECT : Rect2 = Rect2(0.0, 0.0, 640.0, 480.0)

var texture : Texture2D = null


func setup(snapshot : Texture2D) -> void:
	texture = snapshot
	# Above the room's black background layer (-100), below DrBattleBackground (100).
	z_index = 50
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _draw() -> void:
	if texture != null:
		draw_texture_rect(texture, SCREEN_RECT, false, Color.WHITE)
