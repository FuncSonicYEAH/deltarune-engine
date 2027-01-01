class_name BattleUiModel
extends RefCounted
## Read-only presentation model for the DR battle UI shell.
##
## P2 gathers the party roster (PartyService + BattlePartyMember), the live BattleEnemy slots,
## selection indices, Tension values and the current DR menu mode. The UI components read this
## model instead of reaching into battle state directly; later phases extend it with DR action
## queues, spells and enemy MERCY values.

enum Mode {
	NONE,
	MENU_SELECT,
	ENEMY_SELECT,
	PARTY_SELECT,
	ATTACKING,
}

var battle : Battle = null

var party : Array[BattlePartyMember] = []
var enemies : Array[BattleEnemy] = []

## MENUSELECT rows. Each item is a Dictionary: name, description, tp, color, selectable,
## party, icons (all optional except name).
var menu_items : Array[Dictionary] = []

var selected_party_index : int = 0
var selected_party_target_index : int = 0
var selected_enemy_index : int = 0

## X-Action target selection (Kristal ENEMYSELECT reason "XACT"): hide HP bars/comments and
## display each enemy's X-Action name in the acting member's X-Action color.
var enemy_select_xact : bool = false
var xact_color : Color = Color.WHITE
var xact_enemy_names : Array[String] = []

## Action id mapped from the menu choice (fight/act/magic/item/spare/defend).
var hovered_action_id : String = "fight"

## False while the DR flow is resolving actions / playing the attack timing minigame, so all
## action boxes collapse and no button is highlighted.
var allow_party_selection : bool = true

## Encounter soul / menu cursor color (red default).
var soul_color : Color = Color(1.0, 0.0, 0.0, 1.0)

## Tension in Kristal internal units (0..100, max 100); TensionBar displays 0..250.
var tension_internal : float = 0.0
var max_tension_internal : float = 100.0
var reduced_tension : bool = false
var preview_internal : float = 0.0

## Optional explicit mode override for tests/preview tools (-1 = derive from Battle).
var mode_override : int = -1

var _roster_key : String = ""
var _world_mode : int = -1

var _menu_column : int = 1
var _menu_row : int = 1


func _init(p_battle : Battle = null) -> void:
	battle = p_battle
	refresh()


## Re-reads PartyService/Battle state. Party member objects are updated in place while the
## roster/world mode is unchanged so action boxes keep their state/buttons.
func refresh() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	enemy_select_xact = false
	xact_color = Color.WHITE
	xact_enemy_names.clear()

	if battle != null and not battle.party_members.is_empty():
		# P3: share the battle's live party state (HP, spells, icons, defending).
		party.clear()
		for member : BattlePartyMember in battle.party_members:
			party.append(member)
	elif battle != null and boot != null and boot.party != null:
		# Fallback for a Battle constructed before _build_battle_party ran.
		var ids : Array[StringName] = boot.party.get_party_ids()
		if ids.is_empty():
			ids = [OverworldActors.KRIS_DARK] as Array[StringName]
		var world_mode : int = boot.party.get_world_mode()
		var count : int = mini(ids.size(), DrBattleUiTheme.MAX_PARTY_SIZE)
		var roster_key : String = "%s|%d|%d" % [str(ids), world_mode, count]
		var light_world : bool = world_mode == OverworldRules.WorldMode.LIGHT
		if roster_key != _roster_key or party.size() != count:
			_roster_key = roster_key
			_world_mode = world_mode
			party.clear()
			for i : int in range(count):
				party.append(BattlePartyMember.create(String(ids[i]), light_world, boot))
		else:
			for member : BattlePartyMember in party:
				member.sync_from_services(boot)
	elif party.is_empty() and boot != null and boot.party != null:
		var fallback_ids : Array[StringName] = boot.party.get_party_ids()
		if fallback_ids.is_empty():
			fallback_ids = [OverworldActors.KRIS_DARK] as Array[StringName]
		var light : bool = boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT
		for i : int in range(mini(fallback_ids.size(), DrBattleUiTheme.MAX_PARTY_SIZE)):
			party.append(BattlePartyMember.create(String(fallback_ids[i]), light, boot))

	if battle != null:
		if not battle.party_members.is_empty():
			for member : BattlePartyMember in battle.party_members:
				if member != null:
					member.sync_from_services(boot)

		enemies.clear()
		for slot : int in range(Battle.EnemySlotCount):
			var enemy : BattleEnemy = battle.enemy_at(slot)
			if enemy != null:
				enemies.append(enemy)

		tension_internal = battle.get_tension()
		max_tension_internal = battle.get_max_tension()
		reduced_tension = battle.has_reduced_tension()
		preview_internal = battle.get_tension_preview()
		selected_party_index = clampi(battle.current_selecting, 0, maxi(0, party.size() - 1))
		selected_party_target_index = selected_party_index

		var flow : DrBattleFlow = battle.dr_flow
		var flow_controls : bool = flow != null and flow.enabled and flow.owns_menu()
		if flow_controls:
			hovered_action_id = flow.get_hovered_action_id()
			selected_party_target_index = clampi(flow.target_party_index, 0, maxi(0, party.size() - 1))
			selected_enemy_index = clampi(flow.selected_enemy_index, 0, maxi(0, enemies.size() - 1))
			allow_party_selection = flow.selection_enabled()
			if flow.mode == DrBattleFlow.Mode.ENEMY_SELECT and flow.reason == "xact":
				enemy_select_xact = true
				xact_color = flow.get_selected_xact_color()
				for enemy_value : BattleEnemy in enemies:
					xact_enemy_names.append(flow.get_enemy_x_action_display_name(enemy_value))
		else:
			hovered_action_id = _legacy_hovered_action_id()
			# Enemy phases / Result keep the shell visible but never select action buttons.
			allow_party_selection = battle.state == BattleState.Menu
			selected_enemy_index = clampi(battle.menu_choice_enemy, 0, maxi(0, enemies.size() - 1))
	else:
		hovered_action_id = "fight"
		allow_party_selection = true
		selected_party_target_index = selected_party_index

	# Validate indices when data was assigned manually (tests/tools).
	selected_party_index = clampi(selected_party_index, 0, maxi(0, party.size() - 1))
	selected_party_target_index = clampi(selected_party_target_index, 0, maxi(0, party.size() - 1))
	selected_enemy_index = clampi(selected_enemy_index, 0, maxi(0, enemies.size() - 1))

	_refresh_menu()

