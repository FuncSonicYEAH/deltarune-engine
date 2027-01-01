extends SceneTree
## Headless acceptance checks for Deltarune overworld dialog faces (Kristal portrait textures).
##
## Run: godot --headless --path . --script res://tools/verify_overworld_faces.gd
##
## Verifies the imported Kristal face sets, actor portrait metadata, DialogService speaker
## metadata, UiDialog face/geometry/text offset rules and NpcEvent portrait + [face:...] / [facec:...]
## markup (including light/dark anchors, expression swaps, offsets and face removal).

const ROOM_SIZE : Vector2 = Vector2(1000.0, 600.0)
const VOICE_SUSIE : String = "res://assets/dr/audio/voice_susie.wav"
const VOICE_RALSEI : String = "res://assets/dr/audio/voice_ralsei.wav"

var _boot : GameBootstrap = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _camera : UtCamera = null
var _npc : NpcEvent = null

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.party == null or _boot.dialog == null:
		printerr("[verify_overworld_faces] GameBootstrap not initialised")
		quit(1)
		return

	_check_assets_and_defs()
	_check_dialog_service_meta()
	await _build_room()
	await _check_ralsei_default_face()
	await _check_face_markup()
	await _check_portrait_face_override()
	await _check_light_world_susie_face()
	await _check_no_portrait_actor_and_plain_page()
	await _cleanup()

	if _failures.is_empty():
		print("[verify_overworld_faces] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_faces] FAIL: " + failure)
	print("[verify_overworld_faces] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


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


func _place_player(position : Vector2, facing : int) -> void:
	_player.global_position = position
	_player.set_facing(facing)
	_player.reset_movement_state()
	_camera.snap_to_target()
	for follower : PartyFollower in _room.get_party_followers():
		follower.following = true
		follower.returning = false
		follower.snap_to_trail_target()


func _wait_for_dialog_typer() -> UiDialog:
	for _i : int in 30:
		var dialog : UiDialog = UiDialog.active
		if dialog != null and is_instance_valid(dialog) and dialog.is_open and dialog.has_typer():
			return dialog
		await _ticks(1)
	return null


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


func _interact_npc(text : String) -> UiDialog:
	_npc.text = text
	_place_player(Vector2(390.0, 336.0), Dir.Right)
	await _ticks(1)
	await _press_confirm()
	return await _wait_for_dialog_typer()


func _glyph_text(typer : TextTyper) -> String:
	var result : String = ""
	for i : int in range(typer.glyph_count):
		var glyph : TextGlyph = typer.get_glyph(i)
		if glyph != null:
			result += glyph.text
	return result


# ---------------------------------------------------------------------------------------
# Assets and actor portrait definitions
# ---------------------------------------------------------------------------------------

func _check_assets_and_defs() -> void:
	_check(DrFaceLibrary.resource_path("face/ralsei_hat", "neutral")
		== "res://assets/dr/sprites/face/ralsei_hat/neutral.png",
		"Ralsei hat portrait path should resolve under assets/dr/sprites/face")
	_check(DrFaceLibrary.resource_path("", "ralsei/angry")
		== "res://assets/dr/sprites/face/ralsei/angry.png",
		"empty portrait path should use Kristal's default face base path")
	_check(DrFaceLibrary.resource_path("face/susie", "") == "",
		"empty expression should resolve to no face path")

	var ralsei_neutral : Texture2D = DrFaceLibrary.texture("face/ralsei_hat", "neutral")
	_check(ralsei_neutral != null and ralsei_neutral.get_size() == Vector2(57.0, 59.0),
		"Ralsei hat neutral face should be imported at 57x59 (got %s)" % str(ralsei_neutral))
	_check(DrFaceLibrary.has_texture("face/ralsei", "angry"),
		"Ralsei hatless angry face should be imported")
	_check(DrFaceLibrary.texture("face/susie", "neutral") != null
		and DrFaceLibrary.texture("face/susie", "neutral").get_size() == Vector2(45.0, 51.0),
		"Susie neutral face should be imported at 45x51")
	_check(DrFaceLibrary.has_texture("face/susie_bangs", "neutral"),
		"Susie bangs variant face should be imported")
	_check(DrFaceLibrary.texture("face/noelle", "smile") != null
		and DrFaceLibrary.texture("face/noelle", "smile").get_size() == Vector2(54.0, 62.0),
		"Noelle smile face should be imported at 54x62")
	_check(DrFaceLibrary.texture("", "starwalker") != null,
		"root-level face/starwalker.png should be reachable through the face library")
	_check(DrFaceLibrary.texture("face/ralsei_hat", "not_a_face") == null,
		"missing expression should resolve to null")
	_check(DrFaceLibrary.texture("face/ralsei_hat", "") == null, "empty expression should resolve to null")

	var kris_dark : OverworldActorDef = OverworldActors.get_def(OverworldActors.KRIS_DARK)
	_check(kris_dark != null and kris_dark.portrait_path.is_empty() and kris_dark.default_face.is_empty()
		and kris_dark.voice.is_empty(),
		"Kris should have no dialogue portrait or character voice")
	var susie_dark : OverworldActorDef = OverworldActors.get_def(OverworldActors.SUSIE_DARK)
	_check(susie_dark != null and susie_dark.portrait_path == "face/susie"
		and susie_dark.portrait_offset == Vector2(-5.0, 0.0) and susie_dark.default_face == "neutral"
		and susie_dark.voice == "susie",
		"Susie dark portrait metadata and voice should come from Kristal susie.lua")
	var ralsei_default : OverworldActorDef = OverworldActors.get_def(OverworldActors.RALSEI_DARK)
	_check(ralsei_default != null and ralsei_default.portrait_path == "face/ralsei"
		and ralsei_default.portrait_offset == Vector2(-15.0, -10.0)
		and ralsei_default.default_face == "neutral" and ralsei_default.voice == "ralsei",
		"default non-chapter-1 Ralsei portrait metadata should be face/ralsei (-15,-10) neutral with voice ralsei")
	_check(ResourceLoader.exists(VOICE_SUSIE) and ResourceLoader.exists(VOICE_RALSEI)
		and OverworldActors.voice_sound_for_actor(OverworldActors.SUSIE_DARK) == VOICE_SUSIE
		and OverworldActors.voice_sound_for_actor(OverworldActors.SUSIE_LIGHT) == VOICE_SUSIE
		and OverworldActors.voice_sound_for_actor(OverworldActors.RALSEI_DARK) == VOICE_RALSEI
		and OverworldActors.voice_sound_for_actor(OverworldActors.RALSEI_DARK_CH1) == VOICE_RALSEI
		and OverworldActors.voice_sound_for_actor(OverworldActors.KRIS_DARK).is_empty()
		and OverworldActors.voice_sound_path("susie") == VOICE_SUSIE
		and OverworldActors.voice_sound_path("ralsei") == VOICE_RALSEI
		and OverworldActors.voice_sound_for_meta({"voice": "none", "actor_id": "susie_dark"}).is_empty(),
		"Susie/Ralsei typing voice assets should resolve through actor metadata and honor voice none")
	_check(DrFaceLibrary.has_texture("face/ralsei", "neutral")
		and DrFaceLibrary.has_texture("face/ralsei", "blush_pleased"),
		"default Ralsei's imported face set should provide neutral and cutscene expressions")
	var ralsei : OverworldActorDef = OverworldActors.get_def(OverworldActors.RALSEI_DARK_CH1)
	_check(ralsei != null and ralsei.portrait_path == "face/ralsei_hat"
		and ralsei.portrait_offset == Vector2(-15.0, -10.0) and ralsei.default_face == "neutral"
		and ralsei.voice == "ralsei",
		"Ralsei chapter 1 portrait metadata and voice should come from Kristal ralsei.lua")
	var noelle_light : OverworldActorDef = OverworldActors.get_def(OverworldActors.NOELLE_LIGHT)
	_check(noelle_light != null and noelle_light.portrait_path == "face/noelle"
		and noelle_light.portrait_offset == Vector2(-19.0, -20.0)
		and noelle_light.default_face == "smile",
		"Noelle light portrait metadata should come from Kristal noelle_lw.lua")
	var susie_light : OverworldActorDef = OverworldActors.get_def_for_world(
		OverworldActors.SUSIE_DARK, OverworldRules.WorldMode.LIGHT)
	_check(susie_light != null and susie_light.id == OverworldActors.SUSIE_LIGHT
		and susie_light.portrait_path == "face/susie"
		and susie_light.portrait_offset == Vector2(-5.0, 0.0)
		and susie_light.default_face == "neutral" and susie_light.voice == "susie",
		"Light-world Susie should keep the face/susie portrait, (-5,0) offset and susie voice")
	_check(OverworldActors.get_def_for_world(OverworldActors.KRIS_DARK,
		OverworldRules.WorldMode.LIGHT).portrait_path.is_empty(),
		"Light-world Kris should have no portrait")
	_check(OverworldActors.get_def_for_world(OverworldActors.RALSEI_DARK,
		OverworldRules.WorldMode.LIGHT).portrait_path == "face/ralsei",
		"default Ralsei fallback should keep the face/ralsei portrait in LIGHT mode")
	_check(OverworldActors.get_def_for_world(OverworldActors.RALSEI_DARK_CH1,
		OverworldRules.WorldMode.LIGHT).portrait_path == "face/ralsei_hat",
		"Ralsei chapter 1 fallback should keep the hats portrait in LIGHT mode")

	for actor_id : StringName in [OverworldActors.KRIS_DARK, OverworldActors.SUSIE_DARK,
			OverworldActors.RALSEI_DARK, OverworldActors.RALSEI_DARK_CH1, OverworldActors.KRIS_LIGHT,
			OverworldActors.SUSIE_LIGHT, OverworldActors.NOELLE_LIGHT, OverworldActors.FRISK_LIGHT]:
		var actor_def : OverworldActorDef = OverworldActors.get_def(actor_id)
		_check(actor_def != null, "actor definition %s should exist" % actor_id)
		if actor_def != null and not actor_def.portrait_path.is_empty():
			_check(DrFaceLibrary.has_texture(actor_def.portrait_path, actor_def.default_face),
				"%s default face %s/%s should resolve to an imported texture"
					% [actor_id, actor_def.portrait_path, actor_def.default_face])


func _check_dialog_service_meta() -> void:
	_boot.dialog.reset()
	var meta : Dictionary = {
		"portrait_path": "face/ralsei_hat",
		"portrait_offset": Vector2(-15.0, -10.0),
		"face": "neutral",
	}
	_boot.dialog.add("first", meta)
	_boot.dialog.add("second")
	_check(_boot.dialog.count == 2, "two queued pages with metadata should count as two")
	_check(_boot.dialog.get_page() == "first", "get_page should still return the raw text")
	var popped_meta : Dictionary = _boot.dialog.last_page_meta()
	_check(popped_meta.get("portrait_path", "") == "face/ralsei_hat"
		and popped_meta.get("face", "") == "neutral"
		and popped_meta.get("portrait_offset", Vector2.ZERO) == Vector2(-15.0, -10.0),
		"last_page_meta should match the first page metadata")
	var second_page : Dictionary = _boot.dialog.take_page()
	_check(second_page.get("text", "") == "second"
		and (second_page.get("meta", {}) as Dictionary).is_empty(),
		"plain pages should keep aligned empty metadata")
	_boot.dialog.clear()
	_check(_boot.dialog.count == 0 and _boot.dialog.last_page_meta().is_empty(),
		"clear should empty both the text and metadata queues")


# ---------------------------------------------------------------------------------------
# Room / NPC
# ---------------------------------------------------------------------------------------

func _build_room() -> void:
	_boot.party.reset()
	_boot.dialog.reset()
	_clear_inputs()

	_room = OverworldRoom.new()
	_room.name = "FacesTestRoom"
	_room.room_name = "faces_test_room"
	_room.room_size = ROOM_SIZE
	_room.player_path = ^"char_player"

	_npc = (load("res://src/engine/overworld/scenes/npc_event.tscn") as PackedScene).instantiate() as NpcEvent
	_npc.name = "TestNpc"
	_npc.actor_id = "ralsei_dark_ch1"
	_npc.text = "* Hello."
	_npc.start_facing = Dir.Down
	_npc.position = Vector2(420.0, 340.0)
	_room.add_child(_npc)

	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 160.0)
	_room.add_child(_player)

	root.add_child(_room)
	current_scene = _room
	await _ticks(4)
	_camera = _boot.world.camera


