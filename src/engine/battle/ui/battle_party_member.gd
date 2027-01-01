class_name BattlePartyMember
extends RefCounted
## Battle party member state + view-model entry (Kristal PartyBattler/PartyMember subset).
## Built from PartyService + PlayerService + Overworld actor metadata; P3 adds per-member battle
## HP, spells, selected action/icon, defending state and attack timing colors used by the DR flow.

const PARTY_META : Dictionary = {
	"kris": {
		"color": Color(0.0, 1.0, 1.0, 1.0), "damage_color": Color(0.5, 1.0, 1.0, 1.0),
		"hp": 90, "attack": 10, "defense": 2, "magic": 0,
		"has_act": true, "has_spells": false,
		# Kris has no MAGIC menu in the template, so no X-Action.
		"has_xact": false, "xact_name": "K-Action", "xact_color": Color(0.5, 1.0, 1.0, 1.0),
	},
	"susie": {
		"color": Color(1.0, 0.0, 1.0, 1.0), "damage_color": Color(0.8, 0.6, 0.8, 1.0),
		"hp": 110, "attack": 14, "defense": 2, "magic": 1,
		"has_act": false, "has_spells": true,
		"has_xact": true, "xact_name": "S-Action", "xact_color": Color(1.0, 0.5, 1.0, 1.0),
	},
	"ralsei": {
		"color": Color(0.0, 1.0, 0.0, 1.0), "damage_color": Color(0.5, 1.0, 0.5, 1.0),
		"hp": 70, "attack": 8, "defense": 2, "magic": 7,
		"has_act": false, "has_spells": true,
		"has_xact": true, "xact_name": "R-Action", "xact_color": Color(0.5, 1.0, 0.5, 1.0),
	},
	"noelle": {
		"color": Color(1.0, 1.0, 0.0, 1.0), "damage_color": Color(1.0, 1.0, 0.3, 1.0),
		"hp": 90, "attack": 3, "defense": 1, "magic": 11,
		"has_act": false, "has_spells": true,
		"has_xact": true, "xact_name": "N-Action", "xact_color": Color(1.0, 1.0, 0.5, 1.0),
	},
	"frisk": {
		"color": Color(1.0, 1.0, 1.0, 1.0), "damage_color": Color(1.0, 1.0, 1.0, 1.0),
		"hp": 20, "attack": 10, "defense": 2, "magic": 0,
		"has_act": true, "has_spells": false,
		"has_xact": true, "xact_name": "F-Action", "xact_color": Color(170.0 / 255.0, 1.0, 0.0, 1.0),
	},
}

var actor_id : String = "kris_dark"
var base_id : String = "kris"
var display_name : String = ""
var color : Color = Color.WHITE
## Kristal PartyMember:getDamageColor(): color of damage numbers this member deals to enemies.
var damage_color : Color = Color.WHITE
var hp : int = 1
var hp_max : int = 1
var attack : int = 0
var defense : int = 0
var magic : int = 0
var has_act : bool = true
var has_spells : bool = false
## Kristal PartyMember:hasXAct()/getXActName()/getXActColor(): the member-specific X-Action
## listed first in their MAGIC menu (S-Action / R-Action / N-Action). Kris has none.
var has_xact : bool = false
var xact_name : String = ""
var xact_color : Color = Color.WHITE
var light_world : bool = false

## Kristal PartyBattler speech bubble settings and the active bubble reference.
var dialogue_bubble : String = ""
var dialogue_offset : Vector2 = Vector2.ZERO
var bubble : DrBattleSpeechBubble = null

## Spell definitions available to this member: id/name/description/effect/cost/target/tags.
var spells : Array[Dictionary] = []

## Attack timing UI colors (Kristal PartyMember attack_bar_color / attack_box_color).
var attack_bar_color : Color = Color(1.0, 1.0, 1.0, 1.0)
var attack_box_color : Color = Color(0.5, 0.5, 0.5, 1.0)
var attack_crit_size : int = 1

var head_icon_name : String = "head"
var head_icon_path : String = ""
var head_icon : Texture2D = null
var name_sprite_path : String = ""
var name_sprite : Texture2D = null

## Per-turn action state.
var down : bool = false
var sleeping : bool = false
var defending : bool = false
var selected_action : String = ""
var selected_target_slot : int = -1
var selected_spell : String = ""
var selected_item_index : int = -1
var hurt_timer : float = 0.0
var hurt_flash : float = 0.0
## Battler hit_count for consecutive status messages (reset each turn).
var hit_count : int = 0


