class_name DrBattleTensionBar
extends Node2D
## Deltarune Tension / TP bar, ported from Kristal's tensionbar.lua.
##
## The bar shows internal Tension 0..100 as 0..250 (0..100%) and slides in from x=-25 to x=38 on
## the left edge of the screen. Drawing covers the outline, dark background, animated fill (with
## the white catch-up flash and decrease color), preview segment, TP label and value / MAX text.

var battle : Battle = null

## Read values from [member battle] each step when true; otherwise the fields below are used.
var use_battle_values : bool = true
var tension_internal : float = 0.0
var max_tension_internal : float = 100.0
var reduced_tension : bool = false
var preview_internal : float = 0.0

var init_x : float = DrBattleUiTheme.TENSION_INIT_X

## Reference shown flag.
var shown : bool = false
var animating_in : bool = false
var animation_timer : float = 0.0

## Reference apparent/current display values in 0..250 units.
var apparent : float = 0.0
var current : float = 0.0
var change : float = 0.0
var changetimer : float = 15.0

var tension_preview : float = 0.0
var tension_preview_timer : float = 0.0

var maxed : bool = false
var flash_alpha : float = 0.0

## Disable automatic processing (tests call step() or show_bar() manually).
var auto_update : bool = true

var _tp_bar_fill : Texture2D = null
var _tp_bar_outline : Texture2D = null
var _tp_text : Texture2D = null
var _font : Font = null


func _ready() -> void:
	z_index = 350
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	position = Vector2(init_x, DrBattleUiTheme.TENSION_Y)
	_tp_bar_fill = DrBattleAssets.battle_texture(
		"tp_bar_fill_old" if DrBattleUiTheme.OLD_TENSION_BAR else "tp_bar_fill")
	_tp_bar_outline = DrBattleAssets.battle_texture(
		"tp_bar_outline_old" if DrBattleUiTheme.OLD_TENSION_BAR else "tp_bar_outline")
	_tp_text = DrBattleAssets.battle_texture("tp_text")
	_font = DrBattleAssets.font(&"main")
	refresh_from_battle()


func _process(delta : float) -> void:
	if auto_update and delta > 0.0:
		step(delta)


## Copies the battle's current Tension values (no-op when values are driven directly).
func refresh_from_battle() -> void:
	if not use_battle_values or battle == null or not is_instance_valid(battle):
		return
	tension_internal = battle.get_tension()
	max_tension_internal = battle.get_max_tension()
	reduced_tension = battle.has_reduced_tension()
	preview_internal = battle.get_tension_preview()
	tension_preview = preview_internal


## Starts the slide-in animation from x=-25 (Kristal TensionBar:show).
func show_bar() -> void:
	if shown:
		return
	position = Vector2(init_x, DrBattleUiTheme.TENSION_Y)
	shown = true
	animating_in = true
	animation_timer = 0.0
	queue_redraw()


## Hides the bar; it slides back out to the left edge.
func hide_bar() -> void:
	if not shown and not animating_in:
		return
	if shown:
		animating_in = false
		shown = false


## Reference setTensionPreview(amount).
func set_preview(amount : float) -> void:
	tension_preview = amount


## Triggers the optional flash effect.
func flash() -> void:
	flash_alpha = 1.0
	queue_redraw()


## Advances slide, tension smoothing and preview timers. [param delta] is in seconds.
func step(delta : float) -> void:
	refresh_from_battle()
	var dt_mult : float = delta * OverworldRules.ReferenceHz

	# Slide in from x=-25 to x=38 over 12 reference ticks with Ease.outCubic.
	if animating_in:
		animation_timer += dt_mult
		if animation_timer >= float(DrBattleUiTheme.TENSION_SLIDE_FRAMES):
			animation_timer = float(DrBattleUiTheme.TENSION_SLIDE_FRAMES)
			animating_in = false
		position.x = Easing.tween_float(init_x, DrBattleUiTheme.TENSION_SHOWN_X,
			animation_timer / float(DrBattleUiTheme.TENSION_SLIDE_FRAMES),
			AnimTween.Cubic, AnimEase.Out)
	elif not shown:
		# Slide-out: Kristal uses a leftward physics impulse; movement to the hidden x is
		# equivalent for the visual result.
		if position.x > init_x:
			position.x = move_toward(position.x, init_x, 10.0 * dt_mult)
		position.y = DrBattleUiTheme.TENSION_Y

	if flash_alpha > 0.0:
		flash_alpha = move_toward(flash_alpha, 0.0, 0.15 * dt_mult)

	process_tension(dt_mult)
	queue_redraw()


