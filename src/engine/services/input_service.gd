class_name InputService
extends GameService
## Port of GMU_Input (reference scripts/Input_*). Each input is an ordered list of device bindings,
## as built by Input_Bind at boot (objects/world/Other_2.gml). Input_GetState walks that list in
## order and lets the last binding that is active decide the state, so two keys bound to the same
## input do not merge into one "any pressed" edge the way a Godot InputMap action would.
##
## To reproduce that per-binding walk on top of Godot's per-action edge tracking, every binding is
## mirrored into a hidden single-event action ("__ut_<serial>_<action>_<n>"); the base action keeps
## all of its events in sync for callers that still query InputMap directly.

const ActionNames : Dictionary = {
	UtInput.Up: "up",
	UtInput.Down: "down",
	UtInput.Left: "left",
	UtInput.Right: "right",
	UtInput.Confirm: "confirm",
	UtInput.Cancel: "cancel",
	UtInput.Menu: "menu",
}

## Binding order of the boot bindings in objects/world/Other_2.gml (Enter before Z, Shift before
## X, Ctrl before C). project.godot lists the same keys in the opposite order, so the events are
## re-ordered through this table when the per-binding actions are built.
const ReferenceKeyOrder : Dictionary = {
	UtInput.Confirm: [KEY_ENTER, KEY_Z],
	UtInput.Cancel: [KEY_SHIFT, KEY_X],
	UtInput.Menu: [KEY_CTRL, KEY_C],
	UtInput.Up: [KEY_UP],
	UtInput.Down: [KEY_DOWN],
	UtInput.Left: [KEY_LEFT],
	UtInput.Right: [KEY_RIGHT],
}

## Kristal Input.order: the seven core controls shown by the settings Controls screen.
const ControlOrder : Array[int] = [UtInput.Down, UtInput.Right, UtInput.Up, UtInput.Left,
	UtInput.Confirm, UtInput.Cancel, UtInput.Menu]

static var _service_serial : int = 0

var _serial : int = 0
var _sub_counter : int = 0
var _state_override : Dictionary = {}  # int (UtInput) -> int (UtInputState)

## Configurable keyboard bindings per control input (int -> Array[int] of Godot Key codes).
## The first entry is the primary key shown in the settings Controls screen; project.godot's
## own action events stay the runtime source of truth and are rebuilt from this table.
var _control_keys : Dictionary = {}

## Bindings added at runtime through bind(), in reference argument order.
## Each entry: {"input": int, "type": int, "device": int, "button": int}.
var _bindings : Array[Dictionary] = []

## The events each action had before any runtime unbind(), restored by reset().
var _default_events : Dictionary = {}  # int (UtInput) -> Array[InputEvent]

## Hidden single-event actions mirroring each binding, in reference binding order.
var _sub_actions : Dictionary = {}  # int (UtInput) -> Array[String]


func _init() -> void:
	_service_serial += 1
	_serial = _service_serial


func init() -> void:
	for input : Variant in ActionNames.keys():
		var action : String = ActionNames[input]
		if not InputMap.has_action(action):
			push_warning("InputService: action '%s' is missing from the InputMap" % action)
			continue

		# project.godot carries the bindings that world/Other_2.gml performs at boot (Z/Enter,
		# X/Shift, C/Ctrl, arrows); snapshot them so a runtime unbind can be undone by reset().
		_default_events[input] = InputMap.action_get_events(action).duplicate()
		_rebuild_sub_actions(int(input))
	_reset_control_keys()


func reset() -> void:
	_state_override.clear()

	# Restore the project.godot bindings a test or a demo may have cleared with unbind().
	for input : Variant in _default_events.keys():
		if not ActionNames.has(input):
			continue
		var action : String = ActionNames[input]
		if not InputMap.has_action(action):
			continue

		InputMap.action_erase_events(action)
		for event : InputEvent in _default_events[input]:
			InputMap.action_add_event(action, event)

	for input : Variant in ActionNames.keys():
		_rebuild_sub_actions(int(input))

	_bindings.clear()
	_reset_control_keys()


## Port of Input_GetState: HELD / PRESSED / RELEASED / NULL for one identifier.
func get_state(input : int) -> int:
	if _state_override.has(input):
		return int(_state_override[input])
	if not _sub_actions.has(input) or (_sub_actions[input] as Array).is_empty():
		return UtInputState.Null

	# Reference walk: for each binding held sets HELD, pressed overrides with PRESSED, released
	# overrides with RELEASED; later bindings overwrite whatever earlier ones decided.
	var result : int = UtInputState.Null
	for action : String in _sub_actions[input]:
		if Input.is_action_just_released(action):
			result = UtInputState.Released
		elif Input.is_action_just_pressed(action):
			result = UtInputState.Pressed
		elif Input.is_action_pressed(action):
			result = UtInputState.Held

	return result


