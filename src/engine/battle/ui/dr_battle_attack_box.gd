class_name DrBattleAttackBox
extends RefCounted
## State for one attacker's FIGHT timing box (port of Kristal's AttackBox/AttackBar).
## All selected FIGHT members get a box immediately so every attacker is visible in the fight
## menu at the same time, each on its own party row and bolt offset.

var flow : DrBattleFlow = null
var battle : Battle = null
var action : BattleAction = null
var member : BattlePartyMember = null
var char_index : int = 0
var row_y : float = 40.0
var target_x : float = DrBattleUiTheme.ATTACK_BOX_TARGET_X
var bolt_speed : float = DrBattleUiTheme.ATTACK_BOX_BOLT_SPEED
var bolt_start_x : float = 0.0
var bolt_x : float = 0.0
var crit_box_size : int = 1
var bolt_alive : bool = true
var attacked : bool = false
var cancelled : bool = false
var points : int = 0
var flash : float = 0.0
var hit_color : Color = Color.WHITE
## Kristal AttackBar:burst(): the hit bolt scales up and fades out after ~10 reference ticks.
var bursting : bool = false
var burst_scale : float = 1.0
var burst_alpha : float = 0.0
var burst_speed : float = 0.1
var head_texture : Texture2D = null
var start_units : float = 0.0
## Kristal AttackBox afterimages are independent AttackBar children with alpha 0.4 that fade
## out at 0.04 per 30 Hz tick (fadeOutSpeedAndRemove default), then remove themselves.
var afterimages : Array[float] = []
var afterimage_alphas : Array[float] = []

var _anim_time : float = 0.0
var _afterimage_timer : float = 0.0
var _afterimage_count : int = -1


func setup(p_flow : DrBattleFlow, p_battle : Battle, p_action : BattleAction, p_member : BattlePartyMember,
		p_char_index : int, p_start_units : float) -> void:
	flow = p_flow
	battle = p_battle
	action = p_action
	member = p_member
	char_index = p_char_index
	start_units = p_start_units
	row_y = DrBattleUiTheme.ATTACK_BOX_ORIGIN.y + DrBattleUiTheme.ATTACK_BOX_ROW_STEP * float(char_index)
	target_x = DrBattleUiTheme.ATTACK_BOX_TARGET_X
	bolt_speed = DrBattleUiTheme.ATTACK_BOX_BOLT_SPEED
	crit_box_size = member.attack_crit_size if member != null else 1
	bolt_start_x = target_x + start_units * bolt_speed
	bolt_x = bolt_start_x
	head_texture = DrBattleAssets.party_icon(member.actor_id, "head", member.light_world) if member != null else null
	bolt_alive = true
	attacked = false
	cancelled = false
	points = 0
	flash = 0.0
	hit_color = Color.WHITE
	bursting = false
	burst_scale = 1.0
	burst_alpha = 0.0
	burst_speed = 0.1
	afterimages.clear()
	afterimage_alphas.clear()
	_afterimage_timer = 0.0
	_afterimage_count = -1


## Fades and removes afterimage ghosts even after the box has been hit (Kristal AttackBar
## afterimages continue updating independently of the AttackBox).
func _step_afterimages(dt_mult : float) -> void:
	var index : int = afterimages.size() - 1
	while index >= 0:
		afterimage_alphas[index] = maxf(0.0, afterimage_alphas[index] - 0.04 * dt_mult)
		if afterimage_alphas[index] <= 0.0:
			afterimages.remove_at(index)
			afterimage_alphas.remove_at(index)
		index -= 1


func step(delta : float) -> void:
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	_step_afterimages(dt_mult)
	if attacked:
		flash = move_toward(flash, 0.0, dt_mult / 5.0)
		if bursting:
			burst_scale += burst_speed * dt_mult
			burst_alpha = maxf(0.0, burst_alpha - 0.1 * dt_mult)
			if burst_alpha <= 0.0:
				bursting = false
		return
	_anim_time += dt_mult
	if bolt_alive:
		bolt_x -= bolt_speed * dt_mult
	_afterimage_timer += dt_mult / 2.0
	var guard : int = 0
	while floorf(_afterimage_timer) > float(_afterimage_count) and guard < 64:
		guard += 1
		_afterimage_count += 1
		afterimages.append(bolt_x)
		afterimage_alphas.append(0.4)
	flash = move_toward(flash, 0.0, dt_mult / 5.0)


func get_close() -> int:
	return int(roundf((bolt_x - target_x) / bolt_speed))


func hit(close : int) -> int:
	if attacked:
		return 0
	attacked = true
	bolt_alive = false
	flash = 1.0
	points = DrBattleAttackLayer.points_for_close(close, crit_box_size)
	var p : int = absi(close)
	bursting = true
	burst_scale = 1.0
	burst_alpha = 1.0
	if p < maxi(1, crit_box_size):
		hit_color = Color(1.0, 1.0, 0.0)
		burst_speed = 0.2
	else:
		burst_speed = 0.1
		if p >= 3 and p < 15 and member != null:
			hit_color = member.damage_color
		elif member != null:
			hit_color = member.color
		else:
			hit_color = Color.WHITE
	return points


func miss() -> void:
	if attacked:
		return
	attacked = true
	bolt_alive = false
	points = 0
	flash = 0.0
	bursting = false
	burst_alpha = 0.0


func cancel() -> void:
	cancelled = true
	attacked = true
	bolt_alive = false
	points = 0
