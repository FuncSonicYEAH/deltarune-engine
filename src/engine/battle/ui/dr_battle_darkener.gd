class_name DrBattleDarkener
extends Node2D
## Full-screen battle darkener ported from Kristal's battledarkener.lua. It fades a black overlay
## from 0 to alpha 15/20 (= 0.75) while darken is true and fades back out / removes itself after
## undarken().

const MAX_DARK_AMOUNT : float = 15.0
const MAX_ALPHA : float = 0.75

## Reference darken flag.
var darken : bool = true

## Reference dark_amount (approached at 1 per reference tick toward 15 or 0).
var dark_amount : float = 0.0

## Remove this node automatically when the fade-out finishes.
var auto_remove : bool = true

## Disable automatic processing (tests call step() directly).
var auto_update : bool = true

## Set when the fade-out finished.
var finished : bool = false


func _ready() -> void:
	# Sits above the background (100) and below battlers/enemies (200) and the UI (300), matching
	# BATTLE_LAYERS["darkener"] between background and battlers.
	z_index = 150


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


func step(delta : float) -> void:
	if finished:
		if darken and dark_amount <= 0.0:
			finished = false
		else:
			return
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	var target : float = MAX_DARK_AMOUNT if darken else 0.0
	dark_amount = move_toward(dark_amount, target, dt_mult)
	if not darken and dark_amount <= 0.0:
		dark_amount = 0.0
		finished = true
		if auto_remove:
			queue_free()
	queue_redraw()


## Reference BattleDarkener:undarken(): fades out and then removes itself.
func undarken() -> void:
	darken = false


## Convenience re-darken after undarken() (not in Kristal, useful for battle state changes).
func set_darkened(value : bool) -> void:
	if value:
		finished = false
	darken = value


## Current overlay alpha (dark_amount / 20, clamped to 0..1).
func overlay_alpha() -> float:
	return clampf(dark_amount / 20.0, 0.0, 1.0)


func _draw() -> void:
	var a : float = overlay_alpha()
	if a <= 0.0:
		return
	draw_rect(Rect2(-40.0, -40.0, DrBattleUiTheme.SCREEN_WIDTH + 80.0,
		DrBattleUiTheme.SCREEN_HEIGHT + 80.0), Color(0.0, 0.0, 0.0, a), true)
