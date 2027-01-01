class_name Battle
extends Node2D
## Port of objects/battle (Create_0, Other_4, Step_0, CleanUp_0) plus the state machine scripts
## (scripts/Battle_SetState, Battle_SetMenu, Battle_EndMenu, Battle_EndTurnPreparation,
## Battle_EndTurn, Battle_End, Battle_EndMenuFight*).
##
## The node itself is created by the battle room (room_battle.tscn via RoomHost/RoomLoader) and its
## _ready is the reference Other_4 create event: fader, board, UI, the four menu buttons, the red
## soul, three enemy slots and the BATTLE_START event.

## Reference room that hosts the battle node.
const ScenePath : String = "res://src/game/rooms/room_battle.tscn"

## Group used by other systems to find the running battle.
const BattleGroupName : String = "battle"

## Reference number of enemy slots.
const EnemySlotCount : int = 3

## Turn length used when turn content does not provide one (reference default 0 ends immediately).
const DefaultTurnTime : float = 3.0

## Game over room the soul is sent to when the player dies.
const GameOverScenePath : String = "res://src/game/rooms/room_gameover.tscn"

const Q : String = "`"

## Kristal Battle:updateTransition (10 reference ticks) and Battle:updateIntro (13 reference ticks).
const ENTRY_TRANSITION_TICKS : float = 10.0
const ENTRY_INTRO_TICKS : float = 13.0
## Kristal queued encounter spawns slide in from SCREEN_WIDTH + 200 when no world enemy exists.
const ENTRY_ENEMY_OFFSCREEN_OFFSET : float = 200.0
## AfterImage(battler, 0.5) default fade speed (0.04 per reference tick).
const ENTRY_AFTERIMAGE_ALPHA : float = 0.5
const ENTRY_AFTERIMAGE_FADE_SPEED : float = 0.04


## Reference _encounter (FLAG_TEMP_ENCOUNTER).
var encounter_id : int = 0

## Convenience shortcut to the player service.
var player : PlayerService = null

## Board node (reference battle_board).
var board : BattleBoard = null

## Stats UI node (reference battle_ui).
var ui : BattleUi = null

## Shared DR party battle state (HP, spells, defending, selected action/icon).
var party_members : Array[BattlePartyMember] = []

## Kristal Battle.xactions: registered extra party-member X-Actions.
## Each entry: {name, description, party, color, tp, short}.
var xactions : Array[Dictionary] = []
## Kristal encounter.default_xactions: include each member's default enemy-provided X-Action in
## their MAGIC menu (default true).
var default_xactions : bool = true

## True when this battle uses the light world: its ITEM menu then reads the legacy GML
## ItemService inventory; dark-world battles read the independent DarkInventoryService.
var light_world : bool = false

## DR action-selection / action-queue / attack-timing flow (P3).
var dr_flow : DrBattleFlow = null

## Spell / skill VFX layer managed by DrBattleFlow (Rude Buster beam, heal sparkles, etc.).
var spell_fx : DrBattleSpellFx = null

## DR animated party battle sprites (P5), one per party member.
var party_sprites : Array[DrBattlePartySprite] = []

## DR battle background / darkener / TensionBar / encounter textbox (created by BattleUi).
var background : DrBattleBackground = null
var darkener : DrBattleDarkener = null
var tension_bar : DrBattleTensionBar = null
var encounter_text : DrBattleEncounterText = null

## DR Tension/TP (internal 0..100; the TensionBar displays 0..250 / 0..100%).
var tension : float = 0.0
var max_tension : float = 100.0
var reduced_tension : bool = false
var tension_preview : float = 0.0

## Currently selected party member index (0-based) in the DR action strip.
var current_selecting : int = 0

## Current soul (reference battle_soul).
var soul : BattleSoul = null

## Full screen fader (reference battle_fader).
var fader : BattleFader = null

## Per-turn event object (reference battle_turn). The reference creates it from encounter content and
## destroys it in TURN_END; the port re-creates it when a turn's preparation starts so the four turn
## events (Other_10..Other_13) still fire without depending on a persistent instance.
var turn : BattleTurn = null

## Battle_SetTurnInfo / Battle_GetTurnInfo storage (reference battle._turn_info, persists across turns).
var _turn_info : Dictionary = {}

## Runtime arena adjustment animations (enemy attack content). Position and size are independent
## and use the template's static Easing helpers while they are active.
var _arena_position_tween : Dictionary = {}
var _arena_size_tween : Dictionary = {}

## The four menu buttons indexed by slot.
var buttons : Array[BattleButton] = [null, null, null, null]

## Fight menu background (reference battle_menu_fight).
var fight_menu : BattleMenuFight = null

## Fight knife (reference battle_menu_fight_knife).
var knife : BattleMenuFightKnife = null

## Bullets currently loaded on the board.
var bullets : Array[BattleBullet] = []

## Active Kristal-style speech bubbles owned by the battle (enemy and party dialogue).
var speech_bubbles : Array[DrBattleSpeechBubble] = []

## Enemy slots; null means the slot is empty.
var _enemies : Array[BattleEnemy] = [null, null, null]

## Enemy slots; null means the slot is empty (read-only view of _enemies).
var enemies : Array:
	get:
		return _enemies.duplicate()

## Current battle state (reference _state).
var state : int = BattleState.Menu

## State entered by goto_next_state (reference _state_next).
var next_state : int = BattleState.Menu

## Current menu; null is the reference -1 (no menu).
var menu : Variant = null

## Reference _menu_choice_button.
var menu_choice_button : int = 0

## Reference _menu_choice_enemy (index into the living enemy list).
var menu_choice_enemy : int = 0

## Reference _menu_choice_action.
var menu_choice_action : int = 0

## Reference _menu_choice_item.
var menu_choice_item : int = 0

## Reference _menu_choice_item_first.
var menu_choice_item_first : int = 0

## Port of Battle_GetMenuItemUsedLast: item id of the last item used from the menu. The reference
## initialised the field to -1 as a "nothing used yet" sentinel; item ids are strings here.
var menu_item_used_last : String = ""

# Reference accessor scripts replaced by typed members (no code of their own):
#   Battle_GetEnemyName / Battle_SetEnemyName             -> BattleEnemy.name
#   Battle_GetEnemyDEF / Battle_SetEnemyDEF               -> BattleEnemy.def
#   Battle_IsEnemyValid / Battle_IsEnemySlotValid         -> null checks on enemy_at(slot)
#   Battle_IsEnemySpareable / Battle_SetEnemySpareable    -> BattleEnemy.spareable
#   Battle_GetEnemyActionNumber / SetEnemyActionNumber    -> BattleEnemy.get_action_number()
#   Battle_GetEnemyActionName / Battle_SetEnemyActionName -> BattleEnemy.action_name(column)
#   Battle_GetEnemyCenterPosX / Battle_GetEnemyCenterPosY / Battle_SetEnemyCenterPos -> BattleEnemy.center_pos
#   Battle_ConvertEnemySlotToMenuChoiceEnemy              -> Battle.enemy_slot_for_menu_choice
#   Battle_IsBulletValid / Battle_IsSoulValid / Battle_IsTurnValid -> null checks

## Reference _menu_choice_mercy.
var menu_choice_mercy : int = 0

## Reference _menu_choice_mercy_override.
var menu_choice_mercy_override : bool = false

## Reference _menu_choice_mercy_override_number.
var menu_choice_mercy_override_number : int = 1

## Reference _menu_choice_mercy_override_name[] (objects/battle/Create_0.gml: three empty names).
var _menu_choice_mercy_override_names : Array[String] = ["", "", ""]

## Reference _menu_fight_damage.
var menu_fight_damage : int = 0

## Reference _menu_fight_anim_time in seconds.
var menu_fight_anim_time : float = 0.0

## Reference _menu_fight_damage_time in seconds.
var menu_fight_damage_time : float = 0.0

## Reference _turn_number.
var turn_number : int = 0

## Reference _turn_time in seconds.
var turn_time : float = 0.0

## Reference _menu_dialog.
var menu_dialog : String = ""
## Optional Kristal encounter-text speaker metadata for [member menu_dialog] (portrait/actor).
var menu_dialog_speaker : Dictionary = {}

## When true the DR encounter textbox presents the current first-slot dialog instantly instead
## of retyping it (Kristal setEncounterText(text, true) on ACTIONSELECT return / CANCEL).
var encounter_text_instant : bool = false

## Reference _menu_mercy_flee_enabled.
var menu_mercy_flee_enabled : bool = true

## Reference _fleeable.
var fleeable : bool = false

## Reference _turn_preparation_auto_end.
var turn_preparation_auto_end : bool = true

## Reference _dialog_auto_end.
var dialog_auto_end : bool = true

## Reference _dialog_enemy_auto_end.
var dialog_enemy_auto_end : bool = true

## Reference _reward_exp.
var reward_exp : int = 0

## Reference _reward_gold.
var reward_gold : int = 0

## Kristal Battle.used_violence: true once any enemy was defeated through violence (FIGHT/spell
## damage) rather than SPARE/PACIFY. Dark-world "You became stronger." growth only happens when
## this is true (and the encounter allows growing stronger).
var used_violence : bool = false

## EncounterDefinition.grow_stronger / Encounter:shouldGrowStronger() default. Dark-world violent
## victories only level up the player and append the growth line when this is enabled.
var encounter_grow_stronger : bool = true

## Reference _player_temp_atk.
var player_temp_atk : int = 0

## Reference _player_temp_def.
var player_temp_def : int = 0

## Reference _player_temp_spd.
var player_temp_spd : int = 0

## Reference _player_temp_inv.
var player_temp_inv : int = 0

## Raised whenever the battle state changes.
signal state_changed(state_value : int)

## Raised whenever the menu (or its absence) changes.
signal menu_changed(menu_value : Variant)

## Raised when a turn ends.
signal turn_ended

## Raised when the battle finishes; true means won/spared, false means the player died.
signal battle_ended(won : bool)

## Raised when the living enemy set changes.
signal enemies_changed

## Kristal TRANSITION/INTRO battle entry animation state.
## Set before add_child (or by EncounterService.consume_pending_battle_entry) to play the
## overworld-to-battle slide-in and weapon-draw intro before the action menu opens.
var entry_animation_requested : bool = false
var entry_party_positions : Array[Vector2] = []
var entry_enemy_position : Vector2 = Vector2.ZERO
var entry_has_enemy_position : bool = false
## Frozen overworld frame shown behind the fading-in battle background during TRANSITION.
var entry_world_snapshot : Texture2D = null
var _entry_world_snapshot_node : DrBattleEntryWorldSnapshot = null
## Reference fields (Battle:postInit / updateTransition / updateIntro).
var transitioned : bool = false
var transition_timer : float = 0.0
var intro_timer : float = 0.0
var afterimage_count : int = 0
var party_beginning_positions : Array[Vector2] = []
var battler_targets : Array[Vector2] = []
var _enemy_entry_starts : Dictionary = {}
var _enemy_entry_targets : Dictionary = {}
## Reverse exit animation state (BattleState.TransitionOut): party sprites keep their current
## texture while sliding back to their entry starts over the fading background.
var transition_out_timer : float = 0.0
var exit_afterimage_count : int = 0
var _exit_animation_started : bool = false
var _exit_won : bool = false
var _exit_party_starts : Array[Vector2] = []
var _exit_party_targets : Array[Vector2] = []
var _exit_enemy_starts : Dictionary = {}
var _exit_enemy_targets : Dictionary = {}
var _exit_world_snapshot_node : DrBattleEntryWorldSnapshot = null

var _dialog_typers : Array = [null, null]
## Source markup of each dialog slot. Kept separately from TextTyper.text_value because the typer
## rewrites its string in place when it processes {insert}/{define} macros; the DR encounter text
## drives its own typewriter from the original markup and must not restart mid-text.
var _dialog_markup : Array[String] = ["", ""]
## Victory result markup kept available while the Result UI is shown/sliding out, even if the
## hidden TextTyper reaches {end} or is freed independently of the UI Confirm.
var _result_markup : String = ""
## Speaker metadata (portrait/actor/face/offset) per dialog slot for the DR encounter textbox.
var _dialog_meta : Array[Dictionary] = [{}, {}]
var _started : bool = false
var _ended : bool = false
var _end_room_error_logged : bool = false
var _player_died : bool = false
## True while a victory Result is waiting for the BattleUi slide-out to finish before ending.
var _result_wait_for_ui_exit : bool = false


## Active battle ITEM storage helpers: light battles use the legacy ItemService `items`
## inventory, dark battles use the independent DarkInventoryService `items` storage.
func active_item_count() -> int:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return 0
	if light_world:
		var inventory : ItemInventory = boot.items.get_inventory_items() if boot.items != null else null
		return inventory.get_count() if inventory != null else 0
	return boot.dark_inventory.get_storage_count(DarkInventoryService.StorageItems) \
		if boot.dark_inventory != null else 0


func active_item_id_at(index : int) -> String:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return ""
	if light_world:
		var inventory : ItemInventory = boot.items.get_inventory_items() if boot.items != null else null
		if inventory == null or index < 0 or index >= inventory.get_count():
			return ""
		return inventory.get_at(index)
	if boot.dark_inventory == null:
		return ""
	return boot.dark_inventory.get_item_at(DarkInventoryService.StorageItems, index)


func active_item_name_at(index : int) -> String:
	var item_id : String = active_item_id_at(index)
	if item_id.is_empty():
		return ""
	var boot : GameBootstrap = GameBootstrap.instance
	if light_world:
		if boot != null and boot.items != null:
			return boot.items.get_name_or_fallback(item_id)
		return item_id
	return boot.dark_inventory.get_name_or_fallback(item_id) \
		if boot != null and boot.dark_inventory != null else item_id

## Number of living enemies (reference Battle_GetEnemyNumber).
var enemy_number : int:
	get:
		return _count_enemies()

## True while the board geometry is being tweened (reference Battle_IsBoardTransforming).
var is_board_transforming : bool:
	get:
		return board.is_transforming if board != null else false

## Draw_0.gml visibility rule of objects/battle_soul. The DR battle UI draws its own menu heart
## cursor, so the legacy board soul is hidden while the menu shell is active.
var is_soul_visible : bool:
	get:
		return state == BattleState.InTurn or state == BattleState.TurnPreparation


## Port of Battle_GetMenuChoiceMercyOverrideName(slot): slots outside 0..2 read as empty.
func get_menu_choice_mercy_override_name(slot : int) -> String:
	return _menu_choice_mercy_override_names[slot] if slot >= 0 and slot <= 2 else ""


# ---------------------------------------------------------------------------------------
# DR battle UI shell wiring (background/darkener/TensionBar/BattleUi slide state)
# ---------------------------------------------------------------------------------------

## Returns the DR defend TP gain (16, or 2 in reduced-tension battles).
func get_defend_tension() -> float:
	return 2.0 if reduced_tension else 16.0


## Public wrapper used by DrBattleFlow when the last enemy is defeated/spared by an action.
func start_victory_result() -> void:
	_win_result()


