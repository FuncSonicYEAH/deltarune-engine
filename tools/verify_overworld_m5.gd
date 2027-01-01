extends SceneTree
## Headless M5 vertical-slice acceptance test for the Deltarune overworld demo rooms.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_m5.gd
##
## Loads the real room_dark_demo.tscn scene directly (the F6/debug entry) with a throwaway save
## root and drives the complete loop with InputService overrides:
## - three-person dark-world party and follower spawning; walk / run speed tiers; wall sliding
## - sign / NPC / chest / save-point interactions and dialogs; chest flag + reward
## - save-point overworld snapshot (party ids, marker, scene, world mode) through UiSave
## - interact door to room_dark_demo_inner.tscn and back with marker arrivals/followers
## - loading slot 0 restores the saved party/player/chest state at the save point marker
## Main flow (boot -> chapter select -> menu) is untouched.

const ROOM_MAIN : String = "res://src/game/rooms/room_dark_demo.tscn"
const ROOM_INNER : String = "res://src/game/rooms/room_dark_demo_inner.tscn"
const TEST_SAVE_DIR : String = "overworld_m5_verify"
const CHEST_FLAG : String = "m5_demo_chest"

var _boot : GameBootstrap = null
var _original_save_root : String = ""
var _test_save_root : String = ""

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null or _boot.save == null:
		printerr("[verify_overworld_m5] GameBootstrap not initialised")
		quit(1)
		return

	_original_save_root = _boot.save.save_root_path
	_test_save_root = OS.get_user_data_dir().path_join(TEST_SAVE_DIR)
	_remove_dir_recursive(_test_save_root)
	_boot.save.save_root_path = _test_save_root
	_boot.save.reset()
	_boot.party.reset()
	OverworldBridge.flag_erase(CHEST_FLAG)
	clear_inputs()

	_check_project_flow_untouched()
	await _check_demo_room_loop()
	await _cleanup()
	_finish()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_overworld_m5] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_m5] FAIL: " + failure)
	print("[verify_overworld_m5] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.05) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _hold(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Held)


func _release(input_id : int) -> void:
	_boot.input.remove_state_override(input_id)


func _press_confirm() -> void:
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.remove_state_override(UtInput.Confirm)


func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _place_player(player : CharPlayer, room : OverworldRoom, position : Vector2, facing : int) -> void:
	player.global_position = position
	player.set_facing(facing)
	player.reset_movement_state()
	_boot.world.camera.snap_to_target()
	for follower : PartyFollower in room.get_party_followers():
		follower.following = true
		follower.returning = false
		follower.snap_to_trail_target()


func _change_room(scene_path : String) -> MapRoom:
	_boot.world.change_room(scene_path)
	for _i : int in 180:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is MapRoom and scene.scene_file_path == scene_path:
			await _ticks(4)
			return scene as MapRoom
	return null


func _wait_for_room(room_path : String) -> OverworldRoom:
	for _i : int in 240:
		await _ticks(1)
		var scene : Node = current_scene
		if scene is OverworldRoom and scene.scene_file_path == room_path:
			var room : OverworldRoom = scene as OverworldRoom
			for _j : int in 180:
				if not _boot.world.overworld.is_transitioning():
					await _ticks(4)
					return room
				await _ticks(1)
			return room
	return null


func _wait_for_dialog_typer() -> UiDialog:
	for _i : int in 30:
		var dialog : UiDialog = UiDialog.active
		if dialog != null and is_instance_valid(dialog) and dialog.is_open and dialog.has_typer():
			return dialog
		await _ticks(1)
	return null


## Deterministic dialog teardown for the test (frees the live typer so UiDialog drains/closes).
func _close_active_dialog() -> void:
	var dialog : UiDialog = UiDialog.active
	if dialog == null or not is_instance_valid(dialog) or not dialog.is_open:
		return
	dialog = await _wait_for_dialog_typer()
	if dialog != null:
		var typer : TextTyper = dialog._typer
		if typer != null and is_instance_valid(typer):
			typer.queue_free()
	for _i : int in 60:
		await _ticks(1)
		var active : UiDialog = UiDialog.active
		if active == null or not is_instance_valid(active) or not active.is_open:
			break
	await _ticks(3)


func _interact_dialog(player : CharPlayer, room : OverworldRoom, position : Vector2,
		facing : int, expected_text : String, label : String) -> UiDialog:
	_place_player(player, room, position, facing)
	await _ticks(1)
	await _press_confirm()
	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null, "%s should open a dialog" % label)
	if dialog != null:
		_check(dialog.current_text().contains(expected_text),
			"%s dialog should contain '%s' (got '%s')" % [label, expected_text, dialog.current_text()])
	return dialog


