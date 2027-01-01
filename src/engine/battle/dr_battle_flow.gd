class_name DrBattleFlow
extends Node
## Deltarune battle action-selection, action-queue resolution and attack-timing flow.
##
## Runs while Battle.state == BattleState.Menu, replacing the legacy four-button UT menu for the
## normal battle flow (the legacy BattleMenu entry points stay available for compatibility).
## Supports the full DR party action strip (FIGHT / ACT / MAGIC / ITEM / SPARE / DEFEND for each
## active member), ENEMYSELECT / PARTYSELECT / MENUSELECT submenus, TP costs and previews,
## status ACTs, MERCY/SPARE/Pacify, Heal Prayer, DEFEND tension gain and the FIGHT timing bar.

enum Mode {
	ACTION_SELECT,
	ENEMY_SELECT,
	PARTY_SELECT,
	MENU_SELECT,
	ATTACKING,
	BUSY,
	DONE,
}

## Kristal ACTIONSDONE hold after the last FIGHT box resolves and before the enemy phase
## (or victory) begins. The old 0.45/0.35 values made enemy bullets appear almost immediately
## after the attack timing minigame.
const ATTACK_RESULT_DELAY : float = 1.2
const ATTACK_MISS_DELAY : float = 1.0
## Extra hold after the last FIGHT box resolves when the attack killed the last enemy, so the
## battle settles only after the whole FIGHT timing state has completed (Kristal ACTIONSDONE).
const VICTORY_AFTER_ATTACK_DELAY : float = 1.2
const MESSAGE_BASE_TIME : float = 0.55
const MESSAGE_MIN_TIME : float = 0.65
const MESSAGE_MAX_TIME : float = 6.0

var battle : Battle = null
var enabled : bool = true

var mode : int = Mode.ACTION_SELECT

## 0-based party index currently selecting/acting.
var selecting_index : int = 0

## Selected button within the current member's available actions.
var selected_button_index : int = 0
var selected_action_id : String = "fight"

## Submenu context: "attack", "act", "magic", "item", "spare".
var reason : String = ""

## MENUSELECT rows (same dictionary shape consumed by BattleUiModel / DrBattleMenuLayer).
var menu_items : Array[Dictionary] = []
var menu_selection : int = 0

## ENEMYSELECT choice index (0-based into living enemies).
var selected_enemy_index : int = 0

## PARTYSELECT target party index.
var target_party_index : int = 0

## Per-party-index pending BattleAction (or null).
var pending_actions : Array = []

## Attack timing state.
var attack_queue : Array[BattleAction] = []
var active_attack : BattleAction = null
var attack_layer : DrBattleAttackLayer = null

## Spell / skill VFX manager (child of Battle, stepped from tick()).
var spell_fx : DrBattleSpellFx = null

## BUSY message state. message_timer is the estimated reveal duration for tests/UI; action
## messages now wait for Confirm instead of auto-advancing.
var message_timer : float = 0.0
var last_message : String = ""

var _message_active : bool = false
## Each page: {"text": String, "speaker": Dictionary (battle face metadata)}.
var _message_pages : Array[Dictionary] = []
var _message_page_index : int = 0

## Submenu intermediate selection.
var selected_spell_id : String = ""
## Selected X-Action id (0 = default enemy-provided Standard action, >=1 Battle.xactions index).
var selected_xact_id : int = -1
var selected_item_index : int = -1
var selected_item_id : String = ""

## Presentation state consumed by DrBattlePartySprite during BUSY action resolution.
var presentation_member_index : int = -1
var presentation_action_type : String = ""
var presentation_spell_id : String = ""

var _nonfight_queue : Array[BattleAction] = []
## DEFEND actions are committed (TP granted) during selection but enter the defending pose only
## at DIALOGUEEND, matching Kristal Battle:onDialogueEndState.
var _defend_actions : Array[BattleAction] = []
var _defends_applied : bool = false
var _attack_result_timer : float = 0.0
var _attack_result_pending : bool = false
var _attack_armed : bool = false
var _last_choice_button : int = 0
## Number of cast spells whose gameplay impact is waiting for their VFX hit callback
## (Rude Buster beam). Action resolution waits until it drains to zero.
var _pending_impact_count : int = 0


func _ready() -> void:
	if battle == null:
		battle = get_parent() as Battle
	if battle != null and battle.ui != null:
		attack_layer = DrBattleAttackLayer.new()
		attack_layer.name = "AttackLayer"
		attack_layer.battle = battle
		attack_layer.flow = self
		battle.ui.add_child(attack_layer)
		attack_layer.visible = false
	if battle != null:
		spell_fx = DrBattleSpellFx.new()
		spell_fx.name = "SpellFx"
		spell_fx.battle = battle
		spell_fx.auto_update = false
		battle.add_child(spell_fx)
		battle.spell_fx = spell_fx


func _play_sound(dr_name : String, fallback : String = "") -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var path : String = DrBattleAssets.sound_path(dr_name)
	if not path.is_empty():
		boot.audio.play_sound(path)
	elif not fallback.is_empty() and boot.audio.has_sound(fallback):
		boot.audio.play_sound(fallback)


func _play_cant_select() -> void:
	_play_sound("ui_cant_select", "snd_menu_cancel")


# ---------------------------------------------------------------------------------------
# State queries consumed by Battle / BattleUiModel / BattleUi
# ---------------------------------------------------------------------------------------

## True when the DR flow owns the current battle menu (legacy direct BattleMenu calls still fall
## back to the old presentation when this is false).
func owns_menu() -> bool:
	if battle == null or not enabled or battle.state != BattleState.Menu:
		return false
	if mode == Mode.ACTION_SELECT:
		return battle.menu == BattleMenu.ButtonSlot
	return true


func should_show_encounter_text() -> bool:
	if not owns_menu():
		return false
	return mode == Mode.ACTION_SELECT or mode == Mode.BUSY


func selection_enabled() -> bool:
	match mode:
		Mode.ACTION_SELECT, Mode.ENEMY_SELECT, Mode.PARTY_SELECT, Mode.MENU_SELECT:
			return true
		_:
			return false


## Maps this flow's mode onto BattleUiModel.Mode.
func get_model_mode() -> int:
	match mode:
		Mode.ENEMY_SELECT:
			return BattleUiModel.Mode.ENEMY_SELECT
		Mode.PARTY_SELECT:
			return BattleUiModel.Mode.PARTY_SELECT
		Mode.MENU_SELECT:
			return BattleUiModel.Mode.MENU_SELECT
		Mode.ATTACKING:
			return BattleUiModel.Mode.ATTACKING
		_:
			return BattleUiModel.Mode.NONE


func get_menu_column() -> int:
	return 1 + (menu_selection % 2)


func get_menu_row() -> int:
	return int(floor(float(menu_selection) / 2.0)) + 1


func get_current_menu_item() -> Dictionary:
	if menu_selection < 0 or menu_selection >= menu_items.size():
		return {}
	return menu_items[menu_selection]


func get_party_cursor_index() -> int:
	if mode == Mode.PARTY_SELECT:
		return target_party_index
	return selecting_index


func _selecting_member() -> BattlePartyMember:
	if battle == null:
		return null
	if selecting_index < 0 or selecting_index >= battle.party_members.size():
		return null
	return battle.party_members[selecting_index]


func _action_ids_for_member(member : BattlePartyMember) -> Array[String]:
	if member == null:
		return []
	return member.available_action_ids()


func _legacy_button_for(action_id : String) -> int:
	match action_id:
		"fight":
			return BattleMenuChoiceButton.Fight
		"act":
			return BattleMenuChoiceButton.Act
		"item":
			return BattleMenuChoiceButton.Item
		"spare":
			return BattleMenuChoiceButton.Mercy
		"magic":
			return BattleMenuChoiceButton.Act
		"defend":
			return BattleMenuChoiceButton.Mercy
		_:
			return BattleMenuChoiceButton.Fight


func _legacy_action_id(button : int) -> String:
	match button:
		BattleMenuChoiceButton.Fight:
			return "fight"
		BattleMenuChoiceButton.Act:
			return "act"
		BattleMenuChoiceButton.Item:
			return "item"
		BattleMenuChoiceButton.Mercy:
			return "spare"
		_:
			return "fight"


func _publish_legacy_button() -> void:
	if battle == null:
		return
	var mapped : int = _legacy_button_for(selected_action_id)
	_last_choice_button = mapped
	battle.menu_choice_button = mapped


## Keeps P2/direct consumers that assign battle.menu_choice_button in sync with the DR button.
func _sync_legacy_choice_override() -> void:
	if battle == null or mode != Mode.ACTION_SELECT or battle.state != BattleState.Menu:
		return
	if battle.menu != BattleMenu.ButtonSlot:
		return
	var current : int = battle.menu_choice_button
	if current == _last_choice_button:
		return
	if current < 0 or current > 3:
		return
	var action_id : String = _legacy_action_id(current)
	var ids : Array[String] = _action_ids_for_member(_selecting_member())
	if ids.has(action_id):
		selected_action_id = action_id
		selected_button_index = ids.find(action_id)
		_last_choice_button = current


func get_hovered_action_id() -> String:
	_sync_legacy_choice_override()
	return selected_action_id


func _set_selected_action(action_id : String) -> void:
	var ids : Array[String] = _action_ids_for_member(_selecting_member())
	if ids.is_empty():
		selected_action_id = "fight"
		selected_button_index = 0
		_publish_legacy_button()
		return
	if not ids.has(action_id):
		selected_button_index = clampi(selected_button_index, 0, ids.size() - 1)
		selected_action_id = ids[selected_button_index]
	else:
		selected_button_index = ids.find(action_id)
		selected_action_id = action_id
	_publish_legacy_button()


