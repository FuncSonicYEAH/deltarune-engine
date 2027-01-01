class_name Easing
extends RefCounted
## Pure static easing / tween helpers shared by UI and gameplay code.
##
## Every function works on a normalised progress in 0..1 and returns the eased progress. The
## full Penner family (Sine/Quad/Cubic/Quart/Quint/Expo/Circ/Back/Elastic/Bounce) is available
## both as concise methods (`cubic_out`) and as descriptive aliases (`ease_out_cubic`), plus
## [method apply] which accepts the existing [AnimTween]/[AnimEase] enums so the static helpers
## and the stateful [AnimService] use the same curve vocabulary.
##
## All progress values are clamped to 0..1, so a caller can drive an animation from an elapsed
## timer without overshooting at the end of a frame. Back / Elastic intentionally overshoot the
## 0..1 output range in the middle of the curve; their input is still clamped.

const DEFAULT_BACK_OVERSHOOT : float = 1.70158
const DEFAULT_ELASTIC_AMPLITUDE : float = 1.0
const DEFAULT_ELASTIC_PERIOD : float = 0.3
const BOUNCE_N1 : float = 7.5625
const BOUNCE_D1 : float = 2.75


## Clamps a progress value and maps NaN to 0 so easing never poisons a Node transform.
static func clamp_progress(progress : float) -> float:
	if is_nan(progress):
		return 0.0
	return clampf(progress, 0.0, 1.0)


## Linear interpolation.
static func linear(t : float) -> float:
	return clamp_progress(t)


# ---------------------------------------------------------------------------------------
# Sine
# ---------------------------------------------------------------------------------------

static func sine_in(t : float) -> float:
	var x : float = clamp_progress(t)
	return 1.0 - cos(x * PI * 0.5)


static func sine_out(t : float) -> float:
	var x : float = clamp_progress(t)
	return sin(x * PI * 0.5)


static func sine_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	return -(cos(PI * x) - 1.0) * 0.5


# ---------------------------------------------------------------------------------------
# Quad
# ---------------------------------------------------------------------------------------

static func quad_in(t : float) -> float:
	var x : float = clamp_progress(t)
	return x * x


static func quad_out(t : float) -> float:
	var x : float = clamp_progress(t)
	return 1.0 - (1.0 - x) * (1.0 - x)


static func quad_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 0.5:
		return 2.0 * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 2.0) * 0.5


# ---------------------------------------------------------------------------------------
# Cubic
# ---------------------------------------------------------------------------------------

static func cubic_in(t : float) -> float:
	var x : float = clamp_progress(t)
	return x * x * x


static func cubic_out(t : float) -> float:
	var x : float = clamp_progress(t)
	return 1.0 - pow(1.0 - x, 3.0)


static func cubic_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 0.5:
		return 4.0 * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5


# ---------------------------------------------------------------------------------------
# Quart
# ---------------------------------------------------------------------------------------

static func quart_in(t : float) -> float:
	var x : float = clamp_progress(t)
	return x * x * x * x


static func quart_out(t : float) -> float:
	var x : float = clamp_progress(t)
	return 1.0 - pow(1.0 - x, 4.0)


static func quart_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 0.5:
		return 8.0 * x * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 4.0) * 0.5


# ---------------------------------------------------------------------------------------
# Quint
# ---------------------------------------------------------------------------------------

static func quint_in(t : float) -> float:
	var x : float = clamp_progress(t)
	return x * x * x * x * x


static func quint_out(t : float) -> float:
	var x : float = clamp_progress(t)
	return 1.0 - pow(1.0 - x, 5.0)


static func quint_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 0.5:
		return 16.0 * x * x * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 5.0) * 0.5


# ---------------------------------------------------------------------------------------
# Expo
# ---------------------------------------------------------------------------------------

static func expo_in(t : float) -> float:
	var x : float = clamp_progress(t)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return pow(2.0, 10.0 * x - 10.0)


static func expo_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return 1.0 - pow(2.0, -10.0 * x)


static func expo_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	if x < 0.5:
		return pow(2.0, 20.0 * x - 10.0) * 0.5
	return (2.0 - pow(2.0, -20.0 * x + 10.0)) * 0.5


# ---------------------------------------------------------------------------------------
# Circ
# ---------------------------------------------------------------------------------------

static func circ_in(t : float) -> float:
	var x : float = clamp_progress(t)
	return 1.0 - sqrt(maxf(0.0, 1.0 - x * x))


static func circ_out(t : float) -> float:
	var x : float = clamp_progress(t)
	var y : float = x - 1.0
	return sqrt(maxf(0.0, 1.0 - y * y))