## Builds the shared BattlePartyMember roster from PartyService + PlayerService.
func _build_battle_party() -> void:
	party_members.clear()
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.party == null:
		return
	var ids : Array[StringName] = boot.party.get_party_ids()
	if ids.is_empty():
		ids = [OverworldActors.KRIS_DARK] as Array[StringName]
	var light : bool = boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT
	var count : int = mini(ids.size(), DrBattleUiTheme.MAX_PARTY_SIZE)
	for i : int in range(count):
		party_members.append(BattlePartyMember.create(String(ids[i]), light, boot))


## Kristal Battle:registerXAction(party, name, description, tp): registers an additional
## X-Action for one party member (party is the base id like "susie").
func register_x_action(party_id : String, x_action_name : String, description : String = "",
		tp : float = 0.0) -> void:
	var color : Color = Color.WHITE
	for member : BattlePartyMember in party_members:
		if member != null and (member.base_id == party_id or member.actor_id == party_id):
			color = member.xact_color
			break
	xactions.append({
		"name": x_action_name,
		"description": description,
		"party": party_id,
		"color": color,
		"tp": maxf(tp, 0.0),
		"short": false,
	})


## Builds the animated DR party battle sprites (P5) positioned by the Kristal layout formula.
func _build_party_sprites() -> void:
	for sprite : DrBattlePartySprite in party_sprites:
		if sprite != null and is_instance_valid(sprite):
			sprite.queue_free()
	party_sprites.clear()
	var count : int = party_members.size()
	for i : int in range(count):
		var member : BattlePartyMember = party_members[i]
		if member == null:
			continue
		var sprite : DrBattlePartySprite = DrBattlePartySprite.new()
		sprite.name = "PartySprite%d" % (i + 1)
		sprite.setup(self, member, i, count)
		add_child(sprite)
		party_sprites.append(sprite)


## Restores every party box head icon to its default when the enemy bullet phase starts so
## action-selection icons (attack / act / spell / item / defend...) do not linger.
func reset_party_head_icons() -> void:
	for member : BattlePartyMember in party_members:
		if member != null:
			member.reset_head_icon()


## Shows the DR action UI while the legacy menu state is active and hides it once the turn
## starts; darkens the background after the player commits an action (Kristal's enemy phase).
func _update_ui_for_state() -> void:
	if state == BattleState.Transition or state == BattleState.Intro \
			or state == BattleState.TransitionOut:
		undarken()
		return
	if state == BattleState.Menu:
		if ui != null and is_instance_valid(ui):
			ui.transition_in()
		undarken()
	elif state == BattleState.Result:
		# Keep the action UI visible through the result typewriter; BattleUi waits for Confirm
		# after typing finishes before sliding it out (Kristal Battle:onTransitionOut).
		undarken()
	else:
		# Kristal keeps BattleUI on screen throughout action resolution and the enemy turn.
		# Only the option buttons hide and the active member's raised HP box descends to rest.
		if ui != null and is_instance_valid(ui) and not ui.shown:
			ui.transition_in()
		if state == BattleState.Dialog or state == BattleState.TurnPreparation or state == BattleState.InTurn:
			darken()
		else:
			undarken()


## Port of Battle:darken(): enables the DR battle darkener (created by BattleUi).
func darken() -> void:
	if darkener == null or not is_instance_valid(darkener):
		return
	darkener.set_darkened(true)


## Port of Battle:undarken(): fades the darkener out.
func undarken() -> void:
	if darkener == null or not is_instance_valid(darkener):
		return
	if darkener.darken:
		darkener.undarken()


## The legacy bullet board is hidden on the DR action-select/menu screens, during the darkened
## enemy dialogue before the attack, and on the victory/result screen (Deltarune has no arena
## there); it reappears for the fight aiming flow, the enemy turn and board resetting.
func _update_board_visibility() -> void:
	if board == null or not is_instance_valid(board):
		return
	var show_board : bool = true
	if state == BattleState.Transition or state == BattleState.Intro \
			or state == BattleState.TransitionOut:
		show_board = false
	elif state == BattleState.Menu:
		show_board = menu != null and (int(menu) == BattleMenu.FightAim
			or int(menu) == BattleMenu.FightAnim or int(menu) == BattleMenu.FightDamage)
	elif state == BattleState.Dialog or state == BattleState.Result:
		show_board = false
	board.visible = show_board


# ---------------------------------------------------------------------------------------
# P4 party damage / enemy attacks / down state
# ---------------------------------------------------------------------------------------

## Screen position used for a party member's floating damage/heal/status popups
## (Kristal PartyBattler:statusMessage anchor + DamageNumber x+4/y+16 offset).
func party_popup_position(index : int) -> Vector2:
	var safe_index : int = clampi(index, 0, maxi(0, party_members.size() - 1))
	return DrBattlePartyPopup.party_spawn_position(self, safe_index, true)


func _active_party_indices() -> Array[int]:
	var result : Array[int] = []
	for i : int in range(party_members.size()):
		var member : BattlePartyMember = party_members[i]
		if member != null and member.is_active():
			result.append(i)
	return result


func _play_party_hurt_sound() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var path : String = DrBattleAssets.sound_path("hurt")
	if not path.is_empty():
		boot.audio.play_sound(path)
	elif boot.audio.has_sound("snd_hurt"):
		boot.audio.play_sound("snd_hurt")


## Applies enemy attack damage to the party.
## [param target_mode]: "ANY" (random active member), "ALL" (every active member) or "INDEX"
## (explicit [param target_index], falling back to a random active member if down/invalid).
## Returns the list of members actually damaged.
func hurt_party(amount : int, target_mode : String = "ANY", target_index : int = -1,
		exact : bool = false) -> Array[BattlePartyMember]:
	var hit : Array[BattlePartyMember] = []
	if amount <= 0 or DebugService.damage_blocked():
		return hit
	if party_members.is_empty():
		# Legacy fallback when no DR party state exists.
		if player != null:
			player.hurt(amount)
		return hit

	var active : Array[int] = _active_party_indices()
	if active.is_empty():
		check_party_defeat()
		return hit

	var target_indices : Array[int] = []
	var all_targets : bool = false
	var mode : String = target_mode.to_upper()
	if mode == "ALL":
		target_indices = active.duplicate()
		all_targets = true
	elif mode == "INDEX" or mode == "PARTY" or target_index >= 0:
		if target_index >= 0 and target_index < party_members.size():
			var explicit_member : BattlePartyMember = party_members[target_index]
			if explicit_member != null and explicit_member.is_active():
				target_indices.append(target_index)
		if target_indices.is_empty():
			target_indices.append(active[randi_range(0, active.size() - 1)])
	else:
		target_indices.append(active[randi_range(0, active.size() - 1)])

	for index : int in target_indices:
		if index < 0 or index >= party_members.size():
			continue
		var member : BattlePartyMember = party_members[index]
		if member == null or not member.is_active():
			continue
		var display_damage : int = member.calculate_incoming_damage(amount, all_targets, exact)
		var before : int = member.hp
		var lost : int = member.take_damage(display_damage)
		var fainted : bool = before > 0 and member.hp <= 0
		if lost > 0 or display_damage > 0:
			DrBattlePartyPopup.spawn_damage(self, index, display_damage, fainted)
			hit.append(member)

	if not hit.is_empty():
		_play_party_hurt_sound()
		var boot : GameBootstrap = GameBootstrap.instance
		if boot != null and boot.world != null and boot.world.camera != null:
			boot.world.camera.shake(2.0, 2.0, 4.0, 4.0)
		check_party_defeat()
	return hit


## Applies a bullet's damage/targeting to the party (called from BattleBullet.on_soul_collision).
func hurt_party_from_bullet(bullet : BattleBullet) -> Array[BattlePartyMember]:
	if bullet == null or not is_instance_valid(bullet):
		return []
	var amount : int = bullet.get_bullet_damage()
	var mode : String = bullet.get_target_mode()
	var target_index : int = bullet.target_party_index if mode == "INDEX" else -1
	return hurt_party(amount, mode, target_index, false)


## True when every party member is down (or the legacy player is dead with no party state).
func is_party_down() -> bool:
	if party_members.is_empty():
		return player != null and player.hp <= 0
	for member : BattlePartyMember in party_members:
		if member != null and member.is_active():
			return false
	return true


## Checks the DR party wipe condition and starts the game-over sequence only when ALL members
## are down. A single downed member (even Kris) leaves the battle running while others are up.
func check_party_defeat() -> bool:
	if _player_died or _ended:
		return false
	if not is_party_down():
		return false
	on_player_died()
	return _player_died


## Revives downed party members after a victory with ceil(max HP / 8) (Kristal autoHealAmount).
func revive_downed_party() -> void:
	for member : BattlePartyMember in party_members:
		if member == null:
			continue
		if member.hp <= 0 or member.down:
			var heal_amount : int = maxi(1, int(ceil(float(member.hp_max) / 8.0)))
			member.heal(heal_amount)
			member.down = false
			member.sleeping = false
			member.defending = false
			member.reset_head_icon()


# ---------------------------------------------------------------------------------------
# DR Tension / TP state (consumed by the TensionBar; battle actions wire gains/spends later)
# ---------------------------------------------------------------------------------------

func get_tension() -> float:
	return tension


func get_max_tension() -> float:
	return maxf(max_tension, 0.0001)


func has_reduced_tension() -> bool:
	return reduced_tension


func get_tension_preview() -> float:
	return tension_preview


func set_tension(value : float) -> void:
	tension = clampf(value, 0.0, get_max_tension())


func add_tension(amount : float) -> void:
	set_tension(tension + amount)


func spend_tension(amount : float) -> bool:
	if amount < 0.0 or amount > tension:
		return false
	set_tension(tension - amount)
	return true


func set_tension_preview(amount : float) -> void:
	tension_preview = maxf(amount, 0.0)


## Port of Battle_SetMenuChoiceMercyOverrideName(slot, name): false for an invalid slot.
func set_menu_choice_mercy_override_name(slot : int, override_name : String) -> bool:
	if slot < 0 or slot > 2:
		return false

	_menu_choice_mercy_override_names[slot] = override_name
	return true


## The 640x480 bullet canvas (reference Battle_GetBoardSurface).
func get_board_surface() -> SubViewport:
	return board.get_board_surface() if board != null else null


func _ready() -> void:
	# Create_0.gml: this node reads the pending encounter and starts the battle in Other_4.
	add_to_group(BattleGroupName)

	var boot : GameBootstrap = GameBootstrap.instance
	var encounters : EncounterService = null
	if boot != null:
		player = boot.player
		encounters = boot.encounters
		light_world = boot.party != null \
			and boot.party.get_world_mode() == OverworldRules.WorldMode.LIGHT

	if encounters != null:
		encounter_id = encounters.pending_encounter_id
		menu_dialog = encounters.get_menu_dialog(encounter_id)
		menu_dialog_speaker = encounters.get_menu_dialog_speaker(encounter_id)
		encounter_grow_stronger = encounters.get_grow_stronger(encounter_id)
		if menu_dialog.is_empty():
			menu_dialog = EncounterService.default_menu_dialog()
			menu_dialog_speaker = {}
		menu_mercy_flee_enabled = encounters.is_menu_mercy_flee_enabled(encounter_id)
		var entry_info : Dictionary = encounters.consume_pending_battle_entry()
		if not entry_info.is_empty():
			entry_animation_requested = true
			var positions_value : Variant = entry_info.get("party_positions", [])
			if positions_value is Array:
				entry_party_positions.clear()
				for position_value : Variant in positions_value as Array:
					if position_value is Vector2:
						entry_party_positions.append(position_value as Vector2)
			entry_has_enemy_position = bool(entry_info.get("has_enemy_position", false))
			var enemy_pos_value : Variant = entry_info.get("enemy_position", Vector2.ZERO)
			if enemy_pos_value is Vector2:
				entry_enemy_position = enemy_pos_value as Vector2
			var snapshot_value : Variant = entry_info.get("world_snapshot", null)
			if snapshot_value is Texture2D:
				entry_world_snapshot = snapshot_value as Texture2D
	else:
		encounter_id = 0
		menu_dialog = EncounterService.default_menu_dialog()
		menu_dialog_speaker = {}
		encounter_grow_stronger = true
		menu_mercy_flee_enabled = true

	if entry_animation_requested:
		# Kristal Battle:postInit("TRANSITION"): the action menu opens only after the slide-in
		# and the weapon-draw INTRO have completed.
		state = BattleState.Transition
		next_state = BattleState.Menu

	# Arm the player's battle flags/temps before the party members sync their ATK/DEF from them.
	if player != null:
		player.set_battle_active(true)
		player.clear_battle_temps()
		player.set_battle_temps(player_temp_atk, player_temp_def, player_temp_spd, player_temp_inv)
		player.died.connect(on_player_died)

	# P3 shared party state must exist before BattleUi/BattleUiModel read the roster.
	_build_battle_party()
	# P5 animated party battle sprites (siblings of UI/enemies, always visible during battle).
	_build_party_sprites()

	# Other_4.gml: fader, board, UI, buttons, soul.
	fader = BattleFader.new()
	fader.name = "Fader"
	add_child(fader)

	board = BattleBoard.new()
	board.name = "Board"
	add_child(board)

	ui = BattleUi.new()
	ui.name = "Ui"
	ui.battle = self
	add_child(ui)

	# P3 DR action-selection / queue / attack-timing controller (adds its attack layer to BattleUi).
	dr_flow = DrBattleFlow.new()
	dr_flow.name = "DrBattleFlow"
	dr_flow.battle = self
	add_child(dr_flow)

	# The legacy UT four menu buttons are replaced by the DR action boxes inside BattleUi. The
	# `buttons` array stays for reference compatibility (null entries) while the old input flow
	# still drives menu_choice_button / menu.
	for slot : int in range(buttons.size()):
		buttons[slot] = null

	set_soul("battle_soul_red")

	# Other_4.gml: BGM_Play(5, encounter bgm).
	if encounters != null and boot != null and boot.audio != null:
		var bgm : String = encounters.get_bgm(encounter_id)
		if not bgm.is_empty():
			boot.audio.play_bgm(5, bgm)

	# Three enemy slots, empty ones stay null.
	for slot : int in range(EnemySlotCount):
		var enemy_id : String = encounters.get_enemy(encounter_id, slot) if encounters != null else ""
		set_enemy(enemy_id, slot)

	if entry_animation_requested:
		# Kristal TRANSITION: party/enemy battlers slide into their target positions over 10
		# ticks with AfterImage ghosts, then INTRO plays the weapon-draw pose for 13 ticks before
		# entering ACTIONSELECT (our BattleState.Menu, which also slides the BattleUI in).
		set_next_state(BattleState.Menu)
		call_enemy_event(BattleEnemyEvent.BattleStart)
		_setup_battle_entry()
		_started = true
		print("[Battle] initialized. Encounter ID ", encounter_id, ", enemies=", enemy_number, ", state=", state, ", menu=", menu)
		return

	# Other_4.gml: SetNextState(MENU), CallEnemyEvent(BATTLE_START), GotoNextState().
	set_next_state(BattleState.Menu)
	call_enemy_event(BattleEnemyEvent.BattleStart)
	_started = true
	goto_next_state()

	# objects/battle/Other_4.gml: show_debug_message("Battle initialized. Encounter ID " + _encounter)
	print("[Battle] initialized. Encounter ID ", encounter_id, ", enemies=", enemy_number, ", state=", state, ", menu=", menu)


