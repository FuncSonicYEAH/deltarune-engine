class_name DrBattlePartyPopup
extends DrBattleDamageNumber
## Party-facing wrapper around [DrBattleDamageNumber] (Kristal PartyBattler:statusMessage):
## positions popups at the battler's left-centre anchor + the PartyBattler y-4 adjustment, and
## adds the per-member hit_count stacking offset when a message does not kill other numbers.

const OPPONENT_DOWN_COLOR : Color = Color(1.0, 0.0, 0.0, 1.0)
const HEAL_COLOR : Color = Color(0.0, 1.0, 0.0, 1.0)

var member_index : int = 0


## Battler-relative point passed to DamageNumber before its +4/+20(-4 PartyBattler) offsets:
## PartyBattler:statusMessage uses local (0, height/2), which is the actor's left-centre in world
## space because the battler is drawn 2x with a bottom-centre origin.
static func party_status_anchor(battle : Battle, p_member_index : int) -> Vector2:
	var count : int = 1
	var origin : Vector2 = Vector2.ZERO
	var member : BattlePartyMember = null
	if battle != null:
		count = maxi(1, battle.party_members.size())
		if p_member_index >= 0 and p_member_index < battle.party_members.size():
			member = battle.party_members[p_member_index]
		if p_member_index >= 0 and p_member_index < battle.party_sprites.size():
			var sprite : DrBattlePartySprite = battle.party_sprites[p_member_index]
			if sprite != null and is_instance_valid(sprite):
				origin = sprite.position
			else:
				origin = Vector2(DrBattleUiTheme.action_box_x(p_member_index, count) + 106.5, 230.0)
		else:
			origin = Vector2(DrBattleUiTheme.action_box_x(p_member_index, count) + 106.5, 230.0)
	var actor_size : Vector2 = DrBattlePartySprite.actor_source_size_for(member)
	# Scale 2 around the bottom-centre battler position: world x = pos.x - actor.width,
	# world y = pos.y - actor.height (vertical middle of the 2x sprite).
	return origin + Vector2(-actor_size.x, -actor_size.y)


## Spawn point of a party DamageNumber (`statusMessage` x+4, y+20-offset, PartyBattler y-4).
static func party_spawn_position(battle : Battle, p_member_index : int,
		kill : bool = false) -> Vector2:
	var hit_offset : float = 0.0
	if not kill and battle != null and p_member_index >= 0 \
			and p_member_index < battle.party_members.size():
		var member : BattlePartyMember = battle.party_members[p_member_index]
		if member != null:
			hit_offset = float(member.hit_count) * 20.0
	return party_status_anchor(battle, p_member_index) + Vector2(4.0, 16.0 - hit_offset)


static func _create_party_popup(battle : Battle, p_member_index : int, p_type : String,
		arg : Variant, p_color : Color, kill : bool, p_delay : float,
		node_name : String) -> DrBattlePartyPopup:
	if battle == null or p_member_index < 0 or p_member_index >= battle.party_members.size():
		return null
	var member : BattlePartyMember = battle.party_members[p_member_index]
	if member == null:
		return null
	var popup : DrBattlePartyPopup = DrBattlePartyPopup.new()
	popup.name = node_name
	popup.member_index = p_member_index
	popup.setup(p_type, arg, p_color, p_delay)
	popup.kill_others = kill
	popup.position = party_spawn_position(battle, p_member_index, kill)
	battle.add_child(popup, true)
	if not kill:
		member.hit_count += 1
	return popup


## Spawns the party hurt result: white bignumbers damage, or the red DOWN message when fainted
## (PartyBattler:hurt calls statusMessage("damage", amount, color, true) / msg "down").
static func spawn_damage(battle : Battle, p_member_index : int, amount : int,
		fainted : bool = false) -> DrBattlePartyPopup:
	var value : int = maxi(0, amount)
	if fainted:
		return _create_party_popup(battle, p_member_index, "msg", "down", OPPONENT_DOWN_COLOR,
			true, 2.0, "PartyStatusPopup")
	return _create_party_popup(battle, p_member_index, "damage", value, Color.WHITE,
		true, 2.0, "PartyDamagePopup")


## Spawns the lime heal number (and optional UP status when revived with show_up).
static func spawn_heal(battle : Battle, p_member_index : int, amount : int,
		revived : bool = false) -> DrBattlePartyPopup:
	var popup : DrBattlePartyPopup = _create_party_popup(battle, p_member_index, "heal", amount,
		HEAL_COLOR, false, 8.0, "PartyHealPopup")
	if revived:
		spawn_status(battle, p_member_index, "msg/up", HEAL_COLOR, false, 1.0)
	return popup


## Spawns a party status image popup (msg/down, msg/up, msg/max, ...).
static func spawn_status(battle : Battle, p_member_index : int, relative_texture : String,
		color : Color = Color.WHITE, kill : bool = false,
		delay : float = 2.0) -> DrBattlePartyPopup:
	return _create_party_popup(battle, p_member_index, "msg", relative_texture, color, kill,
		delay, "PartyStatusPopup")