static func create(p_actor_id : String, p_light_world : bool = false,
		boot : GameBootstrap = null) -> BattlePartyMember:
	var member : BattlePartyMember = BattlePartyMember.new()
	member.actor_id = p_actor_id if not p_actor_id.is_empty() else "kris_dark"
	member.light_world = p_light_world
	var folder : Array[String] = DrBattleAssets.party_folder(member.actor_id)
	member.base_id = folder[0]
	var meta : Dictionary = PARTY_META.get(member.base_id, {}) as Dictionary
	var localized_name : String = LangService.translate("ui.party." + member.base_id + ".name",
		member.base_id.capitalize())
	member.display_name = localized_name if not localized_name.is_empty() else member.base_id.capitalize()
	member.color = meta.get("color", Color.WHITE) as Color
	member.damage_color = meta.get("damage_color", member.color) as Color
	member.hp_max = int(meta.get("hp", 1))
	member.hp = member.hp_max
	member.attack = int(meta.get("attack", 0))
	member.defense = int(meta.get("defense", 0))
	member.magic = int(meta.get("magic", 0))
	member.has_act = bool(meta.get("has_act", true))
	member.has_spells = bool(meta.get("has_spells", false))
	member.has_xact = bool(meta.get("has_xact", false))
	member.xact_name = LangService.translate("battle.xact." + member.base_id + ".name",
		String(meta.get("xact_name", "X-Action")))
	var xact_color_value : Variant = meta.get("xact_color", member.color)
	member.xact_color = xact_color_value as Color if xact_color_value is Color else member.color
	member._configure_character()
	member.refresh_assets()
	member.sync_from_services(boot)
	return member


func refresh_assets() -> void:
	head_icon_path = DrBattleAssets.party_icon_path(actor_id, head_icon_name, light_world)
	head_icon = DrBattleAssets.party_icon(actor_id, head_icon_name, light_world)
	name_sprite_path = DrBattleAssets.party_name_path(actor_id)
	name_sprite = DrBattleAssets.party_name_sprite(actor_id)


func set_head_icon(icon : String) -> void:
	if icon == head_icon_name:
		return
	head_icon_name = icon
	refresh_assets()


func reset_head_icon() -> void:
	# Default battle head icon: downed members keep head_hurt, living members show head.
	set_head_icon("head_hurt" if hp <= 0 or down else "head")


## Battle dialogue speaker metadata for this member (Kristal actor portrait_path/offset + face).
## Returns {} for actors without a dialogue portrait (Kris/Frisk). [param face_override] swaps the
## default expression, e.g. "nervous_side" for Susie or "blush" for Ralsei.
## Spawns a Kristal-style speech bubble on this party battler. Defaults to the member's right
## side (the party stands on the left of the battle screen).
func spawn_speech_bubble(battle : Battle, text : Variant, options : Dictionary = {}) -> DrBattleSpeechBubble:
	if battle == null:
		return null
	var member_index : int = battle.party_members.find(self)
	if member_index < 0:
		return null
	return battle.spawn_party_speech_bubble(member_index, text, options)


func get_speaker_meta(face_override : String = "") -> Dictionary:
	var actor_def : OverworldActorDef = OverworldActors.get_def(StringName(actor_id))
	if actor_def == null:
		match base_id:
			"kris":
				actor_def = OverworldActors.get_def(OverworldActors.KRIS_DARK)
			"susie":
				actor_def = OverworldActors.get_def(
					OverworldActors.SUSIE_LIGHT if light_world else OverworldActors.SUSIE_DARK)
			"ralsei":
				actor_def = OverworldActors.get_def(OverworldActors.RALSEI_DARK)
			"noelle":
				actor_def = OverworldActors.get_def(OverworldActors.NOELLE_LIGHT)
	if actor_def == null:
		return {}
	var has_portrait : bool = not actor_def.portrait_path.is_empty()
	if not has_portrait and actor_def.voice.is_empty():
		return {}
	var meta : Dictionary = {"actor_id": actor_id}
	if has_portrait:
		var face : String = face_override.strip_edges()
		if face.is_empty():
			face = actor_def.default_face
		meta["portrait_path"] = actor_def.portrait_path
		meta["portrait_offset"] = actor_def.portrait_offset
		meta["face"] = face
	if not actor_def.voice.is_empty():
		meta["voice"] = actor_def.voice
	return meta