static func circ_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 0.5:
		return (1.0 - sqrt(maxf(0.0, 1.0 - pow(2.0 * x, 2.0)))) * 0.5
	return (sqrt(maxf(0.0, 1.0 - pow(-2.0 * x + 2.0, 2.0))) + 1.0) * 0.5


# ---------------------------------------------------------------------------------------
# Back (with configurable overshoot)
# ---------------------------------------------------------------------------------------

static func back_in(t : float, overshoot : float = DEFAULT_BACK_OVERSHOOT) -> float:
	var x : float = clamp_progress(t)
	var s : float = overshoot if overshoot > 0.0 else DEFAULT_BACK_OVERSHOOT
	return x * x * ((s + 1.0) * x - s)


static func back_out(t : float, overshoot : float = DEFAULT_BACK_OVERSHOOT) -> float:
	var x : float = clamp_progress(t)
	var s : float = overshoot if overshoot > 0.0 else DEFAULT_BACK_OVERSHOOT
	var y : float = x - 1.0
	return 1.0 + y * y * ((s + 1.0) * y + s)


static func back_in_out(t : float, overshoot : float = DEFAULT_BACK_OVERSHOOT) -> float:
	var x : float = clamp_progress(t)
	var s : float = overshoot if overshoot > 0.0 else DEFAULT_BACK_OVERSHOOT
	s *= 1.525
	if x < 0.5:
		var y : float = 2.0 * x
		return y * y * ((s + 1.0) * y - s) * 0.5
	var z : float = 2.0 * x - 2.0
	return (z * z * ((s + 1.0) * z + s) + 2.0) * 0.5


# ---------------------------------------------------------------------------------------
# Elastic (with configurable amplitude / period)
# ---------------------------------------------------------------------------------------

static func elastic_in(t : float, amplitude : float = DEFAULT_ELASTIC_AMPLITUDE,
		period : float = 0.0) -> float:
	var x : float = clamp_progress(t)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	var a : float = amplitude if amplitude > 0.0 else DEFAULT_ELASTIC_AMPLITUDE
	var p : float = period if period > 0.0 else DEFAULT_ELASTIC_PERIOD
	var s : float = p * 0.25
	if a > 1.0:
		s = p / (2.0 * PI) * asin(clampf(1.0 / a, -1.0, 1.0))
	return -a * pow(2.0, 10.0 * x - 10.0) * sin((x - 1.0 - s) * (2.0 * PI) / p)


static func elastic_out(t : float, amplitude : float = DEFAULT_ELASTIC_AMPLITUDE,
		period : float = 0.0) -> float:
	var x : float = clamp_progress(t)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	var a : float = amplitude if amplitude > 0.0 else DEFAULT_ELASTIC_AMPLITUDE
	var p : float = period if period > 0.0 else DEFAULT_ELASTIC_PERIOD
	var s : float = p * 0.25
	if a > 1.0:
		s = p / (2.0 * PI) * asin(clampf(1.0 / a, -1.0, 1.0))
	return a * pow(2.0, -10.0 * x) * sin((x - s) * (2.0 * PI) / p) + 1.0


static func elastic_in_out(t : float, amplitude : float = DEFAULT_ELASTIC_AMPLITUDE,
		period : float = 0.0) -> float:
	var x : float = clamp_progress(t)
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	var a : float = amplitude if amplitude > 0.0 else DEFAULT_ELASTIC_AMPLITUDE
	var p : float = period if period > 0.0 else DEFAULT_ELASTIC_PERIOD
	var s : float = p * 0.25
	if a > 1.0:
		s = p / (2.0 * PI) * asin(clampf(1.0 / a, -1.0, 1.0))
	if x < 0.5:
		return -a * pow(2.0, 20.0 * x - 10.0) \
			* sin((2.0 * x - 1.0 - s) * (2.0 * PI) / p) * 0.5
	return a * pow(2.0, -20.0 * x + 10.0) \
		* sin((2.0 * x - 1.0 - s) * (2.0 * PI) / p) * 0.5 + 1.0


# ---------------------------------------------------------------------------------------
# Bounce
# ---------------------------------------------------------------------------------------

static func bounce_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 1.0 / BOUNCE_D1:
		return BOUNCE_N1 * x * x
	if x < 2.0 / BOUNCE_D1:
		x -= 1.5 / BOUNCE_D1
		return BOUNCE_N1 * x * x + 0.75
	if x < 2.5 / BOUNCE_D1:
		x -= 2.25 / BOUNCE_D1
		return BOUNCE_N1 * x * x + 0.9375
	x -= 2.625 / BOUNCE_D1
	return BOUNCE_N1 * x * x + 0.984375


static func bounce_in(t : float) -> float:
	return 1.0 - bounce_out(1.0 - clamp_progress(t))


