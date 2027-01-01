class_name OverworldActorDef
extends Resource
## Data-driven definition of an overworld actor (party member or NPC).
##
## Values follow Kristal's actor definitions: [member body_size] is the actor's nominal
## width/height and [member hitbox_offset] / [member hitbox_size] describe the overworld
## collision box in top-left pixel coordinates of that nominal body. The actor's world position
## is the bottom-center of the nominal body (feet origin), matching Kristal's (0.5, 1) origin.

## Stable identifier used by party rosters and scripts, e.g. &"kris_dark".
@export var id : StringName = &""

## Display name shown by dialogue or debug tools.
@export var display_name : String = ""

## SpriteFrames resource with the animations walk_down, walk_up, walk_left, walk_right.
@export var walk_frames : SpriteFrames = null

## Nominal actor width and height in world pixels (Kristal actor width/height).
@export var body_size : Vector2 = Vector2.ZERO

## Collision hitbox top-left in nominal body pixels (Kristal actor hitbox x/y).
@export var hitbox_offset : Vector2 = Vector2.ZERO

## Collision hitbox size (Kristal actor hitbox width/height).
@export var hitbox_size : Vector2 = Vector2.ZERO

## Soul hitbox offset from the actor's feet in project world pixels (Kristal actor.soul_offset
## halved for the project's 2x overworld camera). Zero derives a body-height-relative default.
@export var soul_offset : Vector2 = Vector2.ZERO

## Kristal actor portrait base path for the overworld dialog box (e.g. "face/ralsei_hat").
## Empty means the actor has no dialogue face (Kris / Frisk / text-only actors).
@export var portrait_path : String = ""

## Kristal actor portrait_offset: added to the textbox face anchor before the 2x face scale.
@export var portrait_offset : Vector2 = Vector2.ZERO

## Default expression file used when the NPC or dialogue does not name a face
## (e.g. "neutral" for Ralsei/Susie, "smile" for Noelle). Empty hides the face until a
## [face:...] command runs.
@export var default_face : String = ""

## Kristal actor voice name for typing sounds (e.g. "susie" or "ralsei"). Empty uses the
## engine's default dialogue voice.
@export var voice : String = ""


## Collision hitbox relative to the feet origin (negative y is above the feet).
func hitbox_rect_from_feet() -> Rect2:
	var origin_from_top_left : Vector2 = Vector2(-body_size.x * 0.5, -body_size.y)
	return Rect2(origin_from_top_left + hitbox_offset, hitbox_size)


## Nominal body rectangle relative to the feet origin.
func body_rect_from_feet() -> Rect2:
	return Rect2(-body_size.x * 0.5, -body_size.y, body_size.x, body_size.y)


## Overworld soul centre relative to the feet origin. Kristal actors put it around the torso;
## the default uses ~35% of nominal body height above the feet.
func soul_position_from_feet() -> Vector2:
	if soul_offset != Vector2.ZERO:
		return soul_offset
	return Vector2(0.0, -body_size.y * 0.35)