func _legacy_hovered_action_id() -> String:
	if battle == null:
		return "fight"
	match int(battle.menu_choice_button):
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


func _refresh_menu() -> void:
	_menu_column = 1
	_menu_row = 1
	menu_items.clear()
	if battle == null:
		return

	var flow : DrBattleFlow = battle.dr_flow
	if flow != null and flow.enabled and flow.owns_menu():
		var flow_mode : int = get_mode()
		if flow_mode == Mode.ENEMY_SELECT:
			_menu_row = clampi(flow.selected_enemy_index + 1, 1, maxi(1, enemies.size()))
			return
		if flow_mode == Mode.PARTY_SELECT:
			_menu_row = clampi(flow.target_party_index + 1, 1, maxi(1, party.size()))
			return
		if flow_mode == Mode.MENU_SELECT:
			for item : Dictionary in flow.menu_items:
				menu_items.append(item)
			if menu_items.is_empty():
				return
			var selection : int = clampi(flow.menu_selection, 0, menu_items.size() - 1)
			_menu_column = 1 + (selection % 2)
			_menu_row = int(floor(float(selection) / 2.0)) + 1
		return

	# Legacy BattleMenu presentation fallback (direct BattleMenu calls / P2 compatibility).
	var mode : int = get_mode()
	if mode == Mode.ENEMY_SELECT:
		_menu_row = selected_enemy_index + 1
		return
	if mode == Mode.PARTY_SELECT:
		_menu_row = selected_party_index + 1
		return
	if mode != Mode.MENU_SELECT:
		return

	if battle.menu == null:
		return
	var boot : GameBootstrap = GameBootstrap.instance
	match int(battle.menu):
		BattleMenu.ActAction:
			var enemy : BattleEnemy = selected_enemy()
			var count : int = enemy.get_action_number() if enemy != null else 0
			for i : int in range(count):
				var action_name : String = enemy.action_name(i) if enemy != null else ""
				menu_items.append({"name": action_name, "description": "", "tp": 0.0, "selectable": true})
			var selected : int = clampi(battle.menu_choice_action, 0, maxi(0, count - 1))
			_menu_column = 1 + (selected % 2)
			_menu_row = int(floor(float(selected) / 2.0)) + 1
		BattleMenu.Item:
			var count_items : int = battle.active_item_count()
			for i : int in range(count_items):
				menu_items.append({
					"name": battle.active_item_name_at(i),
					"description": "",
					"tp": 0.0,
					"selectable": true,
				})
			var selected_item : int = clampi(battle.menu_choice_item, 0, maxi(0, count_items - 1))
			_menu_column = 1 + (selected_item % 2)
			_menu_row = int(floor(float(selected_item) / 2.0)) + 1
		BattleMenu.Mercy:
			if battle.menu_choice_mercy_override:
				for i : int in range(battle.menu_choice_mercy_override_number):
					menu_items.append({
						"name": battle.get_menu_choice_mercy_override_name(i),
						"description": "",
						"tp": 0.0,
						"selectable": true,
					})
			else:
				var spare_text : String = "* Spare"
				if boot != null and boot.lang != null:
					spare_text = boot.lang.get_string("battle.menu.mercy.spare", "* Spare")
				menu_items.append({"name": spare_text, "description": "", "tp": 0.0, "selectable": true})
				if battle.menu_mercy_flee_enabled:
					var flee_text : String = "* Flee"
					if boot != null and boot.lang != null:
						flee_text = boot.lang.get_string("battle.menu.mercy.flee", "* Flee")
					menu_items.append({"name": flee_text, "description": "", "tp": 0.0, "selectable": true})
			var selected_mercy : int = clampi(battle.menu_choice_mercy, 0, maxi(0, menu_items.size() - 1))
			_menu_column = 1 + (selected_mercy % 2)
			_menu_row = int(floor(float(selected_mercy) / 2.0)) + 1