# ---------------------------------------------------------------------------------------
# Dialog face checks
# ---------------------------------------------------------------------------------------

func _check_ralsei_default_face() -> void:
	_check(UiDialog.FaceScale == Vector2(2.0, 2.0), "dialog faces should use Kristal's 2x scale")
	_check(UiDialog.FaceTextShift == 116.0, "dialog faces should reserve Kristal's 116 px text column")
	_check(UiDialog.FaceDarkAnchor == Vector2(18.0, 6.0) and UiDialog.FaceLightAnchor == Vector2(13.0, 6.0),
		"Kristal face anchors should be (18,6) dark / (13,6) light")
	_check(UiDialog.fill_rect(false, false) == Rect2(56.0, 344.0, 529.0, 103.0)
		and UiDialog.fill_rect(false, true) == Rect2(56.0, 344.0, 530.0, 104.0)
		and UiDialog.fill_rect(true, false) == Rect2(56.0, 34.0, 529.0, 103.0)
		and UiDialog.fill_rect(true, true) == Rect2(56.0, 34.0, 530.0, 104.0),
		"Kristal Textbox fill rects should match WorldCutscene (529x103 dark / 530x104 light, top y=34)")
	_check(UiDialog.outer_rect(false, false) == Rect2(24.0, 312.0, 593.0, 167.0)
		and UiDialog.outer_rect(true, false) == Rect2(24.0, 2.0, 593.0, 167.0)
		and UiDialog.outer_rect(false, true) == Rect2(24.0, 312.0, 594.0, 168.0)
		and UiDialog.outer_rect(true, true) == Rect2(24.0, 2.0, 594.0, 168.0),
		"Kristal Textbox outer rects (border +32) should match WorldCutscene")
	_check(UiDialog.text_position_for(false, false) == Vector2(58.0, 339.0)
		and UiDialog.text_position_for(true, false) == Vector2(58.0, 29.0)
		and UiDialog.text_position_for(false, true) == Vector2(58.0, 339.0)
		and UiDialog.text_position_for(true, true) == Vector2(58.0, 29.0),
		"Textbox text inset should be fill + (2,-5): bottom (58,339), top (58,29)")

	_check(_npc.get_actor_def().id == OverworldActors.RALSEI_DARK_CH1,
		"NPC should use the Ralsei chapter 1 definition in DARK world")
	var meta : Dictionary = _npc.get_speaker_meta()
	_check(meta.get("portrait_path", "") == "face/ralsei_hat"
		and meta.get("face", "") == "neutral"
		and meta.get("portrait_offset", Vector2.ZERO) == Vector2(-15.0, -10.0)
		and meta.get("voice", "") == "ralsei",
		"NpcEvent speaker metadata should carry the actor portrait path/offset/default face and voice")

	var dialog : UiDialog = await _interact_npc("* Hello there.")
	_check(dialog != null, "NPC interaction should open the dialog box")
	if dialog == null:
		return
	_check(dialog.face_visible(), "NPC dialog should show its default portrait")
	_check(dialog.face_path() == "face/ralsei_hat" and dialog.face_source_portrait_path() == "face/ralsei_hat",
		"dialog face path should be the actor's face/ralsei_hat")
	_check(dialog.face_expression() == "neutral", "default face expression should be neutral")
	var texture : Texture2D = dialog.face_texture()
	_check(texture != null and texture.resource_path
		== "res://assets/dr/sprites/face/ralsei_hat/neutral.png",
		"face texture should be the imported face/ralsei_hat/neutral.png")
	_check(dialog.box_inner_rect() == Rect2(56.0, 344.0, 529.0, 103.0)
		and dialog.box_outer_rect() == Rect2(24.0, 312.0, 593.0, 167.0),
		"DARK bottom dialog should use Kristal's 529x103 fill / 593x167 outer box")
	var sprite : Sprite2D = dialog.face_sprite()
	_check(sprite != null and not sprite.centered and sprite.scale == Vector2(2.0, 2.0),
		"face sprite should be top-left anchored at 2x scale")
	_check(sprite != null and sprite.position.is_equal_approx(Vector2(59.0, 340.0)),
		"Ralsei dark face should sit at (59,340) = inner(56,344)+(18,6)+(-15,-10) (got %s)"
			% (str(sprite.position) if sprite != null else "null"))
	_check(dialog.face_offset() == Vector2(-15.0, -10.0), "face offset should reflect portrait_offset")
	_check(dialog.face_rect().is_equal_approx(Rect2(59.0, 340.0, 114.0, 118.0)),
		"Ralsei face rect should be 114x118 at (59,340), got %s" % str(dialog.face_rect()))
	_check(dialog.face_rect().end.x <= dialog.text_position().x,
		"face artwork should not overlap the shifted text column")
	var typer : TextTyper = dialog._typer
	_check(typer != null and typer.position.is_equal_approx(UiDialog.BottomTextPosition + Vector2(116.0, 0.0)),
		"dialog text should shift right by 116 px while the face is visible (got %s)"
			% (str(typer.position) if typer != null else "null"))
	_check(dialog.text_position().is_equal_approx(Vector2(174.0, 339.0)),
		"shifted text origin should be (174,339)")
	_check(dialog.current_text().begins_with(UiStyle.DrDialogPrefix)
		and dialog.current_text().contains("* Hello there."),
		"face-enabled dialog should keep the DR prefix and message")
	_check(dialog.voice_sound_path() == VOICE_RALSEI and typer != null and typer.voice == 0,
		"Ralsei dialogue should play the Ralsei typing voice")
	await _close_active_dialog()
	_check(UiDialog.active == null, "dialog should close after freeing the typer")


