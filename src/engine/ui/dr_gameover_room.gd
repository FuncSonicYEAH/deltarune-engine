class_name DrGameoverRoom
extends MapRoom
## Standalone Deltarune Game Over room. Opens DrGameover on the persistent UI layer; the battle
## fades here after storing the soul position and (dark world) frozen battle screenshot in World.

const RoomNameText : String = "room_gameover"

var gameover : DrGameover = null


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
	gameover = DrGameover.open(boot)


func _exit_tree() -> void:
	if gameover != null and is_instance_valid(gameover):
		gameover.close()
	gameover = null
