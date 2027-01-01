class_name BattleUi
extends Node2D
## Deltarune battle UI shell (phase 2), ported from Kristal's battleui.lua, actionbox.lua and the
## other ui/ battle components.
##
## Owns the battle background, darkener, Tension bar, action strip/arena, per-member action boxes
## and buttons, the menu drawing layer and the encounter textbox. The shell is driven by a
## [BattleUiModel] read from the existing battle state machine; phase 3 replaces the legacy menu
## interaction with the full DR action queue.

## Owning battle (assigned before add_child by Battle._ready).
var battle : Battle = null

## Presentation model shared by the action boxes and menu layer.
var model : BattleUiModel = null

var background : DrBattleBackground = null
var darkener : DrBattleDarkener = null
var tension_bar : DrBattleTensionBar = null
var menu_layer : DrBattleMenuLayer = null
var encounter_text : DrBattleEncounterText = null
var action_boxes : Array[DrBattleActionBox] = []

## Reference shown flag (true between transition_in and transition_out).
var shown : bool = false
var animate_out : bool = false
var animation_timer : float = 0.0
var animation_done : bool = true
var animation_y : float = 0.0
var animation_y_lag : float = 0.0

## Disable automatic processing (tests may drive step()/transition methods directly).
var auto_update : bool = true

var _box_roster_key : String = ""
var _encounter_markup : String = ""
var _encounter_meta : Dictionary = {}


func _ready() -> void:
	# -(DEPTH_BATTLE.UI): above enemies (200), below fader (400) and the board (600).
	z_index = 300
	position = Vector2(0.0, DrBattleUiTheme.UI_HIDDEN_Y)

	if battle == null:
		battle = get_parent() as Battle

	model = BattleUiModel.new(battle)

	# Background, darkener and Tension bar live on the battle (siblings of the UI) so they are not
	# translated by the BattleUI slide and keep their screen-space y positions.
	var host : Node = battle if battle != null else self

	background = DrBattleBackground.new()
	background.name = "Background"
	host.add_child(background)
	if battle != null:
		battle.background = background

	darkener = DrBattleDarkener.new()
	darkener.name = "Darkener"
	darkener.darken = false
	darkener.auto_remove = false
	host.add_child(darkener)
	if battle != null:
		battle.darkener = darkener

	tension_bar = DrBattleTensionBar.new()
	tension_bar.name = "TensionBar"
	tension_bar.battle = battle
	host.add_child(tension_bar)
	if battle != null:
		battle.tension_bar = tension_bar

	_sync_action_boxes(true)

	menu_layer = DrBattleMenuLayer.new()
	menu_layer.name = "MenuLayer"
	menu_layer.model = model
	add_child(menu_layer)

	encounter_text = DrBattleEncounterText.new()
	encounter_text.name = "EncounterText"
	# Screen-space text layer above the UI/board (Kristal BATTLE_LAYERS["text"]); it must stay at
	# y=378 while BattleUi slides out for enemy dialogue / results.
	encounter_text.z_index = 700
	host.add_child(encounter_text)
	if battle != null:
		battle.encounter_text = encounter_text

	_refresh_model()
	queue_redraw()


func _exit_tree() -> void:
	# When the BattleUi is removed independently (tests/preview), its sibling visuals should go
	# with it. During a normal battle teardown Battle frees the whole subtree.
	for node_value : Variant in [background, darkener, tension_bar, encounter_text]:
		# The background/darkener may already have queue_freed themselves (e.g. after the battle
		# exit fade_out); never insert a stale freed instance into a typed Node loop/array.
		if not is_instance_valid(node_value):
			continue
		if not (node_value is Node):
			continue
		var node : Node = node_value as Node
		if battle != null:
			if battle.background == node:
				battle.background = null
			if battle.darkener == node:
				battle.darkener = null
			if battle.tension_bar == node:
				battle.tension_bar = null
			if battle.encounter_text == node:
				battle.encounter_text = null
		if node.get_parent() != null:
			node.queue_free()


