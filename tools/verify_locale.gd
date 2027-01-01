extends SceneTree
## Locale text audit for every English string JSON file.
##
## Run: godot --headless --path . --script res://tools/verify_locale.gd
##
## Checks that all locale JSON files parse, are loaded by LangService, contain non-empty string
## values without duplicate keys, only use TextTyper `{...}` commands this template implements,
## do not leave Kristal-only square-bracket commands (e.g. [wait:5] / [color:yellow]) in the
## text, only use newlines in direct-multiline UI keys, and do not leave whitespace before `&`
## line breaks. Also spot-checks the repaired item strings.

const LOCALE_FILES : Array[String] = [
	"battle.json", "ui.json", "item.json", "menu.json", "font.json", "shop.json",
]
const LOCALE_PATH : String = "res://assets/locale/english/string/"

## Commands implemented by TextTyper._execute_command().
const TEXTTYPER_COMMANDS : Array[String] = [
	"speed", "color", "color_text", "color_shadow", "color_outline",
	"shadow", "outline", "shadow_pos", "shadow_x", "shadow_y",
	"alpha", "alpha_text", "alpha_shadow", "alpha_outline",
	"sleep", "pause", "instant", "skippable", "voice", "voice_single",
	"font", "clear", "end", "scale", "scale_x", "scale_y", "space_x", "space_y",
	"define", "undefine", "insert", "choice", "if", "effect", "depth", "gui",
	"skip_space", "face", "face_emotion", "face_link", "face_unlink",
	"char_link", "char_unlink", "char_dir", "char_move", "char_player_moveable",
	"sprite", "script", "sound", "emote",
]

