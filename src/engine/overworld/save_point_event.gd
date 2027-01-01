class_name SavePointEvent
extends Interactable
## Deltarune save point.
##
## Plays the six-frame savepoint animation, shows its dialog text (optional) and opens the
## save screen. Healing follows the world mode: dark world restores HP to full, light world
## does not (see OverworldRules.WorldMode). The save screen is requested through
## [signal save_menu_requested], which UiRuntime connects to UiSave.open; when nothing is
## listening (tool/tests without the runtime) the event opens UiSave directly as a fallback.

## Emitted after the heal/sound step so UiRuntime can open the save screen (UiSave waits for
## the dialog box to close before showing its slot panel).
signal save_menu_requested

const SAVEPOINT_FRAMES_PATH : String = "res://assets/dr/sprites/world/events/savepoint_frames.tres"
const POWER_SOUND_PATH : String = "res://assets/dr/audio/power.wav"
const SPRITE_WIDTH : float = 20.0
const SPRITE_HEIGHT : float = 19.0

## Optional dialog text shown before the save panel.
@export_multiline var text : String = ""

## Named RoomMarker in this room that a load from this save point uses to respawn the party
## (Kristal Savepoint.marker). The marker's position is saved instead of the player's coords.
@export var marker_id : String = "save_point"

## Play the Kristal "power" sound when interacted with.
@export var play_sound : bool = true

## Number of times this save point was used.
var uses : int = 0

var _sprite : AnimatedSprite2D = null


func _ready() -> void:
	# The node anchor is the foot of the save point. The interaction/solid box covers its lower
	# body (20x12, centred 8 px above the foot).
	interact_size = Vector2(20.0, 12.0)
	interact_offset = Vector2(0.0, -8.0)
	_ensure_sprite()
	super._ready()


func _ensure_sprite() -> void:
	_sprite = get_node_or_null("Sprite") as AnimatedSprite2D
	if _sprite == null:
		_sprite = AnimatedSprite2D.new()
		_sprite.name = "Sprite"
		add_child(_sprite)
	_sprite.sprite_frames = load(SAVEPOINT_FRAMES_PATH) as SpriteFrames
	_sprite.centered = false
	_sprite.offset = Vector2(-SPRITE_WIDTH * 0.5, -SPRITE_HEIGHT)
	_sprite.animation = &"default"
	_sprite.play()


## The animated savepoint sprite (for tests/tools).
func sprite() -> AnimatedSprite2D:
	return _sprite


## Dark world heals on use; light world does not. Falls back to the default world mode when no
## PartyService is available.
func should_heal() -> bool:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.party != null:
		return boot.party.get_world_mode() == OverworldRules.WorldMode.DARK
	return OverworldRules.DefaultWorldMode == OverworldRules.WorldMode.DARK


func interact(player : Node2D, facing : int) -> void:
	uses += 1
	_prepare_overworld_save(facing)

	if play_sound:
		OverworldBridge.request_sound(POWER_SOUND_PATH)

	if should_heal():
		OverworldBridge.player_heal(999)

	var message : String = text if not text.is_empty() else LangService.translate("world.savepoint.default")
	show_text(message)

	if save_menu_requested.get_connections().is_empty():
		# No UiRuntime wiring yet (e.g. the event was added at runtime): open the save screen here.
		if GameBootstrap.instance != null:
			UiSave.open(GameBootstrap.instance)
	else:
		save_menu_requested.emit()

	interacted.emit(player)


## Hands the save point's room/marker/facing to SaveService so the next save writes the
## Deltarune "respawn at marker" snapshot. Runs even before the optional dialog closes because
## UiSave opens in the background while the text box drains.
func _prepare_overworld_save(facing : int) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.save == null:
		return

	var room : MapRoom = _find_map_room()
	if room == null:
		boot.save.clear_overworld_save_request()
		return

	var scene_path : String = room.scene_file_path
	var room_name : String = room.room_name
	if scene_path.is_empty() and is_inside_tree():
		var current : Node = get_tree().current_scene
		if current is MapRoom:
			scene_path = current.scene_file_path
			if room_name.is_empty():
				room_name = (current as MapRoom).room_name
	if room_name.is_empty():
		room_name = boot.save.current_room_name

	boot.save.request_overworld_save(scene_path, room_name, marker_id, facing)


## Nearest MapRoom ancestor (the hand-authored OverworldRoom root), or the current scene.
func _find_map_room() -> MapRoom:
	var node : Node = get_parent()
	while node != null:
		if node is MapRoom:
			return node as MapRoom
		node = node.get_parent()
	if is_inside_tree():
		var current : Node = get_tree().current_scene
		if current is MapRoom:
			return current as MapRoom
	return null