func _process(delta : float) -> void:
	if not auto_update or delta <= 0.0:
		return
	step(delta)


## Advances model refresh, slide animation, action boxes and encounter text.
func step(delta : float) -> void:
	_refresh_model()
	_step_transition(delta)
	var previous_encounter_markup : String = _encounter_markup
	_update_encounter_text()
	var encounter_markup_changed : bool = _encounter_markup != previous_encounter_markup
	if encounter_text != null and is_instance_valid(encounter_text):
		encounter_text.step(delta)
		# The same Confirm edge that dismissed the final action message and opened Result must
		# not immediately complete the freshly started "You WON!" typewriter on that same frame.
		if not encounter_markup_changed:
			_step_result_transition()


## True while the Result UI still needs to finish (still shown, or its slide-out is running).
## Battle uses this to avoid ending the fight before the result transition completes.
func is_result_exit_pending() -> bool:
	return shown or not animation_done


## Hides the battle UI on the Result screen: first Confirm completes the typewriter reveal, the
## next Confirm (when no longer typing) slides the UI out. The hidden legacy Battle dialog typer
## is never allowed to require an extra Confirm to finish the battle.
func _step_result_transition() -> void:
	if battle == null or encounter_text == null or not shown:
		return
	if battle.state != BattleState.Result:
		return
	var boot : GameBootstrap = GameBootstrap.instance
	if boot == null or boot.input == null:
		return
	if not boot.input.is_pressed(UtInput.Confirm):
		return
	if encounter_text.is_typing():
		encounter_text.finish_typing()
		return
	transition_out()


func _refresh_model() -> void:
	if model == null:
		return
	model.refresh()
	_sync_action_boxes(false)
	for box : DrBattleActionBox in action_boxes:
		box.update_from_model(model, shown and model.allow_party_selection)
	if menu_layer != null:
		menu_layer.model = model


## Rebinds action boxes to the current party roster.
func _sync_action_boxes(force : bool) -> void:
	if model == null:
		return
	var count : int = model.party.size()
	var ids : PackedStringArray = PackedStringArray()
	for member : BattlePartyMember in model.party:
		ids.append(member.actor_id if member != null else "")
	var key : String = "%s|%d" % [",".join(ids), count]
	if not force and key == _box_roster_key and action_boxes.size() == count:
		return
	_box_roster_key = key
	for box : DrBattleActionBox in action_boxes:
		if is_instance_valid(box):
			if box.get_parent() == self:
				remove_child(box)
			box.queue_free()
	action_boxes.clear()

	for i : int in range(count):
		var member : BattlePartyMember = model.party_member(i)
		var box : DrBattleActionBox = DrBattleActionBox.new()
		box.name = "ActionBox%d" % (i + 1)
		box.setup(model, member, i, count)
		add_child(box)
		action_boxes.append(box)


# ---------------------------------------------------------------------------------------
# Transition (Kristal BattleUI:transitionIn / update / getTransitionBounds)
# ---------------------------------------------------------------------------------------

func transition_in() -> void:
	if shown:
		return
	animate_out = false
	animation_timer = 0.0
	animation_done = false
	shown = true
	if tension_bar != null and is_instance_valid(tension_bar):
		tension_bar.show_bar()


func transition_out() -> void:
	if not shown:
		return
	animate_out = true
	animation_timer = 0.0
	animation_done = false
	animation_y_lag = position.y
	shown = false
	if tension_bar != null and is_instance_valid(tension_bar):
		tension_bar.hide_bar()


## Kristal BattleUI:getTransitionBounds(): returns [lower, upper].
func get_transition_bounds() -> Array[float]:
	return [DrBattleUiTheme.UI_HIDDEN_Y, DrBattleUiTheme.UI_SHOWN_Y]


