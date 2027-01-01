extends SceneTree
## Headless acceptance checks for the overworld danmaku feature:
## WorldBullet spawning/movement/options, OverworldSoul hitbox/visual, battle areas + battle_alpha,
## collision damage/invulnerability, offscreen/lifetime/clear cleanup, ring/fan/aimed/rain helpers,
## OverworldBulletEmitter scheduling and World.hurt_party HP/target rules.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_bullets.gd

const TICK : float = 1.0 / 30.0
const ROOM_SIZE : Vector2 = Vector2(640.0, 360.0)

var _failures : Array[String] = []
var _checks : int = 0
var _boot : GameBootstrap = null
var _world : World = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _area : OverworldBattleArea = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised or _boot.world == null:
		printerr("[verify_overworld_bullets] GameBootstrap/World not initialised")
		quit(1)
		return
	_world = _boot.world
	_world.combat_auto_update = false
	await _build_room()

	await _check_bullet_creation_and_movement()
	await _check_collision_invulnerability_and_battle_area()
	await _check_soul_visibility_and_fade()
	await _check_removal_limits()
	await _check_patterns_and_emitter()
	await _check_hurt_party()

	await _cleanup()
	if _failures.is_empty():
		print("[verify_overworld_bullets] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_overworld_bullets] FAIL: " + failure)
	print("[verify_overworld_bullets] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.001) -> bool:
	return absf(actual - expected) <= tolerance


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _build_room() -> void:
	_boot.party.reset()
	_boot.dark_inventory.reset()
	_boot.save.clear_overworld_save_request()
	_room = OverworldRoom.new()
	_room.name = "BulletTestRoom"
	_room.room_name = "bullet_test_room"
	_room.room_size = ROOM_SIZE
	_room.player_path = ^"char_player"
	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(200.0, 200.0)
	_room.add_child(_player)
	_area = OverworldBattleArea.new()
	_area.name = "TestBattleArea"
	_area.area_size = Vector2(120.0, 120.0)
	_area.position = Vector2(200.0, 200.0)
	_room.add_child(_area)
	root.add_child(_room)
	await _ticks(2)


func _reset_combat() -> void:
	_world.clear_bullets()
	_world.clear_overworld_popups()
	_world._clear_health_bar()
	_world.reset_invulnerability()
	_world.in_battle = false
	_world.in_battle_area = false
	_world.battle_alpha = 0.0
	_world._reset_battle_visuals()
	if _world.battle_fader != null:
		_world.battle_fader.queue_redraw()
	_area.active = true
	_area.position = Vector2(200.0, 200.0)
	_player.global_position = Vector2(200.0, 200.0)
	_player.reset_movement_state()
	_boot.dark_inventory.reset()
	_boot.party.reset()
	_boot.player.hp_max = 90
	_boot.player.hp = 90
	_boot.world.camera.shake_x = 0.0
	_boot.world.camera.shake_y = 0.0


func _bullets_of(bullet_list : Array[WorldBullet], index : int) -> WorldBullet:
	return bullet_list[index] if index >= 0 and index < bullet_list.size() else null


func _check_bullet_creation_and_movement() -> void:
	_reset_combat()
	_world.step_overworld_bullets(TICK)
	_check(_world.in_battle_area and _world.should_bullets_hurt(),
		"player inside an active OverworldBattleArea should enable bullet damage")
	_check(_approx(_world.battle_alpha, 0.08), "battle_alpha should rise by 0.08 per reference tick")
	_check(_world.battle_fader != null and _world.battle_fader.z_index == World.BATTLE_FADER_Z_INDEX
		and _approx(_world.battle_fader.get_fade_alpha(), 0.08 * 0.52),
		"World battle_fader should darken the room map by battle_alpha * 0.52")
	_check(_approx(_player.get_battle_darken_amount(), 0.04)
		and _player.sprite().material is ShaderMaterial,
		"Kris should darken by 0.04 per tick with the battle darken shader")
	var followers_now : Array[PartyFollower] = _room.get_party_followers()
	_check(followers_now.size() == 2, "test room should spawn the two default followers")
	var follower_shade_ok : bool = not followers_now.is_empty()
	for follower_now : PartyFollower in followers_now:
		if not _approx(follower_now.get_overworld_shade(), 1.0 - 0.08 * 0.52):
			follower_shade_ok = false
	_check(follower_shade_ok, "party followers should darken with World battle_alpha * 0.52")
	_check(_world.soul != null and _world.soul.visible and _world.soul.alpha > 0.0,
		"OverworldSoul should become visible in a battle area")
	_check(_world.soul.position == _player.get_soul_position(),
		"OverworldSoul should follow the player's soul offset")
	_check(_world.bullet_layer != null and _world.bullet_layer.z_index == World.BULLET_LAYER_Z_INDEX,
		"World should own the overworld bullet overlay layer above room actors")
	_check(_world.soul.z_index == World.SOUL_LAYER_Z_INDEX,
		"OverworldSoul should draw just below the bullet layer")

	var bullet : WorldBullet = _world.spawn_bullet("smallbullet", 100.0, 100.0, {
		"velocity": Vector2(60.0, 0.0),
		"damage": 12,
		"destroy_on_hit": true,
		"battle_fade": true,
	})
	_check(bullet != null and _world.bullets.size() == 1 and _world.get_bullet_count() == 1,
		"spawn_bullet should add the bullet to World.bullets")
	_check(bullet.world == _world and bullet.get_parent() == _world.bullet_layer,
		"spawned bullet should belong to World and live on the bullet layer")
	_check(bullet.position == Vector2(100.0, 100.0) and bullet.velocity == Vector2(60.0, 0.0)
		and bullet.damage == 12 and bullet.destroy_on_hit,
		"spawn options should configure position, velocity, damage and destroy_on_hit")
	_check(bullet.get_visual_size() == Vector2(8.0, 8.0),
		"smallbullet visual should be the 8x8 Kristal bullet texture in world pixels")
	_check(bullet.get_collider_rect().size == Vector2(4.0, 4.0)
		and bullet.get_collider_rect().get_center() == Vector2(100.0, 100.0),
		"default WorldBullet collider should be the centred half-size 4x4 rectangle")
	_check(_approx(bullet.get_draw_color().a, 0.08),
		"battle_fade bullet alpha should multiply World.battle_alpha (got %.3f)" % bullet.get_draw_color().a)
	_check(bullet.current_texture() == DrBattleAssets.bullet_texture("smallbullet"),
		"bullet texture should resolve from assets/dr/sprites/bullets")

	var removed_ids : Array[int] = []
	bullet.removed.connect(func(_b : WorldBullet) -> void: removed_ids.append(1))
	_world.step_overworld_bullets(TICK)
	_check(_approx(_world.battle_alpha, 0.16), "battle_alpha should continue fading in")
	_check(_approx(bullet.position.x, 102.0), "bullet should move by velocity * delta (60 px/s -> 2 px/tick)")
	_check(_approx(bullet.get_draw_color().a, 0.16),
		"stationary/active bullet draw alpha should follow the latest battle_alpha")
	_check(removed_ids.is_empty(), "live bullet should not emit removed")

	var constant_fade : WorldBullet = _world.spawn_bullet("smallbullet", 200.0, 100.0, {
		"battle_fade": false,
	})
	_check(_approx(constant_fade.get_draw_color().a, 1.0),
		"battle_fade=false bullets should ignore World.battle_alpha")

	# Existing bullet instances can be spawned directly; options configure them too.
	var custom : WorldBullet = WorldBullet.new("smallbullet", Vector2(300.0, 120.0),
		Vector2.ZERO)
	custom.apply_options({"lifetime": 2.0})
	var spawned_custom : WorldBullet = _world.spawn_bullet(custom, 0.0, 0.0)
	_check(spawned_custom == custom and custom.get_parent() == _world.bullet_layer
		and custom.position == Vector2(300.0, 120.0) and _approx(custom.lifetime, 2.0),
		"spawn_bullet should accept a prepared WorldBullet instance without overwriting its position")

	# Animated bullet frames and kristal_speed conversion.
	var tex : Texture2D = DrBattleAssets.bullet_texture("smallbullet")
	var animated : WorldBullet = _world.spawn_bullet([tex, tex], 400.0, 100.0, {
		"frame_duration": 0.1,
		"loop_frames": true,
		"kristal_speed": 8.0,
		"direction": PI,
		"battle_fade": false,
	})
	_check(animated.frames.size() == 2 and _approx(animated.velocity.x, -120.0)
		and _approx(animated.velocity.y, 0.0),
		"animated frames and kristal_speed 8 in project world px/s should be (8*0.5*30)=120")
	_world.step_overworld_bullets(0.11)
	_check(animated.frame_index == 1, "multi-frame bullet should advance animation frames")


func _check_collision_invulnerability_and_battle_area() -> void:
	_reset_combat()
	_world.step_overworld_bullets(TICK)
	_boot.dark_inventory.set_party_hp("kris", 90)
	_boot.dark_inventory.set_party_hp("susie", 110)
	_boot.dark_inventory.set_party_hp("ralsei", 70)
	_boot.player.hp = 90
	var soul_position : Vector2 = _player.get_soul_position()
	_boot.world.camera.shake_x = 0.0
	var hits : Array[int] = []
	var bullet : WorldBullet = _world.spawn_bullet("smallbullet", soul_position.x, soul_position.y, {
		"damage": 10,
		"destroy_on_hit": false,
		"battle_fade": false,
	})
	bullet.hit_player.connect(func(_b : WorldBullet, _s : OverworldSoul, amount : int) -> void:
		hits.append(amount))
	_world.step_overworld_bullets(TICK)
	_check(_boot.dark_inventory.get_party_hp("kris") == 80
		and _boot.dark_inventory.get_party_hp("susie") == 100
		and _boot.dark_inventory.get_party_hp("ralsei") == 60,
		"overworld bullet hit should damage every dark-world party member by 10")
	_check(_boot.player.hp == 80, "Kris bullet damage should also update PlayerService HP")
	_check(hits == [10] and _world.bullets.has(bullet),
		"non-destroying bullet should emit hit_player once and remain active")
	_check(_approx(_world.invulnerable_frames, 40.0) and _world.has_invulnerability(),
		"hit should grant the bullet's 40-frame invulnerability")
	_check(_world.camera.shake_x > 0.0 and _world.camera.shake_y > 0.0,
		"hurt_party should shake the overworld camera")
	_check(bullet.meets_circle(soul_position, _world.soul.radius),
		"bullet collider should intersect the soul circle at the player soul offset")
	var popups : Array[DrBattleDamageNumber] = []
	for child : Node in _world.get_children():
		if child is DrBattleDamageNumber:
			popups.append(child as DrBattleDamageNumber)
	_check(popups.size() == 3, "hurt_party should spawn one floating damage popup per party character (got %d)" % popups.size())
	if not popups.is_empty():
		var kris_popup : DrBattleDamageNumber = popups[0]
		for popup_value : DrBattleDamageNumber in popups:
			kris_popup = popup_value
			if popup_value.position.distance_to(_player.global_position + Vector2(-_player.sprite_size().x * 0.5, -10.0)) < 0.01:
				break
		var player_popup_found : bool = false
		for popup_value : DrBattleDamageNumber in popups:
			if popup_value.text == "10" and popup_value.amount == 10 and popup_value.type == "damage":
				player_popup_found = true
			_check(popup_value.type == "damage" and popup_value.text == "10"
				and popup_value.amount == 10 and popup_value.color == Color.WHITE
				and _approx(popup_value.motion_scale, 0.5) and _approx(popup_value.scale.x, 0.5)
				and popup_value.layer_z == World.DAMAGE_POPUP_Z_INDEX,
				"overworld damage popups should show the dealt amount with half-scale world motion/draw")
			popup_value.auto_update = false
		_check(player_popup_found, "damage popup should show the dealt HP amount as text")
		var first_popup : DrBattleDamageNumber = popups[0]
		var popup_start_x : float = first_popup.position.x
		for _i : int in range(3):
			first_popup.step(TICK)
		_check(first_popup.do_once and first_popup.speed_x > 0.0 and first_popup.speed_x <= 5.0
			and first_popup.position.x > popup_start_x,
			"overworld damage popup should float right at half of the battle speed")
	var health_bar : OverworldHealthBar = _world.health_bar
	_check(health_bar != null and is_instance_valid(health_bar)
		and health_bar.get_parent() == _world.ui_layer,
		"hurt_party should show the persistent OverworldHealthBar on World.ui_layer")
	if health_bar != null:
		health_bar.auto_update = false
		for _i : int in range(10):
			health_bar.step(TICK)
		_check(health_bar.is_fully_shown()
			and _approx(health_bar.get_health_bar_top(), DarkMenu.HEALTH_BAR_Y),
			"OverworldHealthBar should slide up to the dark-menu health strip position y=417")
		for _i : int in range(70):
			health_bar.step(TICK)
		_check(is_instance_valid(health_bar) and not health_bar.animate_out,
			"health strip should stay visible while inside the bullet battle area")
		_area.active = false
		_world.in_battle = false
		_world.step_overworld_bullets(TICK)
		for _i : int in range(61):
			health_bar.step(TICK)
		_check(is_instance_valid(health_bar) and health_bar.animate_out,
			"health strip should start sliding out after 60 ticks outside battle")
		for _i : int in range(5):
			if is_instance_valid(health_bar):
				health_bar.step(TICK)
		_check(_world.health_bar == null, "health strip should remove itself after its slide-out animation")
		_area.active = true

	# During invulnerability the touching bullet neither hurts again nor grants a new inv timer.
	_world.step_overworld_bullets(TICK)
	_check(_boot.dark_inventory.get_party_hp("kris") == 80 and _boot.player.hp == 80
		and hits.size() == 1,
		"touching a bullet during invulnerability should not damage again")
	_check(_world.has_invulnerability() and _world.invulnerable_frames < 40.0,
		"invulnerability should count down while in battle")
	_check(_world.soul.inv_flash_timer > 0.0,
		"OverworldSoul should advance its invulnerability blink timer")

	# destroy_on_hit bullets are consumed even while invulnerable, without damage.
	var inv_bullet : WorldBullet = _world.spawn_bullet("smallbullet",
		soul_position.x, soul_position.y, {
			"damage": 10,
			"destroy_on_hit": true,
			"battle_fade": false,
		})
	_world.step_overworld_bullets(TICK)
	_check(not _world.bullets.has(inv_bullet) and inv_bullet.finished,
		"destroy_on_hit bullet should be consumed on contact even during invulnerability")
	_check(_boot.player.hp == 80, "consumed invulnerability-frame bullet should not deal damage")

	# Once invulnerability ends, the lingering overlapping bullet damages again.
	var guard : int = 0
	while _boot.player.hp == 80 and guard < 60:
		guard += 1
		_world.step_overworld_bullets(TICK)
	_check(_boot.player.hp == 70 and hits.size() == 2,
		"lingering bullet should damage again after invulnerability expires (hp=%d hits=%d)"
			% [_boot.player.hp, hits.size()])
	_check(_world.has_invulnerability(), "second hit should refresh invulnerability")

	# Outside a battle area bullets neither hurt nor consume destroy_on_hit bullets.
	_area.active = false
	_world.step_overworld_bullets(TICK)
	_check(not _world.in_battle_area and not _world.should_bullets_hurt(),
		"leaving/deactivating the battle area should disable bullet damage")
	var hp_before : int = _boot.player.hp
	var outside_bullet : WorldBullet = _world.spawn_bullet("smallbullet",
		soul_position.x, soul_position.y, {
			"damage": 10,
			"destroy_on_hit": true,
			"battle_fade": false,
		})
	_world.step_overworld_bullets(TICK)
	_check(_boot.player.hp == hp_before and _world.bullets.has(outside_bullet),
		"bullets should not hurt or consume on contact outside battle areas")
	_area.active = true
	_world.reset_invulnerability()
	_world.step_overworld_bullets(TICK)
	_check(_boot.player.hp == hp_before - 10 and not _world.bullets.has(outside_bullet),
		"reactivating the battle area should make the overlapping bullet hit and consume")

	# Explicit World:setBattle works without a battle area.
	_area.active = false
	_world.in_battle_area = false
	_world.set_battle(true)
	_world.step_overworld_bullets(TICK)
	_check(_world.should_bullets_hurt(), "World.set_battle(true) should enable bullet damage")
	_world.set_battle(false)
	_world.step_overworld_bullets(TICK)
	_check(not _world.should_bullets_hurt(), "set_battle(false) with no area should disable damage")


func _check_soul_visibility_and_fade() -> void:
	_reset_combat()
	for _i : int in range(20):
		_world.step_overworld_bullets(TICK)
	_check(_approx(_world.battle_alpha, 1.0) and _world.soul.visible
		and _approx(_world.soul.alpha, 1.0),
		"battle_alpha should cap at 1 and the soul should be fully visible in battle")
	_check(_approx(_player.get_battle_darken_amount(), 0.8)
		and _approx(_world.battle_fader.get_fade_alpha(), 0.52),
		"Kris darkening should cap at 0.8 and the room battle fader at 0.52")
	for follower_now : PartyFollower in _room.get_party_followers():
		_check(_approx(follower_now.get_overworld_shade(), 0.48),
			"followers should darken to 0.48 at full battle alpha")
	_area.active = false
	_world.in_battle = false
	for _i : int in range(15):
		_world.step_overworld_bullets(TICK)
	_check(_world.battle_alpha == 0.0 and not _world.soul.visible and _world.soul.alpha == 0.0,
		"leaving battle should fade battle_alpha/soul back to 0 and hide the soul")
	_check(_player.get_battle_darken_amount() == 0.0
		and _world.battle_fader.get_fade_alpha() == 0.0,
		"leaving battle should clear Kris darkening and the battle fader")
	for follower_now : PartyFollower in _room.get_party_followers():
		_check(_approx(follower_now.get_overworld_shade(), 1.0),
			"followers should return to full brightness outside battle")
	_world.set_invulnerability_frames(10.0)
	for _i : int in range(5):
		_world.step_overworld_bullets(TICK)
	_check(_approx(_world.invulnerable_frames, 10.0),
		"invulnerability timer should pause outside battle/battle areas")
	_area.active = true
	for _i : int in range(5):
		_world.step_overworld_bullets(TICK)
	_check(_world.invulnerable_frames < 10.0,
		"invulnerability timer should count down inside a battle area")


func _check_removal_limits() -> void:
	_reset_combat()
	_world.step_overworld_bullets(TICK)
	# Offscreen removal (room 640x360 + 50 margin).
	var far : WorldBullet = _world.spawn_bullet("smallbullet", 720.0, 100.0, {
		"battle_fade": false,
	})
	var removed_events : Array[int] = []
	far.removed.connect(func(_b : WorldBullet) -> void: removed_events.append(1))
	_world.step_overworld_bullets(TICK)
	_check(not _world.bullets.has(far) and far.finished and _world.bullets.is_empty(),
		"bullet beyond room bounds + 50 margin should remove itself offscreen")
	_check(removed_events.size() == 1, "removed bullet should emit its removed signal once")

	var stay_far : WorldBullet = _world.spawn_bullet("smallbullet", 720.0, 100.0, {
		"battle_fade": false,
		"remove_offscreen": false,
		"lifetime": 0.05,
	})
	_world.step_overworld_bullets(TICK)
	_check(_world.bullets.has(stay_far), "remove_offscreen=false should keep an offscreen bullet")
	_world.step_overworld_bullets(TICK)
	_check(not _world.bullets.has(stay_far) and stay_far.finished,
		"lifetime should remove the bullet once elapsed")

	# clear_bullets and attach_room cleanup.
	for _i : int in range(3):
		_world.spawn_bullet("smallbullet", 100.0 + float(_i), 100.0, {"battle_fade": false})
	var cleared_events : Array[int] = []
	for item : WorldBullet in _world.bullets:
		item.removed.connect(func(_b : WorldBullet) -> void: cleared_events.append(1))
	_world.clear_bullets()
	_check(_world.bullets.is_empty() and _world.get_bullet_count() == 0
		and _world.bullet_layer.get_child_count() == 0,
		"clear_bullets should unregister and remove every bullet")
	_check(cleared_events.is_empty(), "clear_bullets should not emit per-bullet removal during teardown")
	_world.spawn_bullet("smallbullet", 100.0, 100.0, {"battle_fade": false})
	_world.attach_room(_room, _player)
	_check(_world.bullets.is_empty() and _world.in_battle_area == false
		and _world.battle_alpha == 0.0 and not _world.has_invulnerability(),
		"attaching a room should clear bullets and reset combat/battle state")


func _check_patterns_and_emitter() -> void:
	_reset_combat()
	_world.step_overworld_bullets(TICK)
	# Ring: 4 bullets evenly around the circle starting at 90 degrees.
	var ring : Array[WorldBullet] = _world.spawn_bullet_ring(Vector2(100.0, 100.0), 4, 120.0,
		{"damage": 7, "battle_fade": false}, PI * 0.5)
	_check(ring.size() == 4 and _world.bullets.size() == 4,
		"spawn_bullet_ring should spawn count bullets into the world")
	if ring.size() == 4:
		_check(_approx(ring[0].velocity.x, 0.0, 0.01)
			and _approx(ring[0].velocity.y, 120.0, 0.01)
			and _approx(ring[1].velocity.x, -120.0, 0.01)
			and _approx(ring[1].velocity.y, 0.0, 0.01)
			and _approx(ring[2].velocity.x, 0.0, 0.01)
			and _approx(ring[2].velocity.y, -120.0, 0.01),
			"ring velocities should be evenly spaced, start at start_angle and keep speed")
		var ring_ok : bool = true
		for b : WorldBullet in ring:
			if b.damage != 7 or b.battle_fade or _approx(b.velocity.length(), 120.0) == false:
				ring_ok = false
		_check(ring_ok, "ring options (damage/battle_fade) should apply to every spawned bullet")

	_world.clear_bullets()
	var fan : Array[WorldBullet] = _world.spawn_bullet_fan(Vector2(200.0, 100.0), 3, 150.0,
		0.0, PI * 0.5, {"battle_fade": false})
	_check(fan.size() == 3, "spawn_bullet_fan should spawn count bullets")
	if fan.size() == 3:
		_check(_approx(fan[0].velocity.x, 150.0 * cos(-PI * 0.25), 0.01)
			and _approx(fan[0].velocity.y, 150.0 * sin(-PI * 0.25), 0.01)
			and _approx(fan[1].velocity.x, 150.0, 0.01)
			and _approx(fan[1].velocity.y, 0.0, 0.01)
			and _approx(fan[2].velocity.x, 150.0 * cos(PI * 0.25), 0.01)
			and _approx(fan[2].velocity.y, 150.0 * sin(PI * 0.25), 0.01),
			"fan bullets should span -spread/2..+spread/2 around center_angle")

	_world.clear_bullets()
	var target : Vector2 = _world.get_player_soul_position()
	var aimed : WorldBullet = _world.spawn_bullet_aimed(Vector2(100.0, 100.0), target, 90.0,
		{"battle_fade": false})
	var expected_dir : Vector2 = (target - Vector2(100.0, 100.0)).normalized()
	_check(aimed != null and aimed.velocity.normalized().dot(expected_dir) > 0.999
		and _approx(aimed.velocity.length(), 90.0),
		"spawn_bullet_aimed should fire toward its target at the requested speed")

	_world.clear_bullets()
	var rain : Array[WorldBullet] = _world.spawn_bullet_rain(Vector2(320.0, 0.0), 200.0, 5,
		100.0, 0.15, {"battle_fade": false})
	var rain_ok : bool = rain.size() == 5
	for b : WorldBullet in rain:
		if (b.position.x < 220.0 - 0.001 or b.position.x > 420.0 + 0.001
				or b.velocity.y <= 0.0 or _approx(b.velocity.length(), 100.0) == false):
			rain_ok = false
	_check(rain_ok, "rain should spawn count downward bullets across the span at the given speed")

	# Emitter: 3-way ring, 2 bursts, 0.5 s interval, 30 degree spin.
	_world.clear_bullets()
	var emitter : OverworldBulletEmitter = OverworldBulletEmitter.new()
	emitter.name = "TestEmitter"
	emitter.pattern = "ring"
	emitter.count = 3
	emitter.kristal_speed = 2.0
	emitter.interval = 0.5
	emitter.initial_delay = 0.0
	emitter.burst_count = 2
	emitter.start_angle_deg = 0.0
	emitter.spin_deg = 30.0
	emitter.damage = 5
	emitter.inv_frames = 5.0
	emitter.destroy_on_hit = true
	emitter.battle_fade = false
	emitter.auto_start = false
	emitter.auto_update = false
	emitter.position = Vector2(400.0, 100.0)
	_room.add_child(emitter)
	emitter.start()
	emitter.step(TICK)
	_check(_world.bullets.size() == 3 and emitter.bursts_fired == 1 and emitter.active,
		"emitter should fire its first burst immediately and stay active before burst_count")
	if _world.bullets.size() == 3:
		var first : WorldBullet = _world.bullets[0]
		_check(_approx(first.velocity.length(), 30.0, 0.01)
			and first.damage == 5 and first.destroy_on_hit and not first.battle_fade
			and _approx(first.inv_frames, 5.0),
			"emitter kristal_speed 2 should fire at 30 world px/s and propagate options")
		_check(_approx(first.velocity.x, 30.0, 0.01) and _approx(first.velocity.y, 0.0, 0.01),
			"first emitter ring bullet should start along angle 0")
	var first_velocities : Array[Vector2] = []
	for b : WorldBullet in _world.bullets:
		first_velocities.append(b.velocity)
	emitter.step(0.5)
	_check(emitter.bursts_fired == 2 and not emitter.active and _world.bullets.size() == 6,
		"emitter should fire the second burst after interval and stop at burst_count")
	if _world.bullets.size() == 6:
		var second : WorldBullet = _world.bullets[3]
		_check(second.velocity.normalized().dot(first_velocities[0].normalized()) < 0.9
			and second.velocity.normalized().dot(first_velocities[0].normalized()) > 0.85,
			"second burst should be rotated 30 degrees by spin_deg")
	emitter.queue_free()

	# Aimed emitter aims at the player soul.
	_world.clear_bullets()
	_player.global_position = Vector2(200.0, 200.0)
	var aimed_emitter : OverworldBulletEmitter = OverworldBulletEmitter.new()
	aimed_emitter.pattern = "aimed"
	aimed_emitter.texture_name = "smallbullet"
	aimed_emitter.speed_world_px_s = 80.0
	aimed_emitter.interval = 1.0
	aimed_emitter.burst_count = 1
	aimed_emitter.aim_at_player = true
	aimed_emitter.battle_fade = false
	aimed_emitter.auto_start = false
	aimed_emitter.auto_update = false
	aimed_emitter.position = Vector2(100.0, 200.0)
	_room.add_child(aimed_emitter)
	aimed_emitter.start()
	aimed_emitter.step(TICK)
	_check(_world.bullets.size() == 1 and not aimed_emitter.active,
		"aimed emitter should fire one aimed bullet and finish its burst_count")
	if _world.bullets.size() == 1:
		var shot : WorldBullet = _world.bullets[0]
		var want : Vector2 = (_world.get_player_soul_position() - Vector2(100.0, 200.0)).normalized()
		_check(shot.velocity.normalized().dot(want) > 0.999
			and _approx(shot.velocity.length(), 80.0),
			"aimed emitter should aim at the player's soul with its world speed override")
	aimed_emitter.queue_free()
	await _ticks(1)


func _check_hurt_party() -> void:
	_reset_combat()
	_boot.dark_inventory.set_party_hp("kris", 90)
	_boot.dark_inventory.set_party_hp("susie", 110)
	_boot.dark_inventory.set_party_hp("ralsei", 70)
	_boot.player.hp = 90
	var killed : bool = _world.hurt_party(20, "susie")
	_check(not killed and _boot.dark_inventory.get_party_hp("susie") == 90
		and _boot.dark_inventory.get_party_hp("kris") == 90
		and _boot.dark_inventory.get_party_hp("ralsei") == 70,
		"hurt_party with a base-id target should only damage that member")
	_check(_boot.player.hp == 90, "non-Kris party damage should not change PlayerService HP")
	_check(_count_popups() == 1, "targeted hurt_party should spawn a popup only for that member")
	var susie_popup : DrBattleDamageNumber = _first_popup()
	_check(susie_popup != null and susie_popup.amount == 20 and susie_popup.text == "20",
		"targeted hurt popup should show the 20 HP damage")
	_world.clear_overworld_popups()
	_boot.dark_inventory.set_party_hp("kris", 5)
	killed = _world.hurt_party(10, "kris")
	_check(killed and _boot.dark_inventory.get_party_hp("kris") == 1,
		"lethal party-target damage should clamp overworld HP to 1 and report killed")
	_check(_boot.player.hp == 80, "Kris party damage should also reduce PlayerService HP")
	var lethal_popup : DrBattleDamageNumber = _first_popup()
	_check(lethal_popup != null and lethal_popup.amount == 4 and lethal_popup.text == "4",
		"floating damage text should show the actual HP lost (5 -> 1 = 4)")
	_world.clear_overworld_popups()
	killed = _world.hurt_party(5, "unknown")
	_check(not killed and _boot.dark_inventory.get_party_hp("kris") == 1,
		"unknown hurt_party target should not damage anyone")
	killed = _world.hurt_party(10, "ALL")
	_check(not killed and _boot.dark_inventory.get_party_hp("susie") == 80
		and _boot.dark_inventory.get_party_hp("ralsei") == 60,
		"ALL should damage every member while surviving members keep the fight alive")


func _count_popups() -> int:
	var count : int = 0
	for child : Node in _world.get_children():
		if child is DrBattleDamageNumber:
			count += 1
	return count


func _first_popup() -> DrBattleDamageNumber:
	for child : Node in _world.get_children():
		if child is DrBattleDamageNumber:
			return child as DrBattleDamageNumber
	return null


func _cleanup() -> void:
	_world.clear_bullets()
	_world.clear_overworld_popups()
	_world._clear_health_bar()
	_world._reset_battle_visuals()
	_world.combat_auto_update = true
	_world.reset_invulnerability()
	_world.set_battle(false)
	_world.in_battle_area = false
	_world.battle_alpha = 0.0
	if _world.battle_fader != null:
		_world.battle_fader.queue_redraw()
	for child : Node in _room.get_children():
		if child is OverworldBulletEmitter:
			child.queue_free()
	if _room != null and is_instance_valid(_room):
		_room.queue_free()
	await _ticks(2)
	if _boot != null:
		_boot.dark_inventory.reset()
		_boot.party.reset()
		if _boot.audio != null:
			_boot.audio.release()
		if _boot.dialog != null:
			_boot.dialog.clear()
