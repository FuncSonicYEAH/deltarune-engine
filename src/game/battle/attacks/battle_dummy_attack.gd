class_name BattleDummyAttack
extends Node
## Content-side Dummy attack controller. Unlike the removed engine wave system, Battle does not
## know about this node: the enemy starts it in its UT TURN_START hook and frees it in TURN_END.

const ReferenceHz : float = 30.0
const SpawnIntervals : Dictionary = {
	"basic": 1.0 / 3.0,
	"aiming": 0.5,
	"sparks": 0.6,
	"rain": 0.45,
}
const BulletSpeeds : Dictionary = {
	"basic": 8.0 * ReferenceHz,
	"aiming": 8.0 * ReferenceHz,
	"sparks": 3.5 * ReferenceHz,
	"rain": 3.0 * ReferenceHz,
}

var battle : Battle = null
var enemy : BattleEnemy = null
var pattern : String = "basic"
var interval : float = 1.0 / 3.0
var spawn_timer : float = 1.0 / 3.0
var spawn_count : int = 0
var elapsed : float = 0.0
var active : bool = true
var auto_update : bool = true


## Starts the controller with [param p_pattern] ("basic"/"aiming"/"sparks"/"rain").
func setup(p_battle : Battle, p_enemy : BattleEnemy, p_pattern : String) -> void:
	battle = p_battle
	enemy = p_enemy
	pattern = p_pattern if SpawnIntervals.has(p_pattern) else "basic"
	interval = float(SpawnIntervals.get(pattern, 1.0 / 3.0))
	spawn_timer = interval
	spawn_count = 0
	elapsed = 0.0
	active = true


func _process(delta : float) -> void:
	if not auto_update:
		return
	step(delta)


## Advances the content-side attack timer and spawns projectiles through Battle.spawn_bullet().
func step(delta : float) -> void:
	if not active or battle == null or not is_instance_valid(battle):
		return
	if battle.state != BattleState.InTurn:
		return
	if delta <= 0.0:
		return
	elapsed += delta
	spawn_timer -= delta
	var guard : int = 0
	while spawn_timer <= 0.000001 and guard < 64:
		guard += 1
		spawn_timer += interval
		spawn_count += 1
		_spawn_tick()


## Stops periodic spawning immediately.
func stop() -> void:
	active = false
	spawn_timer = 0.0


func _arena_rect() -> Rect2:
	if battle != null and battle.board != null and is_instance_valid(battle.board):
		return battle.board.board_rect
	return DrBattleUiTheme.default_arena_rect()


func _spawn_bullet(bullet : BattleBulletSmall, position_value : Vector2) -> void:
	if battle == null or bullet == null:
		return
	bullet.source_enemy_slot = enemy.slot if enemy != null else -1
	battle.spawn_bullet(bullet, position_value)


func _spawn_tick() -> void:
	var arena : Rect2 = _arena_rect()
	match pattern:
		"aiming":
			if enemy == null:
				return
			var target : Vector2 = battle.soul.position if battle.soul != null else Vector2(arena.position.x + arena.size.x * 0.5, arena.position.y + arena.size.y * 0.5)
			var origin : Vector2 = enemy.center_pos
			var direction : Vector2 = target - origin
			if direction.length_squared() <= 0.0001:
				direction = Vector2.LEFT
			var aimed : BattleBulletSmall = BattleBulletSmall.new()
			aimed.name = "AimBullet"
			aimed.target_mode = "ANY"
			aimed.velocity = direction.normalized() * float(BulletSpeeds["aiming"])
			_spawn_bullet(aimed, origin)
		"sparks":
			var from_left : bool = spawn_count % 2 == 1
			var x : float = arena.position.x - 12.0 if from_left else arena.end.x + 12.0
			var y : float = randf_range(arena.position.y + 14.0, arena.end.y - 14.0)
			var direction_x : float = 1.0 if from_left else -1.0
			var spark : BattleBulletSmall = BattleBulletSmall.new()
			spark.name = "SparkBullet"
			spark.target_mode = "ANY"
			spark.velocity = Vector2(direction_x * float(BulletSpeeds["sparks"]), 0.0)
			_spawn_bullet(spark, Vector2(x, y))
		"rain":
			var x : float = randf_range(arena.position.x + 14.0, arena.end.x - 14.0)
			var y : float = arena.position.y - 12.0
			var drop : BattleBulletSmall = BattleBulletSmall.new()
			drop.name = "RainBullet"
			drop.target_mode = "ANY"
			drop.velocity = Vector2(0.0, float(BulletSpeeds["rain"]))
			_spawn_bullet(drop, Vector2(x, y))
		_:
			var y : float = randf_range(arena.position.y + 4.0, arena.end.y - 4.0)
			var x : float = arena.end.x + 20.0
			var bullet : BattleBulletSmall = BattleBulletSmall.new()
			bullet.name = "BasicBullet"
			bullet.target_mode = "ANY"
			bullet.velocity = Vector2(-float(BulletSpeeds["basic"]), 0.0)
			_spawn_bullet(bullet, Vector2(x, y))