func _step_transition(delta : float) -> void:
	if animation_done:
		return
	var dt_mult : float = delta * OverworldRules.ReferenceHz
	animation_timer += dt_mult

	var max_time : float = float(DrBattleUiTheme.TRANSITION_OUT_FRAMES) if animate_out \
		else float(DrBattleUiTheme.TRANSITION_IN_FRAMES)
	if animation_timer > max_time + 1.0:
		animation_done = true
		animation_timer = max_time + 1.0

	var bounds : Array[float] = get_transition_bounds()
	var lower : float = bounds[0]
	var upper : float = bounds[1]
	var target : float = lower - upper

	if not animate_out:
		if animation_y < target:
			if target - animation_y < 40.0:
				animation_y += ceilf((target - animation_y) / 2.5) * dt_mult
			else:
				animation_y += 30.0 * dt_mult
		else:
			animation_y = target
	else:
		animation_y_lag = move_toward(animation_y_lag, position.y, 30.0 * dt_mult)
		if animation_y > 0.0:
			if floorf((target - animation_y) / 5.0) > 15.0:
				animation_y -= floorf((target - animation_y) / 2.5) * dt_mult
			else:
				animation_y -= 30.0 * dt_mult
		else:
			animation_y = 0.0
		if animation_y < 0.0:
			animation_y = 0.0

	position.y = lower - animation_y

	for box : DrBattleActionBox in action_boxes:
		if box == null:
			continue
		if not animate_out:
			box.data_offset = animation_y - target
		else:
			box.data_offset = position.y - animation_y_lag


func is_animating_out() -> bool:
	return shown == false and not animation_done and animate_out


func action_box(index : int) -> DrBattleActionBox:
	if index < 0 or index >= action_boxes.size():
		return null
	return action_boxes[index]


# ---------------------------------------------------------------------------------------
# Encounter textbox
# ---------------------------------------------------------------------------------------

func _update_encounter_text() -> void:
	if encounter_text == null:
		return
	var markup : String = ""
	var meta : Dictionary = {}
	if battle != null:
		var flow : DrBattleFlow = battle.dr_flow
		if flow != null and flow.enabled and flow.owns_menu():
			# P3 DR flow owns the bottom textbox: action-select shows the encounter dialog,
			# BUSY shows action messages, submenus/attack timing clear it.
			if flow.should_show_encounter_text():
				markup = battle.get_dialog()
				meta = battle.get_dialog_meta(0)
		elif battle.state == BattleState.Menu:
			# Legacy buttons strip: target/enemy lists, action lists and fight aiming are drawn
			# by the menu layer / action strip instead.
			if battle.menu == BattleMenu.ButtonSlot:
				markup = battle.get_dialog()
				meta = battle.get_dialog_meta(0)
		else:
			markup = battle.get_dialog()
			meta = battle.get_dialog_meta(0)
	if markup != _encounter_markup:
		_encounter_markup = markup
		_encounter_meta = meta.duplicate(true)
		# Configure the speaker before set_markup so the face column width is known on layout.
		encounter_text.set_speaker(meta)
		var instant : bool = battle != null and battle.encounter_text_instant
		encounter_text.set_markup(markup, false, instant)
	elif meta != _encounter_meta:
		_encounter_meta = meta.duplicate(true)
		encounter_text.set_speaker(meta)


# ---------------------------------------------------------------------------------------
# Drawing (BattleUI:draw / drawActionArena / drawActionStrip)
# ---------------------------------------------------------------------------------------

func _draw() -> void:
	# Arena first, then the action strip (same order as Kristal BattleUI:draw).
	DrBattleUiDraw.rect(self, DrBattleUiTheme.ACTION_ARENA_LINE_RECT, BattlePalette.ACTION_STRIP)
	DrBattleUiDraw.rect(self, DrBattleUiTheme.ACTION_ARENA_FILL_RECT, BattlePalette.ACTION_FILL)
	DrBattleUiDraw.rect(self, DrBattleUiTheme.ACTION_STRIP_LINE_RECT, BattlePalette.ACTION_STRIP)
	DrBattleUiDraw.rect(self, DrBattleUiTheme.ACTION_STRIP_FILL_RECT, BattlePalette.ACTION_FILL)