## Kris mirrors PlayerService's HP and equipment/battle bonuses while keeping the Deltarune
## chapter 1 base stats (90 HP / ATK 10 / DEF 2). Legacy UT saves start at 20 max HP; the record
## is widened to the Deltarune max while preserving the current health ratio. ATK/DEF use the
## Kristal base stat + equipment bonuses + active battle temporary stats (never the legacy
## PlayerService base DEF of 10).
func sync_from_services(boot : GameBootstrap = null) -> void:
	if base_id != "kris" or boot == null or boot.player == null:
		return
	var player : PlayerService = boot.player
	var meta : Dictionary = PARTY_META["kris"] as Dictionary
	var base_hp_max : int = int(meta.get("hp", 90))
	if player.hp_max < base_hp_max:
		var old_max : int = player.hp_max
		var old_hp : int = player.hp
		player.hp_max = base_hp_max
		if old_max > 0:
			player.hp = clampi(int(roundf(float(old_hp) * float(base_hp_max) / float(old_max))),
				0, base_hp_max)
		else:
			player.hp = base_hp_max
	hp_max = maxi(base_hp_max, player.hp_max)
	if player.hp_max != hp_max:
		player.hp_max = hp_max
	hp = clampi(player.hp, 0, hp_max)
	var temp_atk : int = player.battle_temp_atk if player.is_in_battle else 0
	var temp_def : int = player.battle_temp_def if player.is_in_battle else 0
	attack = int(meta.get("attack", 10)) + player.atk_item + temp_atk
	defense = int(meta.get("defense", 2)) + player.def_item + temp_def


static func _make_spell(spell_id : String, cost : float, target : String,
		tags : Array[String]) -> Dictionary:
	return {
		"id": spell_id,
		"name": LangService.translate("battle.spell." + spell_id + ".name", spell_id.capitalize()),
		"description": LangService.translate("battle.spell." + spell_id + ".description"),
		"effect": LangService.translate("battle.spell." + spell_id + ".effect"),
		"cost": cost,
		"target": target,
		"tags": tags,
	}


## Character-specific spells and attack-timing colors (Kristal data/party/*.lua defaults).
func _configure_character() -> void:
	spells.clear()
	match base_id:
		"kris":
			attack_bar_color = Color(0.0, 162.0 / 255.0, 232.0 / 255.0, 1.0)
			attack_box_color = Color(0.0, 0.0, 1.0, 1.0)
		"susie":
			attack_bar_color = Color(234.0 / 255.0, 121.0 / 255.0, 200.0 / 255.0, 1.0)
			attack_box_color = Color(0.5, 0.0, 0.5, 1.0)
			spells.append(_make_spell("rude_buster", 50.0, "enemy", ["rude", "damage"]))
		"ralsei":
			attack_bar_color = Color(181.0 / 255.0, 230.0 / 255.0, 29.0 / 255.0, 1.0)
			attack_box_color = Color(0.0, 0.5, 0.0, 1.0)
			spells.append(_make_spell("pacify", 16.0, "enemy", ["spare_tired"]))
			spells.append(_make_spell("heal_prayer", 32.0, "ally", ["heal"]))
		"noelle":
			attack_bar_color = Color(1.0, 1.0, 0.0, 1.0)
			attack_box_color = Color(0.5, 0.5, 0.0, 1.0)
			spells.append(_make_spell("ice_shock", 32.0, "enemy", ["ice", "damage"]))
		"frisk":
			attack_bar_color = Color(1.0, 1.0, 1.0, 1.0)
			attack_box_color = Color(0.5, 0.5, 0.5, 1.0)


## Returns the spell definition for [param spell_id], or an empty dictionary.
func get_spell(spell_id : String) -> Dictionary:
	for spell : Dictionary in spells:
		if String(spell.get("id", "")) == spell_id:
			return spell
	return {}


## True while this party member can still act (not downed or sleeping).
func is_active() -> bool:
	return hp > 0 and not down and not sleeping


## Resets the per-turn selection/defending state and the action-box head icon.
func reset_for_turn() -> void:
	defending = false
	selected_action = ""
	selected_target_slot = -1
	selected_spell = ""
	selected_item_index = -1
	hurt_timer = 0.0
	hurt_flash = 0.0
	hit_count = 0
	sleeping = false
	if hp <= 0:
		hp = 0
		down = true
		set_head_icon("head_hurt")
	else:
		down = false
		reset_head_icon()