## Port of Input_IsHeld (held or pressed in this frame).
func is_held(input : int) -> bool:
	var state : int = get_state(input)
	return state == UtInputState.Held or state == UtInputState.Pressed


func is_pressed(input : int) -> bool:
	return get_state(input) == UtInputState.Pressed


func is_released(input : int) -> bool:
	return get_state(input) == UtInputState.Released


## Port of Input_Bind(input, type, device, button) in scripts/Input_Bind: appends one device
## binding to an input. The reference keeps an ordered list per input; here the base InputMap
## event array mirrors it and a hidden single-event action tracks this binding's edge by itself.
func bind_input(input : int, type : int, device : int, button : int) -> bool:
	if not ActionNames.has(input) or not InputMap.has_action(ActionNames[input]):
		return false
	var action : String = ActionNames[input]

	var event : InputEvent = null
	match type:
		UtInputType.Keyboard:
			var key : InputEventKey = InputEventKey.new()
			key.keycode = button as Key
			key.device = device
			event = key
		UtInputType.Gamepad:
			var pad : InputEventJoypadButton = InputEventJoypadButton.new()
			pad.button_index = button as JoyButton
			pad.device = device
			event = pad
		UtInputType.Mouse:
			var mouse : InputEventMouseButton = InputEventMouseButton.new()
			mouse.button_index = button as MouseButton
			mouse.device = device
			event = mouse
		_:
			return false

	InputMap.action_add_event(action, event.duplicate())
	if not _sub_actions.has(input):
		_sub_actions[input] = [] as Array[String]

	(_sub_actions[input] as Array).append(_create_sub_action(action, event))
	_bindings.append({"input": input, "type": type, "device": device, "button": button})
	return true


## Port of Input_Unbind(input) in scripts/Input_Unbind: drops every device binding an input has.
## Returns false when the action did not exist, exactly like the reference's ds_map_exists check.
func unbind(input : int) -> bool:
	if not ActionNames.has(input) or not InputMap.has_action(ActionNames[input]):
		return false
	var action : String = ActionNames[input]

	var had_bindings : bool = InputMap.action_get_events(action).size() > 0
	if not had_bindings:
		for binding : Dictionary in _bindings:
			if int(binding["input"]) == input:
				had_bindings = true
				break
	InputMap.action_erase_events(action)
	_clear_sub_actions(input)
	for i : int in range(_bindings.size() - 1, -1, -1):
		if int(_bindings[i]["input"]) == input:
			_bindings.remove_at(i)
	return had_bindings


## Runtime bindings recorded for one input, in reference argument order.
## Each entry: {"type": int, "device": int, "button": int}.
func get_bindings(input : int) -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	for binding : Dictionary in _bindings:
		if int(binding["input"]) == input:
			result.append({"type": binding["type"], "device": binding["device"], "button": binding["button"]})

	return result


## All live bindings of an input (defaults plus runtime ones), in reference binding order.
## Each entry: {"type": int, "device": int, "button": int}.
func get_ordered_bindings(input : int) -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	if not ActionNames.has(input) or not InputMap.has_action(ActionNames[input]):
		return result

	var list : Array = _sub_actions.get(input, [])
	for sub : String in list:
		var events : Array[InputEvent] = InputMap.action_get_events(sub)
		if events.is_empty():
			continue

		var event : InputEvent = events[0]
		if event is InputEventKey:
			result.append({"type": UtInputType.Keyboard, "device": 0, "button": int((event as InputEventKey).keycode)})
		elif event is InputEventJoypadButton:
			var pad : InputEventJoypadButton = event as InputEventJoypadButton
			result.append({"type": UtInputType.Gamepad, "device": pad.device, "button": int(pad.button_index)})
		elif event is InputEventMouseButton:
			var mouse : InputEventMouseButton = event as InputEventMouseButton
			result.append({"type": UtInputType.Mouse, "device": mouse.device, "button": int(mouse.button_index)})

	return result


## Number of live device events for an input, including the project.godot defaults.
func get_binding_count(input : int) -> int:
	if ActionNames.has(input) and InputMap.has_action(ActionNames[input]):
		return InputMap.action_get_events(ActionNames[input]).size()
	return 0


## Port of Input_SetStateOverride, used by demo playback.
func set_state_override(input : int, state : int) -> void:
	_state_override[input] = state


func remove_state_override(input : int) -> void:
	_state_override.erase(input)


# ---------------------------------------------------------------------------------------
# Keyboard controls (Kristal config Controls / REBIND state)
# ---------------------------------------------------------------------------------------