func party_count() -> int:
	return party.size()


func party_member(index : int) -> BattlePartyMember:
	if index < 0 or index >= party.size():
		return null
	return party[index]


func selected_party() -> BattlePartyMember:
	return party_member(selected_party_index)


func selected_enemy() -> BattleEnemy:
	if selected_enemy_index < 0 or selected_enemy_index >= enemies.size():
		return null
	return enemies[selected_enemy_index]


func has_tired_enemy() -> bool:
	for enemy : BattleEnemy in enemies:
		if enemy != null and enemy.is_tired():
			return true
	return false


func has_spareable_enemy() -> bool:
	for enemy : BattleEnemy in enemies:
		if enemy != null and enemy.can_spare():
			return true
	return false


func has_full_mercy_enemy() -> bool:
	for enemy : BattleEnemy in enemies:
		if enemy != null and enemy.mercy >= 100.0:
			return true
	return false


## X-Action name displayed next to enemy row [param index] during ENEMYSELECT (XACT).
func enemy_x_action_name(index : int) -> String:
	if index < 0 or index >= xact_enemy_names.size():
		return ""
	return xact_enemy_names[index]


## Current display state derived from the legacy Battle state/menu until phase 3 adds the full
## DR action-selection state machine.
func get_mode() -> int:
	if mode_override >= 0:
		return mode_override
	if battle == null:
		return Mode.NONE
	if battle.dr_flow != null and battle.dr_flow.enabled and battle.dr_flow.owns_menu():
		return battle.dr_flow.get_model_mode()
	if battle.state != BattleState.Menu or battle.menu == null:
		return Mode.NONE
	match int(battle.menu):
		BattleMenu.FightTarget, BattleMenu.ActTarget:
			return Mode.ENEMY_SELECT
		BattleMenu.ActAction, BattleMenu.Item, BattleMenu.Mercy:
			return Mode.MENU_SELECT
		BattleMenu.FightAim, BattleMenu.FightAnim, BattleMenu.FightDamage:
			return Mode.ATTACKING
		_:
			return Mode.NONE


## PARTYSELECT heart target: the DR flow's chosen target, else the selected party index.
func party_cursor_index() -> int:
	if battle != null and battle.dr_flow != null and battle.dr_flow.enabled and battle.dr_flow.owns_menu() \
			and battle.dr_flow.mode == DrBattleFlow.Mode.PARTY_SELECT:
		return clampi(selected_party_target_index, 0, maxi(0, party.size() - 1))
	return selected_party_index

func current_menu_item_index() -> int:
	return (menu_row() - 1) * 2 + (menu_column() - 1)


func current_menu_item() -> Dictionary:
	var index : int = current_menu_item_index()
	if index < 0 or index >= menu_items.size():
		return {}
	return menu_items[index]


func menu_heart_position() -> Vector2:
	var page : int = menu_page()
	return Vector2(
		DrBattleUiTheme.MENU_CURSOR_X + float(clampi(menu_column(), 1, 2) - 1) * DrBattleUiTheme.MENU_CURSOR_STEP_X,
		DrBattleUiTheme.MENU_CURSOR_Y + float(menu_row() - page * 3) * DrBattleUiTheme.MENU_ROW_STEP)


func menu_row() -> int:
	return maxi(1, _menu_row)


func menu_column() -> int:
	return clampi(_menu_column, 1, 2)


func menu_page() -> int:
	return maxi(0, int(ceil(float(menu_row()) / 3.0)) - 1)


func set_menu_selection(column_value : int, row_value : int) -> void:
	_menu_column = clampi(column_value, 1, 2)
	_menu_row = maxi(1, row_value)
