extends SceneTree
## Headless integration check for the Deltarune overworld M1 player controller.
##
## Run: godot --headless --path . --script res://tools/verify_overworld_m1.gd
## Builds a small test room at runtime (solid tilemap tiles, one Block, the real char_player
## scene) and drives it through InputService overrides: dark world walk/run tiers, wall sliding,
## tile collision, facing rules, camera clamp/snap and nearest-interactable Confirm selection.

class ProbeInteractable extends Char:
	var interactions : int = 0

	func _ready() -> void:
		collision_size_override = Vector2(20.0, 14.0)
		start_dir = Dir.Down
		super._ready()

	func interact() -> void:
		interactions += 1


var _boot : GameBootstrap = null
var _room : OverworldRoom = null
var _player : CharPlayer = null
var _camera : UtCamera = null
var _block : Block = null
var _near_probe : ProbeInteractable = null
var _far_probe : ProbeInteractable = null

var _failures : Array[String] = []
var _checks : int = 0

const TICK_SECONDS : float = 1.0 / 60.0
const EPSILON : float = 0.01


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_boot = GameBootstrap.instance
	if _boot == null or not _boot.is_initialised:
		printerr("[verify_overworld_m1] GameBootstrap not initialised")
		quit(1)
		return

	_build_room()
	await _ticks(3)

	await _check_actor_setup()
	_check_camera_setup()
	await _check_walking()
	await _check_running()
	await _check_block_collision_and_sliding()
	await _check_tilemap_collision()
	await _check_facing()
	await _check_interaction()

	_clear_inputs()
	_room.queue_free()
	await _ticks(2)

	if _failures.is_empty():
		print("[verify_overworld_m1] OK (%d checks)" % _checks)
		quit(0)
		return

	for failure : String in _failures:
		printerr("[verify_overworld_m1] FAIL: " + failure)
	print("[verify_overworld_m1] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


# ---------------------------------------------------------------------------------------
# Harness
# ---------------------------------------------------------------------------------------

func _build_room() -> void:
	_room = OverworldRoom.new()
	_room.name = "M1TestRoom"
	_room.room_name = "m1_test_room"
	_room.room_size = Vector2(1280.0, 480.0)
	_room.player_path = ^"char_player"

	# Solid tilemap: reuse the overworld TileSet (atlas 1,0 has a physics polygon).
	var tiles : TileMapLayer = TileMapLayer.new()
	tiles.name = "SolidTiles"
	tiles.tile_set = load("res://src/engine/overworld/tiles/overworld_tileset.tres") as TileSet
	tiles.add_to_group(Char.SolidTilemapGroupName)
	# Solid tile at cells (48,7): world rect x 960..980, y 140..160.
	tiles.set_cell(Vector2i(48, 7), 0, Vector2i(1, 0))
	_room.add_child(tiles)

	# Solid Block at (620,200) with a 20x20 collision rect: world rect x 620..640, y 200..220.
	_block = Block.new()
	_block.name = "TestBlock"
	_block.collision_size = Vector2(20.0, 20.0)
	_block.position = Vector2(620.0, 200.0)
	_room.add_child(_block)

	_player = (load("res://src/engine/overworld/scenes/char_player.tscn") as PackedScene).instantiate() as CharPlayer
	_player.name = "char_player"
	_player.position = Vector2(160.0, 160.0)
	_room.add_child(_player)

	root.add_child(_room)
	_camera = _boot.world.camera


func _ticks(count : int) -> void:
	for _i : int in count:
		await physics_frame
		await process_frame


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = EPSILON) -> bool:
	return absf(actual - expected) <= tolerance


func _check_vec(actual : Vector2, expected : Vector2, tolerance : float, message : String) -> void:
	_check(_approx(actual.x, expected.x, tolerance) and _approx(actual.y, expected.y, tolerance),
		"%s (actual %s, expected %s)" % [message, str(actual), str(expected)])


func _hold(input_id : int) -> void:
	_boot.input.set_state_override(input_id, UtInputState.Held)


func _release(input_id : int) -> void:
	_boot.input.remove_state_override(input_id)


func _clear_inputs() -> void:
	for input_id : int in [UtInput.Up, UtInput.Down, UtInput.Left, UtInput.Right,
			UtInput.Confirm, UtInput.Cancel, UtInput.Menu]:
		_boot.input.remove_state_override(input_id)


func _place_player(position : Vector2, facing : int) -> void:
	_player.global_position = position
	_player.set_facing(facing)
	_player.reset_movement_state()


func _frame_file(character : Char) -> String:
	var sprite : AnimatedSprite2D = character.sprite()
	if sprite == null or sprite.sprite_frames == null:
		return ""
	var texture : Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	return texture.resource_path if texture != null else ""


# ---------------------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------------------