# ---------------------------------------------------------------------------------------
# Turn start / selection
# ---------------------------------------------------------------------------------------

## Resets the flow for a fresh player action-select phase (called from Battle.set_state(Menu)).
func begin_turn() -> void:
	if battle == null or not enabled:
		return
	if attack_layer != null:
		attack_layer.finish()
	if spell_fx != null and is_instance_valid(spell_fx):
		spell_fx.clear()
	attack_queue.clear()
	active_attack = null
	_nonfight_queue.clear()
	_defend_actions.clear()
	_defends_applied = false
	_reset_message_state()
	last_message = ""
	_attack_result_timer = 0.0
	_attack_result_pending = false
	_attack_armed = false
	_pending_impact_count = 0
	selected_spell_id = ""
	selected_xact_id = -1
	selected_item_index = -1
	selected_item_id = ""
	presentation_member_index = -1
	presentation_action_type = ""
	presentation_spell_id = ""
	reason = ""
	menu_items.clear()
	menu_selection = 0
	target_party_index = 0
	selected_enemy_index = 0
	battle.set_tension_preview(0.0)

	pending_actions.clear()
	for i : int in range(battle.party_members.size()):
		var member : BattlePartyMember = battle.party_members[i]
		if member != null:
			member.reset_for_turn()
		pending_actions.append(null)
	for slot : int in range(Battle.EnemySlotCount):
		var enemy : BattleEnemy = battle.enemy_at(slot)
		if enemy != null:
			enemy.hit_count = 0

	if battle.menu != BattleMenu.ButtonSlot:
		battle.set_menu(BattleMenu.ButtonSlot, false)
	else:
		battle.set_dialog(battle.menu_dialog, false, false, false, battle.menu_dialog_speaker)
		battle.set_dialog("", false, true)

	selecting_index = _find_next_member(0)
	if selecting_index < 0:
		mode = Mode.DONE
		return
	mode = Mode.ACTION_SELECT
	battle.current_selecting = selecting_index
	selected_enemy_index = _first_selectable_enemy_index(0)
	battle.menu_choice_enemy = selected_enemy_index
	_set_selected_action("fight")


func _find_next_member(start_index : int) -> int:
	if battle == null:
		return -1
	for i : int in range(maxi(0, start_index), battle.party_members.size()):
		var member : BattlePartyMember = battle.party_members[i]
		if member != null and member.is_active() and i < pending_actions.size() and pending_actions[i] == null:
			return i
	return -1


func _begin_selecting_member(index : int, preferred_action_id : String = "fight") -> void:
	selecting_index = index
	battle.current_selecting = index
	mode = Mode.ACTION_SELECT
	reason = ""
	menu_items.clear()
	menu_selection = 0
	selected_spell_id = ""
	selected_xact_id = -1
	selected_item_index = -1
	selected_item_id = ""
	battle.set_tension_preview(0.0)
	battle.menu = BattleMenu.ButtonSlot
	# Kristal nextParty()/previousParty() returns to ACTIONSELECT with
	# setEncounterText(current_encounter_text, true): do not replay the encounter typewriter.
	battle.set_dialog(battle.menu_dialog, false, false, true, battle.menu_dialog_speaker)
	battle.set_dialog("", false, true)
	_set_selected_action(preferred_action_id)


func _return_to_action_select() -> void:
	mode = Mode.ACTION_SELECT
	reason = ""
	menu_items.clear()
	menu_selection = 0
	selected_xact_id = -1
	battle.set_tension_preview(0.0)
	battle.menu = BattleMenu.ButtonSlot
	battle.current_selecting = selecting_index
	# Backing out of a submenu restores the encounter text instantly (Kristal CANCEL reason).
	battle.set_dialog(battle.menu_dialog, false, false, true, battle.menu_dialog_speaker)
	battle.set_dialog("", false, true)
	_set_selected_action(selected_action_id)


func _move_action_button(step : int) -> void:
	var ids : Array[String] = _action_ids_for_member(_selecting_member())
	if ids.is_empty():
		return
	var next : int = posmod(selected_button_index + step, ids.size())
	if next == selected_button_index:
		return
	selected_button_index = next
	selected_action_id = ids[next]
	_publish_legacy_button()
	_play_sound("ui_move", "snd_menu_switch")


func _confirm_action_button() -> void:
	var member : BattlePartyMember = _selecting_member()
	if member == null:
		return
	match selected_action_id:
		"fight":
			if _open_enemy_select("attack"):
				_play_sound("ui_select", "snd_menu_confirm")
		"act":
			if _open_enemy_select("act"):
				_play_sound("ui_select", "snd_menu_confirm")
		"magic":
			if _open_magic_menu(""):
				_play_sound("ui_select", "snd_menu_confirm")
			else:
				_play_cant_select()
		"item":
			if _open_item_menu(-1):
				_play_sound("ui_select", "snd_menu_confirm")
			else:
				_play_cant_select()
		"spare":
			if _open_enemy_select("spare"):
				_play_sound("ui_select", "snd_menu_confirm")
		"defend":
			_play_sound("ui_select", "snd_menu_confirm")
			var action : BattleAction = BattleAction.new()
			action.action_type = "defend"
			_queue_action(action)


func _cancel_action_selection() -> void:
	if selecting_index <= 0:
		return
	for i : int in range(selecting_index - 1, -1, -1):
		if i >= pending_actions.size():
			continue
		var action : BattleAction = pending_actions[i] as BattleAction
		if action == null:
			continue
		# Undo every commitment made when the action was selected: spell TP cost, Defend TP
		# grant and ITEM inventory consumption.
		_refund_committed_action(action)
		pending_actions[i] = null
		var member : BattlePartyMember = battle.party_members[i] if i < battle.party_members.size() else null
		if member != null:
			member.selected_action = ""
			member.selected_target_slot = -1
			member.selected_spell = ""
			member.selected_item_index = -1
			member.reset_head_icon()
		_play_sound("ui_cancel", "snd_menu_cancel")
		# X-Actions are chosen from the MAGIC button, so undo returns to MAGIC there.
		var restore_action : String = "magic" if action.is_x_action else action.action_type
		_begin_selecting_member(i, restore_action)
		return


# ---------------------------------------------------------------------------------------
# Submenus: ENEMYSELECT / PARTYSELECT / MENUSELECT
# ---------------------------------------------------------------------------------------

func _enemy_choices() -> Array[int]:
	var result : Array[int] = []
	if battle == null:
		return result
	for i : int in range(battle.enemy_number):
		result.append(i)
	return result


func _selectable_enemy_choices() -> Array[int]:
	var result : Array[int] = []
	if battle == null:
		return result
	for i : int in range(battle.enemy_number):
		var enemy : BattleEnemy = battle.enemy_for_menu_choice(i)
		if enemy != null and enemy.selectable:
			result.append(i)
	return result


func _first_selectable_enemy_index(preferred : int) -> int:
	var choices : Array[int] = _selectable_enemy_choices()
	if choices.is_empty():
		return clampi(preferred, 0, maxi(0, battle.enemy_number - 1))
	if choices.has(preferred):
		return preferred
	return choices[0]


func _open_enemy_select(new_reason : String) -> bool:
	if battle == null or battle.enemy_number <= 0:
		return false
	var choices : Array[int] = _selectable_enemy_choices()
	if choices.is_empty():
		return false
	mode = Mode.ENEMY_SELECT
	reason = new_reason
	selected_enemy_index = _first_selectable_enemy_index(battle.menu_choice_enemy)
	battle.menu_choice_enemy = selected_enemy_index
	if new_reason == "act" or new_reason == "xact":
		battle.menu = BattleMenu.ActTarget
	else:
		battle.menu = BattleMenu.FightTarget
	battle.set_tension_preview(0.0)
	_clear_dialog()
	return true


func _cycle_enemy_selection(step : int) -> void:
	var choices : Array[int] = _selectable_enemy_choices()
	if choices.is_empty():
		return
	var pos : int = choices.find(selected_enemy_index)
	if pos < 0:
		pos = 0
	else:
		pos = posmod(pos + step, choices.size())
	var next : int = choices[pos]
	if next == selected_enemy_index:
		return
	selected_enemy_index = next
	battle.menu_choice_enemy = selected_enemy_index
	_play_sound("ui_move", "snd_menu_switch")


func _confirm_enemy_select() -> void:
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(selected_enemy_index) if battle != null else null
	if enemy == null:
		return
	match reason:
		"attack":
			_play_sound("ui_select", "snd_menu_confirm")
			var action : BattleAction = BattleAction.new()
			action.action_type = "fight"
			action.target_enemy_slot = enemy.slot
			_queue_action(action)
		"spare":
			_play_sound("ui_select", "snd_menu_confirm")
			var spare_action : BattleAction = BattleAction.new()
			spare_action.action_type = "spare"
			spare_action.target_enemy_slot = enemy.slot
			_queue_action(spare_action)
		"magic":
			_play_sound("ui_select", "snd_menu_confirm")
			var spell_action : BattleAction = BattleAction.new()
			spell_action.action_type = "magic"
			spell_action.spell_id = selected_spell_id
			spell_action.target_enemy_slot = enemy.slot
			var spell : Dictionary = _selecting_member().get_spell(selected_spell_id)
			spell_action.tp_cost = float(spell.get("cost", 0.0))
			_queue_action(spell_action)
		"xact":
			_play_sound("ui_select", "snd_menu_confirm")
			var xact_action : BattleAction = BattleAction.new()
			xact_action.action_type = "act"
			xact_action.is_x_action = true
			xact_action.xact_id = selected_xact_id
			xact_action.act_name = get_enemy_x_action_display_name(enemy)
			xact_action.target_enemy_slot = enemy.slot
			if selected_xact_id > 0 and battle != null:
				var xact_index : int = selected_xact_id - 1
				if xact_index >= 0 and xact_index < battle.xactions.size():
					xact_action.tp_cost = float((battle.xactions[xact_index] as Dictionary).get("tp", 0.0))
			_queue_action(xact_action)
		"act":
			_play_sound("ui_select", "snd_menu_confirm")
			if not _open_act_menu():
				_play_cant_select()


