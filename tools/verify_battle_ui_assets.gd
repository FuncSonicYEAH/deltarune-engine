extends SceneTree
## Phase 1 acceptance checks for the DR battle UI foundation: imported UI/bubble/player/audio
## assets, DrBattleAssets cache helpers, BattlePalette values and DrBattleUiTheme layout constants.
##
## Run: godot --headless --path . --script res://tools/verify_battle_ui_assets.gd

const BATTLE_BUTTON_IDS : Array[String] = ["fight", "act", "magic", "item", "spare", "defend"]

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DrBattleAssets.reset()
	_check_manifest()
	_check_battle_textures()
	_check_bubble_player_textures()
	_check_spell_effect_assets()
	_check_party_metadata()
	_check_fonts_and_audio()
	_check_palette()
	_check_theme()
	if _failures.is_empty():
		print("[verify_battle_ui_assets] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_battle_ui_assets] FAIL: " + failure)
	print("[verify_battle_ui_assets] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _check_manifest() -> void:
	var path : String = "res://assets/dr/import_manifest.json"
	_check(FileAccess.file_exists(path), "import manifest should exist")
	if not FileAccess.file_exists(path):
		return
	var parsed : Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(parsed is Dictionary, "import manifest should parse as a dictionary")
	if not (parsed is Dictionary):
		return
	var files : Array = (parsed as Dictionary).get("files", [])
	var battle_count : int = 0
	var bubble_count : int = 0
	var player_count : int = 0
	var effects_count : int = 0
	var audio_count : int = 0
	var destinations : Dictionary = {}
	for entry_value : Variant in files:
		if not (entry_value is Dictionary):
			continue
		var entry : Dictionary = entry_value
		var dest : String = str(entry.get("dest", ""))
		destinations[dest] = int(destinations.get(dest, 0)) + 1
		if dest.begins_with("sprites/ui/battle/"):
			battle_count += 1
		elif dest.begins_with("sprites/bubbles/"):
			bubble_count += 1
		elif dest.begins_with("sprites/player/"):
			player_count += 1
		elif dest.begins_with("sprites/effects/"):
			effects_count += 1
		elif dest.begins_with("audio/"):
			audio_count += 1
	_check(battle_count == 52, "manifest should list 52 battle UI PNGs (got %d)" % battle_count)
	_check(bubble_count == 10, "manifest should list 10 speech bubble PNGs (got %d)" % bubble_count)
	_check(player_count == 25, "manifest should list 25 player sprite PNGs (got %d)" % player_count)
	_check(effects_count == 30, "manifest should list 30 spell/defeat effect PNGs (got %d)" % effects_count)
	_check(audio_count >= 21, "manifest should include DR battle/spell audio files (got %d)" % audio_count)
	var duplicates : int = 0
	for dest : Variant in destinations:
		if int(destinations[dest]) > 1:
			duplicates += 1
	_check(duplicates == 0, "manifest destinations should be unique (%d duplicates)" % duplicates)


func _check_battle_textures() -> void:
	_check(DrBattleAssets.battle_texture("background") != null, "battle background texture should load")
	for button_id : String in BATTLE_BUTTON_IDS:
		for state : String in ["normal", "hover", "special", "disabled"]:
			var path : String = DrBattleUiTheme.action_button_texture_name(button_id, state)
			_check(DrBattleAssets.battle_texture(path) != null,
				"battle button texture should load: %s (%s)" % [path, state])
	var extra_textures : Array[String] = [
		"btn/exclamation", "btn/exclamation_h", "btn/exclamation_a", "btn/exclamation_d",
		"tp_bar_fill", "tp_bar_outline", "tp_bar_fill_old", "tp_bar_outline_old", "tp_text",
		"sparestar", "tiredmark", "press", "chartarget_1", "chartarget_2",
		"msg/mercy", "msg/swoon", "msg/down", "msg/awake", "msg/miss", "msg/tired",
	]
	for name : String in extra_textures:
		_check(DrBattleAssets.battle_texture(name) != null, "battle UI texture should load: " + name)
	var bg : Texture2D = DrBattleAssets.battle_texture("background")
	_check(bg != null and bg.get_size() == Vector2(50.0, 50.0),
		"battle background tile should be 50x50 (got %s)" % str(bg.get_size() if bg != null else Vector2.ZERO))
	var tp_fill : Texture2D = DrBattleAssets.battle_texture("tp_bar_fill")
	_check(tp_fill != null and tp_fill.get_size() == Vector2(25.0, 196.0),
		"tp_bar_fill should be 25x196 (got %s)" % str(tp_fill.get_size() if tp_fill != null else Vector2.ZERO))
	# Cached lookup should return the same Texture2D instance.
	_check(DrBattleAssets.battle_texture("background") == bg, "battle textures should be cached")


func _check_bubble_player_textures() -> void:
	var bubbles : Array[String] = [
		"cyber", "cyber_tail", "fill", "long_right", "round_bottom_left",
		"round_bottom_right", "round_side", "round_tail", "round_top_left", "round_top_right",
	]
	for name : String in bubbles:
		_check(DrBattleAssets.bubble_texture(name) != null, "speech bubble texture should load: " + name)
	var player_textures : Array[String] = [
		"heart", "heart_break", "heart_dodge", "heart_hidden", "heart_blur",
		"heart_menu", "heart_menu_outline", "heart_menu_small", "heart_outline_outer",
		"heart_outline_inner", "heart_outline_filled_inner", "graze",
		"heart_shard_1", "heart_shard_2", "heart_shard_3", "heart_shard_4",
		"heart_harrows_1", "heart_harrows_2", "heart_harrows_3", "heart_harrows_4",
	]
	for name : String in player_textures:
		_check(DrBattleAssets.player_texture(name) != null, "player texture should load: " + name)
	_check(DrBattleAssets.ui_texture("page_arrow_down") != null, "ui/page_arrow_down should load")
	_check(DrBattleAssets.ui_texture("hp") != null, "ui/hp should load")


func _check_spell_effect_assets() -> void:
	var beam_frames : Array[Texture2D] = DrBattleAssets.effect_frames("rudebuster/beam", 7)
	var red_beam_frames : Array[Texture2D] = DrBattleAssets.effect_frames("rudebuster/beam_red", 7)
	var star_frames : Array[Texture2D] = DrBattleAssets.effect_frames("spare/star", 6)
	_check(beam_frames.size() == 7 and red_beam_frames.size() == 7,
		"Rude Buster blue/red beam should have 7 frames (got %d/%d)"
			% [beam_frames.size(), red_beam_frames.size()])
	_check(star_frames.size() == 6, "heal/spare sparkle should have 6 frames (got %d)" % star_frames.size())
	if not beam_frames.is_empty():
		_check(beam_frames[0].get_size() == Vector2(43.0, 62.0),
			"Rude Buster beam frame should be 43x62")
	if not star_frames.is_empty():
		_check(star_frames[0].get_size() == Vector2(13.0, 13.0), "spare star frame should be 13x13")
	var spare_z : Texture2D = DrBattleAssets.effect_texture("spare/z")
	_check(spare_z != null and spare_z.get_size() == Vector2(22.0, 21.0),
		"Pacify Z texture should be 22x21")
	var sweat_frames : Array[Texture2D] = DrBattleAssets.effect_frames("defeat/sweat", 2)
	_check(sweat_frames.size() == 2 and sweat_frames[0].get_size() == Vector2(32.0, 32.0)
		and sweat_frames[1].get_size() == Vector2(32.0, 32.0),
		"defeat sweat should have 2 frames of 32x32")
	var snowflake : Texture2D = DrBattleAssets.effect_texture("icespell/snowflake")
	var hexagon : Texture2D = DrBattleAssets.effect_texture("icespell/hexagon")
	_check(snowflake != null and snowflake.get_size() == Vector2(46.0, 46.0),
		"Ice Shock snowflake should be 46x46")
	_check(hexagon != null and hexagon.get_size() == Vector2(22.0, 22.0),
		"Ice Shock hexagon should be 22x22")
	_check(DrBattleAssets.effect_texture("icespell/mist") != null
		and DrBattleAssets.effect_texture("icespell/gradient") != null
		and DrBattleAssets.effect_texture("icespell/snowfall") != null,
		"remaining imported Ice Spell effects should load")
	for sound_name : String in ["rudebuster_swing", "rudebuster_hit", "scytheburst",
			"spell_pacify", "icespell", "spellcast", "mercyadd", "defeatrun"]:
		var path : String = DrBattleAssets.sound_path(sound_name)
		_check(not path.is_empty() and ResourceLoader.exists(path),
			"spell sound should be imported: " + sound_name)
		if not path.is_empty() and ResourceLoader.exists(path):
			_check(load(path) is AudioStream, "spell sound should load as AudioStream: " + sound_name)


func _check_party_metadata() -> void:
	var cases : Dictionary = {
		"kris_dark": ["kris", "dark", "res://assets/dr/sprites/party/kris/icon/head.png"],
		"kris_light": ["kris", "light", "res://assets/dr/sprites/party/kris/icon/head.png"],
		"susie_dark": ["susie", "dark", "res://assets/dr/sprites/party/susie/icon/head.png"],
		"ralsei_dark_ch1": ["ralsei", "dark_ch1", "res://assets/dr/sprites/party/ralsei/icon/head.png"],
		"noelle_light": ["noelle", "light", "res://assets/dr/sprites/party/noelle/icon/head.png"],
		"frisk_light": ["frisk", "light", "res://assets/dr/sprites/party/frisk/light/icon/head.png"],
	}
	for actor_id : String in cases:
		var expected : Array = cases[actor_id]
		var parts : Array[String] = DrBattleAssets.party_folder(actor_id)
		_check(parts[0] == expected[0] and parts[1] == expected[1],
			"party_folder(%s) should be %s (got %s)" % [actor_id, str(expected.slice(0, 2)), str(parts)])
		var icon_path : String = DrBattleAssets.party_icon_path(actor_id, "head")
		_check(icon_path == expected[2], "party head icon path for %s should be %s (got %s)"
			% [actor_id, expected[2], icon_path])
		_check(DrBattleAssets.party_icon(actor_id, "head") != null,
			"party head icon should load for " + actor_id)
		_check(DrBattleAssets.party_name_path(actor_id).ends_with("/name.png"),
			"party name sprite path should exist for " + actor_id)
		_check(DrBattleAssets.party_name_sprite(actor_id) != null,
			"party name sprite should load for " + actor_id)
	for icon_name : String in ["head", "head_hurt", "head_error", "act", "attack", "defend", "item", "spell", "spare", "sleep", "heart"]:
		_check(DrBattleAssets.party_icon("kris_dark", icon_name) != null,
			"Kris party icon should load: " + icon_name)
	_check(DrBattleAssets.party_icon_path("noelle_light", "heart", true)
		== "res://assets/dr/sprites/party/noelle/icon/heart.png",
		"light overrides should resolve to the Noelle icon set")
	_check(DrBattleAssets.party_icon_path("unknown_actor", "head").is_empty(),
		"unknown actor should resolve to an empty icon path")


func _check_fonts_and_audio() -> void:
	for font_key : StringName in [&"main", &"main_mono", &"small", &"smallnumbers"]:
		var loaded : Font = DrBattleAssets.font(font_key)
		_check(loaded != null, "battle font should load: " + String(font_key))
		if loaded != null:
			_check(loaded.get_height(DrBattleUiTheme.FONT_MAIN_SIZE) > 0.0
				or font_key == &"smallnumbers",
				"font %s should report a positive height" % String(font_key))
	_check(DrBattleAssets.font(&"main") == DrBattleAssets.font(&"main"), "fonts should be cached")
	_check(DrBattleAssets.font(&"missing_font") == null, "unknown font key should return null")
	for sound_name : String in ["ui_move", "ui_select", "ui_cancel", "ui_cancel_small",
			"ui_cant_select", "spare", "damage", "hurt", "impact"]:
		var path : String = DrBattleAssets.sound_path(sound_name)
		_check(not path.is_empty(), "sound path should exist: " + sound_name)
		if not path.is_empty():
			_check(ResourceLoader.exists(path), "imported sound should exist: " + path)
			var stream : Variant = load(path)
			_check(stream is AudioStream, "sound should load as AudioStream: " + sound_name)


func _check_palette() -> void:
	_check(BattlePalette.ACTION_STRIP == Color(51.0 / 255.0, 32.0 / 255.0, 51.0 / 255.0, 1.0),
		"ACTION_STRIP should match Kristal action_strip")
	_check(BattlePalette.ACTION_FILL == Color(0, 0, 0, 1), "ACTION_FILL should be black")
	_check(BattlePalette.ACTION_HEALTH_BG == Color(128.0 / 255.0, 0, 0, 1),
		"ACTION_HEALTH_BG should be 128,0,0")
	_check(BattlePalette.ACTION_HEALTH == Color(0, 1, 0, 1), "ACTION_HEALTH should be green")
	_check(BattlePalette.ACTION_HEALTH_TEXT_LOW == Color(1, 1, 0, 1), "low health text should be yellow")
	_check(BattlePalette.ACTION_HEALTH_TEXT_DOWN == Color(1, 0, 0, 1), "down health text should be red")
	_check(BattlePalette.BATTLE_MERCY_BG == Color(1.0, 80.0 / 255.0, 32.0 / 255.0, 1.0),
		"BATTLE_MERCY_BG should match Kristal")
	_check(BattlePalette.BATTLE_MERCY_TEXT == Color(128.0 / 255.0, 0, 0, 1),
		"BATTLE_MERCY_TEXT should match Kristal")
	_check(BattlePalette.BATTLE_ATTACK_LINES == Color(0, 0, 0.5, 1),
		"BATTLE_ATTACK_LINES should be 0,0,0.5")
	_check(BattlePalette.tension_back(false) == Color(128.0 / 255.0, 0, 0, 1)
		and BattlePalette.tension_back(true) == Color(0, 0, 128.0 / 255.0, 1),
		"tension back colors should switch on reduced tension")
	_check(BattlePalette.tension_fill(false) == Color(1.0, 160.0 / 255.0, 64.0 / 255.0, 1)
		and BattlePalette.tension_fill(true) == Color(0, 63.0 / 255.0, 191.0 / 255.0, 1),
		"tension fill colors should switch on reduced tension")
	_check(BattlePalette.tension_max_color(false) == Color(1.0, 208.0 / 255.0, 32.0 / 255.0, 1)
		and BattlePalette.tension_max_color(true) == Color(0, 95.0 / 255.0, 159.0 / 255.0, 1),
		"tension max colors should switch on reduced tension")
	for key : String in ["action_strip", "action_fill", "battle_mercy_bg", "tension_fill", "white", "gray"]:
		_check(BattlePalette.get_color(key) == BattlePalette.BY_KEY[key],
			"BY_KEY lookup should match constant for " + key)
	_check(BattlePalette.get_color("no_such_color") == BattlePalette.WHITE,
		"unknown palette key should fall back to white")


func _check_theme() -> void:
	_check(DrBattleUiTheme.UI_SHOWN_Y == 325.0 and DrBattleUiTheme.UI_HIDDEN_Y == 480.0,
		"BattleUI should slide between y=325 and y=480")
	_check(DrBattleUiTheme.UI_HEIGHT == 155.0, "BattleUI height should be 155")
	_check(DrBattleUiTheme.ACTION_STRIP_LINE_RECT == Rect2(0, 0, 640, 2)
		and DrBattleUiTheme.ACTION_STRIP_FILL_RECT == Rect2(0, 2, 640, 35)
		and DrBattleUiTheme.ACTION_ARENA_LINE_RECT == Rect2(0, 37, 640, 3)
		and DrBattleUiTheme.ACTION_ARENA_FILL_RECT == Rect2(0, 40, 640, 115),
		"action strip/arena rects should match Kristal BattleUI")
	_check(DrBattleUiTheme.OLD_UI_POSITIONS == false and DrBattleUiTheme.OLD_TENSION_BAR == false
		and DrBattleUiTheme.MERCY_BAR == true and DrBattleUiTheme.ENEMY_BAR_PERCENTAGES == true,
		"theme should default to Kristal modern Chapter 2+ layout flags")

	_check(DrBattleUiTheme.action_box_x(0, 1) == 213.0, "1-party action box should be at x=213")
	_check(DrBattleUiTheme.action_box_x(0, 2) == 108.0
		and DrBattleUiTheme.action_box_x(1, 2) == 322.0,
		"2-party action boxes should be at x=108,322")
	_check(DrBattleUiTheme.action_box_x(0, 3) == 0.0
		and DrBattleUiTheme.action_box_x(1, 3) == 213.0
		and DrBattleUiTheme.action_box_x(2, 3) == 426.0,
		"3-party action boxes should be at x=0,213,426")

	_check(DrBattleUiTheme.action_button_x(0, 6) == 18.5
		and DrBattleUiTheme.action_button_x(5, 6) == 193.5,
		"6 action buttons should start at x=18.5 and end at x=193.5")
	_check(DrBattleUiTheme.action_button_x(0, 5) == 35.5
		and DrBattleUiTheme.action_button_x(4, 5) == 175.5,
		"5 action buttons should start at x=35.5 (got %.1f)" % DrBattleUiTheme.action_button_x(0, 5))
	_check(DrBattleUiTheme.action_button_x(0, 4) == 53.5
		and DrBattleUiTheme.action_button_x(3, 4) == 158.5,
		"4 action buttons should start at x=53.5")
	_check(DrBattleUiTheme.action_button_x(0, 3) == 70.5
		and DrBattleUiTheme.action_button_x(0, 2) == 88.5
		and DrBattleUiTheme.action_button_x(0, 1) == 105.5,
		"3/2/1 button rows should be centred in the 213 px box (got %.1f/%.1f/%.1f)"
			% [DrBattleUiTheme.action_button_x(0, 3), DrBattleUiTheme.action_button_x(0, 2),
				DrBattleUiTheme.action_button_x(0, 1)])
	_check(DrBattleUiTheme.ACTION_BUTTON_SIZE == Vector2(31, 32)
		and DrBattleUiTheme.ACTION_BUTTON_Y == 21.0
		and DrBattleUiTheme.ACTION_BUTTON_SPACING == 35.0,
		"action button geometry should match Kristal")
	_check(DrBattleUiTheme.action_button_texture_name("fight") == "btn/fight.png"
		and DrBattleUiTheme.action_button_texture_name("fight", "hover") == "btn/fight_h.png"
		and DrBattleUiTheme.action_button_texture_name("fight", "special") == "btn/fight_a.png"
		and DrBattleUiTheme.action_button_texture_name("fight", "disabled") == "btn/fight_d.png",
		"action button texture state mapping should match Kristal")
	_check(DrBattleUiTheme.ACTION_BUTTON_IDS == ["fight", "act", "magic", "item", "spare", "defend"],
		"DR action button order should be fight/act/magic/item/spare/defend")

	_check(DrBattleUiTheme.TENSION_BAR_SIZE == Vector2(25, 196)
		and DrBattleUiTheme.TENSION_SHOWN_X == 38.0
		and DrBattleUiTheme.TENSION_Y == 40.0
		and DrBattleUiTheme.TENSION_TP_TEXT_POSITION == Vector2(-30, 30)
		and DrBattleUiTheme.TENSION_MAX_TEXT_POSITIONS.size() == 3,
		"TensionBar geometry should match Kristal")
	_check(DrBattleUiTheme.ENCOUNTER_TEXT_POSITION == Vector2(30, 378)
		and DrBattleUiTheme.ENCOUNTER_TEXT_WIDTH == 610.0
		and DrBattleUiTheme.FONT_MAIN_SIZE == 32
		and DrBattleUiTheme.FONT_MAIN_MONO_SIZE == 32
		and DrBattleUiTheme.FONT_SMALLNUMBERS_SIZE == 10,
		"encounter text/font constants should match Kristal")
	_check(DrBattleUiTheme.MENU_COLUMN_X == [0.0, 230.0]
		and DrBattleUiTheme.ENEMY_CURSOR_X == 55.0
		and DrBattleUiTheme.ENEMY_HP_BAR_POSITION_WITH_MERCY == Vector2(420, 55)
		and DrBattleUiTheme.ENEMY_MERCY_BAR_POSITION == Vector2(520, 55)
		and DrBattleUiTheme.PARTY_HP_BAR_SIZE == Vector2(101, 16),
		"menu layout constants should match Kristal drawState coordinates")
	_check(DrBattleUiTheme.ATTACK_LINES_MODERN == [Rect2(79, 78, 224, 2), Rect2(79, 116, 224, 2)],
		"modern attack guideline rects should match Kristal")