func process_tension(dt_mult : float) -> void:
	var target : float = get_tension_250()
	if absf(apparent - target) < 20.0:
		apparent = target
	if apparent < target:
		apparent = minf(apparent + 20.0 * dt_mult, target)
	if apparent > target:
		apparent = maxf(apparent - 20.0 * dt_mult, target)

	if not is_equal_approx(apparent, current):
		changetimer += 1.0 * dt_mult
		if changetimer > 15.0:
			var diff : float = apparent - current
			if diff > 0.0:
				current += 2.0 * dt_mult
				if diff > 10.0:
					current += 2.0 * dt_mult
				if diff > 25.0:
					current += 3.0 * dt_mult
				if diff > 50.0:
					current += 4.0 * dt_mult
				if diff > 100.0:
					current += 5.0 * dt_mult
				if current > apparent:
					current = apparent
			elif diff < 0.0:
				current -= 2.0 * dt_mult
				if diff < -10.0:
					current -= 2.0 * dt_mult
				if diff < -25.0:
					current -= 3.0 * dt_mult
				if diff < -50.0:
					current -= 4.0 * dt_mult
				if diff < -100.0:
					current -= 5.0 * dt_mult
				if current < apparent:
					current = apparent
			if absf(apparent - current) < 3.0:
				current = apparent

	if tension_preview > 0.0:
		tension_preview_timer += dt_mult
	else:
		tension_preview_timer = 0.0
	maxed = get_display_tension() >= 100


static func ease_out_cubic(t : float, b : float, c : float, d : float) -> float:
	if d <= 0.0:
		return b + c
	return Easing.tween_float(b, b + c, t / d, AnimTween.Cubic, AnimEase.Out)


func get_percentage_for(variable : float) -> float:
	return variable / maxf(max_tension_internal, 0.0001)


func get_percentage_for_250(variable : float) -> float:
	return variable / 250.0


func get_tension_250() -> float:
	return get_percentage_for(tension_internal) * 250.0


## Displayed TP number (0..100) derived from the apparent 0..250 value.
func get_display_tension() -> int:
	return maxi(0, int(floor(get_percentage_for_250(apparent) * 100.0)))


func get_fill_color() -> Color:
	return BattlePalette.tension_fill(reduced_tension)


func get_fill_max_color() -> Color:
	return BattlePalette.tension_max_color(reduced_tension)


func get_fill_decrease_color() -> Color:
	return BattlePalette.tension_decrease(reduced_tension)


func get_back_color() -> Color:
	return BattlePalette.tension_back(reduced_tension)


func _draw() -> void:
	refresh_from_battle()

	# Outline at (0, 0).
	if _tp_bar_outline != null:
		draw_texture(_tp_bar_outline, Vector2.ZERO)

	draw_back()
	draw_fill()
	draw_text()

	if flash_alpha > 0.0:
		# Simplified TensionBarGlow: a soft white overlay over the bar and its text area.
		draw_rect(Rect2(0.0, 30.0, 25.0, 166.0), Color(1.0, 1.0, 1.0, 0.35 * flash_alpha), true)


func _draw_region_from_y(texture : Texture2D, y : float, color : Color) -> void:
	if texture == null:
		return
	var texture_height : float = texture.get_size().y
	var clamped_y : float = clampf(y, 0.0, texture_height)
	var h : float = texture_height - clamped_y
	if h <= 0.0:
		return
	draw_texture_rect_region(texture, Rect2(0.0, clamped_y, 25.0, h),
		Rect2(0.0, clamped_y, 25.0, h), color)


func _draw_region_from_top(texture : Texture2D, height : float, color : Color) -> void:
	if texture == null:
		return
	var texture_height : float = texture.get_size().y
	var h : float = clampf(height, 0.0, texture_height)
	if h <= 0.0:
		return
	draw_texture_rect_region(texture, Rect2(0.0, 0.0, 25.0, h), Rect2(0.0, 0.0, 25.0, h), color)


func draw_back() -> void:
	var height : float = 196.0 - get_percentage_for_250(current) * 196.0 + 1.0
	_draw_region_from_top(_tp_bar_fill, height, get_back_color())


