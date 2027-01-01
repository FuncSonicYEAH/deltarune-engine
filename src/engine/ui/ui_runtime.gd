class_name UiRuntime
extends Node
## Port of the Dialog_Add / Dialog_Start pair (scripts/Dialog_Add, scripts/Dialog_Start)
## exposed as the text presenter the overworld characters talk to.
##
## The reference has no persistent presenter object: char_sign calls Dialog_Add + Dialog_Start,
## which creates ui_dialog when none exists. The port needs a long-lived presenter because
## TextPresenterHook.presenter is read by CharPlayer/CharBox between frames and after the box closes
## (last_choice). This node is therefore created once under the UI layer and
## forwards to DialogService plus UiDialog.

const RuntimeNodeName : String = "UiRuntime"

var _lastChoice : int = -1
var _wired : Dictionary = {}
var _scanRequested : bool = true
var _scanTimer : float = 0.0

## The live presenter, if ensure() has run.
static var instance : UiRuntime = null


## Installs the presenter once and returns it (null when no GameBootstrap exists).
static func ensure(boot : GameBootstrap = null) -> UiRuntime:
	if instance != null and is_instance_valid(instance):
		if TextPresenterHook.presenter != instance:
			TextPresenterHook.presenter = instance
		return instance

	if boot == null:
		boot = GameBootstrap.instance
	if boot == null:
		return null

	var runtime : UiRuntime = UiRuntime.new()
	runtime.name = RuntimeNodeName
	boot.world.ui_layer.add_child(runtime)
	instance = runtime
	TextPresenterHook.presenter = runtime
	return runtime


## Reference Dialog_Add(text) + Dialog_Start(). [param speaker] optionally carries face metadata
## (portrait_path/portrait_offset/face) for an NPC page.
func show_text(text : String, speaker : Dictionary = {}) -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	boot.dialog.add(text, speaker)
	UiDialog.open(boot)


## Enqueues one page and awaits until its dialog box closes. Cutscene scripts use this through
## OverworldCutscene.say()/TextPresenterHook.say().
func say_and_wait(text : String, speaker : Dictionary = {}) -> void:
	var boot_ : GameBootstrap = GameBootstrap.instance
	if boot_ == null or not is_inside_tree():
		return
	await _drain_existing_dialogs()
	if not is_inside_tree():
		return
	boot_.dialog.add(text, speaker)
	var dialog : UiDialog = UiDialog.open(boot_)
	if dialog != null and dialog.is_open:
		await dialog.closed


## Enqueues a choice prompt page and awaits the confirmed choice index (or -1 if the box closes
## without a selection). Cutscene ask() formats the TextTyper choice markup and calls this.
func ask_and_wait(text : String, speaker : Dictionary = {}) -> int:
	var boot_ : GameBootstrap = GameBootstrap.instance
	if boot_ == null or not is_inside_tree():
		return -1
	await _drain_existing_dialogs()
	if not is_inside_tree():
		return -1

	boot_.dialog.add(text, speaker)
	var dialog : UiDialog = UiDialog.open(boot_)
	if dialog == null or not dialog.is_open:
		return -1
	var picked : Array[int] = [-1]
	var on_choice : Callable = func(choice : int) -> void:
		picked[0] = choice
	dialog.choice_confirmed.connect(on_choice)
	await dialog.closed
	if is_instance_valid(dialog) and dialog.choice_confirmed.is_connected(on_choice):
		dialog.choice_confirmed.disconnect(on_choice)
	if picked[0] < 0 and is_instance_valid(dialog):
		picked[0] = dialog.last_choice
	if picked[0] >= 0:
		_lastChoice = picked[0]
	return picked[0]


func _drain_existing_dialogs() -> void:
	var boot_ : GameBootstrap = GameBootstrap.instance
	if boot_ == null:
		return
	# Drain any box that was already open before starting this cutscene page.
	for _guard : int in range(64):
		if not is_inside_tree():
			return
		var current : UiDialog = UiDialog.active
		if current != null and is_instance_valid(current) and current.is_open:
			await current.closed
			continue
		if boot_.dialog.count > 0:
			var opened : UiDialog = UiDialog.open(boot_)
			if opened != null and opened.is_open:
				await opened.closed
				continue
		break


## True while a dialog line is queued or the dialog box is still on screen.
var is_busy : bool:
	get:
		var boot : GameBootstrap = GameBootstrap.instance
		if boot == null:
			return false
		if boot.dialog.count > 0:
			return true
		var active : UiDialog = UiDialog.active
		return active != null and is_instance_valid(active) and active.is_open