func _cancel_enemy_select() -> void:
	_play_sound("ui_cancel", "snd_menu_cancel")
	match reason:
		"magic":
			_open_magic_menu(selected_spell_id)
		"xact":
			_open_magic_menu("", selected_xact_id)
		_:
			_return_to_action_select()


func _open_act_menu() -> bool:
	var enemy : BattleEnemy = battle.enemy_for_menu_choice(selected_enemy_index) if battle != null else null
	if enemy == null:
		return false
	var acts : Array[Dictionary] = enemy.get_act_list()
	if acts.is_empty():
		return false
	menu_items.clear()
	for act : Dictionary in acts:
		menu_items.append({
			"kind": "act",
			"act_id": String(act.get("id", "")),
			"name": String(act.get("name", "")),
			"description": String(act.get("description", "")),
			"tp": float(act.get("tp", 0.0)),
			"selectable": true,
		})
	if menu_items.is_empty():
		return false
	mode = Mode.MENU_SELECT
	reason = "act"
	menu_selection = 0
	battle.menu = null
	_clear_dialog()
	_update_preview()
	return true


func _make_spell_color(spell : Dictionary) -> Color:
	var tags : Variant = spell.get("tags", [])
	if tags is Array and (tags as Array).has("spare_tired") and _has_tired_enemy():
		return Color(0.0, 178.0 / 255.0, 1.0, 1.0)
	return Color.WHITE


func _has_tired_enemy() -> bool:
	if battle == null:
		return false
	for i : int in range(battle.enemy_number):
		var enemy : BattleEnemy = battle.enemy_for_menu_choice(i)
		if enemy != null and enemy.is_tired():
			return true
	return false


func _open_magic_menu(restore_spell_id : String = "", restore_xact_id : int = -1) -> bool:
	var member : BattlePartyMember = _selecting_member()
	if member == null or battle == null:
		return false
	menu_items.clear()
	var tension : float = battle.get_tension()
	# Kristal Battle:enterSpellMenu: X-Actions are listed before spells.
	if battle.default_xactions and member.has_xact:
		menu_items.append({
			"kind": "xact",
			"xact_id": 0,
			"xact_default": true,
			"name": member.xact_name,
			"description": "",
			"tp": 0.0,
			"target": "enemy",
			"selectable": true,
			"color": member.xact_color,
		})
	for i : int in range(battle.xactions.size()):
		var entry : Dictionary = battle.xactions[i]
		var owner_id : String = String(entry.get("party", ""))
		if owner_id != member.base_id and owner_id != member.actor_id:
			continue
		var cost : float = float(entry.get("tp", 0.0))
		var color_value : Variant = entry.get("color", member.xact_color)
		menu_items.append({
			"kind": "xact",
			"xact_id": i + 1,
			"xact_default": false,
			"name": String(entry.get("name", "")),
			"description": String(entry.get("description", "")),
			"tp": cost,
			"target": "enemy",
			"selectable": cost <= tension + 0.0001,
			"color": color_value if color_value is Color else member.xact_color,
		})
	for spell : Dictionary in member.spells:
		var cost : float = float(spell.get("cost", 0.0))
		menu_items.append({
			"kind": "spell",
			"spell_id": String(spell.get("id", "")),
			"name": String(spell.get("name", "")),
			"description": String(spell.get("effect", spell.get("description", ""))),
			"effect": String(spell.get("effect", "")),
			"tp": cost,
			"target": String(spell.get("target", "none")),
			"selectable": cost <= tension + 0.0001,
			"color": _make_spell_color(spell),
		})
	if menu_items.is_empty():
		return false
	mode = Mode.MENU_SELECT
	reason = "magic"
	menu_selection = 0
	if restore_xact_id >= 0:
		for i : int in range(menu_items.size()):
			if String(menu_items[i].get("kind", "")) == "xact" \
					and int(menu_items[i].get("xact_id", -1)) == restore_xact_id:
				menu_selection = i
				break
	elif not restore_spell_id.is_empty():
		for i : int in range(menu_items.size()):
			if String(menu_items[i].get("spell_id", "")) == restore_spell_id:
				menu_selection = i
				break
	else:
		for i : int in range(menu_items.size()):
			if bool(menu_items[i].get("selectable", true)):
				menu_selection = i
				break
	_sync_magic_menu_selection()
	battle.menu = null
	_clear_dialog()
	_update_preview()
	return true


func _sync_magic_menu_selection() -> void:
	selected_spell_id = ""
	selected_xact_id = -1
	if menu_selection < 0 or menu_selection >= menu_items.size():
		return
	var item : Dictionary = menu_items[menu_selection]
	if String(item.get("kind", "")) == "xact":
		selected_xact_id = int(item.get("xact_id", 0))
	else:
		selected_spell_id = String(item.get("spell_id", ""))


## Current selected X-Action's color for the ENEMYSELECT X-Action label.
func get_selected_xact_color() -> Color:
	var member : BattlePartyMember = _selecting_member()
	return member.xact_color if member != null else Color.WHITE


## Display name for the X-Action target selection: default uses EnemyBattler:getXAction,
## registered X-Actions use their registered name.
func get_enemy_x_action_display_name(enemy : BattleEnemy) -> String:
	if enemy == null:
		return ""
	if selected_xact_id > 0 and battle != null:
		var index : int = selected_xact_id - 1
		if index >= 0 and index < battle.xactions.size():
			return String((battle.xactions[index] as Dictionary).get("name", ""))
	return enemy.get_x_action(_selecting_member())


## Public helper used by enemy X-Action content such as Dummy's Susie punch.
func apply_act_damage(enemy : BattleEnemy, amount : int, member : BattlePartyMember) -> int:
	return _damage_enemy(enemy, amount, member)

func _is_light_battle() -> bool:
	return battle != null and battle.light_world


func _dark_inventory() -> DarkInventoryService:
	var boot : GameBootstrap = GameBootstrap.instance
	return boot.dark_inventory if boot != null else null


func _battle_item_storage() -> String:
	return DarkInventoryService.StorageItems


func _battle_item_count() -> int:
	if _is_light_battle():
		var boot : GameBootstrap = GameBootstrap.instance
		var inventory : ItemInventory = boot.items.get_inventory_items() \
			if boot != null and boot.items != null else null
		return inventory.get_count() if inventory != null else 0
	var dark : DarkInventoryService = _dark_inventory()
	return dark.get_storage_count(_battle_item_storage()) if dark != null else 0


func _battle_item_id_at(index : int) -> String:
	if _is_light_battle():
		var boot : GameBootstrap = GameBootstrap.instance
		var inventory : ItemInventory = boot.items.get_inventory_items() \
			if boot != null and boot.items != null else null
		if inventory == null or index < 0 or index >= inventory.get_count():
			return ""
		return inventory.get_at(index)
	var dark : DarkInventoryService = _dark_inventory()
	if dark == null:
		return ""
	return dark.get_item_at(_battle_item_storage(), index)


func _battle_item_name_at(index : int) -> String:
	if _is_light_battle():
		var boot : GameBootstrap = GameBootstrap.instance
		var inventory : ItemInventory = boot.items.get_inventory_items() \
			if boot != null and boot.items != null else null
		if inventory == null or index < 0 or index >= inventory.get_count():
			return ""
		return inventory.get_item_name(index)
	var dark : DarkInventoryService = _dark_inventory()
	if dark == null:
		return ""
	return dark.get_item_name(dark.get_item_at(_battle_item_storage(), index))


func _battle_item_remove_at(index : int) -> bool:
	if _is_light_battle():
		var boot : GameBootstrap = GameBootstrap.instance
		var inventory : ItemInventory = boot.items.get_inventory_items() \
			if boot != null and boot.items != null else null
		return inventory != null and inventory.remove(index)
	var dark : DarkInventoryService = _dark_inventory()
	if dark == null:
		return false
	return not dark.remove_item_at(_battle_item_storage(), index).is_empty()


func _battle_item_insert_at(index : int, item_id : String) -> bool:
	if _is_light_battle():
		var boot : GameBootstrap = GameBootstrap.instance
		var inventory : ItemInventory = boot.items.get_inventory_items() \
			if boot != null and boot.items != null else null
		if inventory == null:
			return false
		var insert_at : int = clampi(index, 0, inventory.get_count())
		return inventory.insert(insert_at, item_id)
	var dark : DarkInventoryService = _dark_inventory()
	if dark == null:
		return false
	var current_count : int = dark.get_storage_count(_battle_item_storage())
	var insert_at : int = clampi(index, 0, current_count)
	return dark.insert_item_at(_battle_item_storage(), insert_at, item_id)