func _check_face_markup() -> void:
	# Expression command: default neutral is replaced when [face:smile] is reached.
	var dialog : UiDialog = await _interact_npc("* First[face:smile] second.")
	_check(dialog != null, "markup NPC interaction should open a dialog")
	if dialog == null:
		return
	_check(dialog.face_visible() and dialog.face_expression() == "neutral",
		"before [face:smile] is typed the default neutral face should be active")
	var typer : TextTyper = dialog._typer
	typer.finish()
	_check(dialog.face_expression() == "smile", "finishing the line should apply [face:smile]")
	_check(dialog.face_texture() != null and dialog.face_texture().resource_path
		== "res://assets/dr/sprites/face/ralsei_hat/smile.png",
		"[face:smile] should load face/ralsei_hat/smile.png")
	_check(dialog.face_rect().position.is_equal_approx(Vector2(59.0, 340.0)),
		"bare [face:smile] should keep the actor portrait offset")
	_check(dialog.current_text().contains("[face:smile]"),
		"raw typer text keeps the markup for debugging")
	var shown : String = _glyph_text(typer)
	_check(shown.contains("First") and shown.contains("second")
		and not shown.contains("face:") and not shown.contains("["),
		"[face:...] markup should not produce visible glyphs (got '%s')" % shown)
	await _close_active_dialog()

	# Custom offsets + [facec:...] (base path "face", absolute offset like Kristal).
	dialog = await _interact_npc("* A[face:smile,6,-3] B[facec:ralsei/angry,4,5] C")
	_check(dialog != null, "offset markup NPC interaction should open a dialog")
	if dialog == null:
		return
	typer = dialog._typer
	typer.finish()
	_check(dialog.face_visible() and dialog.face_path() == "face"
		and dialog.face_expression() == "ralsei/angry",
		"[facec:ralsei/angry,4,5] should switch the base path to face and expression to ralsei/angry (got %s / %s)"
			% [dialog.face_path(), dialog.face_expression()])
	_check(dialog.face_texture() != null and dialog.face_texture().resource_path
		== "res://assets/dr/sprites/face/ralsei/angry.png",
		"[facec] should resolve face/ralsei/angry.png")
	_check(dialog.face_offset().is_equal_approx(Vector2(4.0, 5.0)),
		"[facec] offsets should be absolute from the anchor (got %s)" % str(dialog.face_offset()))
	_check(dialog.face_rect().position.is_equal_approx(Vector2(56.0 + 18.0 + 4.0, 344.0 + 6.0 + 5.0)),
		"[facec] sprite should be placed at inner+(18,6)+(4,5) = (78,355), got %s"
			% str(dialog.face_rect().position))
	await _close_active_dialog()

	# [face:...] custom offset adds to the actor offset.
	dialog = await _interact_npc("* A[face:smile,6,-3] B")
	if dialog == null:
		return
	dialog._typer.finish()
	_check(dialog.face_offset().is_equal_approx(Vector2(-9.0, -13.0)),
		"[face:smile,6,-3] should add (6,-3) to (-15,-10) (got %s)" % str(dialog.face_offset()))
	_check(dialog.face_rect().position.is_equal_approx(Vector2(56.0 + 18.0 + 6.0 - 15.0,
		344.0 + 6.0 - 3.0 - 10.0)),
		"[face] offset sprite position mismatch, got %s" % str(dialog.face_rect().position))
	await _close_active_dialog()

	# Removing the face pulls the text back to the default origin.
	dialog = await _interact_npc("* A[face:smile]* B[face:] C")
	if dialog == null:
		return
	dialog._typer.finish()
	_check(not dialog.face_visible() and dialog.face_texture() == null,
		"[face:] should remove the active face")
	_check(dialog._typer.position.is_equal_approx(UiDialog.BottomTextPosition),
		"removing the face should pull the text back to (58,339)")
	_check(dialog.face_rect() == Rect2(), "hidden face should report an empty rect")
	await _close_active_dialog()

	# Non-face bracketed strings stay literal (legacy text is untouched).
	dialog = await _interact_npc("* [wait:5] keep [X] literal")
	if dialog == null:
		return
	dialog._typer.finish()
	var literal_shown : String = _glyph_text(dialog._typer)
	_check(literal_shown.contains("[wait:5]") and literal_shown.contains("[X]"),
		"non-face bracket strings should remain visible text (got '%s')" % literal_shown)
	_check(dialog.face_visible() and dialog.face_expression() == "neutral",
		"non-face brackets should not change the default portrait")
	await _close_active_dialog()


