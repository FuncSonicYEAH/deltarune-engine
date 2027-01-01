class_name BattleEnemy
extends Node2D
## Port of objects/battle_enemy (Create_0 + the fourteen Other_10..Other_23 event stubs).
##
## The reference base object declares one empty event per BattleEnemyEvent and content objects
## override/connect the ones they need. The port keeps that shape with fourteen signals plus
## fourteen hook methods, dispatched through notify(). Concrete enemies (for example
## BattleEnemyDummy) only override the hooks they care about.

## Owning battle (assigned by Battle.set_enemy).
var battle : Battle = null

## Reference _enemy_slot.
var slot : int = -1

## Enemy display name, e.g. "Dummy" (C# BattleEnemy.name; renamed because Node.name is built-in).
var enemy_name : String = ""

## Current HP (reference _enemy_hp).
var hp : float = 0.0

## Maximum HP.
var hp_max : float = 20.0

## Attack stat used by enemy damage calculations.
var atk : float = 5.0

## Kristal EnemyBattler.graze_tension: TP granted the first time a bullet from this enemy is grazed.
var graze_tension : float = 1.6

## Defence stat used by the fight damage formula.
var def : float = 0.0

## Reference _enemy_spareable: can be spared through the mercy menu.
var spareable : bool = false

## DR enemy-select MERCY percentage (0..100).
var mercy : float = 0.0

## MERCY added when sparing below 100% (Kristal EnemyBattler.spare_points).
var spare_points : float = 20.0

## DR enemy-select selectable flag.
var selectable : bool = true

## Defeat reason (Kristal EnemyBattler.done_state): "SPARED"/"PACIFIED"/"" while active.
var done_state : String = ""

## Gray comment shown after the enemy name in ENEMYSELECT (e.g. "(Tired)" / custom text).
var comment : String = ""

## Optional extra icon paths/names shown next to the name.
var icons : Array = []

## DR TIRED state (used by the enemy-select display and MAGIC button glow).
var tired : bool = false

## Fraction of max HP at/below which taking damage makes the enemy TIRED (Kristal 0.5 in dark).
var tired_percentage : float = 0.5

## Hurt animation timer in reference frames (set on damage, cleared by the sprite step).
var hurt_timer : float = 0.0

## Battler hit_count used by Kristal statusMessage to stack consecutive numbers (reset each turn).
var hit_count : int = 0

## Kristal EnemyBattler speech bubble settings: style override ("round"/"cyber"/"long_right")
## and offset from the battler's side centre. A speech bubble is spawned via
## spawn_speech_bubble() by enemy content or cutscenes.
var dialogue_bubble : String = ""
var dialogue_offset : Vector2 = Vector2.ZERO
var bubble : DrBattleSpeechBubble = null

## P6 animated DR enemy sprite (created by _ready when the actor has imported battle art).
var dr_sprite : DrBattleEnemySprite = null

## DR snowgrave-style disabled MERCY bar (drawn with a red X instead of the yellow fill).
var disable_mercy : bool = false

## Reference _enemy_center_pos: centre of the body, used by the fight animation.
var center_pos : Vector2 = Vector2.ZERO

## Raised when HP changes (current, maximum).
signal hp_changed(current : float, maximum : float)

## Raised once when HP reaches 0.
signal defeated(enemy : BattleEnemy)

# The fourteen reference enemy events (Other_10 .. Other_23).
signal on_init
signal on_battle_start
signal on_menu_start
signal on_menu_switch
signal on_menu_choice_switch
signal on_menu_end
signal on_dialog_start
signal on_dialog_end
signal on_turn_preparation_start
signal on_turn_preparation_end
signal on_turn_start
signal on_turn_end
signal on_board_resetting_start
signal on_board_resetting_end

var _body : AnimatedSprite2D = null

## True once notify() dispatched the INIT event.
var initialised : bool = false

## True when this enemy has been defeated and must be removed.
var is_dead : bool:
	get:
		return hp <= 0.0


## Kristal actor id used for the imported enemy battle art ("" when the enemy has no DR art).
func get_actor_id() -> String:
	return ""


## Kristal actor display size in source pixels (used for layout/centre calculations).
func get_actor_source_size() -> Vector2:
	var id : String = get_actor_id()
	if id.is_empty():
		return Vector2.ZERO
	return DrBattleEnemySprite.actor_source_size(id)


## Offset from the enemy's bottom-centre position to the middle of its visible body.
func get_center_offset() -> Vector2:
	var id : String = get_actor_id()
	if id.is_empty():
		return Vector2(0.0, -80.0)
	return DrBattleEnemySprite.center_offset(id)


## Refreshes center_pos from the current enemy position and DR sprite metadata.
func refresh_center_pos() -> void:
	center_pos = position + get_center_offset()