func _open_item_menu(restore_index : int = -1) -> bool:
	var count : int = _battle_item_count()
	if count <= 0:
		return false
	menu_items.clear()
	for i : int in range(count):
		var item_id : String = _battle_item_id_at(i)
		var item_name : String = _battle_item_name_at(i)
		var description : String = ""
		var selectable : bool = true
		if not _is_light_battle():
			var dark : DarkInventoryService = _dark_inventory()
			var item_def : DarkItemDef = dark.get_item(item_id) if dark != null else null
			if item_def != null:
				description = item_def.get_battle_description()
				selectable = item_def.is_usable_in_battle() and item_def.type == DarkItemDef.TYPE_ITEM
			else:
				selectable = false
		menu_items.append({
			"kind": "item",
			"item_index": i,
			"item_id": item_id,
			"name": item_name,
			"description": description,
			"tp": 0.0,
			"selectable": selectable,
		})
	if menu_items.is_empty():
		return false
	mode = Mode.MENU_SELECT
	reason = "item"
	menu_selection = 0
	if restore_index >= 0 and restore_index < menu_items.size():
		menu_selection = restore_index
		if not bool(menu_items[menu_selection].get("selectable", true)):
			for i : int in range(menu_items.size()):
				if bool(menu_items[i].get("selectable", true)):
					menu_selection = i
					break
	selected_item_index = int(menu_items[menu_selection].get("item_index", 0))
	selected_item_id = _battle_item_id_at(selected_item_index)
	battle.menu = null
	_clear_dialog()
	_update_preview()
	return true


func _move_menu(dx : int, dy : int) -> void:
	var count : int = menu_items.size()
	if count <= 0:
		return
	var row : int = int(floor(float(menu_selection) / 2.0))
	var col : int = menu_selection % 2
	var next : int = menu_selection
	if dx != 0:
		var candidate : int = row * 2 + (1 - col)
		if candidate < count:
			next = candidate
	if dy != 0:
		var new_row : int = row + dy
		if new_row >= 0:
			var candidate : int = new_row * 2 + col
			if candidate >= 0 and candidate < count:
				next = candidate
	if next == menu_selection:
		return
	menu_selection = next
	if reason == "magic":
		_sync_magic_menu_selection()
	elif reason == "item":
		selected_item_index = int(menu_items[menu_selection].get("item_index", -1))
	_update_preview()
	_play_sound("ui_move", "snd_menu_switch")


func _confirm_menu_select() -> void:
	var item : Dictionary = get_current_menu_item()
	if item.is_empty():
		return
	if not bool(item.get("selectable", true)):
		_play_cant_select()
		return
	match reason:
		"act":
			var enemy : BattleEnemy = battle.enemy_for_menu_choice(selected_enemy_index) if battle != null else null
			if enemy == null:
				return
			var act_action : BattleAction = BattleAction.new()
			act_action.action_type = "act"
			act_action.act_id = String(item.get("act_id", ""))
			act_action.act_name = String(item.get("name", ""))
			act_action.target_enemy_slot = enemy.slot
			var act_key : String = act_action.act_id if not act_action.act_id.is_empty() else act_action.act_name
			act_action.tp_gain = enemy.get_act_tension(act_key)
			_play_sound("ui_select", "snd_menu_confirm")
			_queue_action(act_action)
		"magic":
			_play_sound("ui_select", "snd_menu_confirm")
			if String(item.get("kind", "")) == "xact":
				selected_spell_id = ""
				selected_xact_id = int(item.get("xact_id", 0))
				_open_enemy_select("xact")
				return
			selected_spell_id = String(item.get("spell_id", ""))
			selected_xact_id = -1
			var target_mode : String = String(item.get("target", "enemy"))
			if target_mode == "enemy":
				_open_enemy_select("magic")
			elif target_mode == "ally":
				_open_party_select("magic")
			else:
				var spell_action : BattleAction = BattleAction.new()
				spell_action.action_type = "magic"
				spell_action.spell_id = selected_spell_id
				spell_action.tp_cost = float(item.get("tp", 0.0))
				_queue_action(spell_action)
		"item":
			_play_sound("ui_select", "snd_menu_confirm")
			selected_item_index = int(item.get("item_index", -1))
			selected_item_id = _battle_item_id_at(selected_item_index)
			if not _is_light_battle():
				var dark : DarkInventoryService = _dark_inventory()
				var item_def : DarkItemDef = dark.get_item(selected_item_id) if dark != null else null
				if item_def != null and (item_def.target == DarkItemDef.TARGET_PARTY
						or item_def.target == DarkItemDef.TARGET_NONE
						or item_def.target == DarkItemDef.TARGET_ENEMIES):
					var direct_action : BattleAction = BattleAction.new()
					direct_action.action_type = "item"
					direct_action.item_index = selected_item_index
					direct_action.item_id = selected_item_id
					direct_action.target_party_index = selecting_index
					_queue_action(direct_action)
					return
			_open_party_select("item")


static func _inventory_item_id(index : int) -> String:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return ""
	if boot.dark_inventory != null \
			and boot.party != null \
			and boot.party.get_world_mode() == OverworldRules.WorldMode.DARK:
		return boot.dark_inventory.get_item_at(DarkInventoryService.StorageItems, index)
	var inventory : ItemInventory = boot.items.get_inventory_items() if boot.items != null else null
	if inventory == null or index < 0 or index >= inventory.get_count():
		return ""
	return inventory.get_at(index)


func _cancel_menu_select() -> void:
	_play_sound("ui_cancel", "snd_menu_cancel")
	battle.set_tension_preview(0.0)
	_return_to_action_select()


func _update_preview() -> void:
	if battle == null:
		return
	if mode == Mode.MENU_SELECT and reason == "magic":
		var item : Dictionary = get_current_menu_item()
		var tp : float = float(item.get("tp", 0.0))
		battle.set_tension_preview(maxf(0.0, tp))
	else:
		battle.set_tension_preview(0.0)


func _open_party_select(new_reason : String) -> bool:
	if battle == null or battle.party_members.is_empty():
		return false
	mode = Mode.PARTY_SELECT
	reason = new_reason
	target_party_index = clampi(selecting_index, 0, battle.party_members.size() - 1)
	battle.menu = null
	battle.set_tension_preview(0.0)
	_clear_dialog()
	return true


func _cycle_party_target(step : int) -> void:
	if battle == null or battle.party_members.is_empty():
		return
	var count : int = battle.party_members.size()
	var next : int = posmod(target_party_index + step, count)
	if next == target_party_index:
		return
	target_party_index = next
	_play_sound("ui_move", "snd_menu_switch")


func _confirm_party_select() -> void:
	if battle == null or battle.party_members.is_empty():
		return
	target_party_index = clampi(target_party_index, 0, battle.party_members.size() - 1)
	match reason:
		"magic":
			_play_sound("ui_select", "snd_menu_confirm")
			var spell_action : BattleAction = BattleAction.new()
			spell_action.action_type = "magic"
			spell_action.spell_id = selected_spell_id
			spell_action.target_party_index = target_party_index
			var member : BattlePartyMember = _selecting_member()
			var spell : Dictionary = member.get_spell(selected_spell_id) if member != null else {}
			spell_action.tp_cost = float(spell.get("cost", 0.0))
			_queue_action(spell_action)
		"item":
			_play_sound("ui_select", "snd_menu_confirm")
			var item_action : BattleAction = BattleAction.new()
			item_action.action_type = "item"
			item_action.item_index = selected_item_index
			item_action.item_id = selected_item_id
			item_action.target_party_index = target_party_index
			_queue_action(item_action)


func _cancel_party_select() -> void:
	_play_sound("ui_cancel", "snd_menu_cancel")
	if reason == "magic":
		_open_magic_menu(selected_spell_id)
	elif reason == "item":
		_open_item_menu(selected_item_index)
	else:
		_return_to_action_select()


func _clear_dialog() -> void:
	if battle == null:
		return
	battle.set_dialog("")
	battle.set_dialog("", false, true)


func _queue_action(action : BattleAction) -> bool:
	if action == null or battle == null:
		return false
	action.character_index = selecting_index
	match action.action_type:
		"magic":
			if action.tp_cost > battle.get_tension() + 0.0001:
				_play_cant_select()
				return false
			if action.tp_cost > 0.0 and not battle.spend_tension(action.tp_cost):
				_play_cant_select()
				return false
			action.tp_spent = action.tp_cost > 0.0
		"act":
			if action.is_x_action and action.tp_cost > 0.0:
				if action.tp_cost > battle.get_tension() + 0.0001:
					_play_cant_select()
					return false
				if not battle.spend_tension(action.tp_cost):
					_play_cant_select()
					return false
				action.tp_spent = true
		"defend":
			# Kristal DefendButton pushes DEFEND with data.tp = -getDefendTension(): the TP is
			# granted when the action is committed, capped by the current Tension maximum and
			# reversed if the action is undone.
			var before : float = battle.get_tension()
			var gain : float = battle.get_defend_tension()
			if gain > 0.0:
				battle.add_tension(gain)
				if battle.tension_bar != null:
					battle.tension_bar.flash()
			action.tp_gain = battle.get_tension() - before
			action.tp_granted = action.tp_gain > 0.0
		"item":
			if not _commit_item_action(action):
				_play_cant_select()
				return false

	if selecting_index >= 0 and selecting_index < pending_actions.size():
		pending_actions[selecting_index] = action
	var member : BattlePartyMember = _selecting_member()
	if member != null:
		member.selected_action = action.action_type
		member.selected_target_slot = action.target_enemy_slot
		member.selected_spell = action.spell_id
		member.selected_item_index = action.item_index
		member.set_head_icon(BattlePartyMember.icon_for_action(action.action_type))

	battle.set_tension_preview(0.0)
	_clear_dialog()

	var next : int = _find_next_member(selecting_index + 1)
	if next >= 0:
		_begin_selecting_member(next)
	else:
		_start_resolution()
	return true


