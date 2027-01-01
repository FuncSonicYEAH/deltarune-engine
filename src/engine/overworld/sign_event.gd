class_name SignEvent
extends Interactable
## Readable sign for the Deltarune overworld.
##
## The node position is the foot of the sign. Until dedicated sign artwork is imported, the
## sign itself is drawn as a small wooden board + post placeholder (the same approach as the
## placeholder map tiles); swap in a Sprite2D under the node when real art is available.
## Confirm in front of it shows [member text] through the dialog presenter.

## Message shown on interaction (supports the TextTyper markup: {pause}, {clear}, & line breaks).
@export_multiline var text : String = ""

## Board fill colour of the placeholder drawing.
@export var board_color : Color = Color(0.62, 0.43, 0.24)

## Post / outline colour of the placeholder drawing.
@export var post_color : Color = Color(0.36, 0.24, 0.13)

## Size of the sign board in world pixels (the interaction box follows it).
@export var board_size : Vector2 = Vector2(18.0, 12.0)

## Height of the post below the board.
@export var post_height : float = 8.0

## Number of times the sign has been read.
var interaction_count : int = 0


func _ready() -> void:
	var total_height : float = board_size.y + post_height
	interact_size = Vector2(maxf(board_size.x, 12.0), total_height)
	interact_offset = Vector2(0.0, -total_height * 0.5)
	super._ready()
	queue_redraw()


func _draw() -> void:
	var top : float = -(post_height + board_size.y)
	# Post.
	draw_rect(Rect2(-2.0, -post_height - 1.0, 4.0, post_height + 2.0), post_color, true)
	# Board and outline.
	var board : Rect2 = Rect2(-board_size.x * 0.5, top, board_size.x, board_size.y)
	draw_rect(board, board_color, true)
	draw_rect(board, post_color.darkened(0.25), false, 1.0)
	# Two "writing" lines so the placeholder reads as a sign.
	if board_size.y >= 10.0 and board_size.x >= 12.0:
		var line_color : Color = post_color.darkened(0.15)
		draw_line(Vector2(-board_size.x * 0.5 + 4.0, top + board_size.y * 0.36),
			Vector2(board_size.x * 0.5 - 4.0, top + board_size.y * 0.36), line_color, 1.0)
		draw_line(Vector2(-board_size.x * 0.5 + 4.0, top + board_size.y * 0.66),
			Vector2(board_size.x * 0.5 - 4.0, top + board_size.y * 0.66), line_color, 1.0)


func interact(player : Node2D, facing : int) -> void:
	interaction_count += 1
	if try_play_cutscene(player, facing):
		interacted.emit(player)
		return
	var message : String = text if not text.is_empty() else LangService.translate("world.sign.default")
	show_text(message)
	interacted.emit(player)