func _panel() -> UiSave:
	return _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave


func _wait_for_panel(state : int = -2) -> UiSave:
	for _i : int in 80:
		await _ticks(1)
		var panel : UiSave = _panel()
		if panel == null or not is_instance_valid(panel):
			continue
		if state == -2 or panel.state() == state:
			return panel
	return null


func _wait_for_panel_gone() -> bool:
	for _i : int in 80:
		await _ticks(1)
		if _panel() == null:
			return true
	return false


func _find_follower(room : OverworldRoom, actor_id : StringName) -> PartyFollower:
	for follower : PartyFollower in room.get_party_followers():
		if follower.actor_id == String(actor_id):
			return follower
	return null


func _remove_dir_recursive(path : String) -> void:
	var dir : DirAccess = DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry : String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var child : String = path.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(child)
			else:
				DirAccess.remove_absolute(child)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


# ---------------------------------------------------------------------------------------
# Project flow + demo room loop
# ---------------------------------------------------------------------------------------

func _check_project_flow_untouched() -> void:
	_check(String(ProjectSettings.get_setting("application/run/main_scene", "")) == "res://src/game/scenes/boot.tscn",
		"project main scene should remain boot.tscn (chapter-select/menu flow untouched)")
	_check(ResourceLoader.exists(ROOM_MAIN) and ResourceLoader.exists(ROOM_INNER),
		"both demo room scenes should be runnable standalone scenes")
	var main_packed : PackedScene = load(ROOM_MAIN) as PackedScene
	_check(main_packed != null, "room_dark_demo.tscn should load as a PackedScene")
	var menu_script : Script = load("res://src/engine/ui/menu.gd") as Script
	_check(menu_script != null, "main menu script should still load")