func _check_portrait_face_override() -> void:
	_npc.portrait_face = "blush"
	var dialog : UiDialog = await _interact_npc("* Shy.")
	_check(dialog != null, "portrait_face interaction should open a dialog")
	if dialog != null:
		_check(dialog.face_expression() == "blush"
			and dialog.face_texture() != null and dialog.face_texture().resource_path
				== "res://assets/dr/sprites/face/ralsei_hat/blush.png",
			"NpcEvent.portrait_face should override the actor's default expression")
		await _close_active_dialog()
	_npc.portrait_face = ""
	_check(_npc.get_speaker_meta().get("face", "") == "neutral",
		"clearing portrait_face should fall back to the actor default face")


func _check_light_world_susie_face() -> void:
	_npc.actor_id = "susie_dark"
	_boot.party.set_world_mode(OverworldRules.WorldMode.LIGHT)
	await _ticks(3)
	_check(_npc.get_actor_def().id == OverworldActors.SUSIE_LIGHT,
		"LIGHT world NPC should resolve Susie's light actor definition")
	var dialog : UiDialog = await _interact_npc("* Susie talks.")
	_check(dialog != null, "LIGHT world Susie interaction should open a dialog")
	if dialog != null:
		_check(dialog.face_visible() and dialog.face_path() == "face/susie"
			and dialog.face_expression() == "neutral",
			"LIGHT world Susie should show face/susie/neutral")
		_check(dialog.face_texture() != null and dialog.face_texture().resource_path
			== "res://assets/dr/sprites/face/susie/neutral.png",
			"Susie face texture should be imported face/susie/neutral.png")
		_check(dialog.box_inner_rect() == Rect2(56.0, 344.0, 530.0, 104.0)
			and dialog.box_outer_rect() == Rect2(24.0, 312.0, 594.0, 168.0),
			"LIGHT bottom dialog should use Kristal's 530x104 fill / 594x168 outer box")
		# Light world face anchor is (13,6); Susie portrait_offset is (-5,0).
		_check(dialog.face_rect().position.is_equal_approx(Vector2(56.0 + 13.0 - 5.0, 344.0 + 6.0)),
			"LIGHT world Susie face should sit at (64,350), got %s" % str(dialog.face_rect().position))
		_check(dialog.face_rect().size.is_equal_approx(Vector2(90.0, 102.0)),
			"Susie face rect should be 45x51 at 2x (got %s)" % str(dialog.face_rect().size))
		_check(dialog.face_rect().end.x <= dialog.text_position().x
			and dialog.text_position().is_equal_approx(UiDialog.BottomTextPosition + Vector2(116.0, 0.0)),
			"Susie face/text layout should use the 116 px column in LIGHT world")
		_check(dialog.voice_sound_path() == VOICE_SUSIE,
			"LIGHT world Susie dialogue should play the Susie typing voice")
		await _close_active_dialog()

	_boot.party.set_world_mode(OverworldRules.WorldMode.DARK)
	await _ticks(3)
	_check(_npc.get_actor_def().id == OverworldActors.SUSIE_DARK,
		"switching back to DARK should restore Susie's dark actor definition")


