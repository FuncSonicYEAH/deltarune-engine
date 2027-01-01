class_name EncounterAnimationRequest
extends RefCounted
## Legacy payload for the old GML <c>encounter_anim</c> object; retained for API compatibility
## only. Kristal-style battles start directly and play Battle's TRANSITION/INTRO instead.

## Encounter being started (assigned to <c>encounter_anim._encounter</c>).
var encounter_id : int = 0

## Whether the "!" bubble is drawn (<c>_exclam</c>).
var exclam : bool = true

## Halves every animation timing (<c>_quick</c>).
var quick : bool = false

## Target soul X for the final tween (<c>_soul_x</c>).
var soul_x : float = EncounterService.DefaultSoulX

## Target soul Y for the final tween (<c>_soul_y</c>).
var soul_y : float = EncounterService.DefaultSoulY

## Whether the BGM pauses when the screen goes black (Encounter_IsPauseBGM).
var pause_bgm : bool = true