## CleanUp_0.gml: unsubscribe from the player service.
func _exit_tree() -> void:
	if player != null and is_instance_valid(player):
		if player.died.is_connected(on_player_died):
			player.died.disconnect(on_player_died)
		# Player_IsInBattle is instance_exists(battle): once the battle leaves the tree the player
		# is no longer in battle even when it left through death / a room change instead of EndBattle.
		player.set_battle_active(false)


func _process(delta : float) -> void:
	if not _started or _ended:
		return

	_update_menu_fight_timers(delta)
	if dr_flow != null and dr_flow.enabled:
		dr_flow.tick(delta)
	_update_state(delta)
	# The reference places the soul right after the menu input has moved the choice
	# (objects/battle/Step_0.gml), so the refresh runs after the state step.
	_update_menu_soul()

	if state != BattleState.Result and state != BattleState.Transition and state != BattleState.Intro \
			and state != BattleState.TransitionOut \
			and enemy_number == 0 \
			and not (dr_flow != null and dr_flow.enabled and dr_flow.blocks_auto_victory()):
		_win_result()


# ---------------------------------------------------------------- enemies

## Battle_SetEnemy: instantiates one enemy slot from an encounter enemy id. The reference checks
## Battle_IsEnemyValid (object_exists + GetObjectBase == battle_enemy) before touching the slot, so
## an unknown id is rejected and leaves whatever was in the slot untouched.
func set_enemy(object_name : String, slot : int) -> bool:
	if slot < 0 or slot >= EnemySlotCount:
		return false
	if object_name.is_empty():
		return false

	var script : Script = _resolve_script(object_name)
	var is_custom : bool = script != null and script != BattleEnemy
	var enemy_script : Script = script if is_custom else null
	if is_custom:
		# typeof check that mirrors C# BattleEnemy.IsAssignableFrom(type), without instantiating.
		var base_script : Variant = script
		var derives : bool = false
		while base_script is Script:
			if base_script == BattleEnemy:
				derives = true
				break
			base_script = (base_script as Script).get_base_script()
		is_custom = derives
	var is_default : bool = object_name == EncounterService.DefaultEnemyId
	if not is_custom and not is_default:
		return false

	var existing : BattleEnemy = _enemies[slot]
	if existing != null:
		if existing.defeated.is_connected(_on_enemy_defeated):
			existing.defeated.disconnect(_on_enemy_defeated)
		if is_instance_valid(existing):
			existing.queue_free()
		_enemies[slot] = null

	var enemy : BattleEnemy
	if is_custom and enemy_script != null:
		enemy = enemy_script.new() as BattleEnemy
	else:
		enemy = BattleEnemyDummy.new()
	if enemy == null:
		return false

	enemy.battle = self
	enemy.slot = slot
	enemy.defeated.connect(_on_enemy_defeated)

	# P6 Kristal Encounter:addEnemy layout: existing enemies shift (-10,-45), and the new enemy
	# is placed at (550 + 10*n, 200 + 45*n) where n is the number of already-active enemies.
	var existing_count : int = 0
	for other_slot : int in range(EnemySlotCount):
		var other : BattleEnemy = _enemies[other_slot]
		if other == null or other_slot == slot:
			continue
		existing_count += 1
		other.position += Vector2(-10.0, -45.0)
		other.refresh_center_pos()

	_enemies[slot] = enemy
	enemy.position = Vector2(550.0 + 10.0 * float(existing_count),
		200.0 + 45.0 * float(existing_count))
	enemy.center_pos = enemy.position

	add_child(enemy)
	enemy.refresh_center_pos()
	enemy.notify(BattleEnemyEvent.Init)
	enemies_changed.emit()
	return true


## Battle_RemoveEnemy: clears the slot data of an enemy. The reference only resets the slot
## fields (slot / enemy / name / spareable / actions / centre / defence); destroying the node is
## the job of the content that removed it (see _on_enemy_defeated).
func remove_enemy(slot : int) -> void:
	if slot < 0 or slot >= EnemySlotCount:
		return
	var enemy : BattleEnemy = _enemies[slot]
	if enemy == null:
		return
	if enemy.defeated.is_connected(_on_enemy_defeated):
		enemy.defeated.disconnect(_on_enemy_defeated)
	enemy.slot = -1
	enemy.center_pos = Vector2.ZERO
	enemy.spareable = false
	_enemies[slot] = null
	enemies_changed.emit()


## Battle_GetEnemy: returns the enemy in a slot (null when empty).
func enemy_at(slot : int) -> BattleEnemy:
	return _enemies[slot] if slot >= 0 and slot < EnemySlotCount else null


## Battle_ConvertMenuChoiceEnemyToEnemySlot: menu index -> enemy slot.
func enemy_slot_for_menu_choice(choice : int) -> int:
	var index : int = 0
	for slot : int in range(EnemySlotCount):
		if _enemies[slot] == null:
			continue
		if index == choice:
			return slot
		index += 1
	return -1


## Living enemy addressed by a menu choice index.
func enemy_for_menu_choice(choice : int) -> BattleEnemy:
	return enemy_at(enemy_slot_for_menu_choice(choice))


func _count_enemies() -> int:
	var count : int = 0
	for enemy : BattleEnemy in _enemies:
		if enemy != null:
			count += 1
	return count


func _on_enemy_defeated(enemy : BattleEnemy) -> void:
	if not is_instance_valid(enemy):
		return
	# Kristal EnemyBattler:defeat(reason, violent=true) for FIGHT/spell damage defeats.
	used_violence = true
	var slot : int = enemy.slot
	reward_exp += enemy.get_exp_reward()
	reward_gold += enemy.get_gold_reward()

	var particles : BattleDeathParticle = BattleDeathParticle.new()
	particles.name = "DeathParticle"
	particles.battle = self
	particles.sprite_name = enemy.get_sprite_name()
	particles.position = enemy.center_pos
	add_child(particles)

	remove_enemy(slot)
	# The reference base object leaves the instance alive after Battle_RemoveEnemy; P6 plays the
	# DR enemy defeat animation/fade on the sprite before freeing the removed enemy node.
	if is_instance_valid(enemy):
		enemy.begin_defeat()


## Non-violent enemy removal used by SPARE and Pacify (Kristal EnemyBattler:spare/defeat).
## Rewards match normal defeat, but the visual presentation is the spare flash/fade and no death
## particles are spawned. The enemy leaves its slot immediately so later actions retarget.
func spare_enemy(enemy : BattleEnemy, pacified : bool = false) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if enemy.hp <= 0.0 or enemy.slot < 0 or enemy.slot >= EnemySlotCount:
		return false
	var slot : int = enemy.slot
	reward_exp += enemy.get_exp_reward()
	reward_gold += enemy.get_gold_reward()
	enemy.hp = 0.0
	remove_enemy(slot)
	if is_instance_valid(enemy):
		enemy.begin_spare(pacified)
	return true


## Resolves a GameMaker object id ("battle_enemy", "froggit", "froggit_special", ...) to its ported
## GDScript class: the class_name is the PascalCase of the snake id. Falls back to null when no
## script with that global class name exists (C# Type.GetType equivalent).
static func _resolve_script(object_name : String) -> Script:
	if object_name.contains("."):
		return null
	var pascal : String = _to_pascal_case(object_name)
	for entry : Dictionary in ProjectSettings.get_global_class_list():
		if String(entry.get("class", "")) != pascal:
			continue
		return load(String(entry.get("path", ""))) as Script
	return null


static func _to_pascal_case(snake : String) -> String:
	var builder : String = ""
	for part : String in snake.split("_", false):
		builder += part.substr(0, 1).to_upper() + part.substr(1)
	return builder


# ------------------------------------------------------------------- soul

## Battle_SetSoul: replaces the soul with a new soul object. The reference requires
## Battle_IsSoulValid (object_exists + GetObjectBase == battle_soul); an unknown id is rejected
## and the current soul stays.
func set_soul(object_name : String) -> bool:
	var script : Script = _resolve_script(object_name)
	if script == null:
		return false
	# AssignableFrom(BattleSoul) without instantiating.
	var base_script : Variant = script
	var derives : bool = false
	while base_script is Script:
		if base_script == BattleSoul:
			derives = true
			break
		base_script = (base_script as Script).get_base_script()
	if not derives:
		return false

	# Battle_SetSoul.gml: the new soul inherits the old soul's x/y (0,0 when there was none).
	var position_value : Vector2 = Vector2(soul.x, soul.y) if soul != null else Vector2.ZERO
	if soul != null and is_instance_valid(soul):
		soul.queue_free()

	var new_soul : BattleSoul = script.new() as BattleSoul
	if new_soul == null:
		return false

	new_soul.name = "Soul"
	new_soul.battle = self
	soul = new_soul
	add_child(new_soul)
	new_soul.x = position_value.x
	new_soul.y = position_value.y
	return true


# ------------------------------------------------------------------ state

## Battle_EndMenu flee roll: round(value / 100) with GML's banker's rounding (50 fails, 51 succeeds).
static func is_flee_roll_successful(value : int) -> bool:
	return roundf(value / 100.0) != 0.0


## Battle_SetState: performs the entry side effects of a state.
func set_state(state_value : int) -> void:
	state = state_value
	state_changed.emit(state_value)

	_update_ui_for_state()
	_update_board_visibility()

	match state_value:
		BattleState.Transition:
			pass

		BattleState.Intro:
			_on_intro_state()

		BattleState.TransitionOut:
			_on_transition_out_state()

		BattleState.Menu:
			# Battle_SetState.gml menu branch.
			_result_wait_for_ui_exit = false
			set_next_state(BattleState.Dialog)
			set_menu_choice_enemy(0, false)
			set_menu_choice_action(0, false)
			set_menu(BattleMenu.ButtonSlot, false)
			call_enemy_event(BattleEnemyEvent.MenuStart)

		BattleState.Dialog:
			set_next_state(BattleState.TurnPreparation)
			call_enemy_event(BattleEnemyEvent.DialogStart)
			# Reference battle/Step_0 only checks instance_exists(battle_dialog_enemy) here; no code ever
			# creates that object, so no bubble is spawned (parity with the reference's dead object).

		BattleState.TurnPreparation:
			set_next_state(BattleState.InTurn)
			_cancel_arena_runtime_tweens()
			reset_party_head_icons()
			_ensure_turn()
			call_enemy_event(BattleEnemyEvent.TurnPreparationStart)
			_notify_turn(BattleTurnEvent.TurnPreparationStart)

			# Battle_SetState.gml: only the turn information configured by enemy content drives
			# the board, soul and timer. No engine-side attack/wave selection happens.
			turn_time = get_turn_info(BattleTurnIndex.TurnTime, 0.0)
			if dr_flow != null and dr_flow.enabled and board != null:
				# Kristal DEFENDINGBEGIN: snap the arena to the requested rect first, then play
				# the Arena:onAdd spin/scale/fade-in and place the soul at that same centre.
				# Tweening the board at the same time made the arena drift while spinning and let
				# the old board clamping push the soul away from the centre.
				set_arena_geometry_from_turn_info()
				board.begin_arena_open()
				_place_soul_for_turn()
			else:
				_place_soul_for_turn()
				_transform_board(false)
			if player != null:
				player.set_battle_temps(player_temp_atk, player_temp_def, player_temp_spd, player_temp_inv)

		BattleState.InTurn:
			set_next_state(BattleState.BoardResetting)
			reset_party_head_icons()
			if dr_flow != null and dr_flow.enabled:
				# Arena is fully open now; re-affirm the soul centre in case content/test started
				# the turn directly from another state.
				_place_soul_for_turn()
			# TURN_START is the UT hook: enemies spawn their attack bullets synchronously here.
			call_enemy_event(BattleEnemyEvent.TurnStart)
			_notify_turn(BattleTurnEvent.TurnStart)

		BattleState.BoardResetting:
			set_next_state(BattleState.Menu)
			_cancel_arena_runtime_tweens()
			if dr_flow != null and dr_flow.enabled and board != null:
				# Kristal DEFENDINGEND: Arena:onRemove spin/scale/fade-out; Menu hides the
				# board once the close animation has completed (no simultaneous board tween).
				board.begin_arena_close()
			else:
				_transform_board(true)
			call_enemy_event(BattleEnemyEvent.BoardResettingStart)

		BattleState.Result:
			_cancel_arena_runtime_tweens()
			set_next_state(BattleState.Result)

	if state_value == BattleState.Menu and dr_flow != null and dr_flow.enabled:
		dr_flow.begin_turn()


## Battle_SetNextState.
func set_next_state(state_value : int) -> void:
	next_state = state_value


## Battle_GotoNextState.
func goto_next_state() -> void:
	set_state(next_state)


## Applies the turn's SOUL spawn position relative to the current arena/board center.
func _place_soul_for_turn() -> void:
	if soul == null or board == null:
		return
	# Enemy content sets the target board rect in TURN_PREPARATION_START; place the soul against
	# that target so it starts inside the arena while the UT board tween moves/sizes the board.
	var target_x : float = get_turn_info(BattleTurnIndex.BoardX, board.x)
	var target_y : float = get_turn_info(BattleTurnIndex.BoardY, board.y)
	soul.x = target_x + get_turn_info(BattleTurnIndex.SoulX, 0.0)
	soul.y = target_y + get_turn_info(BattleTurnIndex.SoulY, 0.0)


## Changes only the arena centre at runtime (enemy attack content can call this during InTurn).
## The current width/height is preserved. Coordinates are the arena centre in screen space.
## speed is in pixels per second; <= 0 snaps immediately. Positive speed animates over
## distance/speed seconds using the template's static Easing family (AnimTween/AnimEase).
func set_arena_position(center_x : float, center_y : float, speed : float = 0.0,
		tween_type : int = AnimTween.Linear, ease_type : int = AnimEase.InOut) -> void:
	if board == null or not is_instance_valid(board):
		return
	var target : Vector2 = Vector2(center_x, center_y)
	var current : Vector2 = Vector2(board.x, board.y)
	if speed > 0.0:
		if not _arena_position_tween.is_empty() \
				and (_arena_position_tween["target"] as Vector2).distance_to(target) <= 0.0001:
			return
		var distance : float = current.distance_to(target)
		if distance <= 0.0001:
			_arena_position_tween.clear()
			return
		_arena_position_tween = {
			"start": current,
			"target": target,
			"elapsed": 0.0,
			"duration": distance / speed,
			"tween_type": tween_type,
			"ease_type": ease_type,
		}
		return
	_arena_position_tween.clear()
	board.set_arena_geometry(center_x, center_y, board.left, board.right, board.up, board.down)


## Changes only the arena size at runtime (enemy attack content can call this during InTurn).
## The current centre is preserved. Omit [param height] to use a square arena.
## speed is in pixels per second; <= 0 snaps immediately. Positive speed animates over
## max(width change, height change) / speed seconds using the template's static Easing family.
func set_arena_size(width : float, height : float = -1.0, speed : float = 0.0,
		tween_type : int = AnimTween.Linear, ease_type : int = AnimEase.InOut) -> void:
	if board == null or not is_instance_valid(board):
		return
	if height < 0.0:
		height = width
	width = maxf(0.0, width)
	height = maxf(0.0, height)
	var current_width : float = board.left + board.right
	var current_height : float = board.up + board.down
	if speed > 0.0:
		if not _arena_size_tween.is_empty() \
				and _arena_size_tween["target"] == Vector2(width, height):
			return
		var max_change : float = maxf(absf(width - current_width), absf(height - current_height))
		if max_change <= 0.0001:
			_arena_size_tween.clear()
			return
		_arena_size_tween = {
			"start": Vector2(current_width, current_height),
			"target": Vector2(width, height),
			"elapsed": 0.0,
			"duration": max_change / speed,
			"tween_type": tween_type,
			"ease_type": ease_type,
		}
		return
	_arena_size_tween.clear()
	var half_width : float = width * 0.5
	var half_height : float = height * 0.5
	board.set_arena_geometry(board.x, board.y, half_width, half_width, half_height, half_height)