func _check_no_portrait_actor_and_plain_page() -> void:
	_npc.actor_id = "kris_dark"
	_npc.refresh_actor_def()
	_check(_npc.get_actor_def().id == OverworldActors.KRIS_DARK,
		"runtime actor_id change + refresh should load Kris")
	_check(_npc.get_speaker_meta().is_empty(), "Kris should not produce speaker/portrait metadata")
	var dialog : UiDialog = await _interact_npc("* Text only.")
	_check(dialog != null, "text-only NPC interaction should open a dialog")
	if dialog != null:
		_check(not dialog.face_visible() and dialog.face_texture() == null,
			"actor without a portrait should show no face")
		_check(dialog.face_source_portrait_path().is_empty(), "no-portrait page should have no source portrait")
		_check(dialog._typer.position.is_equal_approx(UiDialog.BottomTextPosition),
			"no-face dialog text should stay at the unshifted position")
		_check(dialog.voice_sound_path().is_empty(),
			"Kris dialogue should keep the generic/default voice without an actor voice override")
		await _close_active_dialog()

	# Two queued pages: the first has a speaker portrait, the second is plain -> face resets.
	_boot.dialog.reset()
	var speaker_meta : Dictionary = {
		"portrait_path": "face/susie",
		"portrait_offset": Vector2(-5.0, 0.0),
		"face": "neutral",
		"voice": "susie",
	}
	_boot.dialog.add("* Face page.", speaker_meta)
	_boot.dialog.add("* Plain page.")
	UiDialog.open(_boot)
	dialog = await _wait_for_dialog_typer()
	_check(dialog != null, "multi-page dialog should open its first page")
	if dialog != null:
		_check(dialog.face_visible() and dialog.face_path() == "face/susie"
			and dialog.voice_sound_path() == VOICE_SUSIE,
			"first queued page should show its speaker portrait and Susie voice")
		var first_typer : TextTyper = dialog._typer
		first_typer.queue_free()
		var second_ready : bool = false
		for _i : int in 30:
			await _ticks(1)
			if dialog != null and is_instance_valid(dialog) and dialog.has_typer() \
					and dialog.current_text().contains("Plain page"):
				second_ready = true
				break
		_check(second_ready, "dialog should drain to the second queued page")
		if second_ready:
			_check(not dialog.face_visible() and dialog.face_texture() == null,
				"second plain page should clear the previous page's portrait")
			_check(dialog.face_source_portrait_path().is_empty(),
				"plain page should reset the portrait source path")
			_check(dialog.voice_sound_path().is_empty(),
				"plain page should reset the previous page's speaker voice")
			_check(dialog._typer.position.is_equal_approx(UiDialog.BottomTextPosition),
				"plain page text should return to the base position")
	await _close_active_dialog()

	# Kristal WorldCutscene:text top placement: player screen y > 260 -> top box
	# (Textbox.y = border + 2 = 34 fill top; text origin (58,29) for DARK 529x103).
	_place_player(Vector2(160.0, 500.0), Dir.Down)
	await _ticks(2)
	_boot.dialog.reset()
	_boot.dialog.add("* Top box page.")
	UiDialog.open(_boot)
	var top_dialog : UiDialog = await _wait_for_dialog_typer()
	_check(top_dialog != null and top_dialog.is_top,
		"player screen y > 260 should place the dialog box at the top")
	if top_dialog != null:
		_check(top_dialog.box_inner_rect() == Rect2(56.0, 34.0, 529.0, 103.0)
			and top_dialog.box_outer_rect() == Rect2(24.0, 2.0, 593.0, 167.0),
			"DARK top dialog should use fill (56,34,529,103) / outer (24,2,593,167)")
		_check(top_dialog._typer.position.is_equal_approx(UiDialog.TopTextPosition)
			and UiDialog.TopTextPosition == Vector2(58.0, 29.0),
			"DARK top dialog text should sit at (58,29), got %s"
				% (str(top_dialog._typer.position) if top_dialog.has_typer() else "no typer"))
	await _close_active_dialog()


func _cleanup() -> void:
	_clear_inputs()
	_boot.dialog.reset()
	if is_instance_valid(_npc):
		_npc.portrait_face = ""
	current_scene = null
	for child : Node in root.get_children():
		if child is OverworldRoom:
			child.queue_free()
	await _ticks(3)
	if _boot != null:
		if _boot.world != null and _boot.world.overworld != null:
			_boot.world.overworld.reset()
		if _boot.world != null and _boot.world.ui_layer != null:
			for child : Node in _boot.world.ui_layer.get_children():
				if child is UiDialog:
					child.queue_free()
		_boot.party.reset()
	await _ticks(2)