## Healing helper; Kris mirrors the change into PlayerService. Revives downed members.
func heal(amount : int) -> int:
	if amount <= 0 or hp_max <= 0:
		return 0
	var was_down : bool = hp <= 0 or down
	var before : int = hp
	hp = mini(hp_max, hp + amount)
	var restored : int = hp - before
	if restored > 0:
		if was_down:
			down = false
			sleeping = false
			hurt_timer = 0.0
			hurt_flash = 0.0
			reset_head_icon()
		if base_id == "kris":
			var boot : GameBootstrap = GameBootstrap.instance
			if boot != null and boot.player != null:
				boot.player.hp = hp
	return restored


## Damage helper; returns the HP lost. Reaching 0 HP downs the member.
func take_damage(amount : int) -> int:
	if amount <= 0 or hp <= 0:
		return 0
	var before : int = hp
	hp = maxi(0, hp - amount)
	var lost : int = before - hp
	if lost > 0:
		hurt_timer = 30.0
		hurt_flash = 0.5
		if base_id == "kris":
			var boot : GameBootstrap = GameBootstrap.instance
			if boot != null and boot.player != null:
				boot.player.hp = hp
		if hp <= 0:
			down = true
			sleeping = false
			defending = false
			selected_action = ""
			selected_target_slot = -1
			selected_spell = ""
			selected_item_index = -1
			set_head_icon("head_hurt")
	return lost


## Kristal PartyBattler:calculateDamage + defending reduction.
## [param all_targets] uses the 3/4 all-party defending multiplier (single target uses 2/3).
## [param exact] bypasses defense and defending reduction entirely.
func calculate_incoming_damage(amount : int, all_targets : bool = false, exact : bool = false) -> int:
	if amount <= 0:
		return 0
	var value : int = amount
	if not exact:
		var def_value : int = maxi(0, defense)
		var threshold_a : float = float(maxi(1, hp_max)) / 5.0
		var threshold_b : float = float(maxi(1, hp_max)) / 8.0
		for _i : int in range(mini(def_value, 1000)):
			if float(value) > threshold_a:
				value -= 3
			elif float(value) > threshold_b:
				value -= 2
			else:
				value -= 1
			if value <= 0:
				value = 0
				break
		value = maxi(value, 1)
		if defending:
			if all_targets:
				value = int(ceil(float(value) * 3.0 / 4.0))
			else:
				value = int(ceil(float(value) * 2.0 / 3.0))
	return maxi(value, 1)


## Applies an incoming enemy attack with defense/defending reduction. Returns HP lost.
func apply_incoming_damage(amount : int, all_targets : bool = false, exact : bool = false) -> int:
	if amount <= 0 or hp <= 0:
		return 0
	var reduced : int = calculate_incoming_damage(amount, all_targets, exact)
	return take_damage(reduced)


## Action-box head icon id for a selected action button ("fight", "act", "magic", ...).
static func icon_for_action(action_id : String) -> String:
	match action_id:
		"fight":
			return "attack"
		"magic":
			return "spell"
		"act", "item", "spare", "defend":
			return action_id
		_:
			return "head"


## Either FIGHT/ACT/MAGIC/ITEM/SPARE/DEFEND filtered by this member's capabilities (same as
## Kristal ActionBox:createButtons: drop act if !hasAct, drop magic if !hasSpells).
func available_action_ids() -> Array[String]:
	var result : Array[String] = []
	for button_id : String in DrBattleUiTheme.ACTION_BUTTON_IDS:
		match button_id:
			"act":
				if has_act:
					result.append(button_id)
			"magic":
				if has_spells:
					result.append(button_id)
			_:
				result.append(button_id)
	return result


func hp_ratio() -> float:
	if hp_max <= 0:
		return 0.0
	return clampf(float(hp) / float(hp_max), 0.0, 1.0)


## ActionBoxDisplay HP text color: red when down, yellow at <= 1/4 HP, white otherwise.
func health_text_color() -> Color:
	if hp <= 0:
		return BattlePalette.ACTION_HEALTH_TEXT_DOWN
	if hp <= int(floor(float(hp_max) / 4.0)):
		return BattlePalette.ACTION_HEALTH_TEXT_LOW
	return BattlePalette.ACTION_HEALTH_TEXT
