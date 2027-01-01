class_name DialogService
extends GameService
## Port of scripts/Dialog_*: the FIFO of dialog pages consumed by the text typer (ui_dialog pulls
## one page per text_typer instance, and battle pages append "{pause}{end}" themselves).
##
## Dialog_Start created the ui_dialog object; the box itself lives in src/engine/ui/ui_dialog.gd and
## this service exposes start() as the reference entry point (it returns true only when it created
## the box, matching Dialog_Start.gml).

var _queue : Array[String] = []
## Optional per-page metadata aligned with [_queue] (speaker portrait info from NpcEvent).
## Plain Dialog_Add pages use an empty dictionary, so legacy callers are unchanged.
var _meta_queue : Array[Dictionary] = []
var _last_meta : Dictionary = {}

## Number of queued pages (ds_queue_size, kept for the UIs that show progress).
var count : int:
	get:
		return _queue.size()

## Port of scripts/Dialog_IsEmpty/Dialog_IsEmpty.gml.
var is_empty : bool:
	get:
		return _queue.is_empty()


## Port of scripts/Dialog_Init/Dialog_Init.gml.
func init() -> void:
	_queue.clear()
	_meta_queue.clear()
	_last_meta.clear()


## Restores the empty state (used by GameBootstrap.reset()).
func reset() -> void:
	_queue.clear()
	_meta_queue.clear()
	_last_meta.clear()


## Port of scripts/Dialog_Uninit/Dialog_Uninit.gml.
func uninit() -> void:
	_queue.clear()
	_meta_queue.clear()
	_last_meta.clear()


## Port of scripts/Dialog_Add/Dialog_Add.gml. GameMaker enqueued the argument unchanged and
## Dialog_Get dropped non-strings, so a null argument is stored as an empty page here.
## [param meta] optionally carries dialogue-box speaker data (e.g. portrait_path/face/offset).
func add(text : Variant, meta : Dictionary = {}) -> bool:
	_queue.append("" if text == null else str(text))
	_meta_queue.append(meta.duplicate(true))
	return true


## Port of scripts/Dialog_Get/Dialog_Get.gml: dequeues the oldest page and returns "" when the
## queue is empty (GameMaker's ds_queue_dequeue returned undefined in that case).
func get_page() -> String:
	if _queue.is_empty():
		return ""
	_last_meta = _meta_queue.pop_front() if not _meta_queue.is_empty() else {}
	return _queue.pop_front()


## Pops the oldest page together with its speaker metadata: {"text": String, "meta": Dictionary}.
## UiDialog uses this to configure the portrait bar / text offset before spawning the typer.
func take_page() -> Dictionary:
	if _queue.is_empty():
		return {"text": "", "meta": {}}
	_last_meta = _meta_queue.pop_front() if not _meta_queue.is_empty() else {}
	return {"text": _queue.pop_front(), "meta": _last_meta}


## Metadata attached to the most recently popped page (empty for plain pages).
func last_page_meta() -> Dictionary:
	return _last_meta.duplicate(true)


## Port of scripts/Dialog_Clear/Dialog_Clear.gml.
func clear() -> bool:
	_queue.clear()
	_meta_queue.clear()
	_last_meta.clear()
	return true


## Port of scripts/Dialog_Start/Dialog_Start.gml: create the overworld dialog box when none exists
## and the player is not in a battle. Returns true only when a new box was created (the reference
## returned false in both the "already open" and the "in battle" cases).
func start() -> bool:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return false

	var active : UiDialog = UiDialog.active
	if active != null and is_instance_valid(active) and active.is_open:
		return false

	if boot.player != null and boot.player.is_in_battle:
		return false

	return UiDialog.open(boot) != null
