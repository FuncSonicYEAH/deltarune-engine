class_name DrMainMenuBackground
extends ColorRect
## Kristal MainMenu animated background (src/engine/menu/mainmenu.lua drawBackground).
##
## Full-screen 640x480 canvas (design 320x240 scaled 2x) with the sine-distorted title_bg_wave
## texture drawn twice plus three staggered title_bg_anim strips. The wave distortion and strip
## compositing run in dr_main_menu_background.gdshader; this node advances Kristal's
## animation_sine / background_alpha timers and rotates the strip frames.

const SHADER_PATH : String = "res://src/engine/ui/dr_main_menu_background.gdshader"
const ASSET_ROOT : String = "res://assets/dr/sprites/menu/"
const WAVE_PATH : String = ASSET_ROOT + "title_bg_wave.png"
const ANIM_FRAME_COUNT : int = 5
const REFERENCE_HZ : float = 30.0

var animation_sine : float = 0.0
var background_alpha : float = 0.0
var background_offset : float = 10.0
var auto_update : bool = true

var _wave_texture : Texture2D = null
var _anim_frames : Array[Texture2D] = []
var _material : ShaderMaterial = null
var _shader : Shader = null


func _ready() -> void:
	name = "MainMenuBackground"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = Vector2(GameConstants.ViewWidth, GameConstants.ViewHeight)
	color = Color.BLACK
	_ensure_material()
	_apply_uniforms()


func _process(delta : float) -> void:
	if auto_update:
		step(delta)


## Restores the animation timers when the background is recreated for the name screen or when
## returning from it, so the background does not visibly restart.
func set_time_state(sine : float, alpha : float) -> void:
	animation_sine = maxf(0.0, sine)
	background_alpha = clampf(alpha, 0.0, 0.5)
	background_offset = 10.0 - background_alpha * 20.0
	_apply_uniforms()


## Advances the background animation by [param delta] seconds.
func step(delta : float) -> void:
	var dt_mult : float = delta * REFERENCE_HZ
	animation_sine += dt_mult
	if background_alpha < 0.5:
		background_alpha += (0.04 - (background_alpha / 14.0)) * dt_mult
	if background_alpha > 0.5:
		background_alpha = 0.5
	background_offset = 10.0 - background_alpha * 20.0
	_apply_uniforms()


func _frame_texture(subimg : float) -> Texture2D:
	if _anim_frames.is_empty():
		return null
	var count : int = _anim_frames.size()
	# Kristal drawAnimStrip: (floor(subimg) % (#sprite - 1)) + 1 with 1-based frames.
	var index : int = 0
	if count > 1:
		index = int(floor(subimg)) % (count - 1)
	else:
		index = 0
	return _anim_frames[clampi(index, 0, count - 1)]


func _apply_uniforms() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"wave_texture", _wave_texture)
	_material.set_shader_parameter(&"bg_sine", animation_sine)
	_material.set_shader_parameter(&"bg_alpha", background_alpha)
	var base : float = animation_sine / 12.0
	_material.set_shader_parameter(&"anim_a", _frame_texture(base))
	_material.set_shader_parameter(&"anim_b", _frame_texture(base + 0.4))
	_material.set_shader_parameter(&"anim_c", _frame_texture(base + 0.8))


func _ensure_material() -> void:
	if _shader == null and ResourceLoader.exists(SHADER_PATH):
		_shader = load(SHADER_PATH) as Shader
	if _wave_texture == null and ResourceLoader.exists(WAVE_PATH):
		_wave_texture = load(WAVE_PATH) as Texture2D
	if _anim_frames.is_empty():
		for i : int in range(1, ANIM_FRAME_COUNT + 1):
			var path : String = ASSET_ROOT + "title_bg_anim_%d.png" % i
			if ResourceLoader.exists(path):
				var texture : Texture2D = load(path) as Texture2D
				if texture != null:
					_anim_frames.append(texture)
	if _material == null and _shader != null:
		_material = ShaderMaterial.new()
		_material.shader = _shader
		material = _material
