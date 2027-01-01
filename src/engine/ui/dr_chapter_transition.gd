class_name DrChapterTransition
extends Node2D
## Obscura Chapters `ChapterTransitionEffect` port (1:1 update/draw logic):
## after confirming Play, a snapshot of the chapter-select screen is shown full-frame anchored at
## the top centre and shrinks/fades over ~1.43 s (`clock += DT * 0.7`, done when `clock > 1`):
##   alpha = 1 - clock
##   scale x = 1 - clock, scale y = 1 - clock / 3
## The snapshot is drawn at local (-SCREEN_WIDTH / 2, 0) around the top-centre origin, so it
## collapses horizontally toward x=320 while keeping the top edge fixed. After it finishes the
## room fades to black and enters the selected chapter.

const CLOCK_SPEED : float = 0.7
const SCREEN_WIDTH : float = 640.0
const SCREEN_HEIGHT : float = 480.0
## Kristal caps DT at 1/30 s, matching the reference step.
const MAX_STEP_SECONDS : float = 1.0 / 30.0

signal finished

var clock : float = 0.0
var texture : Texture2D = null
var is_done : bool = false


func _ready() -> void:
	name = "ChapterTransition"
	z_index = 3000
	z_as_relative = false
	set_process(true)
	queue_redraw()


func _process(delta : float) -> void:
	if is_done:
		return
	clock += minf(delta, MAX_STEP_SECONDS) * CLOCK_SPEED
	if clock > 1.0:
		is_done = true
		set_process(false)
		queue_redraw()
		finished.emit()
		queue_free()
		return
	queue_redraw()


## Current horizontal scale: 1 - clock (1 at start, 0 at the end).
func scale_x() -> float:
	return clampf(1.0 - clock, 0.0, 1.0)


## Current vertical scale: 1 - clock / 3 (1 -> 2/3 over the transition).
func scale_y() -> float:
	return clampf(1.0 - clock / 3.0, 0.0, 1.0)


## Current snapshot opacity: 1 - clock.
func alpha() -> float:
	return clampf(1.0 - clock, 0.0, 1.0)


## Screen-space destination of the 640x480 snapshot (top-centre anchored at (320, 0)).
func snapshot_rect() -> Rect2:
	var sx : float = scale_x()
	var sy : float = scale_y()
	return Rect2(SCREEN_WIDTH * 0.5 - SCREEN_WIDTH * 0.5 * sx, 0.0,
		SCREEN_WIDTH * sx, SCREEN_HEIGHT * sy)


func _draw() -> void:
	if texture == null or clock > 1.0:
		return
	draw_texture_rect(texture, snapshot_rect(), false, Color(1.0, 1.0, 1.0, alpha()))
