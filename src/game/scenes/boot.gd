class_name Boot
extends Node2D
## Root scene. Services are up (autoload) before this node readies, so it only hands control to the
## first room of the template flow: the chapter-select room (room_logo has been removed).

const FirstRoom : String = "res://src/game/rooms/room_chapter_select.tscn"


func _ready() -> void:
	print("[Boot] ready, entering room_chapter_select")

	if GameBootstrap.instance == null:
		push_error("[Boot] GameBootstrap autoload missing")
		return

	call_deferred("_go_to_first_room")


func _go_to_first_room() -> void:
	get_tree().change_scene_to_file(FirstRoom)
