shader_type canvas_item;
render_mode unshaded;

uniform sampler2D wave_texture : filter_nearest, repeat_disable;
uniform sampler2D anim_a : filter_nearest, repeat_disable;
uniform sampler2D anim_b : filter_nearest, repeat_disable;
uniform sampler2D anim_c : filter_nearest, repeat_disable;
uniform float bg_sine = 0.0;
uniform float bg_alpha = 0.0;

void fragment() {
	vec2 p = UV * vec2(320.0, 240.0);
	vec3 col = vec3(0.0);
	float alpha = clamp(bg_alpha, 0.0, 0.5);

	// Kristal MainMenu:drawBackground wave shader (background_offset_inv = -10 - alpha*20).
	vec2 wave_size = vec2(textureSize(wave_texture, 0));
	float wave_y = -10.0 - alpha * 20.0;
	if (p.y >= wave_y && p.y < wave_y + wave_size.y) {
		float i = p.y - wave_y;
		float wave_mag = max(0.0, 6.0 - ((6.0 * (i / 240.0)) * 1.3));
		float shift = sin((i / 8.0) + (bg_sine / 30.0)) * wave_mag;
		for (int s = 0; s < 2; s++) {
			float direction = (s == 0) ? 1.0 : -1.0;
			vec2 uv = vec2(clamp((p.x + direction * shift) / wave_size.x, 0.0, 1.0),
				i / wave_size.y);
			vec4 c = texture(wave_texture, uv);
			col = mix(col, c.rgb, clamp(c.a * alpha * 0.8, 0.0, 1.0));
		}
	}

	// Three staggered 5-frame animation strips along the bottom of the 320x240 canvas.
	float offset = 10.0 - alpha * 20.0;
	float strip_y = offset + 240.0 - 70.0;
	if (p.y >= strip_y && p.y < strip_y + 70.0) {
		vec2 uv = vec2(p.x / 320.0, (p.y - strip_y) / 70.0);
		vec4 a = texture(anim_a, uv);
		vec4 b = texture(anim_b, uv);
		vec4 c = texture(anim_c, uv);
		col = mix(col, a.rgb, clamp(a.a * alpha * 0.46, 0.0, 1.0));
		col = mix(col, b.rgb, clamp(b.a * alpha * 0.56, 0.0, 1.0));
		col = mix(col, c.rgb, clamp(c.a * alpha * 0.70, 0.0, 1.0));
	}

	COLOR = vec4(col, 1.0);
}