## Number of ACT actions offered for this enemy (reference _enemy_action_number).
func get_action_number() -> int:
	return 0


## ACT action labels, row/column order of the reference _enemy_action_names.
func action_name(_column : int) -> String:
	return ""


## Sprite used for the battle body; empty means the enemy draws nothing. The reference
## battle_enemy object has no sprite at all, so the base default is empty.
func get_sprite_name() -> String:
	return ""


## EXP awarded when this enemy is defeated.
func get_exp_reward() -> int:
	return 0


## GOLD awarded when this enemy is defeated.
func get_gold_reward() -> int:
	return 0


## Line shown in a speech bubble during the DIALOG state (empty means no bubble).
func get_dialog_text() -> String:
	return ""


## World-space anchor for this battler's speech bubble (Kristal Battler:spawnSpeechBubble).
func get_speech_bubble_anchor(right : bool = false) -> Vector2:
	var source_size : Vector2 = get_actor_source_size()
	if source_size == Vector2.ZERO:
		source_size = DrBattleEnemySprite.actor_source_size(get_actor_id())
	return position + Vector2(source_size.x if right else -source_size.x,
		-source_size.y) + dialogue_offset


## Creates a Kristal-style speech bubble for this enemy. Defaults to the left side (right=false)
## like Kristal Battler:spawnSpeechBubble; pass options {"right": true} for the other side.
func spawn_speech_bubble(text : Variant, options : Dictionary = {}) -> DrBattleSpeechBubble:
	if battle == null:
		return null
	var opts : Dictionary = options.duplicate(true) if options != null else {}
	if not opts.has("right"):
		opts["right"] = false
	var right : bool = bool(opts.get("right", false))
	return battle.spawn_speech_bubble(text, get_speech_bubble_anchor(right), opts, self)


# ---------------------------------------------------------------------------------------
# DR battle UI state helpers (enemy-select HP/MERCY bars)
# ---------------------------------------------------------------------------------------

## True when the enemy is TIRED (DR phase 2 enemy-select display / pacify glow).
func is_tired() -> bool:
	return tired


## True when the enemy can be spared in DR (full MERCY, or the legacy spareable flag).
func can_spare() -> bool:
	return spareable or mercy >= 100.0


## DR enemy-select HP percentage text (e.g. "50%").
func get_health_display() -> String:
	if hp_max <= 0.0:
		return "0%"
	return "%d%%" % int(ceil(clampf(hp / hp_max, 0.0, 1.0) * 100.0))


## DR enemy-select MERCY percentage text.
func get_mercy_display() -> String:
	return "%d%%" % int(ceil(clampf(mercy, 0.0, 100.0)))


func get_mercy_color() -> Color:
	return BattlePalette.BATTLE_MERCY_TEXT


## Adds (or removes) MERCY, clamped to 0..100 (Kristal EnemyBattler:addMercy).
## Shows the floating "+X%" / "MISS" / full-MERCY status at the enemy and plays mercyadd with
## Kristal's amount-based pitch.
func add_mercy(amount : float) -> void:
	mercy = clampf(mercy + amount, 0.0, 100.0)
	if battle == null or not is_instance_valid(battle) or not battle.is_inside_tree():
		return
	if is_zero_approx(amount):
		DrBattleDamageNumber.spawn_enemy_status(battle, self, "msg", "miss", Color.WHITE,
			false, 2.0, "EnemyStatusPopup")
		return
	if amount > 0.0:
		var pitch : float = 0.8
		if amount < 99.0:
			pitch = 1.0
		if amount <= 50.0:
			pitch = 1.2
		if amount <= 25.0:
			pitch = 1.4
		var path : String = DrBattleAssets.sound_path("mercyadd")
		var boot : GameBootstrap = GameBootstrap.instance
		if not path.is_empty() and boot != null and boot.audio != null:
			boot.audio.play_sfx(path, 0.8, pitch)
	var popup_color : Color = Color(0.0, 1.0, 0.0, 1.0) if is_equal_approx(amount, 100.0) else Color.WHITE
	DrBattleDamageNumber.spawn_enemy_status(battle, self, "mercy", amount, popup_color,
		false, 2.0, "Damage")