func draw_fill() -> void:
	var tension_fill : Color = get_fill_color()
	var tension_max : Color = get_fill_max_color()
	var tension_decrease : Color = get_fill_decrease_color()

	var preview_ratio : float = get_percentage_for(preview_internal)

	if apparent < current:
		var y : float = clampf(196.0 - get_percentage_for_250(current) * 196.0 + 1.0, 0.0, 196.0)
		_draw_region_from_y(_tp_bar_fill, y, tension_decrease)
		var y2 : float = clampf(196.0 - get_percentage_for_250(apparent) * 196.0 + 1.0 + preview_ratio * 196.0, 0.0, 196.0)
		_draw_region_from_y(_tp_bar_fill, y2, tension_fill)
	elif apparent > current:
		var y : float = clampf(196.0 - get_percentage_for_250(apparent) * 196.0 + 1.0, 0.0, 196.0)
		_draw_region_from_y(_tp_bar_fill, y, Color.WHITE)
		var fill_color : Color = tension_max if maxed else tension_fill
		var y2 : float = clampf(196.0 - get_percentage_for_250(current) * 196.0 + 1.0 + preview_ratio * 196.0, 0.0, 196.0)
		_draw_region_from_y(_tp_bar_fill, y2, fill_color)
	else:
		var fill_color2 : Color = tension_max if maxed else tension_fill
		var y3 : float = clampf(196.0 - get_percentage_for_250(current) * 196.0 + 1.0 + preview_ratio * 196.0, 0.0, 196.0)
		_draw_region_from_y(_tp_bar_fill, y3, fill_color2)

	if preview_internal > 0.0:
		# Pulsing preview segment marking the TP that will be consumed from the current fill
		# (the fill itself is already shortened by preview_ratio in the y2/y3 formulas above).
		var blink_alpha : float = absf(sin(tension_preview_timer / 8.0) * 0.5) + 0.2
		var fill_top : float = 196.0 - get_percentage_for_250(current) * 196.0
		var preview_height : float = clampf(preview_ratio * 196.0, 0.0, 196.0)
		var preview_top : float = clampf(fill_top, 0.0, 196.0)
		var preview_bottom : float = clampf(fill_top + preview_height, 0.0, 196.0)
		if preview_bottom > preview_top:
			var h : float = preview_bottom - preview_top
			draw_texture_rect_region(_tp_bar_fill, Rect2(0.0, preview_top, 25.0, h),
				Rect2(0.0, preview_top, 25.0, h), Color(0.25, 0.25, 0.25, 0.7))
			draw_texture_rect_region(_tp_bar_fill, Rect2(0.0, preview_top, 25.0, h),
				Rect2(0.0, preview_top, 25.0, h), Color(1.0, 1.0, 1.0, blink_alpha))

	if apparent > 20.0 and apparent < 250.0:
		var y_line : float = clampf(196.0 - get_percentage_for_250(current) * 196.0 + 1.0, 0.0, 196.0)
		var line_h : float = minf(3.0, 196.0 - y_line)
		if line_h > 0.0:
			draw_texture_rect_region(_tp_bar_fill, Rect2(0.0, y_line, 25.0, line_h),
				Rect2(0.0, y_line, 25.0, line_h), Color.WHITE)


func draw_text() -> void:
	if _tp_text != null:
		draw_texture(_tp_text, DrBattleUiTheme.TENSION_TP_TEXT_POSITION)
	if _font == null:
		return

	var tamt : int = int(floor(get_percentage_for_250(apparent) * 100.0))
	maxed = tamt >= 100
	# Keep the reference's MAX threshold but clamp the displayed non-max value at 99.
	if tamt < 0:
		tamt = 0
	if not maxed:
		DrBattleUiDraw.text(self, _font, DrBattleUiTheme.TENSION_VALUE_POSITION, str(tamt),
			Color.WHITE, DrBattleUiTheme.FONT_MAIN_SIZE)
		DrBattleUiDraw.text(self, _font, DrBattleUiTheme.TENSION_PERCENT_POSITION, "%",
			Color.WHITE, DrBattleUiTheme.FONT_MAIN_SIZE)
	else:
		var color : Color = BattlePalette.tension_max_text(reduced_tension)
		var letters : Array[String] = ["M", "A", "X"]
		for i : int in range(3):
			DrBattleUiDraw.text(self, _font, DrBattleUiTheme.TENSION_MAX_TEXT_POSITIONS[i], letters[i],
				color, DrBattleUiTheme.FONT_MAIN_SIZE)