## Stops any runtime arena position/size animations (state change / immediate snap).
func _cancel_arena_runtime_tweens() -> void:
	_arena_position_tween.clear()
	_arena_size_tween.clear()


## Advances runtime arena animations with the template's static easing curves.
func _update_arena_runtime_tweens(delta : float) -> void:
	if board == null or not is_instance_valid(board):
		_arena_position_tween.clear()
		_arena_size_tween.clear()
		return
	var step_delta : float = maxf(0.0, delta)
	if not _arena_position_tween.is_empty():
		var pos_state : Dictionary = _arena_position_tween
		pos_state["elapsed"] = float(pos_state.get("elapsed", 0.0)) + step_delta
		var pos_duration : float = float(pos_state.get("duration", 0.0))
		var pos_progress : float = 1.0 if pos_duration <= 0.0 \
			else clampf(float(pos_state["elapsed"]) / pos_duration, 0.0, 1.0)
		var start_pos : Vector2 = pos_state["start"] as Vector2
		var target_pos : Vector2 = pos_state["target"] as Vector2
		var pos_x : float = Easing.tween_float(start_pos.x, target_pos.x, pos_progress,
			int(pos_state["tween_type"]), int(pos_state["ease_type"]))
		var pos_y : float = Easing.tween_float(start_pos.y, target_pos.y, pos_progress,
			int(pos_state["tween_type"]), int(pos_state["ease_type"]))
		board.set_arena_geometry(pos_x, pos_y, board.left, board.right, board.up, board.down)
		if pos_progress >= 1.0:
			_arena_position_tween.clear()
	if not _arena_size_tween.is_empty():
		var size_state : Dictionary = _arena_size_tween
		size_state["elapsed"] = float(size_state.get("elapsed", 0.0)) + step_delta
		var size_duration : float = float(size_state.get("duration", 0.0))
		var size_progress : float = 1.0 if size_duration <= 0.0 \
			else clampf(float(size_state["elapsed"]) / size_duration, 0.0, 1.0)
		var start_size : Vector2 = size_state["start"] as Vector2
		var target_size : Vector2 = size_state["target"] as Vector2
		var current_width : float = Easing.tween_float(start_size.x, target_size.x, size_progress,
			int(size_state["tween_type"]), int(size_state["ease_type"]))
		var current_height : float = Easing.tween_float(start_size.y, target_size.y, size_progress,
			int(size_state["tween_type"]), int(size_state["ease_type"]))
		var half_width : float = maxf(0.0, current_width) * 0.5
		var half_height : float = maxf(0.0, current_height) * 0.5
		board.set_arena_geometry(board.x, board.y, half_width, half_width, half_height, half_height)
		if size_progress >= 1.0:
			_arena_size_tween.clear()


## Applies the Kristal arena geometry from the current turn info. Dummy/content sets the
## centered 142x142 rect; without content values this falls back to the DR arena defaults.
func set_arena_geometry_from_turn_info() -> void:
	if board == null or not is_instance_valid(board):
		return
	var center_x : float = get_turn_info(BattleTurnIndex.BoardX, DrBattleUiTheme.ARENA_CENTER_X)
	var center_y : float = get_turn_info(BattleTurnIndex.BoardY, DrBattleUiTheme.ARENA_CENTER_Y)
	var half_left : float = get_turn_info(BattleTurnIndex.BoardLeft, DrBattleUiTheme.ARENA_WIDTH * 0.5)
	var half_right : float = get_turn_info(BattleTurnIndex.BoardRight, DrBattleUiTheme.ARENA_WIDTH * 0.5)
	var half_up : float = get_turn_info(BattleTurnIndex.BoardUp, DrBattleUiTheme.ARENA_HEIGHT * 0.5)
	var half_down : float = get_turn_info(BattleTurnIndex.BoardDown, DrBattleUiTheme.ARENA_HEIGHT * 0.5)
	board.set_arena_geometry(center_x, center_y, half_left, half_right, half_up, half_down)


## Battle_SetState board move/size tween block, shared by TURN_PREPARATION and BOARD_RESETTING.
func _transform_board(reset : bool) -> void:
	var battle_board : BattleBoard = board
	var boot : GameBootstrap = GameBootstrap.instance
	var anim : AnimService = boot.anim if boot != null else null
	if battle_board == null or anim == null:
		return

	var x_old : float = battle_board.x
	var y_old : float = battle_board.y
	var up_old : float = battle_board.up
	var down_old : float = battle_board.down
	var left_old : float = battle_board.left
	var right_old : float = battle_board.right

	var x_target : float = get_turn_info(BattleTurnIndex.BoardResetX if reset else BattleTurnIndex.BoardX, BattleBoardDefault.X)
	var y_target : float = get_turn_info(BattleTurnIndex.BoardResetY if reset else BattleTurnIndex.BoardY, BattleBoardDefault.Y)
	var up_target : float = get_turn_info(BattleTurnIndex.BoardResetUp if reset else BattleTurnIndex.BoardUp, BattleBoardDefault.Up)
	var down_target : float = get_turn_info(BattleTurnIndex.BoardResetDown if reset else BattleTurnIndex.BoardDown, BattleBoardDefault.Down)
	var left_target : float = get_turn_info(BattleTurnIndex.BoardResetLeft if reset else BattleTurnIndex.BoardLeft, BattleBoardDefault.Left)
	var right_target : float = get_turn_info(BattleTurnIndex.BoardResetRight if reset else BattleTurnIndex.BoardRight, BattleBoardDefault.Right)

	var move_tween : int = int(get_turn_info(BattleTurnIndex.BoardResetMoveTween if reset else BattleTurnIndex.BoardMoveTween, float(AnimTween.Linear)))
	var move_ease : int = int(get_turn_info(BattleTurnIndex.BoardResetMoveEase if reset else BattleTurnIndex.BoardMoveEase, float(AnimEase.Out)))
	var move_mode : int = int(get_turn_info(BattleTurnIndex.BoardResetMoveMode if reset else BattleTurnIndex.BoardMoveMode, float(BattleTurnBoardTransformMode.Speed)))
	var move_speed : float = get_turn_info(BattleTurnIndex.BoardResetMoveSpeed if reset else BattleTurnIndex.BoardMoveSpeed, 10.0)
	var move_duration_frames : float = get_turn_info(BattleTurnIndex.BoardResetMoveDuration if reset else BattleTurnIndex.BoardMoveDuration, 30.0)

	var size_tween : int = int(get_turn_info(BattleTurnIndex.BoardResetSizeTween if reset else BattleTurnIndex.BoardSizeTween, float(AnimTween.Linear)))
	var size_ease : int = int(get_turn_info(BattleTurnIndex.BoardResetSizeEase if reset else BattleTurnIndex.BoardSizeEase, float(AnimEase.Out)))
	var size_mode : int = int(get_turn_info(BattleTurnIndex.BoardResetSizeMode if reset else BattleTurnIndex.BoardSizeMode, float(BattleTurnBoardTransformMode.Speed)))
	var size_speed : float = get_turn_info(BattleTurnIndex.BoardResetSizeSpeed if reset else BattleTurnIndex.BoardSizeSpeed, 10.0)
	var size_duration_frames : float = get_turn_info(BattleTurnIndex.BoardResetSizeDuration if reset else BattleTurnIndex.BoardSizeDuration, 30.0)

	_tween_board_property(anim, battle_board, "x", x_old, x_target - x_old, move_mode, move_tween, move_ease, move_speed, move_duration_frames)
	_tween_board_property(anim, battle_board, "y", y_old, y_target - y_old, move_mode, move_tween, move_ease, move_speed, move_duration_frames)
	_tween_board_property(anim, battle_board, "up", up_old, up_target - up_old, size_mode, size_tween, size_ease, size_speed, size_duration_frames)
	_tween_board_property(anim, battle_board, "down", down_old, down_target - down_old, size_mode, size_tween, size_ease, size_speed, size_duration_frames)
	_tween_board_property(anim, battle_board, "left", left_old, left_target - left_old, size_mode, size_tween, size_ease, size_speed, size_duration_frames)
	_tween_board_property(anim, battle_board, "right", right_old, right_target - right_old, size_mode, size_tween, size_ease, size_speed, size_duration_frames)


static func _tween_board_property(anim : AnimService, battle_board : BattleBoard, property : String, start : float, change : float,
		mode : int, tween : int, ease : int, speed : float, duration_frames : float) -> void:
	# Battle_SetState.gml:65-82 / 124-140 creates all six tweens unconditionally, with a frame
	# count of round(abs(change/speed)) (banker's rounding, like GML round) or the configured
	# duration. A zero-frame tween still exists until the next Anim_Step (Anim_Create.gml:35 only
	# rejects negative durations), so an unchanged board is still "transforming" for the rest of
	# this frame - TURN_PREPARATION therefore always lasts at least one frame.
	var frames : float = roundf(absf(change / speed)) if mode == BattleTurnBoardTransformMode.Speed else duration_frames
	if frames < 0.0:
		return

	anim.tween(battle_board, property, tween, ease, start, change, frames / GameConstants.FramesPerSecond)


## Battle_SetTurnInfo.
func set_turn_info(slot : int, value : float) -> void:
	_turn_info[slot] = value


## Battle_GetTurnInfo.
func get_turn_info(slot : int, fallback : float = 0.0) -> float:
	if _turn_info.has(slot):
		return float(_turn_info[slot])
	return fallback


## Battle: makes sure a live battle_turn exists for this turn (the reference's TURN_END destroys it).
func _ensure_turn() -> void:
	if turn != null and is_instance_valid(turn):
		return
	turn = BattleTurn.new()
	turn.name = "Turn"
	add_child(turn)


## Battle: with(battle_turn) event_user(event) guarded by instance_exists(battle_turn).
func _notify_turn(battle_turn_event : int) -> void:
	if turn == null or not is_instance_valid(turn):
		return
	turn.notify(battle_turn_event)


## Battle_EndDialog.
func end_dialog() -> bool:
	if state != BattleState.Dialog:
		return false

	# Kristal DIALOGUEEND: DEFEND actions enter the defending pose after enemy dialogue and before
	# the arena / enemy turn begins.
	if dr_flow != null and dr_flow.enabled:
		dr_flow.apply_defends_for_dialogue_end()
	clear_speech_bubbles()
	_clear_dialogs()
	call_enemy_event(BattleEnemyEvent.DialogEnd)
	goto_next_state()
	return true


## Battle_EndTurnPreparation.
func end_turn_preparation() -> bool:
	if state != BattleState.TurnPreparation:
		return false

	call_enemy_event(BattleEnemyEvent.TurnPreparationEnd)
	_notify_turn(BattleTurnEvent.TurnPreparationEnd)
	goto_next_state()
	return true


## Battle_EndTurn.
func end_turn() -> bool:
	if state != BattleState.InTurn:
		return false

	turn_number += 1
	call_enemy_event(BattleEnemyEvent.TurnEnd)
	_notify_turn(BattleTurnEvent.TurnEnd)
	# Other_13 destroys the battle_turn instance on TURN_END.
	turn = null

	for item : Variant in bullets.duplicate():
		if is_instance_valid(item):
			(item as BattleBullet).on_turn_end()
	bullets.clear()

	turn_ended.emit()
	goto_next_state()
	return true


# ------------------------------------------------------------------- battle entry (TRANSITION/INTRO)

## Configures the Kristal TRANSITION start after the party sprites and enemies have been built at
## their target positions: party/enemy battlers start from their captured overworld screen
## positions (or off-screen right for queued enemies) and the sprites play their transition clips.
func _setup_battle_entry() -> void:
	party_beginning_positions.clear()
	battler_targets.clear()
	for i : int in range(party_sprites.size()):
		var sprite : DrBattlePartySprite = party_sprites[i]
		if sprite == null:
			party_beginning_positions.append(Vector2.ZERO)
			battler_targets.append(Vector2.ZERO)
			continue
		var target : Vector2 = sprite.position
		battler_targets.append(target)
		# Kristal createPartyBattlers: use the captured world character screen position; a
		# member with no world character starts from the screen centre (320, 240).
		var start : Vector2 = Vector2(
			float(GameConstants.ViewWidth) * 0.5, float(GameConstants.ViewHeight) * 0.5)
		if i < entry_party_positions.size():
			start = entry_party_positions[i]
		party_beginning_positions.append(start)
		sprite.position = start
		sprite.play_animation("transition", true)

	# Freeze-frame of the overworld sits under DrBattleBackground (z=100) during TRANSITION:
	# BattleBackground draws its black overlay alpha 0->1 over this frame (world dims) while its
	# grid alpha rises 0->1, then the UI appears only after INTRO (Menu).
	if entry_world_snapshot != null:
		_entry_world_snapshot_node = DrBattleEntryWorldSnapshot.new()
		_entry_world_snapshot_node.name = "EntryWorldSnapshot"
		_entry_world_snapshot_node.setup(entry_world_snapshot)
		add_child(_entry_world_snapshot_node)

	_enemy_entry_starts.clear()
	_enemy_entry_targets.clear()
	var used_world_position : bool = false
	for slot : int in range(EnemySlotCount):
		var enemy : BattleEnemy = _enemies[slot]
		if enemy == null or not is_instance_valid(enemy):
			continue
		var target : Vector2 = enemy.position
		var start : Vector2 = Vector2(
			float(GameConstants.ViewWidth) + ENTRY_ENEMY_OFFSCREEN_OFFSET, target.y)
		if entry_has_enemy_position and not used_world_position:
			start = entry_enemy_position
			used_world_position = true
		_enemy_entry_targets[enemy] = target
		_enemy_entry_starts[enemy] = start
		enemy.position = start
		enemy.refresh_center_pos()

	transitioned = true
	transition_timer = 0.0
	intro_timer = 0.0
	afterimage_count = 0
	_update_ui_for_state()
	_update_board_visibility()


## Battle:onIntroState: impact + weapon pull sounds and the party's battle/intro animation.
func _on_intro_state() -> void:
	intro_timer = 0.0
	_play_entry_sound("impact", 0.7)
	_play_entry_sound("weaponpull_fast", 0.8)
	for sprite : DrBattlePartySprite in party_sprites:
		if sprite != null and is_instance_valid(sprite):
			sprite.play_animation("intro", true)


func _play_entry_sound(sound_name : String, volume_linear : float = 1.0) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var path : String = DrBattleAssets.sound_path(sound_name)
	if not path.is_empty():
		boot.audio.play_sfx(path, volume_linear)