## Sets the DR TIRED state (Kristal EnemyBattler:setTired). Newly becoming tired shows the
## blue TIRED status + spellcast sound; waking clears the "(Tired)" menu comment.
func set_tired(value : bool) -> void:
	var was_tired : bool = tired
	tired = value
	if tired:
		comment = LangService.translate("battle.enemy.comment.tired", "(Tired)")
		if not was_tired and battle != null and is_instance_valid(battle) and battle.is_inside_tree():
			var tired_color : Color = Color(0.0, 0.7, 1.0, 1.0)
			DrBattleDamageNumber.spawn_enemy_status(battle, self, "msg", "tired", tired_color,
				false, 2.0, "EnemyStatusPopup")
			var boot : GameBootstrap = GameBootstrap.instance
			var path : String = DrBattleAssets.sound_path("spellcast")
			if not path.is_empty() and boot != null and boot.audio != null:
				boot.audio.play_sfx(path, 0.5, 0.9)
	else:
		comment = ""
		if was_tired and battle != null and is_instance_valid(battle) and battle.is_inside_tree():
			DrBattleDamageNumber.spawn_enemy_status(battle, self, "msg", "awake",
				Color(0.0, 0.7, 1.0, 1.0), false, 2.0, "EnemyStatusPopup")


## DR ACT menu entries: name, description, tp (cost) and optional party restriction.
## The legacy UT ACT helpers (get_action_number/action_name) stay for the old menu path;
## subclasses override this for the richer DR act list.
func get_act_list() -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	for i : int in range(get_action_number()):
		var act_name : String = action_name(i)
		if act_name.is_empty():
			continue
		result.append({
			"id": act_name,
			"name": act_name,
			"description": get_act_description(act_name),
			"tp": 0.0,
		})
	return result


## Description for an ACT action (overridable).
func get_act_description(_action_name : String) -> String:
	return ""


## Default Check/ACT text shown in the battle textbox.
func get_check_text() -> String:
	return LangService.translate("battle.enemy.check") % [
		enemy_name.to_upper(), int(atk), int(def)]


## Executes an ACT and returns the battle text to display (string or array of pages; Kristal EnemyBattler:onAct).
func perform_act(member : BattlePartyMember, act_name : String, _battle : Battle = null) -> Variant:
	if member == null:
		return ""
	if act_name.to_lower() == "check":
		return get_check_text()
	return LangService.translate("battle.enemy.act.used") % [member.display_name, act_name]


## TP awarded by an ACT (default 0, matching the base Kristal act flow).
func get_act_tension(_act_name : String) -> float:
	return 0.0


## Kristal EnemyBattler:getXAction(battler): default name of the enemy-provided X-Action.
func get_x_action(_battler : BattlePartyMember = null) -> String:
	return LangService.translate("battle.xact.standard", "Standard")


## Kristal EnemyBattler:isXActionShort(battler): short X-Actions resolve simultaneously.
func is_x_action_short(_battler : BattlePartyMember = null) -> bool:
	return false


## TP awarded by an X-Action (default 0).
func get_x_action_tension(_x_action_name : String) -> float:
	return 0.0


## Executes an X-Action (Kristal EnemyBattler:onAct with the X-Action name); returns text/pages.
func perform_x_action(member : BattlePartyMember, x_action_name : String, _battle : Battle = null) -> Variant:
	if member == null:
		return ""
	return LangService.translate("battle.flow.xact.used", "* %s used %s.") % [
		member.display_name, x_action_name]


## Default DR attack damage formula (Kristal EnemyBattler:getAttackDamage).
func get_attack_damage(member : BattlePartyMember, points : int) -> int:
	if member == null or points <= 0:
		return 0
	var value : float = (float(member.attack) * float(points)) / 20.0 - float(def) * 3.0
	return maxi(0, int(roundf(value)))


## Kristal EnemyBattler:getGrazeTension.
func get_graze_tension() -> float:
	return graze_tension


## Default TP earned from an attack timing result (Kristal EnemyBattler:getAttackTension).
func get_attack_tension(points : int, reduced : bool = false) -> int:
	if points <= 0:
		return 0
	return maxi(0, int(roundf(float(points) / (65.0 if reduced else 25.0))))


func _ready() -> void:
	# Create_0.gml: depth=DEPTH_BATTLE.ENEMY.
	z_index = 200  # -(DEPTH_BATTLE.ENEMY)

	var sprite_name : String = get_sprite_name()
	if not sprite_name.is_empty():
		_body = BattleSprites.create(self, sprite_name)

	var actor_id : String = get_actor_id()
	if not actor_id.is_empty():
		dr_sprite = DrBattleEnemySprite.new()
		dr_sprite.name = "BattleSprite"
		dr_sprite.setup(self, actor_id)
		add_child(dr_sprite)
		refresh_center_pos()