## Inventory ids whose legacy on_use implementation equips the leader (Kris). Other party
## members cannot use them in battle; reject before committing/consuming in PARTYSELECT.
static func _is_equip_only_item(item_id : String) -> bool:
	return ["toy_knife", "faded_ribbon", "stick"].has(item_id)


## Kristal commitSingleAction() ITEM branch: removes the chosen item from the inventory as soon
## as the target is confirmed (preventing two members from selecting the same item or indices
## shifting underneath a queued action) and records its slot for cancellation refunds.
func _commit_item_action(action : BattleAction) -> bool:
	var index : int = action.item_index
	var count : int = _battle_item_count()
	if index < 0 or index >= count:
		return false
	var inventory_id : String = _battle_item_id_at(index)
	if inventory_id.is_empty():
		return false
	if not action.item_id.is_empty() and action.item_id != inventory_id:
		return false
	action.item_id = inventory_id
	if _is_light_battle() and _is_equip_only_item(inventory_id) and action.target_party_index >= 0 \
			and action.target_party_index < battle.party_members.size():
		var target : BattlePartyMember = battle.party_members[action.target_party_index]
		if target != null and target.base_id != "kris":
			return false
	if not _battle_item_remove_at(index):
		return false
	action.item_consumed = true
	return true


## Re-inserts a committed ITEM at its recorded slot. Cancellation is LIFO, so the original
## inventory order is restored exactly.
func _refund_item_action(action : BattleAction) -> bool:
	if action == null or not action.item_consumed or action.item_id.is_empty():
		return false
	if not _battle_item_insert_at(action.item_index, action.item_id):
		return false
	action.item_consumed = false
	return true


## Reverses all TP/item commitments of an undone action. Used by back-navigation and ITEM
## full-HP/equip rejection after commit.
func _refund_committed_action(action : BattleAction) -> void:
	if action == null or battle == null:
		return
	match action.action_type:
		"magic":
			if action.tp_spent:
				battle.add_tension(action.tp_cost)
				action.tp_spent = false
		"act":
			if action.is_x_action and action.tp_spent:
				battle.add_tension(action.tp_cost)
				action.tp_spent = false
		"defend":
			if action.tp_granted:
				battle.add_tension(-action.tp_gain)
				action.tp_gain = 0.0
				action.tp_granted = false
		"item":
			if action.item_consumed:
				_refund_item_action(action)


# ---------------------------------------------------------------------------------------
# Action queue resolution
# ---------------------------------------------------------------------------------------

func _start_resolution() -> void:
	if battle == null:
		return
	_nonfight_queue.clear()
	_defend_actions.clear()
	_defends_applied = false
	attack_queue.clear()
	active_attack = null
	_attack_result_pending = false
	_attack_result_timer = 0.0
	_pending_impact_count = 0
	_reset_message_state()
	presentation_member_index = -1
	presentation_action_type = ""
	presentation_spell_id = ""
	if attack_layer != null:
		attack_layer.finish()
	if spell_fx != null and is_instance_valid(spell_fx):
		spell_fx.clear()

	# Kristal processCharacterActions order: all ACT actions (party order), then
	# SPELL/ITEM/SPARE (party order), then SKIP, then FIGHT. DEFEND is not processed here: it is
	# applied at DIALOGUEEND after enemy dialogue.
	var act_actions : Array[BattleAction] = []
	var secondary_actions : Array[BattleAction] = []
	for i : int in range(pending_actions.size()):
		var action : BattleAction = pending_actions[i] as BattleAction
		if action == null:
			continue
		match action.action_type:
			"fight":
				attack_queue.append(action)
			"act":
				act_actions.append(action)
			"defend":
				_defend_actions.append(action)
			_:
				secondary_actions.append(action)
	_nonfight_queue.append_array(act_actions)
	_nonfight_queue.append_array(secondary_actions)

	mode = Mode.BUSY
	reason = ""
	menu_items.clear()
	battle.menu = null
	battle.set_tension_preview(0.0)
	battle.current_selecting = 0
	_clear_dialog()
	_resolve_advance()


func _resolve_advance() -> void:
	if battle == null or mode != Mode.BUSY or battle.state != BattleState.Menu:
		return
	if _message_active:
		return
	if _pending_impact_count > 0:
		return
	if battle.enemy_number <= 0:
		_finish_victory()
		return

	while not _nonfight_queue.is_empty():
		if battle.enemy_number <= 0:
			_finish_victory()
			return
		var action : BattleAction = _nonfight_queue.pop_front() as BattleAction
		if action == null:
			continue
		var message : Variant = _execute_nonfight_action(action)
		if _show_action_message(message):
			return

	if battle.enemy_number <= 0:
		_finish_victory()
		return

	if not attack_queue.is_empty():
		_start_attacks()
		return

	_finish_resolution()


## Shows a single action message page (Kristal battleText string). Kept as the common entry
## point for callers that pass already-formatted text.
func _show_message(message : String) -> void:
	_show_message_pages([message])


## Normalizes a message page (String or {"text": ..., "speaker": ...}) into
## {"text": String, "speaker": Dictionary}.
static func _normalize_message_page(value : Variant) -> Dictionary:
	if value is Dictionary:
		var source : Dictionary = value as Dictionary
		var speaker : Dictionary = {}
		var speaker_value : Variant = source.get("speaker", null)
		if speaker_value is Dictionary:
			speaker = (speaker_value as Dictionary).duplicate(true)
		elif source.has("portrait_path") or source.has("portrait") or source.has("face") \
				or source.has("actor_id") or source.has("actor") or source.has("portrait_offset"):
			speaker = source.duplicate(true)
			speaker.erase("text")
			speaker.erase("speaker")
		return {"text": str(source.get("text", "")), "speaker": speaker}
	return {"text": str(value), "speaker": {}}


## Shows one or more action text pages. The current page waits for Confirm: the first press
## completes the typewriter reveal if it is still typing, and the next press advances to the next
## page or dismisses the message and resumes the action queue.
func _show_message_pages(pages : Array) -> void:
	_message_pages.clear()
	for page_value : Variant in pages:
		var page : Dictionary = _normalize_message_page(page_value)
		if not String(page.get("text", "")).is_empty():
			_message_pages.append(page)
	_message_page_index = 0
	if _message_pages.is_empty():
		_message_active = false
		return
	_message_active = true
	_present_current_message_page()


func _present_current_message_page() -> void:
	if battle == null or _message_page_index < 0 or _message_page_index >= _message_pages.size():
		return
	var page : Dictionary = _message_pages[_message_page_index]
	var text_value : String = String(page.get("text", ""))
	var speaker_value : Variant = page.get("speaker", {})
	var speaker : Dictionary = speaker_value if speaker_value is Dictionary else {}
	last_message = text_value
	battle.set_dialog(text_value, false, false, false, speaker)
	var typing_time : float = DrBattleEncounterText.typing_duration_for(text_value)
	message_timer = clampf(MESSAGE_BASE_TIME + typing_time, MESSAGE_MIN_TIME, MESSAGE_MAX_TIME)


func _reset_message_state() -> void:
	_message_active = false
	_message_pages.clear()
	_message_page_index = 0
	message_timer = 0.0


## Confirms the current battle text page (Kristal Textbox advance semantics).
func _confirm_message() -> void:
	if not _message_active or battle == null:
		return
	# First Confirm completes the typewriter if the displayed page is still typing. When the UI
	# has not presented this page yet (immediate headless test input), skip straight to advance.
	var encounter : DrBattleEncounterText = null
	if battle.ui != null and is_instance_valid(battle.ui):
		encounter = battle.ui.encounter_text
	if encounter != null and encounter.get_markup() == battle.get_dialog() and encounter.is_typing():
		encounter.finish_typing()
		return
	if _message_page_index + 1 < _message_pages.size():
		_message_page_index += 1
		_present_current_message_page()
		return
	_reset_message_state()
	_clear_dialog()
	_resolve_advance()


## Legacy helper name: advances/dismisses the current message immediately (used only by tests
## or external callers that explicitly skip a message).
func _skip_message() -> void:
	if not _message_active:
		return
	_reset_message_state()
	_clear_dialog()
	_resolve_advance()


## Turns an action's return value (String or Array of pages) into displayed message pages.
func _show_action_message(message : Variant) -> bool:
	if message == null:
		return false
	var pages : Array = []
	if message is Array:
		for page_value : Variant in message as Array:
			var page : Dictionary = _normalize_message_page(page_value)
			if not String(page.get("text", "")).is_empty():
				pages.append(page)
	else:
		var page : Dictionary = _normalize_message_page(message)
		if not String(page.get("text", "")).is_empty():
			pages.append(page)
	if pages.is_empty():
		return false
	_show_message_pages(pages)
	return true


