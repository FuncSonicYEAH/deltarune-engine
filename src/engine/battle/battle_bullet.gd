class_name BattleBullet
extends Node2D
## Port of objects/battle_bullet (Create_0, Step_0, Draw_0, Other_10, Other_11).
##
## The reference draws itself onto the board surface and destroys itself on the TURN_END bullet
## event. Content subclasses/instances reuse this class and add their own movement; the port ticks
## every bullet from Battle so collisions do not depend on Godot physics.

## Owning battle.
var battle : Battle = null

## Reference depth before Battle redirects it into the board canvas.
var destroyed : bool = false

## P4 enemy bullet combat fields.
## Explicit damage (>= 0) or -1 to derive it from the source enemy's attack.
var damage : int = -1
## Target selection: "ANY" (random active member), "ALL" (whole active party) or "INDEX".
var target_mode : String = "ANY"
## Explicit party target index (>= 0 implies INDEX targeting when target_mode is ANY).
var target_party_index : int = -1
## Enemy slot that fired this bullet (for ATK-derived damage).
var source_enemy_slot : int = -1

## Kristal Bullet graze fields. `tp` < 0 derives the graze TP from the attacker/default 1.6.
var tp : float = -1.0
var can_graze : bool = true
var grazed : bool = false
var destroy_on_hit : bool = true


## Half size used for the soul overlap test (sprite size / 2).
func get_half_size() -> Vector2:
	return Vector2(8.0, 8.0)


## Sprite name for the hand-drawn bullet; empty means no visual.
func get_sprite_name() -> String:
	return ""


## Collision rectangle in world space.
var bullet_rect : Rect2:
	get:
		return Rect2(position - get_half_size(), get_half_size() * 2.0)


func _ready() -> void:
	# Create_0.gml: depth=DEPTH_BATTLE.BULLET (drawn into the board surface by Battle).
	z_index = 500  # -(DEPTH_BATTLE.BULLET)
	var sprite_name : String = get_sprite_name()
	if not sprite_name.is_empty():
		# battle_bullet/Create_0.gml only sets depth, so image_speed keeps GameMaker's default 1
		# and multi-frame bullet sprites animate at their playback speed.
		var body : AnimatedSprite2D = BattleSprites.create(self, sprite_name)
		if body.sprite_frames != null and body.sprite_frames.get_frame_count(BattleSprites.DefaultAnimation) > 1:
			body.play()


## Called once per frame by Battle while a turn is running.
func step(delta : float) -> void:
	if destroyed:
		return

	if battle == null:
		return
	var soul : BattleSoul = battle.soul
	# Kristal Soul:update runs the graze check before the bullet collision list, and only while
	# the player is not invulnerable.
	if soul != null and battle.state == BattleState.InTurn \
			and not soul.is_invulnerable() and can_graze and graze_meets_soul(soul):
		apply_graze(soul, delta)
		if destroyed:
			return

	# Step_0.gml: place_meeting(x, y, battle_soul) -> Battle_CallSoulEventBulletCollision().
	if soul != null and bullet_rect.intersects(soul.soul_rect):
		battle.call_soul_event_bullet_collision(self)


## Effective damage of this bullet. Explicit damage wins; otherwise Kristal uses the source
## attacker's `attack * 5` (Dummy ATK 4 -> 20), with no attacker falling back to 0.
func get_bullet_damage() -> int:
	if damage >= 0:
		return damage
	if battle != null and source_enemy_slot >= 0:
		var enemy : BattleEnemy = battle.enemy_at(source_enemy_slot)
		if enemy != null and enemy.atk > 0.0:
			return maxi(0, int(roundf(enemy.atk * 5.0)))
	return 0


## Effective target mode: an explicit index overrides the string mode.
func get_target_mode() -> String:
	if target_party_index >= 0:
		return "INDEX"
	return target_mode


## TP granted for grazing this bullet (Kristal Bullet:getGrazeTension).
func get_graze_tension() -> float:
	if tp >= 0.0:
		return tp
	if battle != null and source_enemy_slot >= 0:
		var enemy : BattleEnemy = battle.enemy_at(source_enemy_slot)
		if enemy != null:
			return enemy.get_graze_tension()
	return 1.6


## True when this bullet's collider overlaps the soul's circular graze collider.
func graze_meets_soul(soul : BattleSoul) -> bool:
	if soul == null:
		return false
	return soul.graze_intersects_rect(bullet_rect)


## Grants graze TP: the first graze grants the full bullet TP, subsequent frames grant a small
## amount per second. Turn time is owned by the UT timer and is never extended by grazing.
func apply_graze(soul : BattleSoul, delta : float) -> void:
	if battle == null or soul == null:
		return
	var first : bool = not grazed
	if first:
		battle.add_tension(get_graze_tension() * soul.graze_tp_factor)
		soul.flash_graze(1.0 / 3.0)
		grazed = true
		battle.play_graze_sound()
	else:
		battle.add_tension(get_graze_tension() * delta * soul.graze_tp_factor)
		soul.flash_graze(0.1)
	on_graze(first)


## Overridable graze hook (Kristal Bullet:onGraze).
func on_graze(_first : bool) -> void:
	pass


## Other_10.gml (Soul collision): damages the party only while the soul is not invulnerable,
## then consumes the bullet when destroy_on_hit is set. Kristal destroys the bullet even if the
## contact happened during invulnerability frames.
func on_soul_collision() -> void:
	if destroyed or battle == null:
		return
	if DebugService.damage_blocked():
		if destroy_on_hit:
			on_turn_end()
		return
	if battle.soul == null or not battle.soul.is_invulnerable():
		if get_bullet_damage() > 0:
			battle.hurt_party_from_bullet(self)
			battle.call_soul_event_hurt()
	if destroy_on_hit:
		on_turn_end()


## Other_11.gml (Turn end): instance_destroy().
func on_turn_end() -> void:
	if destroyed:
		return
	destroyed = true
	if battle != null:
		battle.on_bullet_destroyed(self)
	queue_free()