## Default keyboard keys per control input in Kristal Input.resetBinds order (first = primary).
static func _default_keys_for(input : int) -> Array[int]:
	var keys : Array[int] = []
	match input:
		UtInput.Up:
			keys.append(KEY_UP)
		UtInput.Down:
			keys.append(KEY_DOWN)
		UtInput.Left:
			keys.append(KEY_LEFT)
		UtInput.Right:
			keys.append(KEY_RIGHT)
		UtInput.Confirm:
			keys.append(KEY_Z)
			keys.append(KEY_ENTER)
		UtInput.Cancel:
			keys.append(KEY_X)
			keys.append(KEY_SHIFT)
		UtInput.Menu:
			keys.append(KEY_C)
			keys.append(KEY_CTRL)
	return keys


## Default control snapshot keyed by Kristal input alias ("down".."menu").
static func default_control_keybinds() -> Dictionary:
	var result : Dictionary = {}
	for input : int in ControlOrder:
		result[String(ActionNames[input])] = _default_keys_for(input)
	return result


func _reset_control_keys() -> void:
	_control_keys.clear()
	for input : int in ControlOrder:
		_control_keys[input] = _default_keys_for(input)


## Ordered control inputs shown by the settings Controls screen (Kristal Input.order first 7).
func get_control_order() -> Array[int]:
	var result : Array[int] = []
	for input : int in ControlOrder:
		result.append(input)
	return result


func get_control_alias(input : int) -> String:
	return String(ActionNames.get(input, ""))


## Current keyboard keys of a control input (primary first). Returns a copy.
func get_control_keys(input : int) -> Array[int]:
	var result : Array[int] = []
	if not _control_keys.has(input):
		_control_keys[input] = _default_keys_for(input)
	var source : Array = _control_keys[input]
	for value : Variant in source:
		result.append(int(value))
	return result


## First (primary) key of a control input; KEY_NONE when none is assigned.
func get_control_primary_key(input : int) -> Key:
	var keys : Array[int] = get_control_keys(input)
	return keys[0] as Key if not keys.is_empty() else KEY_NONE


## Display label for a Godot Key code (e.g. "Z", "Enter", "Shift", "Ctrl", "Up").
static func key_label(keycode : int) -> String:
	match keycode:
		KEY_NONE:
			return LangService.translate("ui.key.unknown", "?")
		KEY_ENTER, KEY_KP_ENTER:
			return LangService.translate("ui.key.enter", "Enter")
		KEY_SHIFT:
			return LangService.translate("ui.key.shift", "Shift")
		KEY_CTRL:
			return LangService.translate("ui.key.ctrl", "Ctrl")
		KEY_ALT:
			return LangService.translate("ui.key.alt", "Alt")
		KEY_ESCAPE:
			return LangService.translate("ui.key.escape", "Escape")
		KEY_SPACE:
			return LangService.translate("ui.key.space", "Space")
		KEY_TAB:
			return LangService.translate("ui.key.tab", "Tab")
		KEY_BACKSPACE:
			return LangService.translate("ui.key.backspace", "Backspace")
		KEY_DELETE:
			return LangService.translate("ui.key.delete", "Delete")
		KEY_UP:
			return LangService.translate("ui.key.up", "Up")
		KEY_DOWN:
			return LangService.translate("ui.key.down", "Down")
		KEY_LEFT:
			return LangService.translate("ui.key.left", "Left")
		KEY_RIGHT:
			return LangService.translate("ui.key.right", "Right")
	var text : String = OS.get_keycode_string(keycode as Key)
	return text if not text.is_empty() else LangService.translate("ui.key.unknown", "?")


func get_control_key_label(input : int, index : int = 0) -> String:
	var keys : Array[int] = get_control_keys(input)
	if index < 0 or index >= keys.size():
		return LangService.translate("ui.key.unknown", "?")
	return key_label(keys[index])


## Serializes the current keyboard bindings as alias -> Array[int].
func get_control_snapshot() -> Dictionary:
	var result : Dictionary = {}
	for input : int in ControlOrder:
		result[String(ActionNames[input])] = get_control_keys(input)
	return result


## Applies a saved alias -> key array snapshot to the live actions. Invalid/missing entries are
## ignored; returns true when at least one control was updated.
func apply_control_snapshot(snapshot : Variant) -> bool:
	if not (snapshot is Dictionary):
		return false
	var source : Dictionary = snapshot
	var applied : bool = false
	for input : int in ControlOrder:
		var alias : String = String(ActionNames[input])
		if not source.has(alias):
			continue
		var parsed : Array[int] = _parse_key_array(source[alias])
		if parsed.is_empty():
			continue
		_control_keys[input] = parsed
		_apply_control_events(input)
		applied = true
	return applied