func _execute_nonfight_action(action : BattleAction) -> Variant:
	if battle == null or action == null:
		return ""
	var member : BattlePartyMember = battle.party_members[action.character_index] \
		if action.character_index >= 0 and action.character_index < battle.party_members.size() else null
	if member == null:
		return ""
	action.finished = true
	presentation_member_index = action.character_index
	presentation_action_type = action.action_type
	presentation_spell_id = action.spell_id if action.action_type == "magic" else ""

	match action.action_type:
		"defend":
			# DEFEND actions are not executed in the action queue: TP was committed at selection
			# and the pose is applied by apply_defends_for_dialogue_end() at DIALOGUEEND.
			return ""
		"act":
			var enemy : BattleEnemy = battle.enemy_at(action.target_enemy_slot)
			if enemy == null or enemy.hp <= 0.0:
				return LangService.translate("battle.flow.no_target")
			if action.is_x_action:
				var xact_text : Variant = enemy.perform_x_action(member, action.act_name, battle)
				var xact_tp : float = enemy.get_x_action_tension(action.act_name)
				action.tp_gain = xact_tp
				if xact_tp > 0.0:
					battle.add_tension(xact_tp)
					if battle.tension_bar != null:
						battle.tension_bar.flash()
				if xact_text == null or (xact_text is String and String(xact_text).is_empty()):
					return LangService.translate("battle.flow.xact.used", "* %s used %s.") % [
						member.display_name, action.act_name]
				return xact_text
			var act_key : String = action.act_id if not action.act_id.is_empty() else action.act_name
			var text_value : Variant = enemy.perform_act(member, act_key, battle)
			var tp_gain : float = enemy.get_act_tension(act_key)
			action.tp_gain = tp_gain
			if tp_gain > 0.0:
				battle.add_tension(tp_gain)
				if battle.tension_bar != null:
					battle.tension_bar.flash()
			if text_value == null or (text_value is String and String(text_value).is_empty()):
				return LangService.translate("battle.flow.act.used") % [member.display_name, action.act_name]
			return text_value
		"magic":
			return _execute_spell(action, member)
		"item":
			return _execute_item(action, member)
		"spare":
			var spare_enemy : BattleEnemy = battle.enemy_at(action.target_enemy_slot)
			if spare_enemy == null or spare_enemy.hp <= 0.0:
				return LangService.translate("battle.flow.no_target")
			if spare_enemy.can_spare():
				battle.spare_enemy(spare_enemy, false)
				_play_sound("spare", "snd_spare")
				return LangService.translate("battle.flow.spared") % [member.display_name, spare_enemy.enemy_name]
			spare_enemy.add_mercy(spare_enemy.spare_points)
			return LangService.translate("battle.flow.spare.not_yellow") % [member.display_name, spare_enemy.enemy_name]
	return ""


func _target_party_member(action : BattleAction, fallback : BattlePartyMember) -> BattlePartyMember:
	if battle == null:
		return fallback
	if action.target_party_index >= 0 and action.target_party_index < battle.party_members.size():
		var target : BattlePartyMember = battle.party_members[action.target_party_index]
		if target != null:
			return target
	return fallback


func _execute_spell(action : BattleAction, member : BattlePartyMember) -> String:
	var spell : Dictionary = member.get_spell(action.spell_id)
	var spell_name : String = String(spell.get("name", action.spell_id.capitalize()))
	var enemy : BattleEnemy = null
	if action.target_enemy_slot >= 0:
		enemy = battle.enemy_at(action.target_enemy_slot)
	if action.spell_id == "heal_prayer":
		var target : BattlePartyMember = _target_party_member(action, member)
		var heal_amount : int = maxi(1, int(roundf(float(member.magic) * 5.0)))
		var before : int = target.hp
		var restored : int = target.heal(heal_amount)
		var target_index : int = battle.party_members.find(target)
		if target_index >= 0:
			if spell_fx != null and is_instance_valid(spell_fx):
				spell_fx.spawn_heal(target_index)
			_play_sound("power")
		if restored > 0 and target_index >= 0:
			DrBattlePartyPopup.spawn_heal(battle, target_index, restored, before <= 0 and target.hp > 0)
		if restored > 0:
			return LangService.translate("battle.flow.heal_prayer.cast") % [
				member.display_name, target.display_name, restored]
		return LangService.translate("battle.flow.heal_prayer.full") % [
			member.display_name, target.display_name]

	if enemy == null or enemy.hp <= 0.0:
		enemy = battle.enemy_for_menu_choice(0)
	if enemy == null or enemy.hp <= 0.0:
		return LangService.translate("battle.flow.no_target")

	match action.spell_id:
		"rude_buster":
			# Kristal rude_buster.lua onCast: start the cast/beam animation first; the damage
			# (and enemy hurt/defeat) is applied when the beam actually reaches the target.
			var target_center : Vector2 = enemy.center_pos
			action.target_enemy_slot = enemy.slot
			var damage : int = maxi(1, int(ceil(float(member.magic) * 5.0 + float(member.attack) * 11.0 - enemy.def * 3.0)))
			action.damage = damage
			action.finished = false
			if spell_fx != null and is_instance_valid(spell_fx):
				_pending_impact_count += 1
				var origin : Vector2 = DrBattleSpellFx.party_cast_origin(battle, action.character_index)
				spell_fx.spawn_rude_buster(origin, target_center, false,
					Callable(self, "_on_rude_buster_impact").bind(action))
			else:
				_apply_rude_buster_damage(action)
				action.finished = true
			return LangService.translate("battle.flow.rude_buster") % member.display_name
		"ice_shock":
			var ice_center : Vector2 = enemy.center_pos
			if enemy.dr_sprite != null and is_instance_valid(enemy.dr_sprite):
				enemy.dr_sprite.flash(Color(0.7, 0.9, 1.0, 1.0))
			if spell_fx != null and is_instance_valid(spell_fx):
				spell_fx.spawn_ice_shock(ice_center)
			var ice_damage : int = maxi(1, int(ceil(float(member.magic) * 4.0 + float(member.attack) * 4.0 - enemy.def * 3.0)))
			action.damage = ice_damage
			_damage_enemy(enemy, ice_damage, member)
			return LangService.translate("battle.flow.ice_shock") % member.display_name
		"pacify":
			if enemy.is_tired():
				var pacify_center : Vector2 = enemy.center_pos
				enemy.add_mercy(100.0)
				battle.spare_enemy(enemy, true)
				if spell_fx != null and is_instance_valid(spell_fx):
					spell_fx.spawn_pacify(pacify_center)
				_play_sound("spare", "snd_spare")
				return LangService.translate("battle.flow.pacify.success") % [
					member.display_name, enemy.enemy_name]
			if enemy.dr_sprite != null and is_instance_valid(enemy.dr_sprite):
				enemy.dr_sprite.flash(Color(0.35, 0.55, 1.0, 1.0), 8.0)
			return LangService.translate("battle.flow.pacify.fail") % member.display_name
		_:
			return LangService.translate("battle.flow.spell.cast") % [
				member.display_name, spell_name.to_upper()]


## Rude Buster beam hit callback: apply the stored formula damage only after the VFX arrives.
func _on_rude_buster_impact(action : BattleAction) -> void:
	_apply_rude_buster_damage(action)
	if action != null:
		action.finished = true
	_pending_impact_count = maxi(0, _pending_impact_count - 1)
	if _pending_impact_count == 0 and mode == Mode.BUSY and battle != null \
			and battle.state == BattleState.Menu and not _message_active:
		_resolve_advance()


func _apply_rude_buster_damage(action : BattleAction) -> void:
	if battle == null or action == null:
		return
	var enemy : BattleEnemy = battle.enemy_at(action.target_enemy_slot)
	if enemy == null or not is_instance_valid(enemy) or enemy.hp <= 0.0:
		return
	var member : BattlePartyMember = null
	if action.character_index >= 0 and action.character_index < battle.party_members.size():
		member = battle.party_members[action.character_index]
	if enemy.dr_sprite != null and is_instance_valid(enemy.dr_sprite):
		enemy.dr_sprite.flash()
	_damage_enemy(enemy, action.damage, member)


func _execute_item(action : BattleAction, member : BattlePartyMember) -> String:
	if action != null:
		action.finished = true
	if _is_light_battle():
		return _execute_light_item(action, member)
	return _execute_dark_item(action, member)


func _finish_dark_item_consumed(action : BattleAction, committed : bool, index : int) -> void:
	if action != null:
		if committed:
			action.item_consumed = false
		else:
			var dark : DarkInventoryService = _dark_inventory()
			if dark != null:
				dark.remove_item_at(_battle_item_storage(), index)