func _check_actor_setup() -> void:
	var actor_def : OverworldActorDef = _player.get_actor_def()
	_check(actor_def != null, "player should resolve the kris_dark actor definition")
	if actor_def == null:
		return
	_check(actor_def.id == OverworldActors.KRIS_DARK, "player actor should be kris_dark")
	_check(_player.get_actor_def().walk_frames != null, "Kris walk frames should be assigned")
	_check(_player.sprite().sprite_frames == actor_def.walk_frames, "sprite should use the actor walk frames")
	_check(_player.sprite().animation == &"walk_down", "player should start in walk_down")
	_check(_player.sprite().frame == Char.DrIdleFrame, "player should start on the idle frame")
	_check(Char.DrIdleFrame == 0, "DR idle frame must be SpriteFrames index 0 (*_1.png)")
	_check(_frame_file(_player).ends_with("/walk/down_1.png"),
		"idle player should display the first frame PNG, not a stepping frame (got %s)" % _frame_file(_player))
	_check(_player.sprite().centered == false, "player sprite should use a top-left offset anchor")
	_check_vec(_player.sprite().offset, Vector2(-9.5, -37.0), EPSILON, "Kris sprite offset should match nominal body anchor")
	_check_vec(_player.get_world_body_rect().size, Vector2(19.0, 14.0), EPSILON, "Kris overworld hitbox size mismatch")
	_check_vec(_player.get_world_body_rect().position, _player.global_position + Vector2(-9.5, -12.0), EPSILON,
		"Kris hitbox should sit at feet -12..+2")
	_check(_player.interact_enabled == false, "player should not target itself for interaction")

	# Walk cycle advances while moving; once input stops it finishes any mid-step and rests on the
	# first frame PNG (*_1.png), never on a stepping frame.
	_place_player(Vector2(300.0, 260.0), Dir.Right)
	_hold(UtInput.Right)
	await _ticks(30)
	var moved_frame : int = _player.sprite().frame
	_release(UtInput.Right)
	await _ticks(12)
	_check(moved_frame >= 0 and moved_frame < 4, "walk animation frame should stay within 0..3")
	_check(moved_frame != Char.DrIdleFrame, "walking should advance away from the idle frame (frame %d)" % moved_frame)
	_check(_player.sprite().frame == Char.DrIdleFrame, "player should rest on the idle frame after stopping")
	_check(_frame_file(_player).ends_with("/walk/right_1.png"),
		"stopped player should display walk/right_1.png, not a stepping frame (got %s)" % _frame_file(_player))
	_check(_player.is_moving() == false, "player should report not moving after stopping")
	_check(_player.sprite().animation == &"walk_right", "sprite should still face walk_right after stopping")


func _check_camera_setup() -> void:
	_check(_camera != null, "world camera should exist")
	if _camera == null:
		return
	_check(_camera.target == _player, "camera should follow the player")
	_check_vec(_camera.zoom, Vector2(2.0, 2.0), 0.0001, "overworld camera zoom should be 2x")
	_check_vec(_camera.room_size, Vector2(1280.0, 480.0), 0.0001, "camera should clamp to the room size")

	# Snap/clamp: view is 320x240 world pixels at 2x zoom, half extents 160x120.
	_place_player(Vector2(700.0, 240.0), Dir.Down)
	_camera.snap_to_target()
	_check_vec(_camera.global_position, Vector2(700.0, 240.0), EPSILON, "camera should centre on the player inside the room")
	_place_player(Vector2(1200.0, 460.0), Dir.Down)
	_camera.snap_to_target()
	_check_vec(_camera.global_position, Vector2(1120.0, 360.0), EPSILON, "camera should clamp to the bottom-right room edge")
	_place_player(Vector2(100.0, 100.0), Dir.Down)
	_camera.snap_to_target()
	_check_vec(_camera.global_position, Vector2(160.0, 120.0), EPSILON, "camera should clamp to the top-left room edge")


func _check_walking() -> void:
	# Dark world walk: 2 world px per reference tick * 30 Hz = 60 world px/s = 1 world px per
	# 60 Hz tick, which is 120 on-screen px/s at the 2x overworld camera zoom (same as Kristal).
	_place_player(Vector2(160.0, 160.0), Dir.Down)
	_hold(UtInput.Right)
	await _ticks(60)
	_release(UtInput.Right)
	_check(_approx(_player.global_position.x, 220.0, 0.05), "dark world walk should move 60 world px in 1 s (got %.3f)" % _player.global_position.x)
	_check(_approx(_player.global_position.y, 160.0), "walking right should not change y")
	_check(_player.global_position.x - 160.0 <= 60.01, "walk must not use the light world speed")
	_check(_player.dir == Dir.Right, "walking right should face Right")
	_check(_player.sprite().animation == &"walk_right", "walking right should play walk_right")


