extends SceneTree
## Headless acceptance checks for the static [Easing] library and its UI integration points.
##
## Run: godot --headless --path . --script res://tools/verify_easing.gd

var _failures : Array[String] = []
var _checks : int = 0


func _initialize() -> void:
	_run()


func _run() -> void:
	_check_functions()
	_check_apply_bridge()
	_check_tween_helpers()
	_check_ui_integration()

	if _failures.is_empty():
		print("[verify_easing] OK (%d checks)" % _checks)
		quit(0)
		return
	for failure : String in _failures:
		printerr("[verify_easing] FAIL: " + failure)
	print("[verify_easing] %d of %d checks failed" % [_failures.size(), _checks])
	quit(1)


func _check(condition : bool, message : String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _approx(actual : float, expected : float, tolerance : float = 0.0001) -> bool:
	return absf(actual - expected) <= tolerance


func _check_endpoints(name : String, at_zero : float, at_one : float) -> void:
	_check(_approx(at_zero, 0.0), "%s(0) should be 0 (got %.6f)" % [name, at_zero])
	_check(_approx(at_one, 1.0), "%s(1) should be 1 (got %.6f)" % [name, at_one])


func _check_midpoints(name : String, at_half : float) -> void:
	_check(_approx(at_half, 0.5), "%s(0.5) should be 0.5 (got %.6f)" % [name, at_half])


func _check_functions() -> void:
	_check(_approx(Easing.linear(0.25), 0.25), "linear(0.25) should be 0.25")
	_check(_approx(Easing.linear(-1.0), 0.0) and _approx(Easing.linear(2.0), 1.0),
		"linear should clamp out-of-range progress")
	_check(_approx(Easing.clamp_progress(NAN), 0.0), "NaN progress should clamp to 0")

	# Endpoint checks for the full curve family.
	_check_endpoints("sine_in", Easing.sine_in(0.0), Easing.sine_in(1.0))
	_check_endpoints("sine_out", Easing.sine_out(0.0), Easing.sine_out(1.0))
	_check_endpoints("sine_in_out", Easing.sine_in_out(0.0), Easing.sine_in_out(1.0))
	_check_endpoints("quad_in", Easing.quad_in(0.0), Easing.quad_in(1.0))
	_check_endpoints("quad_out", Easing.quad_out(0.0), Easing.quad_out(1.0))
	_check_endpoints("quad_in_out", Easing.quad_in_out(0.0), Easing.quad_in_out(1.0))
	_check_endpoints("cubic_in", Easing.cubic_in(0.0), Easing.cubic_in(1.0))
	_check_endpoints("cubic_out", Easing.cubic_out(0.0), Easing.cubic_out(1.0))
	_check_endpoints("cubic_in_out", Easing.cubic_in_out(0.0), Easing.cubic_in_out(1.0))
	_check_endpoints("quart_in", Easing.quart_in(0.0), Easing.quart_in(1.0))
	_check_endpoints("quart_out", Easing.quart_out(0.0), Easing.quart_out(1.0))
	_check_endpoints("quart_in_out", Easing.quart_in_out(0.0), Easing.quart_in_out(1.0))
	_check_endpoints("quint_in", Easing.quint_in(0.0), Easing.quint_in(1.0))
	_check_endpoints("quint_out", Easing.quint_out(0.0), Easing.quint_out(1.0))
	_check_endpoints("quint_in_out", Easing.quint_in_out(0.0), Easing.quint_in_out(1.0))
	_check_endpoints("expo_in", Easing.expo_in(0.0), Easing.expo_in(1.0))
	_check_endpoints("expo_out", Easing.expo_out(0.0), Easing.expo_out(1.0))
	_check_endpoints("expo_in_out", Easing.expo_in_out(0.0), Easing.expo_in_out(1.0))
	_check_endpoints("circ_in", Easing.circ_in(0.0), Easing.circ_in(1.0))
	_check_endpoints("circ_out", Easing.circ_out(0.0), Easing.circ_out(1.0))
	_check_endpoints("circ_in_out", Easing.circ_in_out(0.0), Easing.circ_in_out(1.0))
	_check_endpoints("back_in", Easing.back_in(0.0), Easing.back_in(1.0))
	_check_endpoints("back_out", Easing.back_out(0.0), Easing.back_out(1.0))
	_check_endpoints("back_in_out", Easing.back_in_out(0.0), Easing.back_in_out(1.0))
	_check_endpoints("elastic_in", Easing.elastic_in(0.0), Easing.elastic_in(1.0))
	_check_endpoints("elastic_out", Easing.elastic_out(0.0), Easing.elastic_out(1.0))
	_check_endpoints("elastic_in_out", Easing.elastic_in_out(0.0), Easing.elastic_in_out(1.0))
	_check_endpoints("bounce_in", Easing.bounce_in(0.0), Easing.bounce_in(1.0))
	_check_endpoints("bounce_out", Easing.bounce_out(0.0), Easing.bounce_out(1.0))
	_check_endpoints("bounce_in_out", Easing.bounce_in_out(0.0), Easing.bounce_in_out(1.0))

	# Midpoint / key-value identities.
	_check_midpoints("sine_in_out", Easing.sine_in_out(0.5))
	_check_midpoints("quad_in_out", Easing.quad_in_out(0.5))
	_check_midpoints("cubic_in_out", Easing.cubic_in_out(0.5))
	_check_midpoints("quart_in_out", Easing.quart_in_out(0.5))
	_check_midpoints("quint_in_out", Easing.quint_in_out(0.5))
	_check_midpoints("expo_in_out", Easing.expo_in_out(0.5))
	_check_midpoints("circ_in_out", Easing.circ_in_out(0.5))
	_check_midpoints("back_in_out", Easing.back_in_out(0.5))
	_check_midpoints("elastic_in_out", Easing.elastic_in_out(0.5))
	_check_midpoints("bounce_in_out", Easing.bounce_in_out(0.5))
	_check(_approx(Easing.quad_in(0.5), 0.25), "quad_in(0.5) should be 0.25")
	_check(_approx(Easing.quad_out(0.5), 0.75), "quad_out(0.5) should be 0.75")
	_check(_approx(Easing.cubic_in(0.5), 0.125), "cubic_in(0.5) should be 0.125")
	_check(_approx(Easing.cubic_out(0.5), 0.875), "cubic_out(0.5) should be 0.875")
	_check(_approx(Easing.quart_out(0.5), 0.9375), "quart_out(0.5) should be 0.9375")
	_check(_approx(Easing.quint_in(0.5), 0.03125), "quint_in(0.5) should be 0.03125")
	_check(_approx(Easing.expo_in(0.5), 0.03125), "expo_in(0.5) should be 0.03125")
	_check(_approx(Easing.circ_in(0.5), 1.0 - sqrt(0.75)), "circ_in(0.5) formula mismatch")
	_check(_approx(Easing.bounce_out(0.5), 0.765625), "bounce_out(0.5) should be 0.765625")
	_check(Easing.back_out(0.5) > 1.0, "back_out should overshoot above 1 at the midpoint")
	_check(Easing.back_in(0.5) < 0.0, "back_in should dip below 0 at the midpoint")
	_check(Easing.elastic_out(0.5) > 1.0 or Easing.elastic_out(0.5) < 1.0,
		"elastic_out should have an elastic oscillation at the midpoint")
	_check(Easing.back_out(0.5, 2.5) > Easing.back_out(0.5),
		"back_out should honour a larger custom overshoot argument")
	_check(not _approx(Easing.elastic_out(0.25, 2.0, 0.5), Easing.elastic_out(0.25)),
		"elastic_out should honour custom amplitude/period arguments")

	# Descriptive aliases.
	_check(_approx(Easing.ease_out_cubic(0.5), Easing.cubic_out(0.5))
		and _approx(Easing.ease_in_out_sine(0.25), Easing.sine_in_out(0.25))
		and _approx(Easing.ease_in_quad(0.5), Easing.quad_in(0.5))
		and _approx(Easing.ease_out_bounce(0.5), Easing.bounce_out(0.5))
		and _approx(Easing.ease_out_elastic(0.5), Easing.elastic_out(0.5))
		and _approx(Easing.ease_in_back(0.5), Easing.back_in(0.5)),
		"descriptive ease_* aliases should delegate to the canonical curves")
	_check(_approx(Easing.smoothstep(0.5), 0.5) and _approx(Easing.smoothstep(0.0), 0.0)
		and _approx(Easing.smoothstep(1.0), 1.0), "smoothstep endpoints/midpoint mismatch")
	_check(_approx(Easing.smootherstep(0.5), 0.5) and _approx(Easing.smootherstep(0.25),
		0.25 * 0.25 * 0.25 * (0.25 * (0.25 * 6.0 - 15.0) + 10.0)),
		"smootherstep formula mismatch")


func _check_apply_bridge() -> void:
	var kinds : Array[int] = [
		AnimTween.Linear, AnimTween.Sine, AnimTween.Quad, AnimTween.Cubic,
		AnimTween.Quart, AnimTween.Quint, AnimTween.Expo, AnimTween.Circ,
		AnimTween.Back, AnimTween.Elastic, AnimTween.Bounce,
	]
	var directions : Array[int] = [AnimEase.In, AnimEase.Out, AnimEase.InOut]
	for kind : int in kinds:
		for direction : int in directions:
			var at_zero : float = Easing.apply(kind, direction, 0.0)
			var at_one : float = Easing.apply(kind, direction, 1.0)
			_check(_approx(at_zero, 0.0), "apply(%d,%d,0) should be 0 (got %.6f)"
				% [kind, direction, at_zero])
			_check(_approx(at_one, 1.0), "apply(%d,%d,1) should be 1 (got %.6f)"
				% [kind, direction, at_one])
	_check(_approx(Easing.apply(AnimTween.Cubic, AnimEase.Out, 0.5), 0.875),
		"apply Cubic/Out should match cubic_out")
	_check(_approx(Easing.apply(AnimTween.Cubic, AnimEase.InOut, 0.25),
		Easing.cubic_in_out(0.25)), "apply Cubic/InOut mismatch")
	_check(_approx(Easing.apply(AnimTween.Quad, AnimEase.In, 0.5), 0.25),
		"apply Quad/In should match quad_in")
	_check(_approx(Easing.apply(AnimTween.Back, AnimEase.Out, 0.5, 2.5),
		Easing.back_out(0.5, 2.5)), "apply Back overshoot arg0 mismatch")
	_check(_approx(Easing.apply(AnimTween.Elastic, AnimEase.Out, 0.5, 2.0, 0.5),
		Easing.elastic_out(0.5, 2.0, 0.5)), "apply Elastic arg0/arg1 mismatch")
	_check(_approx(Easing.apply(AnimTween.Bounce, AnimEase.InOut, 0.5),
		Easing.bounce_in_out(0.5)), "apply Bounce/InOut mismatch")


func _check_tween_helpers() -> void:
	_check(_approx(Easing.tween_float(10.0, 20.0, 0.5, AnimTween.Quad, AnimEase.Out), 17.5),
		"tween_float Quad/Out at 0.5 should be 17.5")
	_check(_approx(Easing.tween_float(10.0, 20.0, 0.5, AnimTween.Cubic, AnimEase.Out), 18.75),
		"tween_float Cubic/Out at 0.5 should be 18.75")
	_check(Easing.tween_int(0, 10, 0.5, AnimTween.Cubic, AnimEase.Out) == 9,
		"tween_int should round the eased float (8.75 -> 9)")
	var vector_result : Vector2 = Easing.tween_vector2(Vector2(1.0, 2.0), Vector2(5.0, 10.0), 0.5,
		AnimTween.Quad, AnimEase.Out)
	_check(vector_result.is_equal_approx(Vector2(4.0, 8.0)),
		"tween_vector2 should ease both components (got %s)" % str(vector_result))
	var color_result : Color = Easing.tween_color(Color(0, 0, 0, 0), Color(1, 0.5, 0.25, 1),
		0.5, AnimTween.Quad, AnimEase.Out)
	_check(color_result.is_equal_approx(Color(0.75, 0.375, 0.1875, 0.75)),
		"tween_color should ease all four channels (got %s)" % str(color_result))
	var rect_result : Rect2 = Easing.tween_rect(Rect2(0, 0, 10, 20), Rect2(10, 20, 30, 40), 0.5,
		AnimTween.Linear, AnimEase.InOut)
	_check(rect_result.position.is_equal_approx(Vector2(5, 10))
		and rect_result.size.is_equal_approx(Vector2(20, 30)),
		"tween_rect should ease position and size (got %s)" % str(rect_result))
	_check(is_equal_approx(float(Easing.tween_value(2.0, 6.0, 0.5, AnimTween.Quad, AnimEase.Out)), 5.0),
		"tween_value float mismatch")
	_check(is_equal_approx(float(Easing.tween(2.0, 6.0, 0.5, AnimTween.Quad, AnimEase.Out)), 5.0),
		"tween alias should match tween_value")
	_check(Easing.tween_value(Vector2.ZERO, Vector2(4, 4), 0.5, AnimTween.Quad, AnimEase.Out)
		is Vector2 and (Easing.tween_value(Vector2.ZERO, Vector2(4, 4), 0.5,
			AnimTween.Quad, AnimEase.Out) as Vector2).is_equal_approx(Vector2(3, 3)),
		"tween_value Vector2 mismatch")
	_check(_approx(Easing.damp(0.0, 10.0, 10.0, 0.1), 10.0 * (1.0 - exp(-1.0))),
		"damp should use frame-rate independent exponential smoothing")
	_check(_approx(Easing.damp(3.0, 7.0, 0.0, 0.016), 7.0),
		"damp with zero smoothing should snap to target")
	_check(Easing.damp_vector2(Vector2.ZERO, Vector2(2, 4), 0.0, 0.016)
		.is_equal_approx(Vector2(2, 4)), "damp_vector2 with zero smoothing should snap")


func _check_ui_integration() -> void:
	# The battle tension bar delegates its UI slide curve to Easing.
	_check(_approx(DrBattleTensionBar.ease_out_cubic(6.0, -25.0, 63.0, 12.0),
		Easing.tween_float(-25.0, 38.0, 0.5, AnimTween.Cubic, AnimEase.Out)),
		"DrBattleTensionBar.ease_out_cubic should delegate to Easing")
	_check(_approx(DrBattleTensionBar.ease_out_cubic(3.0, 4.0, 8.0, 0.0), 12.0),
		"DrBattleTensionBar.ease_out_cubic zero duration should return end value")
