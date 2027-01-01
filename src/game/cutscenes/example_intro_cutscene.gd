extends OverworldCutscene
## Example overworld cutscene script. Attach this scene (example_intro_cutscene.tscn) to
## Interactable.cutscene_scene, OverworldRoom.enter_cutscene_scene or CutsceneTrigger.cutscene_scene.
##
## Actions are ordinary Godot coroutines: await the ones you want in order, and use wait(),
## wait_signal() or wait_animation() for custom timing. See OverworldCutscene for the full API.


func _run() -> void:
	detach_camera()
	await say("* This is an example cutscene.", {"top": true})

	# Optional choice (two options, using the existing TextTyper choice prompt):
	# var choice := await ask("* Keep going?", ["Yes", "No"])
	# if choice != 0:
	#     await attach_camera(0.25)
	#     return

	if has_marker("stage"):
		await pan_camera_to("stage", 0.5)
		await wait(0.15)

	# Optional scripted room change (awaits the full fade-out/load/fade-in):
	# await change_room("res://src/game/rooms/room_dark_demo_inner.tscn", "from_main")

	# Optional actor swap, custom animation and path movement:
	# set_actor_id("ralsei_dark", "susie_dark")
	# await play_actor_animation("ralsei_dark", "walk_left", {"loop": true, "duration": 0.4})
	# await walk_path("ralsei_dark", "StagePath", {"duration": 1.0})
	# await slide_path("ralsei_dark", [Vector2(200, 180), Vector2(260, 160)], 0.4)

	# Optional camera zoom / rotation / follow another actor:
	# await set_camera_zoom(1.6, 1.6, 0.4)
	# await rotate_camera(8.0, 0.4)
	# await camera_follow("ralsei_dark", 0.4)
	# await reset_camera_view(0.2)

	await attach_camera(0.25)
	set_flag("example_cutscene_seen", true)
	# F3 (or launching with `-- --cutscene-debug`) shows the marker/actor/HUD debug overlay.
