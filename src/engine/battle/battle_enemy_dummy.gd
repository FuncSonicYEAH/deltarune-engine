class_name BattleEnemyDummy
extends BattleEnemy
## Built-in demo enemy used by the fallback encounter: a small dummy that can be fought, acted on,
## spared and killed through the normal battle flow.


## Content-side attack pattern cycle for the dummy (no Battle wave registry).
var attack_patterns : Array[String] = ["basic", "aiming", "sparks", "rain"]
var attack_override : String = ""
var attack_index : int = 0
var active_attack : BattleDummyAttack = null


func _init() -> void:
	enemy_name = LangService.translate("battle.enemy.dummy.name", "Dummy")


func get_actor_id() -> String:
	return "dummy"


## Chooses the next content-side attack pattern. This is ordinary enemy content, not an
## engine wave selection; an override is consumed once.
func select_attack_pattern() -> String:
	if not attack_override.is_empty():
		var forced : String = attack_override
		attack_override = ""
		return forced
	if attack_patterns.is_empty():
		return ""
	var chosen : String = attack_patterns[attack_index % attack_patterns.size()]
	attack_index += 1
	return chosen


## Stops and frees the current attack controller.
func stop_attack() -> void:
	if active_attack != null and is_instance_valid(active_attack):
		active_attack.stop()
		if active_attack.get_parent() == self:
			remove_child(active_attack)
		active_attack.queue_free()
	active_attack = null


func get_exp_reward() -> int:
	return 10


func get_gold_reward() -> int:
	return 5


func get_dialog_text() -> String:
	return LangService.translate("battle.enemy.dummy.dialog")


func get_action_number() -> int:
	return 1


func _action_key(act_id : String, field : String) -> String:
	return "battle.enemy.dummy.act." + act_id + "." + field


func _act_id_for(value : String) -> String:
	var lower : String = value.to_lower()
	if lower == "check" or lower == "smile" or lower == "tell_story":
		return lower
	for act_id : String in ["check", "smile", "tell_story"]:
		var localized_name : String = LangService.translate(_action_key(act_id, "name")).to_lower()
		if lower == localized_name:
			return act_id
	return lower


func action_name(column : int) -> String:
	return LangService.translate(_action_key("check", "name")) if column == 0 else ""


## DR ACT list: Check plus the two classic dummy ACTs (Smile -> full MERCY, Tell Story -> TIRED).
func get_act_list() -> Array[Dictionary]:
	# The battle menu description column is narrow (x=500..640), so the locale strings carry
	# explicit `&` line breaks instead of relying on an auto-wrap pass.
	var result : Array[Dictionary] = []
	for act_id : String in ["check", "smile", "tell_story"]:
		result.append({
			"id": act_id,
			"name": LangService.translate(_action_key(act_id, "name")),
			"description": LangService.translate(_action_key(act_id, "description")),
			"tp": 0.0,
		})
	return result


func get_act_description(act_name : String) -> String:
	var act_id : String = _act_id_for(act_name)
	if act_id in ["check", "smile", "tell_story"]:
		return LangService.translate(_action_key(act_id, "description"))
	return ""


func get_check_text() -> String:
	return LangService.translate("battle.enemy.dummy.check") % [
		enemy_name.to_upper(), int(atk), int(def)]


func perform_act(member : BattlePartyMember, act_name : String, battle : Battle = null) -> Variant:
	match _act_id_for(act_name):
		"smile":
			add_mercy(100.0)
			return LangService.translate("battle.enemy.dummy.act.smile.text")
		"tell_story":
			set_tired(true)
			return LangService.translate("battle.enemy.dummy.act.tell_story.text")
		_:
			return super.perform_act(member, "check" if _act_id_for(act_name) == "check" else act_name, battle)


