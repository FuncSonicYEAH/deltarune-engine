class_name ShopRoom
extends MapRoom
## Standalone Deltarune dark-world shop scene. Opens the Seam shop on the persistent UI
## layer; leaving the shop returns to [member return_scene_path].

const RoomNameText : String = "room_shop"
const DefaultReturnScene : String = "res://src/game/rooms/room_dark_demo.tscn"

@export var shop_id : String = "seamshop"
@export_file("*.tscn") var return_scene_path : String = DefaultReturnScene

var shop : Shop = null


func _ready() -> void:
	room_name = RoomNameText
	set_meta("room_size", Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight))
	process_mode = Node.PROCESS_MODE_ALWAYS
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	if boot.save != null:
		boot.save.set_current_room_name(RoomNameText)
	if boot.world != null:
		boot.world.attach_room(self, null)
	var leave_options : Dictionary = {}
	if not return_scene_path.is_empty() and ResourceLoader.exists(return_scene_path):
		leave_options["scene"] = return_scene_path
	leave_options["fade"] = true
	shop = Shop.open(boot, shop_id, leave_options)


func _exit_tree() -> void:
	if shop != null and is_instance_valid(shop):
		shop.close()
	shop = null