func _check_running() -> void:
	# Hold Cancel (run) + Right for 3 s: 0.35 s tier 1 (1.5 world px per 60 Hz tick), tier 2
	# (2 px/tick), then tier 3 after 2 s (2.25 px/tick). Expected ~364.25 world px, safely before
	# the tile at x=960. On screen at 2x zoom this is 120/180/240/270 px/s, matching Kristal.
	_place_player(Vector2(160.0, 160.0), Dir.Down)
	_hold(UtInput.Right)
	_hold(UtInput.Cancel)
	await _ticks(60)
	_check(_approx(_player.get_run_time(), 1.0, 0.02), "run timer should accumulate while running (got %.3f)" % _player.get_run_time())
	var after_one_second : float = _player.global_position.x - 160.0
	_check(after_one_second > 106.0 and after_one_second < 113.0,
		"dark run after 1 s should be about 109.5 world px (got %.2f)" % after_one_second)
	await _ticks(120)
	var top_speed : float = _player.get_current_speed()
	_release(UtInput.Right)
	_release(UtInput.Cancel)
	var after_three_seconds : float = _player.global_position.x - 160.0
	_check(after_three_seconds > 358.0 and after_three_seconds < 370.0,
		"dark run after 3 s should be about 364.25 world px (got %.2f)" % after_three_seconds)
	_check(_player.get_run_time() > 2.9, "run timer should exceed 2.9 s after running 3 s")
	_check(_approx(top_speed, 135.0, 0.01), "top dark run speed should be 135 world px/s = 270 on screen (got %.2f)" % top_speed)

	# Releasing Cancel lets the one-tick grace expire and resets the timer.
	await _ticks(4)
	_check(_approx(_player.get_run_time(), 0.0), "run timer should reset after stopping")

	# auto_run inverts the Cancel mapping: running by default, Cancel held walks.
	_place_player(Vector2(160.0, 160.0), Dir.Down)
	_player.auto_run = true
	_hold(UtInput.Right)
	await _ticks(60)
	var auto_run_distance : float = _player.global_position.x - 160.0
	_check(auto_run_distance > 106.0, "auto_run should run without Cancel held")
	_hold(UtInput.Cancel)
	_place_player(Vector2(160.0, 160.0), Dir.Down)
	await _ticks(60)
	var auto_walk_distance : float = _player.global_position.x - 160.0
	_check(_approx(auto_walk_distance, 60.0, 0.05), "auto_run should walk 60 world px while Cancel is held (got %.2f)" % auto_walk_distance)
	_player.auto_run = false
	_release(UtInput.Right)
	_release(UtInput.Cancel)

	# run_enabled = false ignores Cancel.
	_place_player(Vector2(160.0, 160.0), Dir.Down)
	_player.run_enabled = false
	_hold(UtInput.Right)
	_hold(UtInput.Cancel)
	await _ticks(60)
	_check(_approx(_player.global_position.x, 220.0, 0.05), "run_enabled=false should walk 60 world px even while Cancel is held")
	_player.run_enabled = true
	_release(UtInput.Right)
	_release(UtInput.Cancel)


func _check_block_collision_and_sliding() -> void:
	# Walk into the Block at x=620 from the left; body right edge stops at 610.0..610.5.
	_place_player(Vector2(580.0, 210.0), Dir.Right)
	_hold(UtInput.Right)
	await _ticks(40)
	_release(UtInput.Right)
	_check(_player.global_position.x >= 609.0 and _player.global_position.x <= 610.5,
		"player should stop at the solid Block (x=%.2f)" % _player.global_position.x)
	_check(_player.global_position.y == 210.0, "blocked horizontal movement should not drift vertically")

	# Diagonal into the Block: X is blocked but Y still slides down.
	_place_player(Vector2(600.0, 203.0), Dir.Right)
	_hold(UtInput.Right)
	_hold(UtInput.Down)
	await _ticks(12)
	_check(_player.last_move_collided_x == true, "diagonal into the Block should block X")
	_check(_player.last_move_collided_y == false, "diagonal into the Block should keep moving on Y")
	_check(_player.global_position.x >= 609.0 and _player.global_position.x <= 610.5,
		"sliding should hold x at the Block edge (x=%.2f)" % _player.global_position.x)
	_check(_approx(_player.global_position.y, 215.0, 0.05), "sliding should still move down 12 px in 12 ticks (y=%.2f)" % _player.global_position.y)
	_release(UtInput.Right)
	_release(UtInput.Down)


func _check_tilemap_collision() -> void:
	# Solid TileMapLayer tile at cells (48,7) = world x 960..980, y 140..160.
	_place_player(Vector2(900.0, 160.0), Dir.Right)
	_hold(UtInput.Right)
	await _ticks(70)
	_release(UtInput.Right)
	_check(_player.global_position.x >= 949.0 and _player.global_position.x <= 950.5,
		"player should stop at the solid tile (x=%.2f)" % _player.global_position.x)


