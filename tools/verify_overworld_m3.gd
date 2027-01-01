extends SceneTree
## Headless integration check for the Deltarune overworld M3: Interactable events, DR dialog /
## save box skin, presenter wiring and persistent flags.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_m3.gd
##
## Builds a throwaway OverworldRoom with the real event scenes (sign_event, npc_event,
## save_point_event, chest_event) and an interact-mode WarpEvent, then drives them through
## InputService overrides:
## - nearest candidate selection across the Interactable group, facing, solid blocking
## - SignEvent Confirm -> DR dialog opens, locks the player, uses DR box geometry/prefix, closes
## - NpcEvent turn-to-player, first/repeat text, talk frame reset
## - SavePointEvent dark-world heal + light-world no heal, text then UiSave panel, box skin
## - ChestEvent one-shot rewards (gold + item), persistent flag, empty text, re-entry visual
## - interact-mode WarpEvent Confirm -> full M2 transition to fixture room B

const CONFIRM_TICK_LIMIT : int = 30

var _boot : GameBootstrap = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _camera : UtCamera = null
var _sign : SignEvent = null
var _npc : NpcEvent = null
var _save_point : SavePointEvent = null
var _chest : ChestEvent = null
var _interact_warp : WarpEvent = null

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_overworld_m3] GameBootstrap not initialised")
		quit(1)
		return

	_check_ui_and_flag_basics()
	await _build_room()
	await _check_targets_and_solid()
	await _check_sign_dialog()
	await _check_npc()
	await _check_save_point()
	await _check_chest()
	await _check_interact_warp()
	await _cleanup_current_scene()

	if _failures.is_empty():
		print("[verify_overworld_m3] OK (%d checks)" % _checks)
		quit(0)
		return

	for failure : String in _failures:
		printerr("[verify_overworld_m3] FAIL: " + failure)
	print("[verify_overworld_m3] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.01) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _press_confirm() -> void:
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.remove_state_override(UtInput.Confirm)


func _press_cancel() -> void:
	_boot.input.set_state_override(UtInput.Cancel, UtInputState.Pressed)
	await _ticks(1)
	_boot.input.remove_state_override(UtInput.Cancel)


## One-shot press for an idle-process UI screen (UiSave): holds Cancel for one idle frame.
func _ui_tap(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Pressed)
	await process_frame
	_boot.input.remove_state_override(input_id)


func _place_player(position : Vector2, facing : int) -> void:
	_player.global_position = position
	_player.set_facing(facing)
	_player.reset_movement_state()
	_camera.snap_to_target()
	if _room != null and is_instance_valid(_room):
		for follower : PartyFollower in _room.get_party_followers():
			follower.following = true
			follower.returning = false
			follower.snap_to_trail_target()


func _wait_for_dialog_typer() -> UiDialog:
	for _i : int in 20:
		var dialog : UiDialog = UiDialog.active
		if dialog != null and is_instance_valid(dialog) and dialog.is_open and dialog.has_typer():
			return dialog
		await _ticks(1)
	return null


## Reveals the current dialog line, presses Confirm past its {pause} so {end} frees the typer,
## then waits for UiDialog to drain and close.
func _close_active_dialog() -> void:
	var dialog : UiDialog = UiDialog.active
	if dialog == null or not is_instance_valid(dialog) or not dialog.is_open:
		return

	dialog = await _wait_for_dialog_typer()
	if dialog != null:
		var typer : TextTyper = dialog._typer
		typer.finish()
		await _ticks(1)
		if is_instance_valid(typer):
			if typer.paused:
				_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
				await _ticks(1)
				_boot.input.remove_state_override(UtInput.Confirm)
			else:
				typer.queue_free()

	for _i : int in 40:
		await _ticks(1)
		var active : UiDialog = UiDialog.active
		if active == null or not is_instance_valid(active) or not active.is_open:
			break
	await _ticks(2)


## Waits for UiSave (which may be waiting for the dialog box first), closes it with Cancel.
func _close_save_panel() -> void:
	var panel : UiSave = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
	if panel == null or not is_instance_valid(panel):
		return

	for _i : int in 40:
		await _ticks(1)
		panel = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
		if panel == null or not is_instance_valid(panel):
			return
		if panel.state() == 0:
			break

	panel = _boot.world.ui_layer.get_node_or_null("UiSave") as UiSave
	if panel != null and is_instance_valid(panel) and panel.state() == 0:
		# Other tests drive Cancel through input; this helper only needs the panel gone.
		panel.close()

	for _i : int in 40:
		await _ticks(1)
		if _boot.world.ui_layer.get_node_or_null("UiSave") == null:
			break
	await _ticks(2)


func _cleanup_current_scene() -> void:
	_clear_inputs()
	current_scene = null
	for child : Node in root.get_children():
		if child is OverworldRoom:
			child.queue_free()
	await _ticks(3)
	_boot.party.reset()
	if _boot.world != null and _boot.world.overworld != null:
		_boot.world.overworld.reset()
	_clear_inputs()


# ---------------------------------------------------------------------------------------
# UI / flag baseline
# ---------------------------------------------------------------------------------------

func _check_ui_and_flag_basics() -> void:
	_check(UiView.has_dr_box_art("dark"), "DR dark UI box art should be imported")
	_check(UiView.has_dr_box_art("light"), "DR light UI box art should be imported")
	_check(not UiView.has_dr_box_art("missing"), "unknown box skin should report no art")
	_check(_approx(UiView.DrBoxBorder, 32.0), "DR box border should be 32 px")
	_check(UiStyle.DrDialogPrefix == UiStyle.DialogPrefix,
		"DR dialog prefix should keep the original engine typewriter y spacing/prefix")
	_check(UiStyle.DrDialogPrefix.contains("{space_y 2}") and UiStyle.DrDialogPrefix.contains("{shadow true}"),
		"DR dialog prefix should use the original {space_y 2} (36 px) line pitch and text shadow")
	_check(UiStyle.DrMenuPrefix.contains("{instant true}") and UiStyle.DrMenuPrefix.contains("{shadow true}"),
		"DR menu prefix should be instant and shadowed")

	# The restored original engine y spacing is 36 px per line at 2x scale (16 + space_y 2) * 2.
	var pitch_typer : TextTyper = TextTyper.new()
	pitch_typer.text_value = UiStyle.DrDialogPrefix + "* A&* B"
	pitch_typer.finish()
	var y_a : float = INF
	var y_b : float = -INF
	for glyph_index : int in range(pitch_typer.glyph_count):
		var glyph : TextGlyph = pitch_typer.get_glyph(glyph_index)
		if glyph != null and glyph.text == "A":
			y_a = pitch_typer.get_glyph_position(glyph_index).y
		elif glyph != null and glyph.text == "B":
			y_b = pitch_typer.get_glyph_position(glyph_index).y
	_check(_approx(y_b - y_a, 36.0), "typewriter line spacing should be 36 px (got %.2f)" % (y_b - y_a))
	pitch_typer.free()

	# Dialog geometry copied from Kristal WorldCutscene:text + Textbox:init + UIBox:
	# fill 529x103 DARK / 530x104 LIGHT at x=56, y=344 (bottom) or y=34 (top, border + 2);
	# 32 px UIBox border extends outside the fill.
	var inner_bottom_light : Rect2 = UiDialog.fill_rect(false, true)
	var inner_top_light : Rect2 = UiDialog.fill_rect(true, true)
	var inner_bottom_dark : Rect2 = UiDialog.fill_rect(false, false)
	var inner_top_dark : Rect2 = UiDialog.fill_rect(true, false)
	_check(UiDialog.BottomBox == Rect2(24.0, 312.0, 594.0, 168.0), "LIGHT bottom dialog outer rect mismatch")
	_check(UiDialog.TopBox == Rect2(24.0, 2.0, 594.0, 168.0), "LIGHT top dialog outer rect mismatch")
	_check(inner_bottom_light == Rect2(56.0, 344.0, 530.0, 104.0),
		"LIGHT bottom fill should be (56,344,530,104), got %s" % str(inner_bottom_light))
	_check(inner_top_light == Rect2(56.0, 34.0, 530.0, 104.0),
		"LIGHT top fill should be (56,34,530,104), got %s" % str(inner_top_light))
	_check(inner_bottom_dark == Rect2(56.0, 344.0, 529.0, 103.0),
		"DARK bottom fill should be (56,344,529,103), got %s" % str(inner_bottom_dark))
	_check(inner_top_dark == Rect2(56.0, 34.0, 529.0, 103.0),
		"DARK top fill should be (56,34,529,103), got %s" % str(inner_top_dark))
	_check(UiDialog.outer_rect(false, false) == Rect2(24.0, 312.0, 593.0, 167.0),
		"DARK bottom outer rect mismatch")
	_check(UiDialog.outer_rect(true, false) == Rect2(24.0, 2.0, 593.0, 167.0),
		"DARK top outer rect mismatch")
	_check(UiDialog.outer_rect(false, true) == Rect2(24.0, 312.0, 594.0, 168.0),
		"LIGHT bottom outer rect mismatch")
	_check(UiDialog.outer_rect(true, true) == Rect2(24.0, 2.0, 594.0, 168.0),
		"LIGHT top outer rect mismatch")
	var screen_rect : Rect2 = Rect2(0.0, 0.0, 640.0, 480.0)
	for box_rect : Rect2 in [UiDialog.outer_rect(false, true), UiDialog.outer_rect(true, true),
			UiDialog.outer_rect(false, false), UiDialog.outer_rect(true, false)]:
		_check(screen_rect.encloses(box_rect), "dialog outer box %s should fit the 640x480 view" % str(box_rect))
	# Textbox text_x = 2, text_y = -5 (Kristal -4 shifted 1 px up) relative to the fill rect
	# (same for both world modes and placements): bottom text at (58,339), top text at (58,29).
	_check(UiDialog.BottomTextPosition == inner_bottom_light.position + Vector2(2.0, -5.0),
		"bottom dialog text should sit at fill + (2,-5), got %s" % str(UiDialog.BottomTextPosition))
	_check(UiDialog.TopTextPosition == inner_top_light.position + Vector2(2.0, -5.0),
		"top dialog text should sit at fill + (2,-5), got %s" % str(UiDialog.TopTextPosition))
	_check(UiDialog.text_position_for(false, false) == Vector2(58.0, 339.0)
		and UiDialog.text_position_for(true, false) == Vector2(58.0, 29.0),
		"DARK dialog text origins should match the shared (2,-5) inset")
	_check(UiDialog.BottomTextPosition.y + 2.0 * 36.0 + 28.0 <= 344.0 + 103.0,
		"three 36 px-pitch bottom lines should fit the 103 px DARK text area")
	_check(UiDialog.TopTextPosition.y + 2.0 * 36.0 + 28.0 <= 34.0 + 103.0,
		"three 36 px-pitch top lines should fit the 103 px DARK text area")
	_check(UiDialog.BottomTextPosition.y + 2.0 * 36.0 + 28.0 <= 344.0 + 104.0,
		"three 36 px-pitch bottom lines should fit the 104 px LIGHT text area")
	_check(UiDialog.TopTextPosition.y + 2.0 * 36.0 + 28.0 <= 34.0 + 104.0,
		"three 36 px-pitch top lines should fit the 104 px LIGHT text area")

	# SaveMenu geometry copied from Kristal: UIBox inner fills; the DR border extends 32 px out.
	_check(UiSave.MainBoxInner == Rect2(124.0, 130.0, 391.0, 154.0), "Kristal main save box inner rect mismatch")
	_check(UiSave.SaveHeaderInner == Rect2(92.0, 44.0, 457.0, 42.0), "Kristal save header inner rect mismatch")
	_check(UiSave.SaveListInner == Rect2(92.0, 156.0, 457.0, 258.0), "Kristal save list inner rect mismatch")
	_check(UiSave.SaveListSavedHeight == 210.0, "Kristal SAVED list height should shrink to 210")
	_check(UiSave.OverwriteBoxInner == Rect2(42.0, 132.0, 557.0, 217.0), "Kristal overwrite box inner rect mismatch")
	var screen : Rect2 = Rect2(0.0, 0.0, 640.0, 480.0)
	for inner : Rect2 in [UiSave.MainBoxInner, UiSave.SaveHeaderInner, UiSave.SaveListInner,
			UiSave.OverwriteBoxInner]:
		_check(screen.encloses(inner.grow(UiSave.BoxBorder)),
			"Kristal save box %s plus border should fit the 640x480 view" % str(inner))
	var list_outer : Rect2 = UiSave.SaveListInner.grow(UiSave.BoxBorder)
	_check(list_outer.has_point(UiSave.ReturnHeartPosition + Vector2(8.0, 8.0)),
		"file-list Return heart should sit inside the save list box")
	_check(UiSave.ReturnTextPosition.y >= UiSave.SaveListInner.position.y
		and UiSave.ReturnTextPosition.y < UiSave.SaveListInner.end.y,
		"file-list Return text row should sit inside the save list box")
	_check(UiSave.OverwriteBoxInner.grow(-1.0).has_point(UiSave.OverwriteSaveHeart)
		and UiSave.OverwriteBoxInner.grow(-1.0).has_point(UiSave.OverwriteReturnHeart),
		"overwrite Save/Return heart cursors should sit inside the overwrite box inner fill")

	# Persistent flag helpers.
	OverworldBridge.flag_erase("m3_flag_probe")
	_check(OverworldBridge.flag_get("m3_flag_probe", "missing") == "missing", "missing flag should return the fallback")
	OverworldBridge.flag_set("m3_flag_probe", 42)
	_check(int(OverworldBridge.flag_get("m3_flag_probe", 0)) == 42, "flag_set should be readable through flag_get")
	OverworldBridge.flag_erase("m3_flag_probe")
	_check(OverworldBridge.flag_get("m3_flag_probe", "gone") == "gone", "flag_erase should remove the flag")


# ---------------------------------------------------------------------------------------
# Test room
# ---------------------------------------------------------------------------------------

func _build_room() -> void:
	_boot.party.reset()
	_clear_inputs()
	OverworldBridge.flag_erase("m3_test_chest")

	_room = OverworldRoom.new()
	_room.name = "M3TestRoom"
	_room.room_name = "m3_test_room"
	_room.room_size = Vector2(1000.0, 600.0)
	_room.player_path = ^"char_player"

	_sign = (load("res://src/engine/overworld/scenes/sign_event.tscn") as PackedScene).instantiate() as SignEvent
	_sign.name = "TestSign"
	_sign.text = "* SIGN TEXT."
	_sign.position = Vector2(420.0, 270.0)
	_room.add_child(_sign)

	_npc = (load("res://src/engine/overworld/scenes/npc_event.tscn") as PackedScene).instantiate() as NpcEvent
	_npc.name = "TestNpc"
	_npc.actor_id = "susie_dark"
	_npc.text = "* NPC FIRST."
	_npc.repeat_text = "* NPC AGAIN."
	_npc.start_facing = Dir.Down
	_npc.position = Vector2(420.0, 340.0)
	_room.add_child(_npc)

	_save_point = (load("res://src/engine/overworld/scenes/save_point_event.tscn") as PackedScene).instantiate() as SavePointEvent
	_save_point.name = "TestSavePoint"
	_save_point.text = "* SAVE TEXT."
	_save_point.position = Vector2(420.0, 420.0)
	_room.add_child(_save_point)

	_chest = (load("res://src/engine/overworld/scenes/chest_event.tscn") as PackedScene).instantiate() as ChestEvent
	_chest.name = "TestChest"
	_chest.flag_key = "m3_test_chest"
	_chest.gold = 25
	_chest.item_id = "toy_knife"
	_chest.text = "* CHEST TEXT."
	_chest.empty_text = "* CHEST EMPTY."
	_chest.position = Vector2(420.0, 490.0)
	_room.add_child(_chest)

	_interact_warp = WarpEvent.new()
	_interact_warp.name = "InteractWarp"
	_interact_warp.interact_mode = true
	_interact_warp.target_scene = "res://tools/fixtures/m2_room_b.tscn"
	_interact_warp.target_marker = "entry"
	_interact_warp.trigger_size = Vector2(20.0, 20.0)
	_interact_warp.position = Vector2(520.0, 300.0)
	_room.add_child(_interact_warp)

	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 160.0)
	_room.add_child(_player)

	root.add_child(_room)
	current_scene = _room
	await _ticks(4)
	_camera = _boot.world.camera