## Kristal dvls Dummy:onAct(..., "Standard"): default X-Action gives 50% MERCY and has
## character-specific reactions (Susie punch cutscene, Ralsei bow, Noelle/other hat line).
func perform_x_action(member : BattlePartyMember, x_action_name : String, battle : Battle = null) -> Variant:
	if member == null:
		return ""
	var standard_name : String = get_x_action(member)
	if x_action_name == standard_name or x_action_name.to_lower() == "standard":
		add_mercy(50.0)
		match member.base_id:
			"ralsei":
				return LangService.translate("battle.enemy.dummy.xact.ralsei") % member.display_name
			"susie":
				# Kristal battle/cutscenes/dummy.lua susie_punch: deal 1 damage, then dialogue pages.
				if battle != null and battle.dr_flow != null:
					battle.dr_flow.apply_act_damage(self, 1, member)
				else:
					damage(1.0)
				# Pages 2 and 3 are spoken character lines (Kristal cutscene:text portrait/actor):
				# Susie uses nervous_side, Ralsei uses the blushing expression from the cutscene.
				var pages : Array = [
					LangService.translate("battle.enemy.dummy.xact.susie.1") % member.display_name,
					{
						"text": LangService.translate("battle.enemy.dummy.xact.susie.2"),
						"speaker": member.get_speaker_meta("nervous_side"),
					},
				]
				var ralsei_member : BattlePartyMember = _party_member_for_base(battle, "ralsei")
				if ralsei_member != null:
					var ralsei_speaker : Dictionary = ralsei_member.get_speaker_meta("blush_pleased")
					if not _speaker_face_exists(ralsei_speaker):
						# Chapter 1's ralsei_hat face set names this expression "blush".
						ralsei_speaker = ralsei_member.get_speaker_meta("blush")
					pages.append({
						# Ralsei's line addresses Susie (Kristal cutscene uses [name:susie]).
						"text": LangService.translate("battle.enemy.dummy.xact.susie.3") % member.display_name,
						"speaker": ralsei_speaker,
					})
				return pages
			_:
				return LangService.translate("battle.enemy.dummy.xact.other") % member.display_name
	return super.perform_x_action(member, x_action_name, battle)


static func _speaker_face_exists(speaker : Dictionary) -> bool:
	if speaker.is_empty():
		return false
	return DrFaceLibrary.has_texture(String(speaker.get("portrait_path", "")),
		String(speaker.get("face", "")))


static func _party_member_for_base(battle : Battle, base_id : String) -> BattlePartyMember:
	if battle == null:
		return null
	for party_member : BattlePartyMember in battle.party_members:
		if party_member != null and party_member.base_id == base_id and party_member.is_active():
			return party_member
	return null


## Kristal dvls Dummy stats: 450 HP, 4 ATK, 0 DEF. DR dummy starts below full MERCY and becomes
## spareable through ACTs (Smile) or MERCY gain.
func _ready() -> void:
	hp_max = 450.0
	hp = hp_max
	atk = 4.0
	def = 0.0
	spareable = false
	super._ready()


## TURN_PREPARATION_START: three second turn with a small board.
func reference_turn_preparation_start() -> void:
	if battle == null:
		return
	battle.set_turn_info(BattleTurnIndex.TurnTime, 3.0)
	# Kristal DR arena: centered at (320, (480-155)/2+10) with the default 142x142 shape.
	battle.set_turn_info(BattleTurnIndex.BoardX, DrBattleUiTheme.ARENA_CENTER_X)
	battle.set_turn_info(BattleTurnIndex.BoardY, DrBattleUiTheme.ARENA_CENTER_Y)
	battle.set_turn_info(BattleTurnIndex.BoardUp, DrBattleUiTheme.ARENA_HEIGHT * 0.5)
	battle.set_turn_info(BattleTurnIndex.BoardDown, DrBattleUiTheme.ARENA_HEIGHT * 0.5)
	battle.set_turn_info(BattleTurnIndex.BoardLeft, DrBattleUiTheme.ARENA_WIDTH * 0.5)
	battle.set_turn_info(BattleTurnIndex.BoardRight, DrBattleUiTheme.ARENA_WIDTH * 0.5)
	battle.set_turn_info(BattleTurnIndex.SoulX, 0.0)
	battle.set_turn_info(BattleTurnIndex.SoulY, 0.0)


## TURN_START: ordinary UT enemy content starts its own attack controller.
func reference_turn_start() -> void:
	if battle == null:
		return
	stop_attack()
	var pattern : String = select_attack_pattern()
	if pattern.is_empty():
		return
	var attack : BattleDummyAttack = BattleDummyAttack.new()
	attack.name = "DummyAttack"
	attack.setup(battle, self, pattern)
	add_child(attack)
	active_attack = attack


## TURN_END: content stops its attack controller before Battle clears the bullets.
func reference_turn_end() -> void:
	stop_attack()


func _exit_tree() -> void:
	stop_attack()


## MENU_END: the content-side "spared" outcome. Battle_EndMenu.gml leaves removing a spared
## enemy to the enemy content; the dummy (spareable from the start) accepts SPARE and its HP
## drops to 0, so the battle's per-frame victory check (EnemyNumber == 0) ends the fight.
func reference_menu_end() -> void:
	if battle == null or battle.state != BattleState.Menu:
		return
	if battle.menu_choice_button != BattleMenuChoiceButton.Mercy:
		return
	if battle.menu_choice_mercy != BattleMenuChoiceMercy.Spare:
		return
	if not spareable:
		return
	damage(hp)