## Battle:updateTransition: spawn AfterImage ghosts at every 1/10th waypoint, interpolate party and
## enemies from their start to target positions over 10 reference ticks, then enter INTRO.
func _update_entry_transition(delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	while afterimage_count < int(floor(transition_timer)):
		var progress : float = float(afterimage_count + 1) / ENTRY_TRANSITION_TICKS
		for i : int in range(party_sprites.size()):
			var sprite : DrBattlePartySprite = party_sprites[i]
			if sprite == null or i >= party_beginning_positions.size() or i >= battler_targets.size():
				continue
			var ghost_position : Vector2 = party_beginning_positions[i].lerp(battler_targets[i], progress)
			_spawn_entry_afterimage(sprite, ghost_position)
		afterimage_count += 1

	transition_timer += dt_mult
	if transition_timer >= ENTRY_TRANSITION_TICKS:
		transition_timer = ENTRY_TRANSITION_TICKS
		# At 10 ticks DrBattleBackground alpha reaches 1.0 (fully covering the frozen world);
		# after that the world stays hidden for the rest of battle (Kristal Battle:isWorldHidden).
		_free_entry_world_snapshot()
		set_state(BattleState.Intro)

	var t : float = clampf(transition_timer / ENTRY_TRANSITION_TICKS, 0.0, 1.0)
	for i : int in range(party_sprites.size()):
		var sprite : DrBattlePartySprite = party_sprites[i]
		if sprite != null and i < party_beginning_positions.size() and i < battler_targets.size():
			sprite.position = party_beginning_positions[i].lerp(battler_targets[i], t)
	for slot : int in range(EnemySlotCount):
		var enemy : BattleEnemy = _enemies[slot]
		if enemy == null or not is_instance_valid(enemy):
			continue
		if _enemy_entry_starts.has(enemy) and _enemy_entry_targets.has(enemy):
			enemy.position = (_enemy_entry_starts[enemy] as Vector2).lerp(
				_enemy_entry_targets[enemy] as Vector2, t)
			enemy.refresh_center_pos()


func _free_entry_world_snapshot() -> void:
	if _entry_world_snapshot_node != null and is_instance_valid(_entry_world_snapshot_node):
		_entry_world_snapshot_node.queue_free()
	_entry_world_snapshot_node = null


func _spawn_entry_afterimage(sprite : DrBattlePartySprite, at_position : Vector2) -> void:
	if sprite == null or sprite.current_texture == null:
		return
	var ghost : DrBattleAfterImage = DrBattleAfterImage.new()
	ghost.name = "EntryAfterImage"
	ghost.setup(sprite.current_texture, sprite.get_frame_draw_rect(), sprite.scale, at_position,
		ENTRY_AFTERIMAGE_ALPHA, ENTRY_AFTERIMAGE_FADE_SPEED)
	add_child(ghost)


## Battle:updateIntro: after 13 reference ticks the party returns to battle/idle and ACTIONSELECT
## (BattleState.Menu, including the BattleUI slide-in) begins.
func _update_entry_intro(delta : float) -> void:
	intro_timer += delta * OverworldRules.ReferenceHz
	if intro_timer >= ENTRY_INTRO_TICKS:
		intro_timer = ENTRY_INTRO_TICKS
		for sprite : DrBattlePartySprite in party_sprites:
			if sprite != null and is_instance_valid(sprite):
				sprite.play_animation("idle", true)
		set_state(BattleState.Menu)


# ------------------------------------------------------------------- battle exit (TransitionOut)

## Hides the final result / battle UI immediately before the reverse exit animation begins.
func _hide_battle_ui_for_exit() -> void:
	if ui == null or not is_instance_valid(ui):
		return
	ui.shown = false
	ui.animate_out = false
	ui.animation_done = true
	ui.animation_timer = 0.0
	ui.animation_y = 0.0
	ui.animation_y_lag = 0.0
	ui.position = Vector2(0.0, DrBattleUiTheme.UI_HIDDEN_Y)
	for box : DrBattleActionBox in ui.action_boxes:
		if box != null and is_instance_valid(box):
			box.data_offset = 0.0
	if ui.tension_bar != null and is_instance_valid(ui.tension_bar) and ui.tension_bar.shown:
		ui.tension_bar.hide_bar()


## Starts the reverse exit sequence once the victory Result UI / flee text is finished.
func _begin_battle_exit(won : bool) -> void:
	_exit_won = won
	_exit_animation_started = true
	_result_wait_for_ui_exit = false
	_clear_dialogs()
	if spell_fx != null and is_instance_valid(spell_fx):
		spell_fx.clear()
	if ui != null and is_instance_valid(ui):
		if ui.encounter_text != null and is_instance_valid(ui.encounter_text):
			ui.encounter_text.clear()
		_hide_battle_ui_for_exit()
	set_state(BattleState.TransitionOut)


## Battle:onTransitionOutState: starts the reverse slide immediately; member sprite
## animations/textures are deliberately left untouched and frozen for the whole exit.
func _on_transition_out_state() -> void:
	transition_out_timer = 0.0
	exit_afterimage_count = 0
	_capture_exit_reverse_paths()
	_begin_exit_transition_phase()


## Captures the forward entry path (overworld/offscreen -> battle positions) to play backwards.
func _capture_exit_reverse_paths() -> void:
	_exit_party_starts.clear()
	_exit_party_targets.clear()
	var fallback_start : Vector2 = Vector2(
		float(GameConstants.ViewWidth) * 0.5, float(GameConstants.ViewHeight) * 0.5)
	for i : int in range(party_sprites.size()):
		var sprite : DrBattlePartySprite = party_sprites[i]
		var target : Vector2 = sprite.position if sprite != null and is_instance_valid(sprite) else Vector2.ZERO
		if i < battler_targets.size():
			target = battler_targets[i]
		var start : Vector2 = fallback_start
		if i < party_beginning_positions.size():
			start = party_beginning_positions[i]
		_exit_party_starts.append(start)
		_exit_party_targets.append(target)
		if sprite != null and is_instance_valid(sprite):
			sprite.position = target

	_exit_enemy_starts.clear()
	_exit_enemy_targets.clear()
	for slot : int in range(EnemySlotCount):
		var enemy : BattleEnemy = _enemies[slot]
		if enemy == null or not is_instance_valid(enemy):
			continue
		var target : Vector2 = enemy.position
		if _enemy_entry_targets.has(enemy):
			target = _enemy_entry_targets[enemy] as Vector2
		var start : Vector2 = Vector2(
			float(GameConstants.ViewWidth) + ENTRY_ENEMY_OFFSCREEN_OFFSET, target.y)
		if _enemy_entry_starts.has(enemy):
			start = _enemy_entry_starts[enemy] as Vector2
		_exit_enemy_starts[enemy] = start
		_exit_enemy_targets[enemy] = target
		enemy.position = target
		enemy.refresh_center_pos()


## Starts reverse TRANSITION (background fades back to the overworld snapshot while
## party/enemies slide back toward their entry starts with AfterImages). Member sprites keep
## their current textures / animations unchanged.
func _begin_exit_transition_phase() -> void:
	transition_out_timer = 0.0
	exit_afterimage_count = 0
	_free_exit_world_snapshot()
	if entry_world_snapshot != null:
		_exit_world_snapshot_node = DrBattleEntryWorldSnapshot.new()
		_exit_world_snapshot_node.name = "ExitWorldSnapshot"
		_exit_world_snapshot_node.setup(entry_world_snapshot)
		add_child(_exit_world_snapshot_node)
	if background != null and is_instance_valid(background):
		background.fade_out()


## Battle:updateTransitionOut: 10-tick reverse slide back to the captured entry positions.
func _update_transition_out(delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	# Mirror _update_entry_transition: spawn ghosts at 1/10..9/10 while sliding target -> start.
	while exit_afterimage_count < int(floor(transition_out_timer)):
		var progress : float = float(exit_afterimage_count + 1) / ENTRY_TRANSITION_TICKS
		for i : int in range(party_sprites.size()):
			var sprite : DrBattlePartySprite = party_sprites[i]
			if sprite == null or not is_instance_valid(sprite) \
					or i >= _exit_party_starts.size() or i >= _exit_party_targets.size():
				continue
			var ghost_position : Vector2 = _exit_party_targets[i].lerp(_exit_party_starts[i], progress)
			_spawn_exit_afterimage(sprite, ghost_position, i)
		exit_afterimage_count += 1

	transition_out_timer += dt_mult
	if transition_out_timer >= ENTRY_TRANSITION_TICKS:
		transition_out_timer = ENTRY_TRANSITION_TICKS
		_apply_exit_transition_positions(1.0)
		_finish_battle_return(_exit_won)
		return
	var t : float = clampf(transition_out_timer / ENTRY_TRANSITION_TICKS, 0.0, 1.0)
	_apply_exit_transition_positions(t)


func _apply_exit_transition_positions(t : float) -> void:
	for i : int in range(party_sprites.size()):
		var sprite : DrBattlePartySprite = party_sprites[i]
		if sprite == null or not is_instance_valid(sprite) \
				or i >= _exit_party_starts.size() or i >= _exit_party_targets.size():
			continue
		sprite.position = _exit_party_targets[i].lerp(_exit_party_starts[i], t)
	for enemy_value : Variant in _exit_enemy_targets.keys():
		var enemy : BattleEnemy = enemy_value as BattleEnemy
		if enemy == null or not is_instance_valid(enemy):
			continue
		if _exit_enemy_starts.has(enemy):
			enemy.position = (_exit_enemy_targets[enemy] as Vector2).lerp(
				_exit_enemy_starts[enemy] as Vector2, t)
			enemy.refresh_center_pos()


func _spawn_exit_afterimage(sprite : DrBattlePartySprite, at_position : Vector2,
		member_index : int = 0) -> void:
	if sprite == null or sprite.current_texture == null:
		return
	var ghost : DrBattleAfterImage = DrBattleAfterImage.new()
	ghost.name = "ExitAfterImage%d_%d" % [exit_afterimage_count + 1, member_index + 1]
	ghost.setup(sprite.current_texture, sprite.get_frame_draw_rect(), sprite.scale, at_position,
		ENTRY_AFTERIMAGE_ALPHA, ENTRY_AFTERIMAGE_FADE_SPEED)
	add_child(ghost)


func _free_exit_world_snapshot() -> void:
	if _exit_world_snapshot_node != null and is_instance_valid(_exit_world_snapshot_node):
		_exit_world_snapshot_node.queue_free()
	_exit_world_snapshot_node = null


## Per-frame state step (objects/battle/Step_0.gml).
func _update_state(delta : float) -> void:
	_update_arena_runtime_tweens(delta)
	# Kristal Battle:update: TRANSITION and INTRO each own the frame and never fall through to
	# the menu/turn branches in the same step.
	if state == BattleState.TransitionOut:
		_update_transition_out(delta)
		return
	if state == BattleState.Transition:
		_update_entry_transition(delta)
		return
	if state == BattleState.Intro:
		_update_entry_intro(delta)
		return
	# objects/battle/Step_0.gml: every state block is an independent if, checked in file order
	# (MENU -> DIALOG -> TURN_PREPARATION -> IN_TURN -> BOARD_RESETTING -> RESULT). A block that
	# ends its state (EndDialog / EndTurnPreparation / EndTurn / GotoNextState / EndBattle) calls
	# Battle_SetState through Battle_GotoNextState, so the blocks after it already see the new
	# state in the same frame; the reference can therefore cross several states in one step.
	if board != null and is_instance_valid(board):
		board.step_arena(delta)
	if state == BattleState.Dialog or state == BattleState.TurnPreparation:
		_handle_speech_bubble_input()
	if state == BattleState.Menu:
		if dr_flow != null and dr_flow.enabled:
			dr_flow.handle_input()
		else:
			_handle_menu_input()

	if state == BattleState.Dialog:
		# battle/Step_0.gml: DIALOG only looks at _dialog[0].
		if not has_dialog(0):
			var dialog_empty : bool = true
			var boot : GameBootstrap = GameBootstrap.instance
			if boot != null and boot.dialog != null:
				dialog_empty = boot.dialog.is_empty
			if not dialog_empty:
				var page_text : String = ""
				var page_meta : Dictionary = {}
				if boot != null and boot.dialog != null:
					var page : Dictionary = boot.dialog.take_page()
					page_text = String(page.get("text", ""))
					var meta_value : Variant = page.get("meta", {})
					if meta_value is Dictionary:
						page_meta = (meta_value as Dictionary).duplicate(true)
				set_dialog(page_text + "{pause}{end}", false, false, false, page_meta)
			elif dialog_auto_end and not has_active_speech_bubbles():
				end_dialog()

	if state == BattleState.TurnPreparation:
		# UT Step_0: wait for the enemy/party speech objects and the board transform.
		if turn_preparation_auto_end and not BattleDialogEnemy.is_any_alive() \
				and not has_active_speech_bubbles() and not is_board_transforming:
			end_turn_preparation()

	if state == BattleState.InTurn:
		# battle/Step_0.gml: if(_turn_time>0){ _turn_time-=1 } else if(_turn_time==0){ Battle_EndTurn() }.
		# The clamp keeps the port's seconds timer from going negative after the last tick.
		if turn_time > 0.0:
			turn_time -= delta
			if turn_time < 0.0:
				turn_time = 0.0
		elif turn_time <= 0.0:
			end_turn()

	if state == BattleState.BoardResetting:
		if not is_board_transforming:
			call_enemy_event(BattleEnemyEvent.BoardResettingEnd)
			goto_next_state()

	if state == BattleState.Result:
		# Victory Result ends once the Confirm-driven BattleUi slide-out completes; the hidden
		# legacy TextTyper (which may still be typing/paused at a 30 FPS cap) must never require a
		# second Confirm to finish the battle. Flee keeps the legacy dialog-driven completion.
		if _result_wait_for_ui_exit:
			if not _result_ui_exit_pending():
				end_battle(true)
		elif not has_dialog(0):
			end_battle(true)

	# objects/battle_bullet/Step_0.gml runs every step for as long as the bullet exists; the
	# bullets are only destroyed on TURN_END. Stepping them outside the IN_TURN branch keeps
	# collision checks alive while the board is resetting or a preparation dialog is open,
	# matching the reference where each instance has its own Step event.
	for item : Variant in bullets.duplicate():
		if item == null or not is_instance_valid(item):
			continue
		var bullet : BattleBullet = item
		if bullet.destroyed:
			continue
		bullet.step(delta)


# ------------------------------------------------------------------- turn bullets

## Optional Kristal "graze" SFX when the asset has been imported.
func play_graze_sound() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var path : String = DrBattleAssets.sound_path("graze")
	if not path.is_empty():
		boot.audio.play_sound(path)


## Removes a destroyed/hit bullet from the live-bullet tracking list.
func on_bullet_destroyed(bullet : BattleBullet) -> void:
	if bullet == null:
		return
	bullets.erase(bullet)


# ------------------------------------------------------------------- menu

## Battle_SetMenu.
func set_menu(menu_value : Variant = null, call_event : bool = true) -> void:
	menu = menu_value
	menu_changed.emit(menu_value)
	_update_board_visibility()

	set_dialog("")
	# Battle_SetMenu.gml: Battle_SetDialog("", false, false); Battle_SetDialog("", false, true);
	# - both dialog columns are cleared so a previous right-column ACT list cannot linger.
	set_dialog("", false, true)

	if menu_value == BattleMenu.ButtonSlot:
		set_dialog(menu_dialog, false, false, false, menu_dialog_speaker)

	if menu_value == BattleMenu.FightTarget or menu_value == BattleMenu.ActTarget:
		if menu_choice_enemy >= enemy_number:
			set_menu_choice_enemy(0, false)

		var text_value : String = ""
		for enemy : BattleEnemy in _enemies:
			if enemy == null:
				continue
			if enemy.spareable:
				text_value += "{color " + Q + "yellow" + Q + "}"
			text_value += enemy.enemy_name + "{color " + Q + "white" + Q + "}&"
		# Battle_SetMenu: Battle_SetDialog(text, true) - the list is instant-typed and
		# shifted right by 40 px to sit inside the target frame.
		set_dialog(text_value, true)

	if menu_value == BattleMenu.FightAim:
		menu_fight_anim_time = 0.0
		menu_fight_damage_time = 0.0
		_spawn_fight_menu()

	if menu_value == BattleMenu.ActAction:
		var slot : int = enemy_slot_for_menu_choice(menu_choice_enemy)
		var enemy : BattleEnemy = enemy_at(slot)
		var number : int = enemy.get_action_number() if enemy != null else 0
		if menu_choice_action >= number:
			set_menu_choice_action(0, false)

		var left_text : String = ""
		var right_text : String = ""
		for i : int in range(number):
			var action : String = enemy.action_name(i) if enemy != null else ""
			# (enemy.name / action_name accessed through typed calls; see BattleEnemy)
			if i % 2 == 0:
				left_text += action + "&"
			else:
				right_text += action + "&"
		set_dialog(left_text, true)
		set_dialog(right_text, true, true)

	if menu_value == BattleMenu.Item:
		set_menu_choice_item(0, false)
		var scrollbar : BattleMenuItemScrollbar = BattleMenuItemScrollbar.new()
		scrollbar.name = "ItemScrollbar"
		scrollbar.battle = self
		# The DR menu layer draws its own page arrows; keep the legacy scrollbar node for its
		# Item-menu lifecycle but do not draw it over the new shell.
		scrollbar.visible = false
		add_child(scrollbar)

	if menu_value == BattleMenu.Mercy:
		set_dialog(_mercy_text(), true)

	if call_event:
		call_enemy_event(BattleEnemyEvent.MenuSwitch)

	if menu_value == BattleMenu.FightAnim and knife != null:
		knife.notify(BattleMenuFightEvent.Anim)

	if menu_value == BattleMenu.FightDamage:
		if knife != null:
			knife.notify(BattleMenuFightEvent.Damage)
		apply_fight_damage()


func _mercy_text() -> String:
	# Battle_SetMenu.gml MERCY branch.
	var text_value : String = ""
	var boot : GameBootstrap = GameBootstrap.instance
	if not menu_choice_mercy_override:
		if menu_choice_mercy > (1 if menu_mercy_flee_enabled else 0):
			set_menu_choice_mercy(0, false)

		var any_spareable : bool = false
		for enemy : BattleEnemy in _enemies:
			if enemy != null and enemy.spareable:
				any_spareable = true
				break

		if any_spareable:
			text_value += "{color " + Q + "yellow" + Q + "}"
		var spare_text : String = "* Spare"
		if boot != null and boot.lang != null:
			spare_text = boot.lang.get_string("battle.menu.mercy.spare", "* Spare")
		text_value += spare_text
		if menu_mercy_flee_enabled:
			text_value += "&{color " + Q + "white" + Q + "}"
			var flee_text : String = "* Flee"
			if boot != null and boot.lang != null:
				flee_text = boot.lang.get_string("battle.menu.mercy.flee", "* Flee")
			text_value += flee_text
	else:
		if menu_choice_mercy >= menu_choice_mercy_override_number:
			set_menu_choice_mercy(0, false)
		for i : int in range(menu_choice_mercy_override_number):
			text_value += get_menu_choice_mercy_override_name(i) + "&"

	return text_value


## Battle_EndMenu.
func end_menu() -> bool:
	if state != BattleState.Menu:
		return false

	var button : int = menu_choice_button
	var mercy : int = menu_choice_mercy

	set_menu(null, false)

	var boot : GameBootstrap = GameBootstrap.instance
	if button == BattleMenuChoiceButton.Item:
		# Battle_GetMenuItemUsedLast exposes this id; no shipped content reads it yet.
		menu_item_used_last = ""
		if light_world:
			var inventory : ItemInventory = boot.items.get_inventory_items() if boot != null and boot.items != null else null
			if inventory != null:
				# Battle_GetMenuItemUsedLast exposes the raw item id stored in the inventory slot.
				menu_item_used_last = inventory.get_at(menu_choice_item)
				inventory.invoke_item_use(menu_choice_item)
		else:
			menu_item_used_last = active_item_id_at(menu_choice_item)

	if button == BattleMenuChoiceButton.Fight and knife != null:
		# Battle_EndMenu.gml: with(battle_menu_fight) event_user(END). The base's Other_12 is
		# empty; only the child knife reacts (its Other_12 fades it out over 30 frames).
		knife.end()

	if button == BattleMenuChoiceButton.Mercy and mercy == BattleMenuChoiceMercy.Flee:
		# Battle_EndMenu.gml: value = irandom(100) + 10 * turn; Battle_SetFleeable(round(value / 100)).
		# GML round is banker's rounding: round(0.5) == 0, so value == 50 is not fleeable.
		var value : int = randi_range(0, 100) + 10 * turn_number
		fleeable = menu_mercy_flee_enabled and is_flee_roll_successful(value)

	call_enemy_event(BattleEnemyEvent.MenuEnd)

	if enemy_number <= 0:
		return true

	if button == BattleMenuChoiceButton.Mercy and mercy == BattleMenuChoiceMercy.Flee and fleeable:
		_start_flee()
		return true

	# No spare win branch here: the reference leaves "spared -> battle over" to the enemy
	# content (MENU_END handler), and a battle whose EnemyNumber reaches 0 ends through the
	# per-frame victory check in objects/battle/Step_0.gml (see _process / _win_result).
	goto_next_state()
	return true


## Step_0.gml menu input block.
func _handle_menu_input() -> void:
	var menu_value : Variant = menu
	if menu_value == null:
		return

	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.input == null:
		return
	var input_service : InputService = boot.input

	var item_count : int = active_item_count()
	var action_number : int = 0
	if menu_value == BattleMenu.ActAction or menu_value == BattleMenu.FightTarget or menu_value == BattleMenu.ActTarget:
		var enemy : BattleEnemy = enemy_for_menu_choice(menu_choice_enemy)
		action_number = enemy.get_action_number() if enemy != null else 0

	match int(menu_value):
		BattleMenu.ButtonSlot:
			# The reference plays ui_move from Step_0 right before the setter; the
			# setters themselves are silent.
			if input_service.is_pressed(UtInput.Left):
				var button : int = menu_choice_button - 1
				if button < 0:
					button = 3
				_play_menu_sound("ui_move")
				set_menu_choice_button(button, true)
			elif input_service.is_pressed(UtInput.Right):
				var button : int = menu_choice_button + 1
				if button > 3:
					button = 0
				_play_menu_sound("ui_move")
				set_menu_choice_button(button, true)

			if input_service.is_pressed(UtInput.Confirm):
				_play_menu_sound("ui_select")
				match menu_choice_button:
					BattleMenuChoiceButton.Fight:
						set_menu(BattleMenu.FightTarget)
					BattleMenuChoiceButton.Act:
						set_menu(BattleMenu.ActTarget)
					BattleMenuChoiceButton.Item:
						if item_count > 0:
							set_menu(BattleMenu.Item)
						else:
							_stop_menu_sound("ui_select")
					BattleMenuChoiceButton.Mercy:
						set_menu(BattleMenu.Mercy)

		BattleMenu.FightTarget, BattleMenu.ActTarget:
			if input_service.is_pressed(UtInput.Up):
				var enemy : int = menu_choice_enemy - 1
				if enemy >= 0:
					_play_menu_sound("ui_move")
					set_menu_choice_enemy(enemy, true)
			elif input_service.is_pressed(UtInput.Down):
				var enemy : int = menu_choice_enemy + 1
				if enemy < enemy_number:
					_play_menu_sound("ui_move")
					set_menu_choice_enemy(enemy, true)

			# Step_0.gml: CANCEL and CONFIRM are two independent ifs here (no else-if).
			if input_service.is_pressed(UtInput.Cancel):
				set_menu(BattleMenu.ButtonSlot)
			if input_service.is_pressed(UtInput.Confirm):
				_play_menu_sound("ui_select")
				set_menu(BattleMenu.FightAim if menu_value == BattleMenu.FightTarget else BattleMenu.ActAction)

		BattleMenu.ActAction:
			if input_service.is_pressed(UtInput.Up):
				var action : int = menu_choice_action - 2
				if action >= 0:
					_play_menu_sound("ui_move")
					set_menu_choice_action(action, true)
			elif input_service.is_pressed(UtInput.Down):
				var action : int = menu_choice_action + 2
				if action < action_number:
					_play_menu_sound("ui_move")
					set_menu_choice_action(action, true)

			if input_service.is_pressed(UtInput.Left):
				if menu_choice_action % 2 == 1:
					var action : int = menu_choice_action - 1
					if action >= 0:
						_play_menu_sound("ui_move")
						set_menu_choice_action(action, true)
			elif input_service.is_pressed(UtInput.Right):
				if menu_choice_action % 2 == 0:
					var action : int = menu_choice_action + 1
					if action < action_number:
						_play_menu_sound("ui_move")
						set_menu_choice_action(action, true)

			if input_service.is_pressed(UtInput.Cancel):
				set_menu(BattleMenu.ActTarget)
			elif input_service.is_pressed(UtInput.Confirm):
				_play_menu_sound("ui_select")
				end_menu()

		BattleMenu.Item:
			if input_service.is_pressed(UtInput.Up):
				var slot : int = menu_choice_item - 1
				if slot >= 0:
					_play_menu_sound("ui_move")
					set_menu_choice_item(slot, true)
			elif input_service.is_pressed(UtInput.Down):
				var slot : int = menu_choice_item + 1
				if slot < item_count:
					_play_menu_sound("ui_move")
					set_menu_choice_item(slot, true)
			elif input_service.is_pressed(UtInput.Cancel):
				set_menu(BattleMenu.ButtonSlot)
			elif input_service.is_pressed(UtInput.Confirm):
				_play_menu_sound("ui_select")
				end_menu()

		BattleMenu.Mercy:
			if input_service.is_pressed(UtInput.Up):
				var mercy : int = menu_choice_mercy - 1
				if mercy >= 0:
					_play_menu_sound("ui_move")
					set_menu_choice_mercy(mercy, true)
			elif input_service.is_pressed(UtInput.Down):
				var mercy : int = menu_choice_mercy + 1
				var in_range : bool = mercy < menu_choice_mercy_override_number if menu_choice_mercy_override \
					else mercy <= (1 if menu_mercy_flee_enabled else 0)
				if in_range:
					_play_menu_sound("ui_move")
					set_menu_choice_mercy(mercy, true)

			if input_service.is_pressed(UtInput.Cancel):
				set_menu(BattleMenu.ButtonSlot)
			elif input_service.is_pressed(UtInput.Confirm):
				_play_menu_sound("ui_select")
				end_menu()

		BattleMenu.FightAim, BattleMenu.FightAnim, BattleMenu.FightDamage:
			pass


func _update_menu_soul() -> void:
	if soul == null or board == null or menu == null:
		return
	if state != BattleState.Menu:
		return

	soul.position = _menu_soul_position()


## Step_0.gml soul placement for each menu.
func _menu_soul_position() -> Vector2:
	var battle_board : BattleBoard = board
	if battle_board == null:
		return Vector2.ZERO

	var left_pos : float = battle_board.x - battle_board.left - 5.0 + 40.0
	var top_pos : float = battle_board.y - battle_board.up - 5.0 + 36.0
	var menu_value : Variant = menu

	if menu_value == BattleMenu.FightTarget or menu_value == BattleMenu.ActTarget:
		return Vector2(left_pos, top_pos + 32.0 * max(0, menu_choice_enemy))
	if menu_value == BattleMenu.ActAction:
		return Vector2(left_pos + 256.0 * (menu_choice_action % 2), top_pos + 32.0 * (menu_choice_action / 2))
	if menu_value == BattleMenu.Item:
		return Vector2(left_pos, top_pos + 32.0 * max(0, menu_choice_item - menu_choice_item_first))
	if menu_value == BattleMenu.Mercy:
		return Vector2(left_pos, top_pos + 32.0 * menu_choice_mercy)
	return soul.position if soul != null else Vector2.ZERO


## Battle_SetMenuChoiceButton.
func set_menu_choice_button(value : int, call_event : bool) -> bool:
	# Battle_SetMenuChoiceButton.gml: valid for 0..3 only; silent (the caller plays the switch).
	if value < 0 or value > 3:
		return false
	menu_choice_button = value
	if call_event:
		call_enemy_event(BattleEnemyEvent.MenuChoiceSwitch)
	return true


## Battle_SetMenuChoiceEnemy.
func set_menu_choice_enemy(value : int, call_event : bool) -> bool:
	if value < 0 or value >= enemy_number:
		return false
	menu_choice_enemy = value
	if call_event:
		call_enemy_event(BattleEnemyEvent.MenuChoiceSwitch)
	return true


## Battle_SetMenuChoiceAction.
func set_menu_choice_action(value : int, call_event : bool) -> bool:
	if value < 0 or value > 5:
		return false
	menu_choice_action = value
	if call_event:
		call_enemy_event(BattleEnemyEvent.MenuChoiceSwitch)
	return true


## Battle_SetMenuChoiceItem.
func set_menu_choice_item(value : int, call_event : bool) -> bool:
	var count : int = active_item_count()
	if value < 0 or value >= count:
		return false

	menu_choice_item = value
	# Battle_SetMenuChoiceItem.gml: scroll the 3-slot window one row at a time.
	while value >= menu_choice_item_first + 3:
		menu_choice_item_first += 1
	while value < menu_choice_item_first:
		menu_choice_item_first -= 1

	# ... and refresh the ITEM dialog with the visible rows ("* name&" for each of up to 3).
	var text_value : String = ""
	var proc : int = menu_choice_item_first
	for i : int in range(min(3, count)):
		text_value += "* " + active_item_name_at(proc) + "&"
		proc += 1
	set_dialog(text_value, true)

	if call_event:
		call_enemy_event(BattleEnemyEvent.MenuChoiceSwitch)
	return true


## Battle_SetMenuChoiceMercy.
func set_menu_choice_mercy(value : int, call_event : bool) -> bool:
	var valid : bool = (value >= 0 and value < menu_choice_mercy_override_number) if menu_choice_mercy_override \
		else (value >= 0 and value <= 1)
	if not valid:
		return false
	menu_choice_mercy = value
	if call_event:
		call_enemy_event(BattleEnemyEvent.MenuChoiceSwitch)
	return true


func _resolve_menu_sound(sound : String) -> String:
	var path : String = DrBattleAssets.sound_path(sound)
	return path if not path.is_empty() else sound


func _play_menu_sound(sound : String) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.audio == null:
		return
	var resolved : String = _resolve_menu_sound(sound)
	if boot.audio.has_sound(resolved):
		boot.audio.play_sound(resolved)


func _stop_menu_sound(sound : String) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.audio != null:
		boot.audio.stop_sfx(_resolve_menu_sound(sound))


# -------------------------------------------------------------- fight menu

func _spawn_fight_menu() -> void:
	if board == null:
		return

	# Battle_SetMenu.gml FIGHT_AIM: obj = Player_GetBattleFightMenuObj();
	# defaultObj = battle_menu_fight_knife; if(!object_exists(obj)){ debug message; obj = defaultObj; }
	# if(GetObjectBase(obj)==battle_menu_fight) instance_create_depth(0,0,0,obj).
	# With no GameMaker object registry the port ships exactly the base and the knife, so the
	# base name spawns the base object and everything else spawns the knife child.
	var boot : GameBootstrap = GameBootstrap.instance
	var obj : String = ""
	if boot != null and boot.player != null:
		obj = boot.player.battle_fight_menu_obj
	if obj.is_empty():
		print("[Battle] Invalid BattleMenuFightObj! Falling back to battle_menu_fight_knife")
		obj = PlayerService.DefaultBattleFightMenuObj

	if obj == "battle_menu_fight":
		fight_menu = BattleMenuFight.new()
		fight_menu.name = "FightMenu"
		fight_menu.battle = self
		board.board_canvas.add_child(fight_menu)
		return

	knife = BattleMenuFightKnife.new()
	knife.name = "FightKnife"
	knife.battle = self
	knife.position = Vector2(board.x, board.y)
	board.board_canvas.add_child(knife)


## Battle_MenuFightEvent.ANIM: spawns the slash animation on the target enemy.
func spawn_fight_anim() -> void:
	# battle_menu_fight_knife/Other_10.gml:2-7: the slash instance is only created when
	# Battle_GetMenuFightDamage() >= 0; a missed strike (damage -1) neither spawns the slash nor
	# plays snd_slice.
	if menu_fight_damage < 0:
		return

	var enemy : BattleEnemy = enemy_for_menu_choice(menu_choice_enemy)
	var center : Vector2 = Vector2(board.x if board != null else 320.0, board.y if board != null else 320.0)
	if enemy != null:
		center = enemy.center_pos

	var anim : BattleMenuFightAnimKnife = BattleMenuFightAnimKnife.new()
	anim.name = "FightAnimKnife"
	anim.battle = self
	anim.position = center
	add_child(anim)


## Applies the stored fight damage to the chosen enemy (reference leaves this to content).
func apply_fight_damage() -> void:
	var enemy : BattleEnemy = enemy_for_menu_choice(menu_choice_enemy)
	if enemy == null:
		return

	if menu_fight_damage > 0:
		DrBattleDamageNumber.spawn_enemy_status(self, enemy, "damage", menu_fight_damage,
			Color.WHITE, false, 2.0, "Damage")
		enemy.damage(float(menu_fight_damage))
	else:
		DrBattleDamageNumber.spawn_enemy_status(self, enemy, "msg", "miss",
			Color.WHITE, false, 2.0, "EnemyStatusPopup")


## Battle_EndMenuFightAim.
func end_menu_fight_aim() -> void:
	if menu != BattleMenu.FightAim:
		return
	# The reference keeps the knife alive (still blinking, input disabled) through FIGHT_ANIM
	# and FIGHT_DAMAGE; it is only faded out by Battle_EndMenu's END event.
	set_menu(BattleMenu.FightAnim)


## Battle_EndMenuFightAnim.
func end_menu_fight_anim() -> void:
	if menu != BattleMenu.FightAnim:
		return
	menu_fight_anim_time = 0.0
	set_menu(BattleMenu.FightDamage)


## Battle_EndMenuFightDamage.
func end_menu_fight_damage() -> void:
	if menu != BattleMenu.FightDamage:
		return
	menu_fight_damage_time = 0.0
	end_menu()


## Battle_SetMenuFightDamage: only DAMAGE >= -1 is accepted.
func set_menu_fight_damage(value : int) -> bool:
	if value < -1:
		return false

	menu_fight_damage = value
	return true


## Battle_SetMenuFightAnimTime: only in FIGHT_AIM / FIGHT_ANIM and TIME >= -1.
func set_menu_fight_anim_time(seconds : float) -> bool:
	if (menu != BattleMenu.FightAim and menu != BattleMenu.FightAnim) or seconds < -1.0:
		return false

	menu_fight_anim_time = seconds
	return true


## Battle_SetMenuFightDamageTime: only in FIGHT_AIM / FIGHT_ANIM / FIGHT_DAMAGE and TIME >= -1.
func set_menu_fight_damage_time(seconds : float) -> bool:
	if (menu != BattleMenu.FightAim and menu != BattleMenu.FightAnim and menu != BattleMenu.FightDamage) or seconds < -1.0:
		return false

	menu_fight_damage_time = seconds
	return true


func _update_menu_fight_timers(delta : float) -> void:
	# Step_0.gml only counts a timer down while its own menu is active:
	#   FIGHT_ANIM   -> _menu_fight_anim_time   -> Battle_EndMenuFightAnim()
	#   FIGHT_DAMAGE -> _menu_fight_damage_time -> Battle_EndMenuFightDamage()
	# Both timers are armed by the knife at the same moment, so counting them down
	# unconditionally would let the (shorter) damage timer expire while the slash animation is
	# still playing, and its end call would then be swallowed by the menu guard.
	# Step_0.gml ends the menu on the frame AFTER the timer reaches exactly 0 (else-if
	# ==0); a knife that misses the target never arms the timers (they stay 0), so that zero
	# branch is also what carries the miss through FIGHT_ANIM -> FIGHT_DAMAGE -> EndMenu.
	if menu == BattleMenu.FightAnim:
		if menu_fight_anim_time > 0.0:
			menu_fight_anim_time -= delta
			if menu_fight_anim_time <= 0.0:
				menu_fight_anim_time = 0.0
		elif menu_fight_anim_time == 0.0:
			end_menu_fight_anim()
	elif menu == BattleMenu.FightDamage:
		if menu_fight_damage_time > 0.0:
			menu_fight_damage_time -= delta
			if menu_fight_damage_time <= 0.0:
				menu_fight_damage_time = 0.0
		elif menu_fight_damage_time == 0.0:
			end_menu_fight_damage()


# ----------------------------------------------------------------- dialogs

## Battle_SetDialog.
## choice: Battle_SetDialog's CHOICE argument: shifts the text 40 px right and types it instantly
## (used by the FIGHT_TARGET / ACT_TARGET / ACT_ACTION / MERCY menus).
## second: Battle_SetDialog's LINE2 argument: targets the second dialog slot (used by the right
## column of the ACT action list).
## instant: port-only flag for the DR encounter textbox (Kristal setEncounterText(..., true)):
## reveal the first-slot text immediately without restarting the typewriter animation.
## speaker: optional Kristal encounter-text face metadata (portrait_path/portrait_offset/face,
## actor_id, or portrait/actor/x/y aliases) applied by the DR encounter textbox.
func set_dialog(text_value : String, choice : bool = false, second : bool = false,
		instant : bool = false, speaker : Dictionary = {}) -> void:
	var index : int = 1 if second else 0
	_free_typer(_dialog_typers[index])
	_dialog_typers[index] = null
	_dialog_markup[index] = ""
	_dialog_meta[index] = {}
	if index == 0:
		_result_markup = ""
		encounter_text_instant = instant

	if text_value.is_empty():
		return

	if speaker != null and not speaker.is_empty():
		_dialog_meta[index] = speaker.duplicate(true)

	var battle_board : BattleBoard = board
	# Battle_SetDialog.gml: tx = battle_board.x - battle_board.left - 5 + 28 (+40 CHOICE, +256 LINE2);
	# ty = battle_board.y - battle_board.up - 5 + 20.
	var x : float = (battle_board.x if battle_board != null else 320.0) \
		- (battle_board.left if battle_board != null else 283.0) - 5.0 + 28.0 \
		+ (40.0 if choice else 0.0) + (256.0 if second else 0.0)
	var y : float = (battle_board.y if battle_board != null else 320.0) \
		- (battle_board.up if battle_board != null else 65.0) - 5.0 + 20.0

	# Battle_SetDialog.gml: text_prefix = "{scale 2}{voice 1}{speed 2}{shadow true}{gui false}{depth UI_HIGH}"
	# (+ "{instant true}" when CHOICE). The typer keeps the default font group 0 (dialog =
	# determination_mono). Appending "{pause}{end}" stays the caller's job (the DIALOG state does
	# it so the typer destroys itself after the queue drains).
	# Reference: "{depth " + (int)DepthBattle.UiHigh + "}" where UI_HIGH = -700; the TextTyper
	# depth setter maps depth d to z_index = -d, so this lands at z_index 700 (above the board).
	var prefix : String = "{scale 2}{voice 1}{speed 2}{shadow true}{gui false}{depth %d}" % int(DepthBattle.UiHigh) \
		+ ("{instant true}" if choice or instant else "")
	# Snapshot the original full markup before the typer starts mutating its copy on {insert}.
	_dialog_markup[index] = prefix + text_value
	var typer : TextTyper = TextTyper.create(self, _dialog_markup[index], Vector2(x, y), TextTyper.FontGroupDialog)
	# Speaker actors with a Kristal voice (Susie/Ralsei) override the generic battle typer blip.
	var speaker_voice : String = OverworldActors.voice_sound_for_meta(_dialog_meta[index])
	if not speaker_voice.is_empty():
		typer.voice_sound = speaker_voice
	# The DR encounter textbox renders the text in main_mono at the bottom of the UI; the legacy
	# board-space typer still drives DIALOG/RESULT completion but must not draw over the shell.
	typer.visible = false
	_dialog_typers[index] = typer


## Battle_GetDialog text of the first dialog typer.
func get_dialog() -> String:
	# Keep the victory result text available for the DR Result UI (shown or sliding out) even if
	# the hidden legacy TextTyper processed {end} and freed itself independently of Confirm.
	if state == BattleState.Result and not _result_markup.is_empty() \
			and ui != null and is_instance_valid(ui) and ui.is_result_exit_pending():
		return _result_markup
	# Do not assign _dialog_typers[0] to a typed TextTyper variable: once the typer reaches
	# {end} it queue_frees itself, leaving a stale freed instance in the untyped slot. A typed
	# assignment raises "Trying to assign invalid previously freed instance" every frame while
	# the Result UI is still leaving. _alive() takes an untyped Variant and uses is_instance_valid.
	if _alive(_dialog_typers[0]):
		return _dialog_markup[0]
	return ""


## Speaker metadata (portrait/actor/face/offset) attached to the live dialog slot, or {}.
func get_dialog_meta(index : int = 0) -> Dictionary:
	if not has_dialog(index) or index < 0 or index >= _dialog_meta.size():
		return {}
	return _dialog_meta[index].duplicate(true)


## True while a dialog typer is still running (Battle_GetDialog's typer list).
func has_dialogs() -> bool:
	for i : int in range(_dialog_typers.size()):
		if has_dialog(i):
			return true

	return false


## True while the dialog typer in one slot is still alive (instance_exists(_dialog[i])).
func has_dialog(index : int) -> bool:
	return index >= 0 and index < _dialog_typers.size() and _alive(_dialog_typers[index])


func _clear_dialogs() -> void:
	for typer : Variant in _dialog_typers:
		_free_typer(typer)
	for i : int in range(_dialog_typers.size()):
		_dialog_typers[i] = null
		_dialog_markup[i] = ""
		_dialog_meta[i] = {}
	_result_markup = ""


## True when the object still exists in the scene tree and is not disposed.
static func _alive(obj : Variant) -> bool:
	return obj != null and is_instance_valid(obj)


## QueueFrees a possibly already-disposed object (TextTyper frees itself on {end}).
static func _free_typer(node : Variant) -> void:
	# is_instance_valid first: `node is Node` itself errors on a previously freed instance.
	if node == null or not is_instance_valid(node):
		return
	if node is Node:
		(node as Node).queue_free()


# ---------------------------------------------------------------- results

## Stops every active turn bullet through the UT TURN_END bullet event.
func _clear_turn_bullets() -> void:
	for item : Variant in bullets.duplicate():
		if item != null and is_instance_valid(item):
			(item as BattleBullet).on_turn_end()
	bullets.clear()


## True while a victory Result should wait for BattleUi to finish sliding out.
func _result_ui_exit_pending() -> bool:
	if not _result_wait_for_ui_exit:
		return false
	if ui != null and is_instance_valid(ui):
		return ui.is_result_exit_pending()
	return false


## Clears per-turn selection/defending/sleep state for all party members at victory.
func _reset_party_for_victory() -> void:
	for member : BattlePartyMember in party_members:
		if member == null:
			continue
		member.sleeping = false
		member.defending = false
		member.selected_action = ""
		member.selected_target_slot = -1
		member.selected_spell = ""
		member.selected_item_index = -1
		member.hit_count = 0
		member.reset_head_icon()


## Kristal Encounter:shouldGrowStronger(): whether a violent dark-world win levels the party.
func should_grow_stronger() -> bool:
	return encounter_grow_stronger


## Reference end-of-battle block in objects/battle/Step_0.gml.
func _win_result() -> void:
	if state == BattleState.Result:
		return
	_result_wait_for_ui_exit = true
	_clear_turn_bullets()
	clear_speech_bubbles()
	revive_downed_party()
	_reset_party_for_victory()
	set_state(BattleState.Result)
	set_next_state(BattleState.Result)
	if tension_bar != null and is_instance_valid(tension_bar):
		tension_bar.hide_bar()

	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.audio != null:
		boot.audio.stop_bgm(5)

	# Kristal Battle:onVictory converts remaining Tension into money before the result text:
	# floor((Tension * 2.5) / 10) * chapter (project baseline chapter 1).
	var tp_money : int = int(floor((tension * 2.5) / 10.0))
	if tp_money > 0:
		reward_gold += tp_money

	var won_text : String = "* You WON!"
	if boot != null and boot.lang != null:
		won_text = boot.lang.get_string("battle.result.won", "* You WON!")
	var text_value : String = "{define " + Q + "EXP" + Q + " " + str(reward_exp) + "}{define " + Q + "GOLD" + Q + " " + str(reward_gold) + "}" + won_text

	if player != null:
		player.exp_points += reward_exp
		player.gold += reward_gold
		# Kristal dark-world growth: only violent victories with Encounter:shouldGrowStronger()
		# ("You became stronger."). Non-violent spare/pacify wins and disabled encounters still
		# gain rewards but no level-up / growth line. Light battles keep LOVE-based level-ups.
		var can_grow_stronger : bool = light_world or (used_violence and should_grow_stronger())
		if can_grow_stronger and player.update_lv():
			var lv_up_key : String = "battle.result.love_increased" if light_world else "battle.result.lv_up"
			var lv_up_fallback : String = "* Your LOVE increased." if light_world else "* You became stronger."
			var lv_up_text : String = lv_up_fallback
			if boot != null and boot.lang != null:
				lv_up_text = boot.lang.get_string(lv_up_key, lv_up_fallback)
			text_value += "&" + lv_up_text
			if boot != null and boot.audio != null:
				boot.audio.play_sound("snd_level_up")

	# objects/battle/Step_0.gml: Battle_SetDialog(text) - no CHOICE, and the trailing
	# {pause}{end} lets the hidden typer destroy itself after Confirm; the DR Result UI keeps
	# its own copy of the result markup while shown so this hidden typer can never gate ending.
	set_dialog(text_value + "{pause}{end}")
	_result_markup = _dialog_markup[0]
	dialog_auto_end = true


func _start_flee() -> void:
	_result_wait_for_ui_exit = false
	_clear_turn_bullets()
	clear_speech_bubbles()
	set_state(BattleState.Result)
	set_next_state(BattleState.Result)

	var flee_node : BattleResultFlee = BattleResultFlee.new()
	flee_node.name = "ResultFlee"
	flee_node.battle = self
	add_child(flee_node)

	# Battle_EndMenu.gml: text = ""; then either the random fled line (no reward) or the
	# reward line with the EXP/GOLD defines and the level-up chime.
	var text_value : String = ""
	var boot : GameBootstrap = GameBootstrap.instance
	if reward_exp == 0 and reward_gold == 0:
		var rand_value : int = randi_range(0, 20)
		var fled : int = 1 if rand_value < 2 else (2 if rand_value == 2 else (3 if rand_value == 3 else 0))
		var fled_text : String = "* Escaped..."
		if boot != null and boot.lang != null:
			fled_text = boot.lang.get_string("battle.result.fled." + str(fled), "* Escaped...")
		text_value += fled_text
	else:
		text_value += "{define " + Q + "EXP" + Q + " " + str(reward_exp) + "}{define " + Q + "GOLD" + Q + " " + str(reward_gold) + "}"
		var reward_text : String = "* Ran away..."
		if boot != null and boot.lang != null:
			reward_text = boot.lang.get_string("battle.result.fled.reward", "* Ran away...")
		text_value += reward_text
		if player != null:
			player.exp_points += reward_exp
			player.gold += reward_gold
			var can_grow_stronger : bool = light_world or (used_violence and should_grow_stronger())
			if can_grow_stronger and player.update_lv():
				var lv_up_key : String = "battle.result.love_increased" if light_world else "battle.result.lv_up"
				var lv_up_fallback : String = "* Your LOVE increased." if light_world else "* You became stronger."
				var lv_up_text : String = lv_up_fallback
				if boot != null and boot.lang != null:
					lv_up_text = boot.lang.get_string(lv_up_key, lv_up_fallback)
				text_value += "&" + lv_up_text
				if boot != null and boot.audio != null:
					boot.audio.play_sound("snd_level_up")

	# Battle_EndMenu.gml calls Battle_SetDialog(text, true): the flee text is the CHOICE
	# variant (instant + 40 px offset) and carries no {pause}{end} - objects/battle_result_flee
	# Alarm_0 clears the dialog 20 frames after the soul leaves the room.
	set_dialog(text_value, true)
	dialog_auto_end = true


## Port of objects/battle_result_flee/Alarm_0.gml: clears the dialog and stops the BGM slot.
## The RESULT state then sees no dialog and runs Battle_End, exactly like objects/battle/Step_0.gml.
func notify_flee_finished() -> void:
	set_dialog("")
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.audio != null:
		boot.audio.stop_bgm(5)


## Battle_End: starts the reverse exit animation, then returns to the room the encounter started
## from. The actual scene switch happens in _finish_battle_return once TransitionOut completes.
func end_battle(won : bool) -> bool:
	if _ended or _exit_animation_started:
		return false

	var boot : GameBootstrap = GameBootstrap.instance
	# Battle_End.gml: a return room that does not exist aborts the return (the reference shows
	# a message box); the battle stays in RESULT. An empty return scene is the test-harness
	# convention (headless suites never start from a real room): end without a room change.
	var room : String = ""
	if boot != null and boot.encounters != null:
		room = boot.encounters.battle_return_scene
	if not room.is_empty() and not ResourceLoader.exists(room):
		if not _end_room_error_logged:
			_end_room_error_logged = true
			push_error("Room to return doesn't exist: " + room + "!")
		return false

	_begin_battle_exit(won)
	return true


## Final battle cleanup + overworld return after TransitionOut has played in reverse.
func _finish_battle_return(won : bool) -> bool:
	if _ended:
		return false

	var boot : GameBootstrap = GameBootstrap.instance
	var room : String = ""
	if boot != null and boot.encounters != null:
		room = boot.encounters.battle_return_scene
	var world : World = boot.world if boot != null else null
	# When returning to a persistent room, leave the exit snapshot on screen until the deferred
	# room restore frees the battle scene, so the swap from snapshot to real overworld is seamless.
	var keep_exit_snapshot : bool = world != null and not room.is_empty()

	_ended = true
	_exit_animation_started = false
	_result_wait_for_ui_exit = false
	if not keep_exit_snapshot:
		_free_exit_world_snapshot()
	_free_entry_world_snapshot()

	if spell_fx != null and is_instance_valid(spell_fx):
		spell_fx.clear()
	_clear_dialogs()
	battle_ended.emit(won)
	if boot != null and boot.encounters != null:
		boot.encounters.notify_battle_ended(won)

	if player != null and is_instance_valid(player):
		player.set_battle_active(false)

	if boot != null and boot.audio != null:
		boot.audio.resume_bgm(0)
		boot.audio.set_bgm_volume(0, 0.0)
		boot.audio.set_bgm_volume(0, 1.0, 50.0 / GameConstants.FramesPerSecond)

	# The reverse exit animation already faded the battle background back to the overworld
	# snapshot, so restore the preserved room directly without an extra black fade flash.
	if world != null:
		if world.fader != null:
			world.fader.alpha = 0.0
		if not room.is_empty():
			world.change_room(room)
	return true


## Port of scripts/Battle_FadeFader/Battle_FadeFader.gml: an Anim_Create tween of the battle fader's
## alpha. The reference never calls it (Battle_End wipes the room fader instead), but it is part of the
## battle API surface and the node's doc comment points here.
func fade_fader(alpha : float, time : float) -> bool:
	if fader == null:
		return false

	var boot : GameBootstrap = GameBootstrap.instance
	var anim : AnimService = boot.anim if boot != null else null
	if anim == null:
		fader.alpha = alpha
		return true

	anim.destroy(fader, "alpha")
	var start : float = fader.alpha
	anim.tween(fader, "alpha", AnimTween.Linear, AnimEase.In, start, alpha - start, time)
	return true


## Step_2.gml death branch: stores the soul position and sends the game to the gameover room.
func on_player_died() -> void:
	if _player_died or _ended:
		return
	# In the DR party flow, death only ends the battle once every member is down.
	if not party_members.is_empty() and not is_party_down():
		return
	_trigger_game_over()


## Legacy game-over transition (split out so on_player_died can gate it on the whole party).
func _trigger_game_over() -> void:
	if _player_died or _ended:
		return
	_clear_turn_bullets()
	clear_speech_bubbles()
	if spell_fx != null and is_instance_valid(spell_fx):
		spell_fx.clear()
	_player_died = true
	if player != null and is_instance_valid(player):
		player.set_battle_active(false)

	var boot : GameBootstrap = GameBootstrap.instance
	var temp : SaveZone = null
	if boot != null and boot.save != null:
		temp = boot.save.temp_general
	# battle_soul/Step_2.gml stores x - camera.x / y - camera.y (the camera is at 0,0 in
	# every 640x480 room) without rounding.
	if temp != null:
		temp.set_value(Flags.TempGameoverSoulX, soul.x if soul != null else 0.0)
		temp.set_value(Flags.TempGameoverSoulY, soul.y if soul != null else 0.0)

	var world : World = boot.world if boot != null else null
	if world != null and ResourceLoader.exists(GameOverScenePath):
		world.game_over_light = light_world
		world.game_over_snapshot = null
		# Kristal's dark-world game over captures the battle canvas for its first 30 ticks.
		# Light-world game over does not use a screenshot. Headless tests skip the capture and
		# enter the room immediately.
		if not light_world and DisplayServer.get_name().to_lower() != "headless":
			_capture_gameover_frame_and_change(world)
			return
		world.change_room(GameOverScenePath)
		return

	# No gameover room available: report the loss through the normal end path.
	end_battle(false)


## Frozen battle frame for Kristal's dark-world GameOver: wait until the current frame is drawn,
## read the base viewport, store it on World and then enter room_gameover.
func _capture_gameover_frame_and_change(world : World) -> void:
	await RenderingServer.frame_post_draw
	if world != null and is_instance_valid(world):
		var viewport : Viewport = get_viewport()
		if viewport != null:
			var viewport_texture : ViewportTexture = viewport.get_texture()
			if viewport_texture != null:
				var image : Image = viewport_texture.get_image()
				if image != null and not image.is_empty():
					world.game_over_snapshot = ImageTexture.create_from_image(image)
		if ResourceLoader.exists(GameOverScenePath):
			world.change_room(GameOverScenePath)
		else:
			end_battle(false)


# ------------------------------------------------------------- speech bubbles

## Handles Confirm for active Kristal speech bubbles in the dialogue/preparation states.
func _handle_speech_bubble_input() -> void:
	if speech_bubbles.is_empty():
		return
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.input == null:
		return
	if not boot.input.is_pressed(UtInput.Confirm):
		return
	advance_speech_bubbles()


## Advances every active bubble once (Kristal Battle:advanceBoxes input path).
func advance_speech_bubbles() -> void:
	for bubble : DrBattleSpeechBubble in speech_bubbles.duplicate():
		if bubble != null and is_instance_valid(bubble):
			bubble.advance()


## True while any speech bubble is still active and can delay DIALOG/TURN_PREPARATION.
func has_active_speech_bubbles() -> bool:
	for bubble : DrBattleSpeechBubble in speech_bubbles:
		if bubble != null and is_instance_valid(bubble) and not bubble.is_finished():
			return true
	return false


## Removes all active speech bubbles.
func clear_speech_bubbles() -> void:
	for bubble : DrBattleSpeechBubble in speech_bubbles.duplicate():
		if bubble != null and is_instance_valid(bubble):
			bubble.finish()
	speech_bubbles.clear()


func _on_speech_bubble_finished(bubble : DrBattleSpeechBubble) -> void:
	speech_bubbles.erase(bubble)


## Spawns a Kristal SpeechBubble at a world/screen anchor. The speaker may be an enemy or a
## party member; it receives the bubble reference and supplies its dialogue_bubble style.
func spawn_speech_bubble(text : Variant, anchor : Vector2, options : Dictionary = {},
		speaker : Variant = null) -> DrBattleSpeechBubble:
	var opts : Dictionary = options.duplicate(true) if options != null else {}
	if not opts.has("style"):
		var style_value : String = ""
		if speaker != null and is_instance_valid(speaker):
			style_value = str(speaker.get("dialogue_bubble"))
		opts["style"] = style_value if not style_value.is_empty() else DrBattleSpeechBubble.DEFAULT_STYLE
	if speaker != null and is_instance_valid(speaker):
		var previous : Variant = speaker.get("bubble")
		if previous is DrBattleSpeechBubble and is_instance_valid(previous):
			(previous as DrBattleSpeechBubble).finish()
		opts["speaker"] = speaker
	var bubble : DrBattleSpeechBubble = DrBattleSpeechBubble.new()
	bubble.name = "SpeechBubble"
	bubble.setup(text, opts)
	bubble.position = anchor
	add_child(bubble, true)
	speech_bubbles.append(bubble)
	bubble.finished.connect(_on_speech_bubble_finished.bind(bubble))
	if speaker != null and is_instance_valid(speaker):
		speaker.set("bubble", bubble)
	return bubble


## Spawns a bubble on one of the party battlers. Defaults to the right side of the member so it
## stays inside the 640x480 battle screen.
func spawn_party_speech_bubble(member_index : int, text : Variant,
		options : Dictionary = {}) -> DrBattleSpeechBubble:
	if member_index < 0 or member_index >= party_members.size():
		return null
	var member : BattlePartyMember = party_members[member_index]
	if member == null:
		return null
	var opts : Dictionary = options.duplicate(true) if options != null else {}
	if not opts.has("right"):
		opts["right"] = true
	var right : bool = bool(opts.get("right", true))
	var source_size : Vector2 = DrBattlePartySprite.actor_source_size_for(member)
	var sprite_position : Vector2 = Vector2.ZERO
	if member_index < party_sprites.size() and party_sprites[member_index] != null \
			and is_instance_valid(party_sprites[member_index]):
		sprite_position = party_sprites[member_index].position
	else:
		var count : int = maxi(1, party_members.size())
		sprite_position = Vector2(DrBattleUiTheme.action_box_x(member_index, count) + 106.5, 230.0)
	var anchor : Vector2 = sprite_position + Vector2(
		source_size.x if right else -source_size.x, -source_size.y) + member.dialogue_offset
	return spawn_speech_bubble(text, anchor, opts, member)


# ------------------------------------------------------------- events glue

## Battle_CallEnemyEvent; a slot >= 0 limits the call to one enemy.
func call_enemy_event(enemy_event : int, slot : int = -1) -> void:
	# Battle_CallEnemyEvent.gml:10-34: -1 broadcasts to all three slots; any other value must be
	# a valid slot index (0..EnemySlotCount-1), otherwise the call is ignored and returns false.
	if slot != -1:
		if slot >= 0 and slot < EnemySlotCount and _enemies[slot] != null:
			_enemies[slot].notify(enemy_event)
		return

	for enemy : BattleEnemy in _enemies:
		if enemy != null:
			enemy.notify(enemy_event)


## Battle_CallSoulEventHurt.
func call_soul_event_hurt() -> void:
	if DebugService.damage_blocked():
		return
	if soul != null:
		soul.hurt()


## Battle_CallSoulEventBulletCollision.gml: validates the bullet and runs the soul's
## BULLET_COLLISION event. The soul checks its invulnerability timer and calls back into the
## bullet's SOUL_COLLISION event (battle_soul/Other_10.gml).
func call_soul_event_bullet_collision(bullet : BattleBullet = null) -> bool:
	if bullet != null and (bullet.destroyed or not _alive(bullet)):
		return false

	if soul == null or not _alive(soul):
		return false

	if bullet == null:
		# Caller without a specific bullet: keep the overlap scan but run it through the same
		# soul event so invulnerability and hurt are applied exactly once per hit.
		for item : Variant in bullets.duplicate():
			if item == null or not is_instance_valid(item):
				continue
			var other : BattleBullet = item
			if other.destroyed:
				continue
			if not other.bullet_rect.intersects(soul.soul_rect):
				continue
			soul.on_bullet_collision(other)
		return true

	soul.on_bullet_collision(bullet)
	return true


## Battle_CallBulletEventSoulCollision: the bullet's SOUL_COLLISION event (Other_10).
func call_bullet_event_soul_collision(bullet : BattleBullet) -> bool:
	if soul == null or not _alive(soul) or bullet.destroyed or not _alive(bullet):
		return false

	bullet.on_soul_collision()
	return true


## Adds a bullet to the board canvas and tracks it for step/turn-end dispatch.
func spawn_bullet(bullet : BattleBullet, position_value : Vector2) -> BattleBullet:
	bullet.battle = self
	bullet.position = position_value
	bullets.append(bullet)
	var parent : Node = board.board_canvas if board != null and board.board_canvas != null else self
	parent.add_child(bullet)
	return bullet