func _execute_dark_item(action : BattleAction, member : BattlePartyMember) -> String:
	var dark : DarkInventoryService = _dark_inventory()
	if dark == null:
		if action != null and action.item_consumed:
			_refund_item_action(action)
		return LangService.translate("battle.flow.no_item")
	var committed : bool = action != null and action.item_consumed
	var index : int = action.item_index if action != null else -1
	var item_id : String = action.item_id if action != null else ""
	if not committed:
		var count : int = dark.get_storage_count(_battle_item_storage())
		if index >= 0 and index < count:
			item_id = dark.get_item_at(_battle_item_storage(), index)
			if action != null:
				action.item_id = item_id
	var item_def : DarkItemDef = dark.get_item(item_id)
	if item_def == null:
		if committed:
			_refund_item_action(action)
		return LangService.translate("battle.flow.no_item")
	var item_name : String = item_def.get_name()
	var user_name : String = member.display_name if member != null \
		else LangService.translate("ui.party.kris.name")

	var target_index : int = action.target_party_index if action != null else -1
	if target_index < 0 or target_index >= battle.party_members.size():
		target_index = action.character_index if action != null else 0
	target_index = clampi(target_index, 0, maxi(0, battle.party_members.size() - 1))
	var target_member : BattlePartyMember = battle.party_members[target_index] \
		if target_index >= 0 and target_index < battle.party_members.size() else member

	match item_def.behavior:
		DarkItemDef.BEHAVIOR_HEAL:
			if target_member == null:
				if committed:
					_refund_item_action(action)
				return LangService.translate("battle.flow.item.used") % [user_name, item_name]
			var heal_amount : int = item_def.get_battle_heal_amount(target_member.base_id)
			var before : int = target_member.hp
			var restored : int = target_member.heal(heal_amount)
			if restored > 0:
				DrBattlePartyPopup.spawn_heal(battle, target_index, restored,
					before <= 0 and target_member.hp > 0)
				battle.menu_item_used_last = item_id
				_finish_dark_item_consumed(action, committed, index)
				return LangService.translate("battle.flow.item.heal") % [
					user_name, item_name, target_member.display_name, restored]
			if committed:
				_refund_item_action(action)
			return LangService.translate("battle.flow.item.full") % [
				user_name, item_name, target_member.display_name]

		DarkItemDef.BEHAVIOR_REVIVE:
			var any_restored : bool = false
			var revived_any : bool = false
			for i : int in range(battle.party_members.size()):
				var ally : BattlePartyMember = battle.party_members[i]
				if ally == null:
					continue
				var was_down : bool = ally.hp <= 0 or ally.down
				var amount : int = 0
				if item_id == "revivebrite":
					amount = ally.hp_max if was_down else 50
				else:
					amount = int(ceil(float(ally.hp_max) / 4.0)) if was_down else 10
				var restored : int = ally.heal(amount)
				if restored > 0:
					any_restored = true
					if was_down and ally.hp > 0:
						revived_any = true
					DrBattlePartyPopup.spawn_heal(battle, i, restored, was_down and ally.hp > 0)
			if any_restored:
				battle.menu_item_used_last = item_id
				_finish_dark_item_consumed(action, committed, index)
				var revive_key : String = "battle.flow.item.revived" if revived_any \
					else "battle.flow.item.healed_party"
				return LangService.translate(revive_key) % [user_name, item_name]
			if committed:
				_refund_item_action(action)
			return LangService.translate("battle.flow.item.party_full") % [user_name, item_name]

		DarkItemDef.BEHAVIOR_GLOWSHARD:
			if committed:
				_refund_item_action(action)
			return LangService.translate("battle.flow.item.glowshard") % [user_name, item_name]

		DarkItemDef.BEHAVIOR_TENSION:
			battle.add_tension(float(item_def.tp_amount))
			if battle.tension_bar != null:
				battle.tension_bar.flash()
			battle.menu_item_used_last = item_id
			_finish_dark_item_consumed(action, committed, index)
			return LangService.translate("battle.flow.item.tension") % [user_name, item_name]

		_:
			if committed:
				_refund_item_action(action)
			return LangService.translate("battle.flow.item.used") % [user_name, item_name]


func _execute_light_item(action : BattleAction, member : BattlePartyMember) -> String:
	var boot : GameBootstrap = GameBootstrap.instance
	var inventory : ItemInventory = boot.items.get_inventory_items() \
		if boot != null and boot.items != null else null
	if boot == null or boot.items == null or inventory == null:
		if action != null and action.item_consumed:
			_refund_item_action(action)
		return LangService.translate("battle.flow.no_item")
	action.finished = true

	var committed : bool = action.item_consumed
	var index : int = action.item_index
	var item_id : String = action.item_id
	var item_name : String = ""
	var item_type : ItemType = null
	if committed:
		# The item was removed at commit; resolve its type directly from the id.
		item_type = boot.items.get_item(item_id)
		if item_type != null:
			item_name = item_type.get_name()
		else:
			item_name = item_id
	else:
		if index >= 0 and index < inventory.get_count():
			item_id = inventory.get_at(index)
			item_name = inventory.get_item_name(index)
			item_type = inventory.get_item(index)
			action.item_id = item_id
	if item_name.is_empty():
		item_name = item_id
	if item_name.is_empty():
		if committed:
			_refund_item_action(action)
		return LangService.translate("battle.flow.no_item")

	var target_index : int = action.target_party_index
	if target_index < 0 or target_index >= battle.party_members.size():
		target_index = action.character_index
	target_index = clampi(target_index, 0, maxi(0, battle.party_members.size() - 1))
	var target_member : BattlePartyMember = battle.party_members[target_index] \
		if target_index >= 0 and target_index < battle.party_members.size() else member

	# Equipment items in the UT item system only equip the leader (Kris); reject other targets
	# without consuming the item.
	if target_member != null and target_member.base_id != "kris" \
			and _is_equip_only_item(item_id):
		if committed:
			_refund_item_action(action)
		return LangService.translate("battle.flow.item.cannot_use") % [target_member.display_name, item_name]

	if item_type != null:
		# Healing items can target any party member (e.g. Bandage heals Susie/Ralsei).
		var heal_amount : int = item_type.get_battle_heal_amount(target_member)
		if heal_amount > 0 and target_member != null:
			var before : int = target_member.hp
			var restored : int = target_member.heal(heal_amount)
			if restored > 0:
				DrBattlePartyPopup.spawn_heal(battle, target_index, restored, before <= 0 and target_member.hp > 0)
				battle.menu_item_used_last = item_id
				if not committed:
					inventory.remove(index)
				else:
					action.item_consumed = false
				return LangService.translate("battle.flow.item.heal") % [
					member.display_name, item_name, target_member.display_name, restored]
			else:
				# No HP was restored: return a committed item instead of silently consuming it.
				if committed:
					_refund_item_action(action)
				return LangService.translate("battle.flow.item.full") % [
					member.display_name, item_name, target_member.display_name]

	if committed:
		# Legacy ItemType.on_use implementations operate on an inventory slot (equip swaps the old
		# equipment into that slot; Dice can remove/add items). Reinsert the committed item at its
		# recorded slot just for this call so those implementations act on the correct item and
		# final inventory order matches the sequential no-commit path.
		var insert_at : int = clampi(action.item_index, 0, inventory.get_count())
		if inventory.insert(insert_at, item_id):
			index = insert_at
			action.item_consumed = false
		else:
			action.item_consumed = false
			return LangService.translate("battle.flow.item.used") % [member.display_name, item_name]
	if index < 0 or index >= inventory.get_count():
		return LangService.translate("battle.flow.item.used") % [member.display_name, item_name]
	battle.menu_item_used_last = inventory.get_at(index)
	# Delegates to the existing ItemType.on_use implementation (equip/dice, dialog queue,
	# sound, inventory mutation). Its dialog pages are shown when resolution enters Dialog.
	inventory.invoke_item_use(index)
	return LangService.translate("battle.flow.item.used") % [member.display_name, item_name]

func _damage_enemy(enemy : BattleEnemy, damage : int, member : BattlePartyMember) -> int:
	if battle == null or enemy == null or damage <= 0:
		return 0
	if enemy.hp <= 0.0:
		return 0
	# EnemyBattler:hurt creates the damage number before defeat removal and displays the full
	# attack amount coloured by the attacker's PartyMember:getDamageColor().
	var popup_color : Color = member.damage_color if member != null else Color.WHITE
	DrBattleDamageNumber.spawn_enemy_status(battle, enemy, "damage", damage, popup_color,
		false, 2.0, "Damage")
	var actual : float = enemy.damage(float(damage))
	if actual > 0.0:
		_play_sound("impact", "snd_damage")
		if member != null and member.base_id == "susie":
			_play_sound("damage", "snd_damage")
	return int(roundf(actual))



# ---------------------------------------------------------------------------------------
# Attack timing
# ---------------------------------------------------------------------------------------

func _first_living_enemy_slot() -> int:
	if battle == null:
		return -1
	for slot : int in range(Battle.EnemySlotCount):
		var enemy : BattleEnemy = battle.enemy_at(slot)
		if enemy != null and enemy.hp > 0.0:
			return slot
	return -1


## Starts the FIGHT timing minigame with ALL queued attackers visible at once (Kristal
## BattleUI:beginAttack / updateAttacking). Each attacker gets their own row and bolt offset.
func _start_attacks() -> void:
	if battle == null:
		return
	active_attack = null
	var actions : Array[BattleAction] = []
	for action : BattleAction in attack_queue:
		if action == null:
			continue
		var enemy : BattleEnemy = battle.enemy_at(action.target_enemy_slot)
		if enemy == null or enemy.hp <= 0.0:
			var fallback_slot : int = _first_living_enemy_slot()
			if fallback_slot < 0:
				continue
			action.target_enemy_slot = fallback_slot
		actions.append(action)

	if actions.is_empty():
		_finish_resolution()
		return

	mode = Mode.ATTACKING
	_attack_result_pending = false
	_attack_result_timer = 0.0
	_attack_armed = false
	presentation_member_index = -1
	presentation_action_type = ""
	presentation_spell_id = ""
	_clear_dialog()
	battle.set_tension_preview(0.0)
	if attack_layer != null:
		attack_layer.begin_attacks(actions, battle, self)


func _input_attacking(input : InputService) -> void:
	if input == null or attack_layer == null or not attack_layer.active or _attack_result_pending:
		return
	if not _attack_armed:
		return
	if not input.is_pressed(UtInput.Confirm):
		return
	# One press resolves one timing action set (all boxes tied on the closest close value).
	# Disarm so holding Confirm (including OS key-repeat echoes) cannot hit later boxes; the
	# button must be fully released and pressed again. `tick()` re-arms on release.
	_attack_armed = false
	for box : DrBattleAttackBox in attack_layer.boxes:
		if box != null:
			box.flash = 1.0
	var candidates : Array[DrBattleAttackBox] = attack_layer.find_closest_boxes()
	if candidates.is_empty():
		return
	for box : DrBattleAttackBox in candidates:
		var close : int = box.get_close()
		var points : int = box.hit(close)
		_resolve_attack_hit_box(box, points)
	_after_attack_boxes_changed()