static func _parse_key_array(raw : Variant) -> Array[int]:
	var parsed : Array[int] = []
	if not (raw is Array):
		return parsed
	for value : Variant in raw:
		if value is int:
			var keycode : int = int(value)
			if keycode > 0:
				parsed.append(keycode)
		elif value is float:
			var number : float = float(value)
			if number > 0.0 and number <= 2147483647.0 and number == floor(number):
				parsed.append(int(number))
		elif value is String:
			var key_text : String = String(value).strip_edges()
			if not key_text.is_empty():
				var keycode : int = OS.find_keycode_from_string(key_text)
				if keycode > 0:
					parsed.append(keycode)
	return parsed


## Rebinds the primary key of a control (Kristal Input.setBind(alias, 1, key)): if the key is
## already bound elsewhere, the old primary key swaps into that slot so required controls keep a
## key. Returns true when the binding changed/was accepted.
func rebind_control_primary(input : int, keycode : int) -> bool:
	if not ActionNames.has(input) or keycode <= 0 or keycode == KEY_ESCAPE:
		return false
	var keys : Array[int] = get_control_keys(input)
	if keys.is_empty():
		keys = _default_keys_for(input)
		_control_keys[input] = keys
	var old_key : int = keys[0]
	if keycode == old_key:
		return true

	var affected : Array[int] = []
	var handled : bool = false
	for other : int in ControlOrder:
		var other_keys : Array[int] = get_control_keys(other)
		var slot : int = other_keys.find(keycode)
		if slot < 0:
			continue
		handled = true
		if other == input:
			keys[slot] = old_key
			keys[0] = keycode
		else:
			other_keys[slot] = old_key
			_control_keys[other] = other_keys
			affected.append(other)
			keys[0] = keycode
		break
	if not handled:
		keys[0] = keycode
	_control_keys[input] = keys
	_apply_control_events(input)
	for other : int in affected:
		_apply_control_events(other)
	return true


## Restores the default keyboard bindings and live action events.
func reset_control_keys() -> void:
	for input : int in ControlOrder:
		_control_keys[input] = _default_keys_for(input)
		var action : String = String(ActionNames[input])
		if not InputMap.has_action(action):
			continue
		var preserved : Array[InputEvent] = []
		for event : InputEvent in InputMap.action_get_events(action):
			if not (event is InputEventKey):
				preserved.append(event)
		InputMap.action_erase_events(action)
		for default_event : Variant in _default_events.get(input, []):
			if default_event is InputEvent:
				InputMap.action_add_event(action, (default_event as InputEvent).duplicate())
		for event : InputEvent in preserved:
			InputMap.action_add_event(action, event)
		_rebuild_sub_actions(input)
	_state_override.clear()


func _apply_control_events(input : int) -> void:
	var action : String = String(ActionNames.get(input, ""))
	if action.is_empty() or not InputMap.has_action(action):
		return
	var preserved : Array[InputEvent] = []
	for event : InputEvent in InputMap.action_get_events(action):
		if not (event is InputEventKey):
			preserved.append(event)
	InputMap.action_erase_events(action)
	for event : InputEvent in preserved:
		InputMap.action_add_event(action, event)
	for keycode : int in get_control_keys(input):
		var key_event : InputEventKey = InputEventKey.new()
		key_event.keycode = keycode as Key
		key_event.device = -1
		InputMap.action_add_event(action, key_event)
	_rebuild_sub_actions(input)


func _rebuild_sub_actions(input : int) -> void:
	_clear_sub_actions(input)
	if not ActionNames.has(input) or not InputMap.has_action(ActionNames[input]):
		return
	var action : String = ActionNames[input]

	var list : Array[String] = []
	for event : InputEvent in _order_events(input, InputMap.action_get_events(action)):
		list.append(_create_sub_action(action, event))
	_sub_actions[input] = list


func _create_sub_action(action : String, event : InputEvent) -> String:
	var action_name : String = "__ut_%d_%s_%d" % [_serial, action, _sub_counter]
	_sub_counter += 1
	if InputMap.has_action(action_name):
		InputMap.erase_action(action_name)
	InputMap.add_action(action_name)
	InputMap.action_add_event(action_name, event.duplicate())
	return action_name


func _clear_sub_actions(input : int) -> void:
	if not _sub_actions.has(input):
		return

	var list : Array = _sub_actions[input]
	for action_name : String in list:
		if InputMap.has_action(action_name):
			InputMap.erase_action(action_name)

	list.clear()


static func _order_events(input : int, events : Array[InputEvent]) -> Array[InputEvent]:
	var ordered : Array[InputEvent] = []
	if ReferenceKeyOrder.has(input):
		var keys : Array = ReferenceKeyOrder[input]
		for key : Key in keys:
			for event : InputEvent in events:
				var keyboard : InputEventKey = event as InputEventKey
				if keyboard != null and (keyboard.keycode == key or keyboard.physical_keycode == key) \
						and not ordered.has(event):
					ordered.append(event)

	for event : InputEvent in events:
		if not ordered.has(event):
			ordered.append(event)

	return ordered