static func bounce_in_out(t : float) -> float:
	var x : float = clamp_progress(t)
	if x < 0.5:
		return (1.0 - bounce_out(1.0 - 2.0 * x)) * 0.5
	return (1.0 + bounce_out(2.0 * x - 1.0)) * 0.5


# ---------------------------------------------------------------------------------------
# Descriptive aliases (Easing.ease_out_cubic etc.)
# ---------------------------------------------------------------------------------------

static func ease_in_sine(t : float) -> float: return sine_in(t)
static func ease_out_sine(t : float) -> float: return sine_out(t)
static func ease_in_out_sine(t : float) -> float: return sine_in_out(t)
static func ease_in_quad(t : float) -> float: return quad_in(t)
static func ease_out_quad(t : float) -> float: return quad_out(t)
static func ease_in_out_quad(t : float) -> float: return quad_in_out(t)
static func ease_in_cubic(t : float) -> float: return cubic_in(t)
static func ease_out_cubic(t : float) -> float: return cubic_out(t)
static func ease_in_out_cubic(t : float) -> float: return cubic_in_out(t)
static func ease_in_quart(t : float) -> float: return quart_in(t)
static func ease_out_quart(t : float) -> float: return quart_out(t)
static func ease_in_out_quart(t : float) -> float: return quart_in_out(t)
static func ease_in_quint(t : float) -> float: return quint_in(t)
static func ease_out_quint(t : float) -> float: return quint_out(t)
static func ease_in_out_quint(t : float) -> float: return quint_in_out(t)
static func ease_in_expo(t : float) -> float: return expo_in(t)
static func ease_out_expo(t : float) -> float: return expo_out(t)
static func ease_in_out_expo(t : float) -> float: return expo_in_out(t)
static func ease_in_circ(t : float) -> float: return circ_in(t)
static func ease_out_circ(t : float) -> float: return circ_out(t)
static func ease_in_out_circ(t : float) -> float: return circ_in_out(t)
static func ease_in_back(t : float, overshoot : float = DEFAULT_BACK_OVERSHOOT) -> float:
	return back_in(t, overshoot)
static func ease_out_back(t : float, overshoot : float = DEFAULT_BACK_OVERSHOOT) -> float:
	return back_out(t, overshoot)
static func ease_in_out_back(t : float, overshoot : float = DEFAULT_BACK_OVERSHOOT) -> float:
	return back_in_out(t, overshoot)
static func ease_in_elastic(t : float, amplitude : float = DEFAULT_ELASTIC_AMPLITUDE,
		period : float = 0.0) -> float:
	return elastic_in(t, amplitude, period)
static func ease_out_elastic(t : float, amplitude : float = DEFAULT_ELASTIC_AMPLITUDE,
		period : float = 0.0) -> float:
	return elastic_out(t, amplitude, period)
static func ease_in_out_elastic(t : float, amplitude : float = DEFAULT_ELASTIC_AMPLITUDE,
		period : float = 0.0) -> float:
	return elastic_in_out(t, amplitude, period)
static func ease_in_bounce(t : float) -> float: return bounce_in(t)
static func ease_out_bounce(t : float) -> float: return bounce_out(t)
static func ease_in_out_bounce(t : float) -> float: return bounce_in_out(t)


# ---------------------------------------------------------------------------------------
# AnimTween / AnimEase bridge and tween helpers
# ---------------------------------------------------------------------------------------

## Evaluates a curve using the existing [AnimTween] family and [AnimEase] direction enums.
## [param arg0] is the Back overshoot or Elastic amplitude; [param arg1] is the Elastic period.
static func apply(kind : int, direction : int, progress : float, arg0 : float = 0.0,
		arg1 : float = 0.0) -> float:
	var t : float = clamp_progress(progress)
	match kind:
		AnimTween.Linear:
			return t
		AnimTween.Sine:
			match direction:
				AnimEase.In: return sine_in(t)
				AnimEase.Out: return sine_out(t)
				_: return sine_in_out(t)
		AnimTween.Quad:
			match direction:
				AnimEase.In: return quad_in(t)
				AnimEase.Out: return quad_out(t)
				_: return quad_in_out(t)
		AnimTween.Cubic:
			match direction:
				AnimEase.In: return cubic_in(t)
				AnimEase.Out: return cubic_out(t)
				_: return cubic_in_out(t)
		AnimTween.Quart:
			match direction:
				AnimEase.In: return quart_in(t)
				AnimEase.Out: return quart_out(t)
				_: return quart_in_out(t)
		AnimTween.Quint:
			match direction:
				AnimEase.In: return quint_in(t)
				AnimEase.Out: return quint_out(t)
				_: return quint_in_out(t)
		AnimTween.Expo:
			match direction:
				AnimEase.In: return expo_in(t)
				AnimEase.Out: return expo_out(t)
				_: return expo_in_out(t)
		AnimTween.Circ:
			match direction:
				AnimEase.In: return circ_in(t)
				AnimEase.Out: return circ_out(t)
				_: return circ_in_out(t)
		AnimTween.Back:
			var overshoot : float = arg0 if arg0 > 0.0 else DEFAULT_BACK_OVERSHOOT
			match direction:
				AnimEase.In: return back_in(t, overshoot)
				AnimEase.Out: return back_out(t, overshoot)
				_: return back_in_out(t, overshoot)
		AnimTween.Elastic:
			var amplitude : float = arg0 if arg0 > 0.0 else DEFAULT_ELASTIC_AMPLITUDE
			var period : float = arg1 if arg1 > 0.0 else 0.0
			match direction:
				AnimEase.In: return elastic_in(t, amplitude, period)
				AnimEase.Out: return elastic_out(t, amplitude, period)
				_: return elastic_in_out(t, amplitude, period)
		AnimTween.Bounce:
			match direction:
				AnimEase.In: return bounce_in(t)
				AnimEase.Out: return bounce_out(t)
				_: return bounce_in_out(t)
	return t


