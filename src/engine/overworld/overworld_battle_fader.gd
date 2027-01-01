class_name OverworldBattleFader
extends Node2D
## Screen-covering darkening rectangle between the room map and actors (Kristal
## World.battle_fader). Its black alpha is World.battle_alpha * 0.52.

var world : World = null


func get_fade_alpha() -> float:
	if world == null:
		return 0.0
	return clampf(world.battle_alpha * 0.52, 0.0, 1.0)


func _draw() -> void:
	var alpha : float = get_fade_alpha()
	if world == null or alpha <= 0.0:
		return
	draw_rect(world.get_bullet_bounds(), Color(0.0, 0.0, 0.0, alpha), true)