func _check_demo_room_loop() -> void:
	# --- Directly run the demo room as the main scene (same as F6) -----------------------
	var scene : MapRoom = await _change_room(ROOM_MAIN)
	var room : OverworldRoom = scene as OverworldRoom
	_check(room != null and room.room_name == "room_dark_demo", "demo main room should load")
	if room == null:
		return
	_check(room.room_size == Vector2(640.0, 360.0), "demo main room should be 640x360 world pixels")
	_check(room.world_mode == OverworldRules.WorldMode.DARK, "demo room root should be DARK world")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK, "entering demo room should set DARK mode")
	var player : CharPlayer = room.find_follow_target() as CharPlayer
	_check(player != null, "demo room should have Kris as CharPlayer")
	if player == null:
		return
	var followers : Array[PartyFollower] = room.get_party_followers()
	_check(followers.size() == 2, "demo room should spawn Susie and Ralsei followers")
	var susie : PartyFollower = _find_follower(room, OverworldActors.SUSIE_DARK)
	var ralsei : PartyFollower = _find_follower(room, OverworldActors.RALSEI_DARK)
	_check(susie != null and ralsei != null, "demo followers should be Susie and Ralsei")
	_check(player.get_actor_def() != null and player.get_actor_def().id == OverworldActors.KRIS_DARK,
		"dark demo player should display kris_dark sprite")
	_check(player.global_position.is_equal_approx(Vector2(100.0, 260.0)),
		"demo player should spawn at the authored spawn point (got %s)" % str(player.global_position))
	_check(player.dir == Dir.Right, "demo player should start facing Right")
	if susie != null and ralsei != null:
		_check(susie.global_position.is_equal_approx(Vector2(70.0, 260.0))
			and ralsei.global_position.is_equal_approx(Vector2(40.0, 260.0)),
			"followers should start aligned 30/60 px behind the leader (got %s / %s)"
				% [str(susie.global_position), str(ralsei.global_position)])

	# Room content + walls.
	var sign_event : SignEvent = room.get_node_or_null("sign") as SignEvent
	var npc : NpcEvent = room.get_node_or_null("prince") as NpcEvent
	var save_point : SavePointEvent = room.get_node_or_null("save_point") as SavePointEvent
	var chest : ChestEvent = room.get_node_or_null("chest") as ChestEvent
	var door_to_inner : WarpEvent = room.get_node_or_null("door_to_inner") as WarpEvent
	_check(sign_event != null and npc != null and save_point != null and chest != null and door_to_inner != null,
		"demo room should contain sign, NPC, save point, chest and door")
	var walls : TileMapLayer = room.get_node_or_null("Walls") as TileMapLayer
	var floor_layer : TileMapLayer = room.get_node_or_null("Floor") as TileMapLayer
	_check(walls != null and walls.is_in_group("solid_tilemap") and walls.get_used_cells().size() > 40,
		"demo room should have a solid TileMapLayer wall boundary + pillars")
	_check(floor_layer != null and floor_layer.get_used_cells().size() == 32 * 18,
		"demo room floor should cover the whole 32x18 tile map")
	_check(room.get_node_or_null("spawn") is RoomMarker
		and room.get_node_or_null("save_point_marker") is RoomMarker
		and room.get_node_or_null("return_from_inner_marker") is RoomMarker,
		"demo room should define spawn / save_point / return_from_inner markers")
	var demo_battle_area : OverworldBattleArea = room.get_node_or_null("bullet_battle_area") as OverworldBattleArea
	var demo_emitter : OverworldBulletEmitter = room.get_node_or_null("bullet_emitter") as OverworldBulletEmitter
	_check(demo_battle_area != null and demo_battle_area.position == Vector2(85.0, 95.0)
		and demo_battle_area.area_size == Vector2(110.0, 100.0) and demo_battle_area.active,
		"demo room should include the upper-left overworld danmaku battle area")
	_check(demo_emitter != null and demo_emitter.position == Vector2(85.0, 85.0)
		and demo_emitter.pattern == "ring" and demo_emitter.count == 6
		and _approx(demo_emitter.kristal_speed, 3.5) and _approx(demo_emitter.interval, 1.2)
		and _approx(demo_emitter.spin_deg, 20.0) and demo_emitter.active,
		"demo room should include the active spinning ring bullet emitter")

	# --- Movement: walk, run ramp, wall sliding ------------------------------------------
	clear_inputs()
	_place_player(player, room, Vector2(100.0, 300.0), Dir.Right)
	_hold(UtInput.Right)
	await _ticks(60)
	_release(UtInput.Right)
	_check(_approx(player.global_position.x, 160.0, 0.05) and _approx(player.global_position.y, 300.0, 0.05),
		"demo walk should move 60 world px/s right (got %s)" % str(player.global_position))
	if susie != null and ralsei != null:
		_check(_approx(susie.global_position.x, 160.0 - 30.0, 3.5)
			and _approx(ralsei.global_position.x, 160.0 - 60.0, 3.5),
			"followers should stay in 30/60 px formation after walking (got %s / %s)"
				% [str(susie.global_position), str(ralsei.global_position)])

	_place_player(player, room, Vector2(100.0, 300.0), Dir.Right)
	_hold(UtInput.Right)
	_hold(UtInput.Cancel)
	await _ticks(60)
	var run_one_second : float = player.global_position.x - 100.0
	_check(run_one_second > 106.0 and run_one_second < 113.0,
		"demo 1 s dark run should be about 109.5 world px (got %.2f)" % run_one_second)
	await _ticks(120)
	_release(UtInput.Right)
	_release(UtInput.Cancel)
	var run_three_seconds : float = player.global_position.x - 100.0
	_check(run_three_seconds > 358.0 and run_three_seconds < 370.0,
		"demo 3 s dark run should be about 364.25 world px (got %.2f)" % run_three_seconds)
	_check(_approx(player.get_current_speed(), 135.0, 0.01) or run_three_seconds > 355.0,
		"demo run speed at top tier should reach dark world speed")

	# Slide along the top wall: X continues right while Y stops at the 20 px wall (feet y=32).
	_place_player(player, room, Vector2(260.0, 60.0), Dir.Right)
	_hold(UtInput.Right)
	_hold(UtInput.Up)
	await _ticks(30)
	_check(player.last_move_collided_y, "moving diagonally into the wall should block Y")
	_check(not player.last_move_collided_x, "diagonal wall contact should keep sliding on X")
	_release(UtInput.Right)
	_release(UtInput.Up)
	_check(_approx(player.global_position.y, 32.0, 0.05) and player.global_position.x > 280.0,
		"player should slide along the top wall to y=32 and keep moving X (got %s)" % str(player.global_position))
	await _ticks(10)

	# --- Sign dialog --------------------------------------------------------------------
	var sign_dialog : UiDialog = await _interact_dialog(player, room, Vector2(150.0, 260.0), Dir.Right,
		"Deltarune overworld M5 demo", "sign")
	if sign_dialog != null:
		_check(not sign_dialog.face_visible(), "sign dialog should not show a face portrait")
		_check(sign_dialog.is_top, "player near the bottom of the demo room should use the Kristal top box")
		_check(sign_dialog.box_inner_rect() == Rect2(56.0, 34.0, 529.0, 103.0)
			and sign_dialog.box_outer_rect() == Rect2(24.0, 2.0, 593.0, 167.0),
			"top dialog should use the DARK 529x103 fill / 593x167 outer box")
		_check(sign_dialog._typer.position.is_equal_approx(UiDialog.TopTextPosition)
			and UiDialog.TopTextPosition == Vector2(58.0, 29.0),
			"top dialog typer should sit at fill+(2,-5) = (58,29)")
		await _close_active_dialog()
	_check(sign_event != null and sign_event.interaction_count == 1, "sign should count one interaction")
	await _ticks(2)
	_check(player.can_move(), "player movement should unlock after closing the sign dialog")

	# --- NPC: turn, first/repeat text ---------------------------------------------------
	var npc_dialog : UiDialog = await _interact_dialog(player, room, Vector2(250.0, 140.0), Dir.Right,
		"the overworld demo", "prince NPC")
	if npc != null:
		_check(npc.get_facing() == Dir.Left, "NPC should turn to face the player on its left")
	_check(npc_dialog != null, "NPC should show its first text")
	if npc_dialog != null:
		_check(npc_dialog.face_visible() and npc_dialog.face_expression() == "neutral"
			and npc_dialog.face_texture() != null and npc_dialog.face_texture().resource_path
				== "res://assets/dr/sprites/face/ralsei/neutral.png",
			"prince NPC dialog should show Ralsei's Kristal neutral face")
		_check(npc_dialog.face_rect().is_equal_approx(Rect2(59.0, 340.0, 114.0, 118.0)),
			"prince face should sit at the Kristal dark-box portrait position")
		_check(npc_dialog._typer != null
			and npc_dialog._typer.position.is_equal_approx(UiDialog.BottomTextPosition + Vector2(116.0, 0.0)),
			"prince dialog text should shift right for the face column")
		await _close_active_dialog()
	await _ticks(5)
	_place_player(player, room, Vector2(250.0, 140.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	var repeat_dialog : UiDialog = await _wait_for_dialog_typer()
	_check(repeat_dialog != null and repeat_dialog.current_text().contains("door on")
		and repeat_dialog.current_text().contains("side room"),
		"NPC second interaction should show repeat_text")
	if repeat_dialog != null:
		if repeat_dialog.has_typer():
			repeat_dialog._typer.finish()
		_check(repeat_dialog.face_visible() and repeat_dialog.face_expression() == "smile"
			and repeat_dialog.face_texture() != null and repeat_dialog.face_texture().resource_path
				== "res://assets/dr/sprites/face/ralsei/smile.png",
			"repeat NPC text's [face:smile] should switch the portrait expression")
		await _close_active_dialog()
	_check(npc != null and npc.interaction_count == 2, "NPC should count two interactions")
	await _ticks(2)

	# --- Chest reward + persistent flag ------------------------------------------------
	_check(chest != null and not chest.is_opened(), "demo chest should start closed")
	var gold_before : int = _boot.player.gold
	var inventory : ItemInventory = _boot.items.get_inventory_items()
	var items_before : int = inventory.get_count()
	var chest_dialog : UiDialog = await _interact_dialog(player, room, Vector2(470.0, 130.0), Dir.Right,
		"25 D$ and a Toy", "chest")
	if chest_dialog != null:
		_check(chest_dialog.current_text().contains("Knife"),
			"chest dialog should keep the Toy Knife reward text across its wrap")
	if chest != null:
		_check(chest.is_opened(), "chest should open on interaction")
		_check(bool(OverworldBridge.flag_get(CHEST_FLAG, false)), "chest should set its persistent flag")
	_check(_boot.player.gold == gold_before + 25,
		"chest should grant 25 gold (got %d -> %d)" % [gold_before, _boot.player.gold])
	_check(inventory.get_count() == items_before + 1 and inventory.get_at(inventory.get_count() - 1) == "toy_knife",
		"chest should add one toy_knife to the items inventory")
	if chest_dialog != null:
		await _close_active_dialog()
	_place_player(player, room, Vector2(470.0, 130.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	var empty_dialog : UiDialog = await _wait_for_dialog_typer()
	_check(empty_dialog != null and empty_dialog.current_text().contains("chest is empty"),
		"opened chest should show its empty text on re-entry")
	if empty_dialog != null:
		await _close_active_dialog()
	_check(_boot.player.gold == gold_before + 25, "empty chest must not grant gold again")
	await _ticks(2)

	# --- Save point: save slot 0 with overworld marker snapshot -------------------------
	_boot.player.player_name = "M5HERO"
	_boot.player.lv = 5
	_boot.player.hp = 5
	var saved_gold : int = _boot.player.gold
	var max_hp : int = _boot.player.hp_max
	_place_player(player, room, Vector2(390.0, 180.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(save_point != null and save_point.uses == 1, "demo save point should register one use")
	_check(_boot.player.hp == max_hp, "DARK demo save point should heal the player")
	_check(_boot.save.has_overworld_save_request(), "demo save point should queue a DR save request")
	var request : Dictionary = _boot.save.get_overworld_save_request()
	_check(request.get("room_scene", "") == ROOM_MAIN and request.get("room_name", "") == "room_dark_demo"
		and request.get("marker_id", "") == "save_point" and int(request.get("facing", -1)) == Dir.Right,
		"save request should carry the demo room/marker/facing")
	await _close_active_dialog()
	var panel : UiSave = await _wait_for_panel(UiSave.StateMain)
	_check(panel != null, "demo save point should open UiSave MAIN")
	if panel == null:
		return
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSave and panel.selected_y() == 1,
		"Confirm on MAIN Save should open the demo file list on slot 0")
	await _ui_tap(UtInput.Confirm)
	panel = _panel()
	_check(panel != null and panel.state() == UiSave.StateSaved, "Confirm on empty slot 0 should save")
	_check(_boot.save.has_save("0") and _boot.save.get_save_slot() == "0", "demo save should write slot 0")
	var info_zone : SaveZone = _boot.save.read_slot_info("0")
	_check(info_zone.get_string(Flags.InfoName, "") == "M5HERO" and info_zone.get_int(Flags.InfoLv, 0) == 5
		and info_zone.get_string(Flags.InfoRoom, "") == "room_dark_demo",
		"demo info.json should show M5HERO / LV 5 / room_dark_demo")
	var saved_overworld : SaveOverworldUnit = _boot.save.overworld_save
	_check(saved_overworld != null and saved_overworld.has_state(), "demo save should store a full DR overworld snapshot")
	if saved_overworld != null:
		_check(saved_overworld.party_ids == [
			OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK, OverworldActors.RALSEI_DARK],
			"demo save should record the three-person party ids")
		_check(saved_overworld.marker_id == "save_point" and saved_overworld.room_scene == ROOM_MAIN
			and saved_overworld.world_mode == OverworldRules.WorldMode.DARK,
			"demo save should record the marker, room scene and world mode")
	await _ui_tap(UtInput.Cancel)
	_check(await _wait_for_panel_gone(), "demo save panel should close after saving")
	await _ticks(2)

	# --- Door main -> inner: transition, marker arrival, follower placement --------------
	_place_player(player, room, Vector2(580.0, 200.0), Dir.Right)
	await _ticks(1)
	_check(player.find_interactable() == door_to_inner, "facing the demo door should target WarpEvent")
	await _press_confirm()
	_check(door_to_inner != null and door_to_inner.is_triggered(), "Confirm on demo door should start the transition")
	_check(_boot.world.overworld.is_transitioning(), "demo door should use OverworldDirector")
	var inner_room : OverworldRoom = await _wait_for_room(ROOM_INNER)
	_check(inner_room != null and inner_room.room_name == "room_dark_demo_inner",
		"demo door should enter the inner room")
	if inner_room == null:
		return
	_check(inner_room.room_size == Vector2(520.0, 280.0), "inner room should be 520x280 world pixels")
	var inner_player : CharPlayer = inner_room.find_follow_target() as CharPlayer
	_check(inner_player != null, "inner room should have a player")
	if inner_player != null:
		_check(inner_player.global_position.is_equal_approx(Vector2(110.0, 180.0)),
			"inner room player should arrive on the from_main marker (got %s)" % str(inner_player.global_position))
		_check(inner_player.dir == Dir.Right, "inner room arrival should face Right")
		var inner_followers : Array[PartyFollower] = inner_room.get_party_followers()
		_check(inner_followers.size() == 2, "inner room should spawn both followers")
		if inner_followers.size() == 2:
			_check(inner_followers[0].global_position.is_equal_approx(Vector2(80.0, 180.0))
				and inner_followers[1].global_position.is_equal_approx(Vector2(50.0, 180.0)),
				"followers should align behind the from_main marker (got %s / %s)"
					% [str(inner_followers[0].global_position), str(inner_followers[1].global_position)])
	# Inner sign and door back.
	var inner_sign : SignEvent = inner_room.get_node_or_null("inner_sign") as SignEvent
	_check(inner_sign != null and inner_room.get_node_or_null("door_to_main") is WarpEvent,
		"inner room should contain its sign and return door")
	if inner_player != null and inner_sign != null:
		var inner_dialog : UiDialog = await _interact_dialog(inner_player, inner_room,
			Vector2(220.0, 200.0), Dir.Right, "side room", "inner sign")
		if inner_dialog != null:
			await _close_active_dialog()
		await _ticks(2)
	var inner_door : WarpEvent = inner_room.get_node_or_null("door_to_main") as WarpEvent
	if inner_player != null and inner_door != null:
		_place_player(inner_player, inner_room, Vector2(462.0, 180.0), Dir.Right)
		await _ticks(1)
		_check(inner_player.find_interactable() == inner_door, "facing the inner door should target WarpEvent")
		await _press_confirm()
		_check(inner_door.is_triggered(), "Confirm on inner door should start the return transition")

	var main_again : OverworldRoom = await _wait_for_room(ROOM_MAIN)
	_check(main_again != null and main_again.room_name == "room_dark_demo",
		"inner door should return to the demo main room")
	if main_again == null:
		return
	var returned_player : CharPlayer = main_again.find_follow_target() as CharPlayer
	_check(returned_player != null, "returned main room should have a player")
	if returned_player != null:
		_check(returned_player.global_position.is_equal_approx(Vector2(520.0, 200.0)),
			"returning should arrive on return_from_inner marker (got %s)" % str(returned_player.global_position))
		_check(returned_player.dir == Dir.Left, "returning door should face Left")
		var returned_followers : Array[PartyFollower] = main_again.get_party_followers()
		_check(returned_followers.size() == 2, "returned main room should have both followers")
		if returned_followers.size() == 2:
			_check(returned_followers[0].global_position.is_equal_approx(Vector2(550.0, 200.0))
				and returned_followers[1].global_position.is_equal_approx(Vector2(580.0, 200.0)),
				"followers should align behind the return_from_inner marker (got %s / %s)"
					% [str(returned_followers[0].global_position), str(returned_followers[1].global_position)])
	_check(bool(OverworldBridge.flag_get(CHEST_FLAG, false)), "chest flag should survive the room round trip")

	# --- Load saved slot 0: party/player/chest restore at save_point marker -------------
	_boot.player.player_name = "MUTATED"
	_boot.player.lv = 1
	_boot.player.gold = 1
	_boot.player.hp = 1
	var two_party : Array[StringName] = [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK]
	_check(_boot.party.set_party(two_party), "setup: mutate live party to two members")
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	await _ticks(2)
	await _change_room(ROOM_INNER)

	_check(_boot.save.load_game("0"), "load_game should restore the demo slot")
	_check(_boot.player.player_name == "M5HERO" and _boot.player.lv == 5 and _boot.player.gold == saved_gold
		and _boot.player.hp == max_hp,
		"load_game should restore demo player record/gold/HP")
	_check(_boot.party.get_party_ids() == [
		OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK, OverworldActors.RALSEI_DARK],
		"load_game should restore the demo three-person party")
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK,
		"load_game should restore the demo DARK world mode")
	_check(bool(OverworldBridge.flag_get(CHEST_FLAG, false)), "load_game should restore the opened chest flag")
	_check(_boot.party.has_pending_arrival(), "load_game should queue the demo save_point arrival")
	var arrival : RoomArrival = _boot.party.peek_pending_arrival()
	if arrival != null:
		_check(arrival.target_scene == ROOM_MAIN and arrival.marker_id == "save_point"
			and arrival.facing == Dir.Right and not arrival.has_position,
			"load arrival should target the demo main room save_point marker facing Right")
	_check(UiPersistence.room_scene_path(_boot) == ROOM_MAIN,
		"room_scene_path after load should resolve to room_dark_demo.tscn")

	var reloaded_scene : MapRoom = await _change_room(UiPersistence.room_scene_path(_boot))
	var reloaded : OverworldRoom = reloaded_scene as OverworldRoom
	_check(reloaded != null and reloaded.room_name == "room_dark_demo", "loading should re-enter demo main room")
	if reloaded == null:
		return
	var reloaded_player : CharPlayer = reloaded.find_follow_target() as CharPlayer
	_check(reloaded_player != null, "reloaded demo room should have a player")
	if reloaded_player != null:
		_check(reloaded_player.global_position.is_equal_approx(Vector2(390.0, 180.0)),
			"loaded player should respawn on the save_point marker (got %s)" % str(reloaded_player.global_position))
		_check(reloaded_player.dir == Dir.Right and reloaded_player.world_mode == OverworldRules.WorldMode.DARK,
			"loaded player should face Right in DARK world")
		_check(reloaded.get_party_followers().size() == 2, "loaded demo room should respawn both followers")
	_check(reloaded.get_node_or_null("chest") is ChestEvent
		and (reloaded.get_node("chest") as ChestEvent).is_opened(),
		"loaded demo room chest should start opened from its restored flag")
	_check(not _boot.party.has_pending_arrival(), "reloaded room should consume the load arrival")
	_check(_boot.save.current_room_name == "room_dark_demo", "current room name should be the demo room after load")


func _cleanup() -> void:
	clear_inputs()
	if _boot != null:
		OverworldBridge.flag_erase(CHEST_FLAG)
		if _boot.save != null:
			_boot.save.clear_overworld_save_request()
			if _boot.save.overworld_save != null:
				_boot.save.overworld_save.on_clear()
			_boot.save.save_root_path = _original_save_root
			_boot.save.save_slot = SaveService.DefaultSlot
		if _boot.world != null and _boot.world.overworld != null:
			_boot.world.overworld.reset()
		if _boot.world != null and _boot.world.ui_layer != null:
			for child : Node in _boot.world.ui_layer.get_children():
				if child is UiDialog or child is UiSave:
					child.queue_free()
		_boot.party.reset()
	current_scene = null
	for child : Node in root.get_children():
		if child is MapRoom:
			child.queue_free()
	await _ticks(4)
	_remove_dir_recursive(_test_save_root)
