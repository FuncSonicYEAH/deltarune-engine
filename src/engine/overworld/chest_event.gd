class_name ChestEvent
extends Interactable
## One-shot treasure chest.
##
## The first Confirm opens the chest: its persistent flag is set (stored through
## OverworldBridge.flag_get/flag_set in the save's static "flag_compat" zone, so it survives
## room changes), gold and/or an inventory item are granted, the open texture is shown and the
## text is presented. Later interactions (and re-entering the room) show the open chest and the
## empty text. The node anchor is the foot of the chest.

const CLOSED_TEXTURE_PATH : String = "res://assets/dr/sprites/world/events/treasure_chest_1.png"
const OPEN_TEXTURE_PATH : String = "res://assets/dr/sprites/world/events/treasure_chest_2.png"
const ITEM_SOUND_PATH : String = "res://assets/dr/audio/item.wav"
const SPRITE_SIZE : float = 20.0

## Persistent flag key. Empty derives "chest:<room_name>:<node name>".
@export var flag_key : String = ""

## Gold added to the player on opening.
@export var gold : int = 0

## Item id added to the active inventory on opening. In the DARK world a known dark item id is
## routed to DarkInventoryService's default dark storage; legacy/light ids keep using the
## ItemService "items" inventory, so the two inventories stay independent.
@export var item_id : String = ""

## Text shown when opened for the first time.
@export_multiline var text : String = ""

## Text shown when the chest is already open.
@export_multiline var empty_text : String = ""

## Sound played on opening (res:// path). Empty disables the sound.
@export var open_sound : String = ITEM_SOUND_PATH

var _sprite : Sprite2D = null
var _resolved_flag_key : String = ""


func _init() -> void:
	# Anchor at the foot; the 20x20 chest body sits above it.
	interact_size = Vector2(20.0, 16.0)
	interact_offset = Vector2(0.0, -9.0)


func _ready() -> void:
	_resolved_flag_key = flag_key
	if _resolved_flag_key.is_empty():
		var room : MapRoom = _find_room()
		_resolved_flag_key = "chest:%s:%s" % [room.room_name if room != null else "room", name]

	_ensure_sprite()
	_refresh_visual()
	super._ready()


func _find_room() -> MapRoom:
	var node : Node = get_parent()
	while node != null:
		if node is MapRoom:
			return node as MapRoom
		node = node.get_parent()
	return null


func _ensure_sprite() -> void:
	_sprite = get_node_or_null("Sprite") as Sprite2D
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite"
		add_child(_sprite)
	_sprite.centered = false
	_sprite.offset = Vector2(-SPRITE_SIZE * 0.5, -SPRITE_SIZE)


## Flag key actually used (exported flag_key, or the derived per-room key).
func get_resolved_flag_key() -> String:
	return _resolved_flag_key


## True once the chest has been opened (persistent flag).
func is_opened() -> bool:
	return bool(OverworldBridge.flag_get(_resolved_flag_key, false))


func _refresh_visual() -> void:
	if _sprite == null:
		return
	var path : String = OPEN_TEXTURE_PATH if is_opened() else CLOSED_TEXTURE_PATH
	_sprite.texture = load(path) as Texture2D


## Grants gold / item (shared by first open and by save-game loading if needed).
func _grant_rewards() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	if gold != 0 and boot.player != null:
		boot.player.gold = boot.player.gold + gold
	if not item_id.is_empty():
		var dark_world : bool = boot.party != null \
			and boot.party.get_world_mode() == OverworldRules.WorldMode.DARK
		if dark_world and boot.dark_inventory != null and boot.dark_inventory.has_item_type(item_id):
			if not boot.dark_inventory.add_item(item_id):
				push_warning("[ChestEvent] could not add item '%s' to the dark inventory" % item_id)
			return
		if boot.items != null:
			var inventory : ItemInventory = boot.items.get_inventory_items()
			if inventory == null or not inventory.add(item_id):
				push_warning("[ChestEvent] could not add item '%s' to the items inventory" % item_id)


func _opened_text() -> String:
	return text if not text.is_empty() else LangService.translate("world.chest.opened")


func _empty_text() -> String:
	return empty_text if not empty_text.is_empty() else LangService.translate("world.chest.empty")


func interact(player : Node2D, _facing : int) -> void:
	if is_opened():
		show_text(_empty_text())
		interacted.emit(player)
		return

	OverworldBridge.flag_set(_resolved_flag_key, true)
	_grant_rewards()
	if not open_sound.is_empty():
		OverworldBridge.request_sound(open_sound)
	_refresh_visual()
	show_text(_opened_text())
	interacted.emit(player)
