class_name CutsceneDebugOverlay
extends CanvasLayer
## Runtime cutscene debug/preview overlay. Toggle with F3 or launch with `-- --cutscene-debug`.
##
## When enabled it draws room markers and actor boxes/labels in screen space plus a HUD with the
## active cutscene name, current awaited action, trigger and spawned actor count. When disabled
## nothing is drawn, so normal play is untouched.

const HUD_POSITION : Vector2 = Vector2(8.0, 8.0)
const HUD_FONT_SIZE : int = 10

var enabled : bool = false
var _canvas : DebugCanvas = null
var _was_drawing : bool = false


class DebugCanvas extends Node2D:
	var overlay : CutsceneDebugOverlay = null

	func _draw() -> void:
		if overlay != null:
			overlay._draw_debug(self)


func _ready() -> void:
	layer = 150
	_canvas = DebugCanvas.new()
	_canvas.name = "DebugDraw"
	_canvas.overlay = self
	add_child(_canvas)
	set_process(true)


func toggle() -> void:
	set_enabled(not enabled)


func set_enabled(value : bool) -> void:
	enabled = value
	if _canvas != null and is_instance_valid(_canvas):
		_canvas.queue_redraw()


func _process(_delta : float) -> void:
	if _canvas == null or not is_instance_valid(_canvas):
		return
	if enabled or _was_drawing:
		_canvas.queue_redraw()
	_was_drawing = enabled


## Maps a world point to the 640x480 overlay canvas coordinates using the active camera.
func world_to_screen(world_position : Vector2) -> Vector2:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null or boot.world.camera == null:
		return world_position
	var cam : UtCamera = boot.world.camera
	var center : Vector2 = cam.get_screen_center_position()
	var offset : Vector2 = world_position - center
	offset = offset.rotated(-deg_to_rad(cam.view_angle))
	offset *= Vector2(cam.view_scale_x, cam.view_scale_y)
	return Vector2(GameConstants.ViewWidth * 0.5, GameConstants.ViewHeight * 0.5) + offset


func _draw_debug(canvas : Node2D) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.world == null:
		return
	var active : OverworldCutscene = null
	if boot.world.cutscenes != null:
		active = boot.world.cutscenes.active_cutscene()
	if not enabled:
		return

	_draw_markers(canvas, boot.world.current_room)
	_draw_actors(canvas, boot.world.current_room)
	_draw_hud(canvas, active)


func _draw_markers(canvas : Node2D, room : Node) -> void:
	var tree : SceneTree = get_tree()
	if tree == null:
		return
	for node : Node in tree.get_nodes_in_group(RoomMarker.GroupName):
		if not (node is RoomMarker) or not is_instance_valid(node):
			continue
		if room != null and not is_instance_valid(room):
			continue
		if room != null and room.is_inside_tree() and not room.is_ancestor_of(node):
			continue
		var marker : RoomMarker = node as RoomMarker
		var screen : Vector2 = world_to_screen(marker.global_position)
		canvas.draw_line(screen - Vector2(5.0, 0.0), screen + Vector2(5.0, 0.0), Color(1.0, 0.9, 0.2), 1.0)
		canvas.draw_line(screen - Vector2(0.0, 5.0), screen + Vector2(0.0, 5.0), Color(1.0, 0.9, 0.2), 1.0)
		canvas.draw_circle(screen, 2.0, Color(1.0, 0.9, 0.2))
		canvas.draw_string(ThemeDB.fallback_font, screen + Vector2(6.0, -4.0),
			marker.marker_id, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_FONT_SIZE, Color(1.0, 0.95, 0.4))


func _draw_actors(canvas : Node2D, room : Node) -> void:
	if room == null or not is_instance_valid(room) or not room.is_inside_tree():
		return
	for node : Node in room.find_children("*", "", true, false):
		if not is_instance_valid(node):
			continue
		if node is Char:
			var character : Char = node as Char
			var body : Rect2 = character.get_world_body_rect()
			_draw_world_rect(canvas, body, Color(0.35, 0.95, 1.0))
			var label : String = character.actor_id if not character.actor_id.is_empty() else String(character.name)
			var top_screen : Vector2 = world_to_screen(Vector2(body.position.x, body.position.y))
			canvas.draw_string(ThemeDB.fallback_font, top_screen + Vector2(0.0, -3.0),
				label, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_FONT_SIZE, Color(0.6, 0.95, 1.0))
		elif node is NpcEvent:
			var npc : NpcEvent = node as NpcEvent
			var hitbox : Rect2 = npc.get_world_hitbox_rect()
			_draw_world_rect(canvas, hitbox, Color(1.0, 0.6, 0.35))
			var label_npc : String = npc.actor_id if not npc.actor_id.is_empty() else String(npc.name)
			var top_npc : Vector2 = world_to_screen(Vector2(hitbox.position.x, hitbox.position.y))
			canvas.draw_string(ThemeDB.fallback_font, top_npc + Vector2(0.0, -3.0),
				label_npc, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_FONT_SIZE, Color(1.0, 0.75, 0.45))


func _draw_world_rect(canvas : Node2D, world_rect : Rect2, color : Color) -> void:
	var points : Array[Vector2] = [
		world_to_screen(world_rect.position),
		world_to_screen(Vector2(world_rect.end.x, world_rect.position.y)),
		world_to_screen(world_rect.end),
		world_to_screen(Vector2(world_rect.position.x, world_rect.end.y)),
	]
	for i : int in range(4):
		canvas.draw_line(points[i], points[(i + 1) % 4], color, 1.0)


func _draw_hud(canvas : Node2D, active : OverworldCutscene) -> void:
	var lines : Array[String] = []
	if active != null:
		var script_path : String = ""
		var script_ : Script = active.get_script() as Script
		if script_ != null and not script_.resource_path.is_empty():
			script_path = script_.resource_path.get_file()
		lines.append("CUTSCENE: %s%s" % [active.name, " (" + script_path + ")" if not script_path.is_empty() else ""])
		lines.append("ACTION: %s" % active.current_action)
		if active.trigger != null and is_instance_valid(active.trigger):
			lines.append("TRIGGER: %s" % String(active.trigger.name))
		lines.append("SPAWNED: %d   [F3] overlay" % active._spawned.size())
	else:
		lines.append("CUTSCENE: (idle)")
		lines.append("F3 toggles cutscene debug overlay")

	var width : float = 0.0
	for line : String in lines:
		width = maxf(width, ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_FONT_SIZE).x)
	var panel : Rect2 = Rect2(HUD_POSITION, Vector2(width + 12.0, lines.size() * 13.0 + 8.0))
	canvas.draw_rect(panel, Color(0.0, 0.0, 0.0, 0.72), true)
	canvas.draw_rect(panel, Color(0.5, 0.8, 1.0, 0.85), false, 1.0)
	var y : float = HUD_POSITION.y + 12.0
	for line : String in lines:
		canvas.draw_string(ThemeDB.fallback_font, Vector2(HUD_POSITION.x + 6.0, y),
			line, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_FONT_SIZE, Color(0.9, 0.97, 1.0))
		y += 13.0