## Resolves one hit attack box into damage/TP (Kristal processAction + finishAction).
func _resolve_attack_hit_box(box : DrBattleAttackBox, points : int) -> void:
	if battle == null or box == null or box.action == null:
		return
	var action : BattleAction = box.action
	var member : BattlePartyMember = box.member
	if member == null and action.character_index >= 0 and action.character_index < battle.party_members.size():
		member = battle.party_members[action.character_index]
	var enemy : BattleEnemy = battle.enemy_at(action.target_enemy_slot)
	if (enemy == null or enemy.hp <= 0.0) and battle.enemy_number > 0:
		var fallback_slot : int = _first_living_enemy_slot()
		if fallback_slot >= 0:
			action.target_enemy_slot = fallback_slot
			enemy = battle.enemy_at(fallback_slot)
	if enemy == null or member == null:
		# The target died earlier in this FIGHT sequence; the remaining timing box still resolves
		# (hit/auto-miss) without damage or TP instead of cancelling the whole attack state.
		action.points = points
		action.damage = 0
		action.finished = true
		return

	action.points = points
	var damage : int = 0
	if points > 0:
		damage = enemy.get_attack_damage(member, points)
		action.damage = damage
		_damage_enemy(enemy, damage, member)
		var tp : int = enemy.get_attack_tension(points, battle.has_reduced_tension())
		action.tp_gain = float(tp)
		if tp > 0:
			battle.add_tension(float(tp))
			if battle.tension_bar != null:
				battle.tension_bar.flash()
	else:
		action.damage = 0
	action.finished = true
	# Do not cancel remaining FIGHT boxes when this hit defeats the last enemy: every attacker
	# finishes their own timing box, and victory is entered only after the attack state ends.


## Resolves one box whose bolt flew past the timing window (automatic miss).
func _resolve_attack_box_miss(box : DrBattleAttackBox) -> void:
	if battle == null or box == null or box.attacked:
		return
	box.miss()
	var action : BattleAction = box.action
	if action == null:
		return
	var enemy : BattleEnemy = battle.enemy_at(action.target_enemy_slot)
	if enemy != null and battle != null:
		var member : BattlePartyMember = box.member
		if member == null and action.character_index >= 0 and action.character_index < battle.party_members.size():
			member = battle.party_members[action.character_index]
		var miss_color : Color = member.damage_color if member != null else Color.WHITE
		DrBattleDamageNumber.spawn_enemy_status(battle, enemy, "msg", "miss", miss_color,
			false, 2.0, "EnemyStatusPopup")
	action.points = 0
	action.damage = 0
	action.finished = true


func _after_attack_boxes_changed() -> void:
	if attack_layer == null or _attack_result_pending:
		return
	if attack_layer.remaining_unattacked() > 0:
		return
	var any_hit : bool = false
	for box : DrBattleAttackBox in attack_layer.boxes:
		if box != null and box.points > 0:
			any_hit = true
			break
	_attack_result_pending = true
	if battle != null and battle.enemy_number <= 0:
		_attack_result_timer = VICTORY_AFTER_ATTACK_DELAY
	else:
		_attack_result_timer = ATTACK_RESULT_DELAY if any_hit else ATTACK_MISS_DELAY


func _continue_after_attack() -> void:
	active_attack = null
	if attack_layer != null:
		attack_layer.finish()
	if battle == null:
		return
	if battle.enemy_number <= 0:
		_finish_victory()
		return
	attack_queue.clear()
	_finish_resolution()


## Kristal DIALOGUEEND: DEFEND actions selected this turn enter the defending pose only after
## enemy dialogue ends, right before TurnPreparation / the UT enemy turn.
func apply_defends_for_dialogue_end() -> void:
	if battle == null or _defends_applied:
		return
	_defends_applied = true
	for action : BattleAction in _defend_actions:
		if action == null:
			continue
		var member : BattlePartyMember = battle.party_members[action.character_index] \
			if action.character_index >= 0 and action.character_index < battle.party_members.size() else null
		if member != null and member.is_active():
			member.defending = true
		action.finished = true
	_defend_actions.clear()


## While the DR flow owns an action resolution (messages or FIGHT timing), Battle._process must
## not end the battle early; the flow calls _finish_victory() after the current message/animation.
func blocks_auto_victory() -> bool:
	if battle == null:
		return false
	return battle.state == BattleState.Menu and (mode == Mode.BUSY or mode == Mode.ATTACKING)


func _finish_resolution() -> void:
	mode = Mode.DONE
	_pending_impact_count = 0
	presentation_member_index = -1
	presentation_action_type = ""
	presentation_spell_id = ""
	active_attack = null
	_reset_message_state()
	if attack_layer != null:
		attack_layer.finish()
	_clear_dialog()
	if battle == null:
		return
	battle.set_tension_preview(0.0)
	if battle.state != BattleState.Menu:
		return
	if battle.enemy_number <= 0:
		_finish_victory()
		return
	battle.set_next_state(BattleState.Dialog)
	battle.goto_next_state()


func _finish_victory() -> void:
	mode = Mode.DONE
	_pending_impact_count = 0
	presentation_member_index = -1
	presentation_action_type = ""
	presentation_spell_id = ""
	active_attack = null
	_defend_actions.clear()
	_defends_applied = true
	if attack_layer != null:
		attack_layer.finish()
	_reset_message_state()
	_clear_dialog()
	if battle != null:
		battle.set_tension_preview(0.0)
		battle.start_victory_result()


# ---------------------------------------------------------------------------------------
# Per-frame input / timers
# ---------------------------------------------------------------------------------------

## Edge input handler called once per process frame from Battle while state == Menu.
func handle_input() -> void:
	if battle == null or not enabled or battle.state != BattleState.Menu:
		return
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.input == null:
		return
	var input : InputService = boot.input
	match mode:
		Mode.ACTION_SELECT:
			if input.is_pressed(UtInput.Left):
				_move_action_button(-1)
			elif input.is_pressed(UtInput.Right):
				_move_action_button(1)
			if input.is_pressed(UtInput.Cancel):
				_cancel_action_selection()
			elif input.is_pressed(UtInput.Confirm):
				_confirm_action_button()
		Mode.ENEMY_SELECT:
			if input.is_pressed(UtInput.Up):
				_cycle_enemy_selection(-1)
			elif input.is_pressed(UtInput.Down):
				_cycle_enemy_selection(1)
			if input.is_pressed(UtInput.Cancel):
				_cancel_enemy_select()
			elif input.is_pressed(UtInput.Confirm):
				_confirm_enemy_select()
		Mode.PARTY_SELECT:
			if input.is_pressed(UtInput.Up):
				_cycle_party_target(-1)
			elif input.is_pressed(UtInput.Down):
				_cycle_party_target(1)
			if input.is_pressed(UtInput.Cancel):
				_cancel_party_select()
			elif input.is_pressed(UtInput.Confirm):
				_confirm_party_select()
		Mode.MENU_SELECT:
			if input.is_pressed(UtInput.Left):
				_move_menu(-1, 0)
			elif input.is_pressed(UtInput.Right):
				_move_menu(1, 0)
			elif input.is_pressed(UtInput.Up):
				_move_menu(0, -1)
			elif input.is_pressed(UtInput.Down):
				_move_menu(0, 1)
			if input.is_pressed(UtInput.Cancel):
				_cancel_menu_select()
			elif input.is_pressed(UtInput.Confirm):
				_confirm_menu_select()
		Mode.ATTACKING:
			_input_attacking(input)
		Mode.BUSY:
			if input.is_pressed(UtInput.Confirm) and _message_active:
				_confirm_message()
		_:
			pass


## Per-frame timer/attack-bolt update called from Battle._process.
func tick(delta : float) -> void:
	if battle == null or not enabled or delta <= 0.0:
		return
	if spell_fx != null and is_instance_valid(spell_fx):
		spell_fx.step(delta)
	if battle.state != BattleState.Menu:
		if attack_layer != null and attack_layer.active:
			attack_layer.finish()
		if mode != Mode.DONE:
			mode = Mode.DONE
			active_attack = null
			_attack_result_pending = false
		return
	match mode:
		Mode.BUSY:
			# Action text waits for Confirm; no timer-based auto-advance.
			pass
		Mode.ATTACKING:
			if not _attack_armed and not _attack_result_pending:
				var boot : GameBootstrap = GameBootstrap.instance
				if boot != null and boot.input != null \
						and not boot.input.is_held(UtInput.Confirm):
					_attack_armed = true
			if _attack_result_pending:
				# Keep animating hit bursts / white flashes while holding the post-attack pause.
				if attack_layer != null and attack_layer.active:
					attack_layer.step(delta)
				_attack_result_timer -= delta
				if _attack_result_timer <= 0.0:
					_attack_result_timer = 0.0
					_attack_result_pending = false
					_continue_after_attack()
			elif attack_layer != null and attack_layer.active:
				attack_layer.step(delta)
				var missed_any : bool = false
				for box : DrBattleAttackBox in attack_layer.boxes:
					if box != null and not box.attacked and box.get_close() <= -2:
						_resolve_attack_box_miss(box)
						missed_any = true
				if missed_any:
					_after_attack_boxes_changed()
		_:
			pass