func _check_facing() -> void:
	# Idle + Up+Right: walk_direction priority Up wins on the first tick.
	_place_player(Vector2(300.0, 100.0), Dir.Down)
	_hold(UtInput.Up)
	_hold(UtInput.Right)
	await _ticks(1)
	_release(UtInput.Up)
	_release(UtInput.Right)
	_check(_player.dir == Dir.Up, "idle diagonal up+right should start facing Up")
	_check(_player.sprite().animation == &"walk_up", "facing Up should select walk_up")

	# Already facing Right: adding Up keeps Right until Right is released, then turns Up.
	_place_player(Vector2(300.0, 100.0), Dir.Right)
	_hold(UtInput.Right)
	await _ticks(2)
	_hold(UtInput.Up)
	await _ticks(2)
	_check(_player.dir == Dir.Right, "holding Right should keep facing Right in a right+up diagonal")
	_release(UtInput.Right)
	await _ticks(1)
	_release(UtInput.Up)
	_check(_player.dir == Dir.Up, "releasing Right while holding Up should turn Up")

	# Idle + Down+Left: walk_direction priority Down wins first, then Left once Down is released.
	_place_player(Vector2(300.0, 100.0), Dir.Right)
	_hold(UtInput.Down)
	_hold(UtInput.Left)
	await _ticks(1)
	_check(_player.dir == Dir.Down, "idle diagonal down+left should start facing Down")
	_release(UtInput.Down)
	await _ticks(1)
	_release(UtInput.Left)
	_check(_player.dir == Dir.Left, "releasing Down while holding Left should turn Left")

	# Both horizontal keys: negative (Left) wins movement and facing.
	_place_player(Vector2(300.0, 100.0), Dir.Right)
	_hold(UtInput.Left)
	_hold(UtInput.Right)
	await _ticks(1)
	_release(UtInput.Left)
	_release(UtInput.Right)
	_check(_player.dir == Dir.Left, "Left should beat Right when both are held")
	_check(_player.global_position.x < 300.0, "Left+Right should move left like Kristal's overwrite order")


func _check_interaction() -> void:
	# Two overlapping probes in front of the player, the far one added first.
	_far_probe = ProbeInteractable.new()
	_far_probe.name = "FarProbe"
	_far_probe.position = Vector2(426.0, 272.0)
	_room.add_child(_far_probe)

	_near_probe = ProbeInteractable.new()
	_near_probe.name = "NearProbe"
	_near_probe.position = Vector2(420.0, 270.0)
	_room.add_child(_near_probe)

	_place_player(Vector2(400.0, 260.0), Dir.Right)
	await _ticks(2)

	# Facing box for Kris at (400,260) facing Right is x 400..422.5, y 248..262; both probes overlap.
	_check(_player.find_interactable() == _near_probe, "nearest overlapping interactable should win, not scene order")
	_check(_far_probe.get_world_body_rect().intersects(_player.get_interaction_rect()),
		"far probe should overlap the facing box (probe=%s, box=%s)" % [str(_far_probe.get_world_body_rect()), str(_player.get_interaction_rect())])
	_check(_near_probe.get_world_body_rect().intersects(_player.get_interaction_rect()),
		"near probe should overlap the facing box (probe=%s, box=%s)" % [str(_near_probe.get_world_body_rect()), str(_player.get_interaction_rect())])

	# Confirm interacts with the nearest probe exactly once per press.
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_release(UtInput.Confirm)
	_check(_near_probe.interactions == 1, "Confirm should interact with the nearest probe once")
	_check(_far_probe.interactions == 0, "Confirm should not reach the farther probe")
	_check(_player.get_interaction_buffer() > 0.0, "successful interaction should set the interaction buffer")

	# A second press inside the buffer is ignored.
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_release(UtInput.Confirm)
	_check(_near_probe.interactions == 1, "Confirm inside the interaction buffer should be ignored")

	# After the buffer expires the next press interacts again.
	await _ticks(11)
	_check(_approx(_player.get_interaction_buffer(), 0.0), "interaction buffer should expire after 5/30 s")
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_release(UtInput.Confirm)
	_check(_near_probe.interactions == 2, "Confirm after the buffer should interact again")

	# Facing away finds nothing.
	_place_player(Vector2(400.0, 260.0), Dir.Left)
	await _ticks(2)
	_check(_player.find_interactable() == null, "facing away should not find the probes behind the player")
	_boot.input.set_state_override(UtInput.Confirm, UtInputState.Pressed)
	await _ticks(1)
	_release(UtInput.Confirm)
	_check(_near_probe.interactions == 2, "Confirm facing away should not interact")
