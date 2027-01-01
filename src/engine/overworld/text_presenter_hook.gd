class_name TextPresenterHook
extends RefCounted
## Static access point for the overworld's text presenter (the reference objects referenced the
## global ui_dialog instance instead). The scene layer sets presenter once when it creates the
## text UI.
##
## Presenter contract duck-typed by TextPresenterHook:
##   show_text(text : String, speaker : Dictionary = {}) -> void
##   say_and_wait(text : String, speaker : Dictionary = {}) -> void   (optional awaitable)
##   ask_and_wait(text : String, speaker : Dictionary = {}) -> int    (optional awaitable)
##   is_busy : bool            (property)
##   last_choice : int         (property)

## The text typer used by every overworld interactable; null until the scene layer wires it.
static var presenter : Variant = null

static var _warned_missing : bool = false


## Forward text to the presenter. [param speaker] is optional; when non-empty the presenter is
## called with two arguments (portrait metadata for Deltarune NPC dialogue).
static func show(text : String, speaker : Dictionary = {}) -> void:
	var current : Variant = presenter
	if current == null:
		if not _warned_missing:
			_warned_missing = true
			push_warning("Overworld: no text presenter wired (TextPresenterHook.presenter); text is being dropped.")
		return

	if speaker.is_empty():
		current.show_text(text)
	else:
		current.show_text(text, speaker)


## Ports instance_exists(ui_dialog); false when no presenter is wired.
static func is_busy() -> bool:
	return presenter.is_busy if presenter != null else false


## Displays [param text] and awaits the dialog box closing. Presenters without the awaitable
## extension (tests/tools) just forward show() and return immediately.
static func say(text : String, speaker : Dictionary = {}) -> void:
	var current : Variant = presenter
	if current != null and current.has_method("say_and_wait"):
		await current.say_and_wait(text, speaker)
		return
	show(text, speaker)


## Displays a choice prompt and awaits the confirmed index (0/1), or -1 when no presenter can ask.
static func ask(text : String, speaker : Dictionary = {}) -> int:
	var current : Variant = presenter
	if current != null and current.has_method("ask_and_wait"):
		return await current.ask_and_wait(text, speaker)
	show(text, speaker)
	return -1


## Ports Player_GetTextTyperChoice(); -1 when no choice is available.
static func last_choice() -> int:
	return presenter.last_choice if presenter != null else -1