## Battle_CallEnemyEvent equivalent: dispatches one of the fourteen events.
func notify(enemy_event : int) -> void:
	if enemy_event == BattleEnemyEvent.Init:
		initialised = true

	match enemy_event:
		BattleEnemyEvent.Init:
			on_init.emit()
			reference_init()
		BattleEnemyEvent.BattleStart:
			on_battle_start.emit()
			reference_battle_start()
		BattleEnemyEvent.MenuStart:
			on_menu_start.emit()
			reference_menu_start()
		BattleEnemyEvent.MenuSwitch:
			on_menu_switch.emit()
			reference_menu_switch()
		BattleEnemyEvent.MenuChoiceSwitch:
			on_menu_choice_switch.emit()
			reference_menu_choice_switch()
		BattleEnemyEvent.MenuEnd:
			on_menu_end.emit()
			reference_menu_end()
		BattleEnemyEvent.DialogStart:
			on_dialog_start.emit()
			reference_dialog_start()
		BattleEnemyEvent.DialogEnd:
			on_dialog_end.emit()
			reference_dialog_end()
		BattleEnemyEvent.TurnPreparationStart:
			on_turn_preparation_start.emit()
			reference_turn_preparation_start()
		BattleEnemyEvent.TurnPreparationEnd:
			on_turn_preparation_end.emit()
			reference_turn_preparation_end()
		BattleEnemyEvent.TurnStart:
			on_turn_start.emit()
			reference_turn_start()
		BattleEnemyEvent.TurnEnd:
			on_turn_end.emit()
			reference_turn_end()
		BattleEnemyEvent.BoardResettingStart:
			on_board_resetting_start.emit()
			reference_board_resetting_start()
		BattleEnemyEvent.BoardResettingEnd:
			on_board_resetting_end.emit()
			reference_board_resetting_end()


## Applies fight/act damage. Returns the amount actually removed.
func damage(amount : float) -> float:
	if amount <= 0.0 or is_dead:
		return 0.0

	var before : float = hp
	hp = max(0.0, hp - amount)
	if hp > 0.0:
		hurt_timer = 15.0
		# Kristal EnemyBattler:onHurt(): damage shake + auto-TIRED at tired_percentage of max HP.
		if dr_sprite != null and is_instance_valid(dr_sprite):
			dr_sprite.apply_damage_shake()
		if tired_percentage > 0.0 and hp <= hp_max * tired_percentage:
			set_tired(true)
	hp_changed.emit(hp, hp_max)

	if hp <= 0.0:
		defeated.emit(self)
		_on_defeated()

	return before - hp


## Heals the enemy (ACT/mercy content hook).
func heal(amount : float) -> void:
	if amount <= 0.0:
		return
	hp = min(hp_max, hp + amount)
	hp_changed.emit(hp, hp_max)


# Reference hook methods (objects/battle_enemy/Other_10..Other_23); all empty in the base object.
## Other_10.gml (INIT).
func reference_init() -> void:
	pass


## Other_11.gml (BATTLE_START).
func reference_battle_start() -> void:
	pass


## Other_12.gml (MENU_START).
func reference_menu_start() -> void:
	pass


## Other_13.gml (MENU_SWITCH).
func reference_menu_switch() -> void:
	pass


## Other_14.gml (MENU_CHOICE_SWITCH).
func reference_menu_choice_switch() -> void:
	pass


## Other_15.gml (MENU_END).
func reference_menu_end() -> void:
	pass


## Other_16.gml (DIALOG_START).
func reference_dialog_start() -> void:
	pass


## Other_17.gml (DIALOG_END).
func reference_dialog_end() -> void:
	pass


## Other_18.gml (TURN_PREPARATION_START).
func reference_turn_preparation_start() -> void:
	pass


## Other_19.gml (TURN_PREPARATION_END).
func reference_turn_preparation_end() -> void:
	pass


## Other_20.gml (TURN_START).
func reference_turn_start() -> void:
	pass


## Other_21.gml (TURN_END).
func reference_turn_end() -> void:
	pass


## Other_22.gml (BOARD_RESETTING_START).
func reference_board_resetting_start() -> void:
	pass


## Other_23.gml (BOARD_RESETTING_END).
func reference_board_resetting_end() -> void:
	pass


## Starts the defeat presentation (Battle._on_enemy_defeated calls this after removing the
## slot). Enemies without a DR sprite simply free themselves like the legacy port.
func begin_defeat() -> void:
	hurt_timer = 0.0
	done_state = "DEFEATED"
	if dr_sprite != null and is_instance_valid(dr_sprite):
		dr_sprite.play_defeat()
	else:
		queue_free()


## Starts the non-violent spare presentation after Battle removes the slot. Kristal uses a
## spare flash + afterimages instead of the death particles/defeat animation.
func begin_spare(pacified : bool = false) -> void:
	hurt_timer = 0.0
	done_state = "PACIFIED" if pacified else "SPARED"
	on_spared()
	if dr_sprite != null and is_instance_valid(dr_sprite):
		dr_sprite.play_spare(pacified)
	else:
		queue_free()


## Overridable spare hook (Kristal EnemyBattler:onSpared).
func on_spared() -> void:
	pass


## Called after the HP reached 0 (death particles, rewards).
func _on_defeated() -> void:
	pass