var _failures : Array[String] = []
var _checks : int = 0
var _seen_keys : Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _finish() -> void:
	if _failures.is_empty():
		print("[verify_locale] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_locale] FAIL: " + failure)
	print("[verify_locale] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _run() -> void:
	var lang : LangService = null
	if GameBootstrap.instance != null:
		lang = GameBootstrap.instance.lang
	for file_name : String in LOCALE_FILES:
		_audit_file(file_name, lang)
	_check_language_keys()
	_check_repaired_item_texts()
	_finish()


func _audit_file(file_name : String, lang : LangService) -> void:
	var path : String = LOCALE_PATH + file_name
	_check(FileAccess.file_exists(path), "missing locale file " + path)
	if not FileAccess.file_exists(path):
		return
	var text : String = FileAccess.get_file_as_string(path)
	var parsed : Variant = JSON.parse_string(text)
	_check(parsed is Dictionary, "%s should parse as a JSON object" % file_name)
	if not (parsed is Dictionary):
		return
	var data : Dictionary = parsed as Dictionary
	_check(not data.is_empty(), "%s should not be empty" % file_name)
	for raw_key : Variant in data.keys():
		var key : String = String(raw_key)
		var value : Variant = data[raw_key]
		_check(key.strip_edges() == key and not key.is_empty(),
			"%s key should be a non-empty trimmed string: %s" % [file_name, key])
		_check(not _seen_keys.has(key),
			"duplicate locale key across files: %s" % key)
		_seen_keys[key] = true
		_check(value is String, "%s:%s value should be a string" % [file_name, key])
		if not (value is String):
			continue
		var string_value : String = value as String
		_check(not string_value.strip_edges().is_empty(),
			"%s:%s should not have an empty text value" % [file_name, key])
		if lang != null:
			_check(lang.is_string_exists(key) and lang.get_string(key) == string_value,
				"%s:%s should be loaded by LangService" % [file_name, key])
		_check(not string_value.contains("\r"),
			"%s:%s should not contain CR characters" % [file_name, key])
		var braces : Array[String] = _brace_commands(string_value)
		for command : String in braces:
			_check(TEXTTYPER_COMMANDS.has(command),
				"%s:%s uses unsupported typewriter command {%s}" % [file_name, key, command])
		var brackets : Array[String] = _bracket_commands(string_value)
		for body : String in brackets:
			_check(_is_supported_bracket_text(body),
				"%s:%s uses unsupported square-bracket tag [%s]" % [file_name, key, body])
		if string_value.contains("\n"):
			_check(_allows_explicit_newline(key),
				"%s:%s uses \\n in a typewriter-string context; use '&' instead" % [file_name, key])


func _brace_commands(value : String) -> Array[String]:
	var commands : Array[String] = []
	var i : int = 0
	var length : int = value.length()
	while i < length:
		var ch : String = value[i]
		if ch == "\\":
			i += 2
			continue
		if ch == "{":
			var close : int = value.find("}", i + 1)
			if close < 0:
				commands.append("<unterminated>")
				break
			var body : String = value.substr(i + 1, close - i - 1).strip_edges()
			var tokens : PackedStringArray = body.split(" ", false)
			commands.append(tokens[0] if tokens.size() > 0 else "<empty>")
			i = close + 1
			continue
		i += 1
	return commands


func _bracket_commands(value : String) -> Array[String]:
	var brackets : Array[String] = []
	var i : int = 0
	var length : int = value.length()
	while i < length:
		var ch : String = value[i]
		if ch == "\\":
			i += 2
			continue
		if ch == "[":
			var close : int = value.find("]", i + 1)
			if close < 0:
				brackets.append("<unterminated>")
				break
			brackets.append(value.substr(i + 1, close - i - 1).strip_edges())
			i = close + 1
			continue
		i += 1
	return brackets


## The template TextTyper only understands [face:...] / [facec:...] square-bracket commands;
## other bracket text is literal. `[X]` is a literal key prompt (ui.box.finish).
func _is_supported_bracket_text(body : String) -> bool:
	if body == "X":
		return true
	var lower : String = body.to_lower()
	return lower == "face" or lower.begins_with("face:") or lower == "facec" \
		or lower.begins_with("facec:")


## The direct dark-menu / battle-menu renderers draw explicit newlines; TextTyper markup uses &.
func _allows_explicit_newline(key : String) -> bool:
	if key.begins_with("dark.item.") and (key.ends_with(".description") or key.ends_with(".effect") or key.ends_with(".shop")):
		return true
	if key.begins_with("battle.spell.") and (key.ends_with(".description") or key.ends_with(".effect")):
		return true
	if key.begins_with("ui.party.") and key.ends_with(".title"):
		return true
	return key == "ui.dark.toss.confirm"


func _check_language_keys() -> void:
	var lang : LangService = null
	if GameBootstrap.instance != null:
		lang = GameBootstrap.instance.lang
	_check(lang != null, "GameBootstrap should expose LangService for the locale audit")
	if lang == null:
		return
	for required : String in [
		"item.eat", "item.equip", "item.stick.use", "item.faded_ribbon.info",
		"dark.dialog.shadowcrystal.1", "dark.inventory.give.success",
		"dark.inventory.give.full", "ui.box.finish", "battle.spell.rude_buster.description",
		"ui.dark.toss.confirm", "ui.menu.stat.0",
		"ui.gameover.continue", "ui.gameover.give_up", "ui.gameover.susie.0",
		"ui.gameover.susie.1", "ui.gameover.ralsei.0", "ui.gameover.ralsei.1",
		"ui.gameover.world_ended",
		"ui.save.return_to_title", "ui.save.quit_prompt", "ui.save.yes", "ui.save.no",
		"ui.storage.pocket", "ui.storage.page", "ui.storage.empty",
		"shop.currency", "shop.menu.buy", "shop.menu.sell", "shop.menu.talk",
		"shop.menu.exit", "shop.seam.encounter", "shop.seam.buy_confirmation",
		"shop.seam.talk_about", "shop.seam.about.1",
	]:
		_check(lang.is_string_exists(required), "required locale key missing: " + required)


func _check_repaired_item_texts() -> void:
	var lang : LangService = null
	if GameBootstrap.instance != null:
		lang = GameBootstrap.instance.lang
	if lang == null:
		return
	_check(lang.get_string("item.equip") == "* You equipped the {insert ITEM}.",
		"item.equip should spell equipped correctly while keeping {insert ITEM}")
	_check(lang.get_string("item.drop.4") == "* You abandoned the &  {insert ITEM}.",
		"item.drop.4 should keep the reference spacing and two-space continuation indent")
	_check(lang.get_string("item.drop.0").contains("&  thrown away.")
		and lang.get_string("item.drop.1").contains("&  to the {insert ITEM}.")
		and lang.get_string("item.stick.info").contains("&  its bite."),
		"item drop/info continuation lines should keep their two-space typewriter indent")
	var crystal_wait : String = lang.get_string("dark.dialog.shadowcrystal.1")
	_check(crystal_wait == "* ...{sleep 10} but nothing happened.",
		"shadowcrystal wait should use this template's {sleep 10} (5/30 s) tag")
	var give_success : String = lang.get_string("dark.inventory.give.success")
	var give_full : String = lang.get_string("dark.inventory.give.full")
	_check(give_success.contains("{color_text `yellow`}%s{color_text `white`}")
		and give_success.contains("&")
		and not give_success.contains("[color"),
		"dark.inventory.give.success should use {color_text ...} template markup and & breaks")
	_check(give_full.contains("{color_text `yellow`}%s{color_text `white`}")
		and give_full.contains("&")
		and not give_full.contains("[color"),
		"dark.inventory.give.full should use {color_text ...} template markup and & breaks")
	var formatted_success : String = give_success % ["Dark Candy", "ITEMs"]
	var formatted_full : String = give_full % ["ITEMs", "Dark Candy"]
	_check(formatted_success.contains("Dark Candy") and formatted_success.contains("ITEMs")
		and not formatted_success.contains("%"),
		"dark.inventory.give.success should format both %s arguments")
	_check(formatted_full.contains("ITEMs") and formatted_full.contains("Dark Candy")
		and not formatted_full.contains("%"),
		"dark.inventory.give.full should format both %s arguments")
	_check(not lang.get_string("battle.spell.rude_buster.description").contains(" & "),
		"spell description should not use the reserved & line-break glyph as prose punctuation")
	_check(lang.get_string("battle.enemy.dummy.xact.ralsei").contains("in &  return.")
		and lang.get_string("battle.enemy.dummy.xact.susie.2").contains("up &  people like that."),
		"battle wrapped continuation lines should keep their two-space typewriter indent")
