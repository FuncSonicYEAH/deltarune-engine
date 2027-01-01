class_name CutsceneActor
extends RefCounted
## Thin adapter over the overworld node types a cutscene can drive: CharPlayer, PartyFollower,
## legacy Char and NpcEvent. Cutscene scripts usually get one through OverworldCutscene.actor().

var node : Node2D = null


func _init(p_node : Node2D = null) -> void:
	node = p_node


func is_valid() -> bool:
	return node != null and is_instance_valid(node) and node.is_inside_tree()


func get_node() -> Node2D:
	return node if is_valid() else null


func get_position() -> Vector2:
	if not is_valid():
		return Vector2.ZERO
	return node.global_position


func get_facing() -> int:
	if not is_valid():
		return Dir.Down
	if node is Char:
		return (node as Char).dir
	if node.has_method("get_facing"):
		return int(node.call("get_facing"))
	return Dir.Down


func get_actor_id() -> String:
	if not is_valid():
		return ""
	if node is NpcEvent:
		return (node as NpcEvent).actor_id
	if node is Char:
		return (node as Char).actor_id
	return ""


## Runtime actor definition swap (CharPlayer/PartyFollower/legacy Char/NpcEvent).
func set_actor_id(new_actor_id : String) -> bool:
	if not is_valid() or new_actor_id.is_empty():
		return false
	if node is Char:
		var changed : bool = (node as Char).set_cutscene_actor_id(new_actor_id)
		if changed and node is CharPlayer:
			(node as CharPlayer).reset_movement_state()
		return changed
	if node.has_method("set_cutscene_actor_id"):
		return bool(node.call("set_cutscene_actor_id", new_actor_id))
	return false


func get_sprite() -> AnimatedSprite2D:
	if not is_valid():
		return null
	if node is Char:
		return (node as Char).sprite()
	if node is NpcEvent:
		return (node as NpcEvent).sprite()
	var child : Node = node.get_node_or_null("Sprite")
	return child as AnimatedSprite2D


func begin_animation_override() -> void:
	if not is_valid():
		return
	if node.has_method("begin_cutscene_animation_override"):
		node.call("begin_cutscene_animation_override")


func end_animation_override() -> void:
	if not is_valid():
		return
	if node.has_method("end_cutscene_animation_override"):
		node.call("end_cutscene_animation_override")


func set_facing(direction : int) -> void:
	if not is_valid() or not OverworldRules.is_facing(direction):
		return
	if get_facing() == direction:
		return
	if node is Char:
		(node as Char).set_cutscene_facing(direction)
	elif node.has_method("set_cutscene_facing"):
		node.call("set_cutscene_facing", direction)


## Faces [param point] on the dominant axis, like the overworld interaction turn.
func face_point(point : Vector2) -> void:
	if not is_valid():
		return
	var delta : Vector2 = point - node.global_position
	if absf(delta.x) > absf(delta.y):
		set_facing(Dir.Right if delta.x > 0.0 else Dir.Left)
	else:
		set_facing(Dir.Down if delta.y > 0.0 else Dir.Up)


## Moves the actor by [param step] with overworld collision (or raw position for plain nodes).
func move_step(step : Vector2, delta : float, animation_speed : float = 6.0) -> Vector2:
	if not is_valid():
		return Vector2.ZERO
	var moved : Vector2
	if node is Char:
		moved = (node as Char).move_cutscene_step(step, delta, animation_speed)
	elif node.has_method("move_cutscene_step"):
		moved = node.call("move_cutscene_step", step, delta, animation_speed)
	else:
		node.global_position += step
		moved = step
		_update_depth()
	if moved.length_squared() > 0.0001 and node is CharPlayer:
		(node as CharPlayer)._record_follower_trail(delta)
	return moved


func stop_walking() -> void:
	if not is_valid():
		return
	if node is Char:
		(node as Char).stop_cutscene_walk()
	elif node.has_method("stop_cutscene_walk"):
		node.call("stop_cutscene_walk")


## Places the actor at [param target_position] (optionally facing [param facing]). Moving the
## player also clears its run state and follower trail; PartyFollowers are paused in place.
func teleport(target_position : Vector2, facing : int = -1) -> void:
	if not is_valid():
		return
	if node is PartyFollower:
		(node as PartyFollower).pause_following()
	if node is Char:
		var character : Char = node as Char
		character.teleport_cutscene(target_position, facing)
		if character is CharPlayer:
			var player : CharPlayer = character as CharPlayer
			player.reset_movement_state()
			player.reset_follower_trail()
	elif node.has_method("teleport_cutscene"):
		node.call("teleport_cutscene", target_position, facing)
	else:
		node.global_position = target_position
		if OverworldRules.is_facing(facing):
			set_facing(facing)
		_update_depth()


## Dialog speaker metadata for this actor (portrait/face) with an optional expression override.
func get_speaker_meta(face_override : String = "") -> Dictionary:
	var meta : Dictionary = {}
	if not is_valid():
		return meta
	if node is NpcEvent:
		meta = (node as NpcEvent).get_speaker_meta().duplicate(true)
	elif node.has_method("get_speaker_meta"):
		var value : Variant = node.call("get_speaker_meta")
		if value is Dictionary:
			meta = (value as Dictionary).duplicate(true)
	elif node is Char:
		var actor_def : OverworldActorDef = (node as Char).get_actor_def()
		if actor_def != null and (not actor_def.portrait_path.is_empty() or not actor_def.voice.is_empty()):
			meta = {"actor_id": String(actor_def.id)}
			if not actor_def.portrait_path.is_empty():
				meta["portrait_path"] = actor_def.portrait_path
				meta["portrait_offset"] = actor_def.portrait_offset
				meta["face"] = actor_def.default_face
			if not actor_def.voice.is_empty():
				meta["voice"] = actor_def.voice
	var face : String = face_override.strip_edges()
	if not face.is_empty():
		meta["face"] = face
	return meta


func start_talking() -> void:
	if is_valid() and node.has_method("start_talking"):
		node.call("start_talking")


func stop_talking() -> void:
	if is_valid() and node.has_method("stop_talking"):
		node.call("stop_talking")


func _update_depth() -> void:
	if not is_valid():
		return
	if node is Char:
		(node as Char)._update_depth()
	elif node.has_method("_update_depth"):
		node.call("_update_depth")
