class_name DrBattleIceSpellBurst
extends Node2D
## Port of Kristal's effects/icespellburst.lua: an expanding white ring that fades over 12 ticks.

const ReferenceHz : float = 30.0

var timer : float = 0.0
var alpha : float = 1.2
var finished : bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func step(delta : float) -> void:
	if finished or delta <= 0.0:
		return
	var dt : float = delta * ReferenceHz
	timer += dt
	alpha = move_toward(alpha, 0.0, 0.1 * dt)
	if alpha <= 0.0:
		alpha = 0.0
		finished = true
	queue_redraw()


func current_radius() -> float:
	return absf(61.0 - ((timer + 10.0) * 6.0))


func _draw() -> void:
	if alpha <= 0.0:
		return
	var radius : float = current_radius()
	if radius <= 0.5:
		return
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0)), 3.0)