func _expect_target(position : Vector2, facing : int, expected : Node2D, label : String) -> void:
	_place_player(position, facing)
	var actual : Node2D = _player.find_interactable()
	_check(actual == expected, "%s (got %s, expected %s)" % [label, str(actual), str(expected)])


# ---------------------------------------------------------------------------------------
# Interactable base, candidates and solid blocking
# ---------------------------------------------------------------------------------------

func _check_targets_and_solid() -> void:
	_check(_sign != null and _npc != null and _save_point != null and _chest != null and _interact_warp != null,
		"M3 event scenes should instantiate")
	if _sign == null or _npc == null or _save_point == null or _chest == null or _interact_warp == null:
		return

	for node : Interactable in [_sign, _npc, _save_point, _chest, _interact_warp]:
		_check(node.is_in_group(Interactable.GroupName), "%s should register in the interactable group" % node.name)
		_check(node.is_interactable(), "%s should start interactable" % node.name)

	# Visual / hitbox setup.
	_check(_npc.get_actor_def() != null and _npc.get_actor_def().id == OverworldActors.SUSIE_DARK,
		"NPC should use its actor definition as visual")
	_check(_npc.sprite() != null and _npc.sprite().sprite_frames != null, "NPC should create its animated sprite")
	_check(_npc.get_facing() == Dir.Down and _npc.sprite().animation == &"walk_down",
		"NPC should start facing its start_facing (Down)")
	_check(_npc.get_world_hitbox_rect() == Rect2(420.0 - 9.5, 340.0 - 12.0, 19.0, 14.0),
		"NPC hitbox should come from the actor definition (feet anchored), got %s" % str(_npc.get_world_hitbox_rect()))
	_check(_sign.get_world_hitbox_rect() == Rect2(420.0 - 9.0, 270.0 - 20.0, 18.0, 20.0),
		"sign hitbox should cover its board and post, got %s" % str(_sign.get_world_hitbox_rect()))
	_check(_save_point.get_world_hitbox_rect() == Rect2(410.0, 406.0, 20.0, 12.0),
		"save point hitbox mismatch, got %s" % str(_save_point.get_world_hitbox_rect()))
	_check(_save_point.sprite() != null and _save_point.sprite().sprite_frames != null,
		"save point should have its animated sprite frames")
	_check(_save_point.sprite().is_playing(), "save point animation should be playing")
	_check(_chest.get_world_hitbox_rect() == Rect2(410.0, 473.0, 20.0, 16.0),
		"chest hitbox mismatch, got %s" % str(_chest.get_world_hitbox_rect()))
	_check(_chest.get_resolved_flag_key() == "m3_test_chest", "chest should use its exported flag key")
	_check(not _chest.is_opened(), "chest should start closed when its flag is clear")
	_check(_chest.get_node("Sprite") is Sprite2D
		and (_chest.get_node("Sprite") as Sprite2D).texture.resource_path.ends_with("treasure_chest_1.png"),
		"closed chest should show treasure_chest_1.png")

	_check(_interact_warp.interact_mode and _interact_warp.interact_enabled and not _interact_warp.solid,
		"interact-mode warp should be selectable, not solid and not a walk-in trigger")
	_check(_interact_warp.get_world_hitbox_rect() == Rect2(510.0, 290.0, 20.0, 20.0),
		"warp interaction box should equal its trigger rectangle")
	_check(not _interact_warp.is_triggered(), "warp should start untriggered")

	# Nearest candidate in front of the player.
	_expect_target(Vector2(390.0, 270.0), Dir.Right, _sign, "facing the sign should target the sign")
	_expect_target(Vector2(390.0, 270.0), Dir.Left, null, "facing away from the sign should find nothing")
	_expect_target(Vector2(390.0, 336.0), Dir.Right, _npc, "facing the NPC should target the NPC")
	_expect_target(Vector2(390.0, 408.0), Dir.Right, _save_point, "facing the save point should target it")
	_expect_target(Vector2(390.0, 482.0), Dir.Right, _chest, "facing the chest should target it")
	_expect_target(Vector2(490.0, 300.0), Dir.Right, _interact_warp, "facing an interact-mode warp should target it")
	_expect_target(Vector2(490.0, 300.0), Dir.Left, null, "facing away from the warp should find nothing")

	# Disabled interactables are skipped by selection but remain solid.
	_sign.interact_enabled = false
	_expect_target(Vector2(390.0, 270.0), Dir.Right, null, "disabled sign should not be targetable")
	_sign.interact_enabled = true

	# Solid blocking: walking right into the sign stops before its hitbox.
	_place_player(Vector2(390.0, 270.0), Dir.Right)
	_clear_inputs()
	_boot.input.set_state_override(UtInput.Right, UtInputState.Held)
	await _ticks(30)
	_boot.input.remove_state_override(UtInput.Right)
	_check(_player.global_position.x >= 400.5 and _player.global_position.x <= 401.5,
		"solid sign should block the player before its hitbox (x=%.2f)" % _player.global_position.x)
	_check(_player.global_position.x < 411.0, "player must not walk into the sign")
	_check(_sign.interaction_count == 0, "blocking must not trigger an interaction")
	await _ticks(2)
	_place_player(Vector2(160.0, 160.0), Dir.Down)