## Eased blend between two floats.
static func tween_float(from : float, to : float, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> float:
	return lerpf(from, to, apply(kind, direction, progress, arg0, arg1))


## Eased blend between two ints (rounded to the nearest integer).
static func tween_int(from : int, to : int, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> int:
	return roundi(tween_float(float(from), float(to), progress, kind, direction, arg0, arg1))


## Eased blend between two Vector2 values.
static func tween_vector2(from : Vector2, to : Vector2, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> Vector2:
	return from.lerp(to, apply(kind, direction, progress, arg0, arg1))


## Eased blend between two Color values (all four channels).
static func tween_color(from : Color, to : Color, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> Color:
	return from.lerp(to, apply(kind, direction, progress, arg0, arg1))


## Eased blend between two Rect2 values.
static func tween_rect(from : Rect2, to : Rect2, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> Rect2:
	var weight : float = apply(kind, direction, progress, arg0, arg1)
	return Rect2(from.position.lerp(to.position, weight), from.size.lerp(to.size, weight))


## Alias of [method tween_value] for callers that prefer the short name.
static func tween(from : Variant, to : Variant, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> Variant:
	return tween_value(from, to, progress, kind, direction, arg0, arg1)


## Polymorphic tween used by generic UI bindings; supports numeric, Vector2/3/4, Color and Rect2.
static func tween_value(from : Variant, to : Variant, progress : float,
		kind : int = AnimTween.Linear, direction : int = AnimEase.InOut,
		arg0 : float = 0.0, arg1 : float = 0.0) -> Variant:
	var weight : float = apply(kind, direction, progress, arg0, arg1)
	match typeof(from):
		TYPE_INT:
			return roundi(lerpf(float(from), float(to), weight))
		TYPE_FLOAT:
			return lerpf(float(from), float(to), weight)
		TYPE_VECTOR2:
			return (from as Vector2).lerp(to as Vector2, weight)
		TYPE_VECTOR3:
			return (from as Vector3).lerp(to as Vector3, weight)
		TYPE_VECTOR4:
			return (from as Vector4).lerp(to as Vector4, weight)
		TYPE_COLOR:
			return (from as Color).lerp(to as Color, weight)
		TYPE_RECT2:
			return tween_rect(from as Rect2, to as Rect2, progress, kind, direction, arg0, arg1)
		_:
			return from if weight < 1.0 else to


## Frame-rate independent exponential smoothing (useful for cursor / camera follow motion).
## [param smoothing] is the responsiveness in 1/s; 0 snaps to [param target].
static func damp(current : float, target : float, smoothing : float, delta : float) -> float:
	if smoothing <= 0.0 or delta <= 0.0:
		return target
	var factor : float = 1.0 - exp(-smoothing * delta)
	return lerpf(current, target, factor)


## Vector2 variant of [method damp].
static func damp_vector2(current : Vector2, target : Vector2, smoothing : float,
		delta : float) -> Vector2:
	if smoothing <= 0.0 or delta <= 0.0:
		return target
	var factor : float = 1.0 - exp(-smoothing * delta)
	return current.lerp(target, factor)


## Hermite smoothstep on clamped progress.
static func smoothstep(t : float) -> float:
	var x : float = clamp_progress(t)
	return x * x * (3.0 - 2.0 * x)


## Smootherstep (quintic) on clamped progress.
static func smootherstep(t : float) -> float:
	var x : float = clamp_progress(t)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