## Last confirmed choice, kept after the box closes so CharBox can read it once the grace period ends
## (reference Player_GetTextTyperChoice reads the persisted FLAG_TEMP_TEXT_TYPER_CHOICE).
var last_choice : int:
	get:
		return _lastChoice


## Clears the cached choice (called when a fresh question starts), including the reference's
## FLAG_TEMP_TEXT_TYPER_CHOICE value that Player_GetTextTyperChoice reads.
func reset_choice() -> void:
	_lastChoice = -1
	var boot : GameBootstrap = GameBootstrap.instance
	if boot != null and boot.player != null:
		boot.player.set_text_typer_choice(-1)
	OverworldBridge.temp_set(Flags.TempTextTyperChoice, -1.0)


func _ready() -> void:
	# The reference wires every GUI object open call through the room objects themselves; here the
	# room instances cannot reference the UI classes, so the runtime listens to the character signals.
	var tree : SceneTree = get_tree()
	if tree != null:
		tree.node_added.connect(_on_tree_changed)
		tree.node_removed.connect(_on_tree_changed)
	_ensure_wired()


func _on_tree_changed(_node : Node) -> void:
	_scanRequested = true


func _process(delta : float) -> void:
	var active : UiDialog = UiDialog.active
	if active != null and is_instance_valid(active) and active.is_open:
		if active.last_choice >= 0:
			_lastChoice = active.last_choice
		return

	# The box is gone; the dialog service may still hold the last line, but the choice stays cached.
	var boot : GameBootstrap = GameBootstrap.instance
	var stored : int = -1
	if boot != null and boot.player != null:
		stored = boot.player.get_text_typer_choice()
	if (active == null or not is_instance_valid(active)) and stored >= 0:
		_lastChoice = stored

	_scanTimer += delta
	if _scanRequested or _scanTimer >= 0.5:
		_scanTimer = 0.0
		_scanRequested = false
		_ensure_wired()


## Connects the character request signals once per instance: char_player opens ui_menu,
## char_save opens ui_save and char_box opens ui_box (reference menu / ui_save / ui_box call sites).
func _ensure_wired() -> void:
	if not is_inside_tree():
		return
	var stale : Array = []
	for id : Variant in _wired:
		if not is_instance_valid(_wired[id]):
			stale.append(id)
	for id : Variant in stale:
		_wired.erase(id)

	for node : Node in get_tree().get_nodes_in_group(Char.GroupName):
		if not is_instance_valid(node):
			continue
		var id : int = int(node.get_instance_id())
		if _wired.has(id):
			continue
		if node is CharPlayer:
			var player : CharPlayer = node as CharPlayer
			if not player.menu_requested.is_connected(_on_menu_requested):
				player.menu_requested.connect(_on_menu_requested)
		elif node is CharSave:
			var save : CharSave = node as CharSave
			if not save.save_menu_requested.is_connected(_on_save_menu_requested):
				save.save_menu_requested.connect(_on_save_menu_requested)
		elif node is CharBox:
			var box : CharBox = node as CharBox
			if not box.box_requested.is_connected(_on_box_requested):
				box.box_requested.connect(_on_box_requested)
		_wired[id] = node

	# Deltarune overworld interactables: save points request the save screen through a signal.
	for node : Node in get_tree().get_nodes_in_group(Interactable.GroupName):
		if not is_instance_valid(node):
			continue
		var id : int = int(node.get_instance_id())
		if _wired.has(id):
			continue
		if node is SavePointEvent:
			var save_point : SavePointEvent = node as SavePointEvent
			if not save_point.save_menu_requested.is_connected(_on_save_menu_requested):
				save_point.save_menu_requested.connect(_on_save_menu_requested)
		_wired[id] = node


func _on_menu_requested() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.player.is_in_battle:
		return
	reset_choice()
	if boot.party != null and boot.party.get_world_mode() == OverworldRules.WorldMode.DARK:
		DarkMenu.open(boot)
	else:
		UiMenu.open(boot)


func _on_save_menu_requested() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	reset_choice()
	UiSave.open(boot)


func _on_box_requested() -> void:
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null:
		return
	UiBox.open(boot)


func _exit_tree() -> void:
	var tree : SceneTree = get_tree()
	if tree != null:
		if tree.node_added.is_connected(_on_tree_changed):
			tree.node_added.disconnect(_on_tree_changed)
		if tree.node_removed.is_connected(_on_tree_changed):
			tree.node_removed.disconnect(_on_tree_changed)

	if instance == self:
		instance = null
	if TextPresenterHook.presenter == self:
		TextPresenterHook.presenter = null