# ---------------------------------------------------------------------------------------
# Sign + DR dialog
# ---------------------------------------------------------------------------------------

func _check_sign_dialog() -> void:
	_clear_inputs()
	if UiDialog.active != null and is_instance_valid(UiDialog.active) and UiDialog.active.is_open:
		await _close_active_dialog()

	_place_player(Vector2(390.0, 270.0), Dir.Right)
	await _ticks(1)
	_check(UiDialog.active == null, "dialog should not be open before interacting with the sign")
	_check(_player.can_move(), "player should start able to move")

	await _press_confirm()
	_check(_sign.interaction_count == 1, "Confirm on the sign should run SignEvent.interact once")

	var dialog : UiDialog = UiDialog.active
	_check(dialog != null and is_instance_valid(dialog) and dialog.is_open, "SignEvent should open UiDialog")
	_check(_player.moveable_dialog == false and _player.can_move() == false, "dialog should lock player movement")
	if dialog == null or not is_instance_valid(dialog):
		return

	_check(dialog.is_top == false, "player in the lower half of the view (not low rule) should use the bottom box")
	dialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.has_typer(), "dialog should spawn its TextTyper")
	if dialog != null and dialog.has_typer():
		var typer : TextTyper = dialog._typer
		_check(dialog.box_inner_rect() == Rect2(56.0, 344.0, 529.0, 103.0)
			and dialog.box_outer_rect() == Rect2(24.0, 312.0, 593.0, 167.0),
			"M3 sign dialog should use the DARK 529x103 fill / 593x167 outer box, got %s / %s"
				% [str(dialog.box_inner_rect()), str(dialog.box_outer_rect())])
		_check(typer.position == UiDialog.BottomTextPosition,
			"dialog text should sit at the DR bottom text position (got %s)" % str(typer.position))
		_check(dialog.current_text().begins_with(UiStyle.DrDialogPrefix),
			"dialog should use the DR dialog prefix")
		_check(dialog.current_text().contains("* SIGN TEXT."), "dialog should type the sign's text")

	# Closing press must not re-trigger the sign.
	await _close_active_dialog()
	_check(UiDialog.active == null, "dialog should close after Confirm on {pause}{end}")
	await _ticks(2)
	_check(_player.moveable_dialog == true and _player.can_move() == true, "closing the dialog should restore movement")
	_check(_sign.interaction_count == 1, "the Confirm that closes the dialog must not re-interact with the sign")

	# A second look works after release and buffer expiry.
	_place_player(Vector2(390.0, 270.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(_sign.interaction_count == 2, "sign should be readable again after the dialog closed")
	_check(UiDialog.active != null and is_instance_valid(UiDialog.active) and UiDialog.active.is_open,
		"second sign interaction should open a new dialog")
	await _close_active_dialog()


# ---------------------------------------------------------------------------------------
# NPC
# ---------------------------------------------------------------------------------------

func _check_npc() -> void:
	_clear_inputs()
	_place_player(Vector2(390.0, 336.0), Dir.Right)
	await _ticks(1)
	_check(_npc.get_facing() == Dir.Down, "NPC should keep its authored facing before interaction")

	await _press_confirm()
	_check(_npc.interaction_count == 1, "Confirm on the NPC should interact once")
	_check(_npc.get_facing() == Dir.Left, "NPC should turn toward the player on its left")
	_check(_npc.sprite().animation == &"walk_left", "NPC sprite should change to the matching facing animation")
	_check(_npc.get_next_text() == "* NPC AGAIN." or _npc.repeat_text == "* NPC AGAIN.", "NPC repeat text should be configured")

	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.current_text().contains("* NPC FIRST."), "first NPC interaction should show the main text")
	_check(_npc.get_facing() == Dir.Left, "NPC should stay turned during the dialog")
	await _close_active_dialog()
	await _ticks(4)
	_check(_npc.sprite().frame == Char.DrIdleFrame, "NPC should return to its standing frame after the dialog closes")

	_place_player(Vector2(390.0, 336.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(_npc.interaction_count == 2, "second Confirm on the NPC should interact again")
	dialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.current_text().contains("* NPC AGAIN."), "second NPC interaction should use repeat_text")
	await _close_active_dialog()


# ---------------------------------------------------------------------------------------
# Save point
# ---------------------------------------------------------------------------------------

func _check_save_point() -> void:
	_clear_inputs()
	_boot.party.reset()
	_boot.player.hp = 5
	var max_hp : int = _boot.player.hp_max
	_check(_boot.party.get_world_mode() == OverworldRules.WorldMode.DARK, "save point test should start in DARK mode")
	_check(_save_point.should_heal(), "DARK world save point should heal")

	_place_player(Vector2(390.0, 408.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(_save_point.uses == 1, "Confirm on the save point should use it once")
	_check(_boot.player.hp == max_hp, "DARK world save point should heal to full HP (%d/%d)" % [_boot.player.hp, max_hp])
	_check(UiDialog.active != null and is_instance_valid(UiDialog.active), "save point should show its dialog text")
	_check(_boot.world.ui_layer.get_node_or_null("UiSave") is UiSave, "save point should request the save screen")

	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.current_text().contains("* SAVE TEXT."), "save point should show its text")
	await _close_active_dialog()
	await _close_save_panel()
	_check(_boot.world.ui_layer.get_node_or_null("UiSave") == null, "save panel should close after Cancel")
	_check(_player.moveable_dialog and _player.moveable_save and _player.can_move(),
		"closing dialog and save panel should restore both movement locks")

	# LIGHT world: no healing, same UI flow.
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	await _ticks(1)
	_check(not _save_point.should_heal(), "LIGHT world save point should not heal")
	_boot.player.hp = 5
	_place_player(Vector2(390.0, 408.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(_save_point.uses == 2, "LIGHT world save point should still be usable")
	_check(_boot.player.hp == 5, "LIGHT world save point must not heal (hp=%d)" % _boot.player.hp)
	_check(UiDialog.active != null and is_instance_valid(UiDialog.active), "LIGHT save point should still show its text")
	_check(_boot.world.ui_layer.get_node_or_null("UiSave") is UiSave, "LIGHT save point should still open the save screen")
	await _close_active_dialog()
	await _close_save_panel()
	_check(_player.can_move(), "player should be controllable after the LIGHT save flow")

	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	_boot.player.hp = max_hp
	await _ticks(2)


# ---------------------------------------------------------------------------------------
# Chest
# ---------------------------------------------------------------------------------------

func _check_chest() -> void:
	_clear_inputs()
	OverworldBridge.flag_erase("m3_test_chest")
	# _chest was built while the flag was clear, so its visual is still closed.
	_check(not _chest.is_opened(), "chest flag should be clear before the chest test")

	var gold_before : int = _boot.player.gold
	var inventory : ItemInventory = _boot.items.get_inventory_items()
	var item_count_before : int = inventory.get_count()

	_place_player(Vector2(390.0, 482.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(_chest.is_opened(), "opening the chest should set its persistent flag")
	_check(bool(OverworldBridge.flag_get("m3_test_chest", false)), "chest flag should be readable through OverworldBridge.flag_get")
	_check(_boot.player.gold == gold_before + 25, "chest should grant its gold (%d -> %d)" % [gold_before, _boot.player.gold])
	_check(inventory.get_count() == item_count_before + 1
		and inventory.get_at(inventory.get_count() - 1) == "toy_knife",
		"chest should add its item to the main inventory")
	var open_sprite : Sprite2D = _chest.get_node("Sprite") as Sprite2D
	_check(open_sprite != null and open_sprite.texture.resource_path.ends_with("treasure_chest_2.png"),
		"opened chest should switch to treasure_chest_2.png")

	var dialog : UiDialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.current_text().contains("* CHEST TEXT."), "opened chest should show its text")
	await _close_active_dialog()

	# Second interaction: empty text, no extra rewards.
	_place_player(Vector2(390.0, 482.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	_check(_boot.player.gold == gold_before + 25, "empty chest must not grant gold again")
	_check(inventory.get_count() == item_count_before + 1, "empty chest must not add another item")
	dialog = await _wait_for_dialog_typer()
	_check(dialog != null and dialog.current_text().contains("* CHEST EMPTY."), "already-open chest should show empty_text")
	await _close_active_dialog()

	# Re-entering (a new ChestEvent using the same flag) starts opened with the open texture.
	var chest_copy : ChestEvent = (load("res://src/engine/overworld/scenes/chest_event.tscn") as PackedScene).instantiate() as ChestEvent
	chest_copy.name = "ChestCopy"
	chest_copy.flag_key = "m3_test_chest"
	chest_copy.position = Vector2(700.0, 490.0)
	_room.add_child(chest_copy)
	await _ticks(1)
	_check(chest_copy.is_opened(), "re-entering with the flag set should create an opened chest")
	var copy_sprite : Sprite2D = chest_copy.get_node_or_null("Sprite") as Sprite2D
	_check(copy_sprite != null and copy_sprite.texture.resource_path.ends_with("treasure_chest_2.png"),
		"re-entered opened chest should use the open texture")
	chest_copy.queue_free()
	await _ticks(1)

	# Restore state for later tests/runs.
	_boot.player.gold = gold_before
	while inventory.get_count() > item_count_before:
		inventory.remove(inventory.get_count() - 1)
	OverworldBridge.flag_erase("m3_test_chest")
	await _ticks(1)


# ---------------------------------------------------------------------------------------
# Interact-mode WarpEvent + full transition
# ---------------------------------------------------------------------------------------

func _check_interact_warp() -> void:
	_clear_inputs()
	_boot.party.reset()
	await _ticks(2)

	_place_player(Vector2(490.0, 300.0), Dir.Right)
	await _ticks(2)
	_check(_player.find_interactable() == _interact_warp, "interact-mode warp should be the Confirm target")
	_check(not _boot.world.overworld.is_transitioning(), "director should be idle before the interact warp")
	_check(not _interact_warp.is_triggered(), "interact-mode warp must not trigger by overlap")

	await _press_confirm()
	_check(_interact_warp.is_triggered(), "Confirm on the interact-mode warp should start it")
	_check(_boot.world.overworld.is_transitioning(), "interact-mode warp should start the OverworldDirector transition")
	_check(_player.moveable_warp == false, "interact-mode warp should lock player input during fade-out")

	var old_room : OverworldRoom = _room
	var new_room : OverworldRoom = null
	for _i : int in 180:
		await _ticks(1)
		if current_scene is OverworldRoom and current_scene != old_room \
				and (current_scene as OverworldRoom).room_name == "m2_room_b":
			new_room = current_scene as OverworldRoom
			break
	_check(new_room != null, "interact-mode warp should change the scene to fixture room B")
	if new_room != null:
		var new_player : CharPlayer = new_room.find_follow_target() as CharPlayer
		_check(new_player != null, "destination room should have a player")
		if new_player != null:
			_check(new_player.global_position.is_equal_approx(Vector2(400.0, 240.0)),
				"destination player should land on the entry marker")
			_check(new_player.dir == Dir.Left, "destination player should face the entry marker's facing")
		_check(new_room.get_party_followers().size() == 2, "destination room should spawn both followers")
		for _i : int in 120:
			await _ticks(1)
			if not _boot.world.overworld.is_transitioning():
				break
		_check(not _boot.world.overworld.is_transitioning(), "transition should finish after the destination loads")
		await _ticks(3)
		_check(_approx(_boot.world.fader.alpha, 0.0, 0.01), "fader should be transparent after the interact-mode warp")
