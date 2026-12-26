shader_type canvas_item;

// Subtle miniature Post-FX layer rendered BEHIND GardenHUD (Tilt-Shift, Seasonal Color Tint, Soft Vignette)
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform bool tilt_shift_enabled = true;
uniform float tilt_shift_strength = 0.55;
uniform bool vignette_enabled = true;
uniform float vignette_strength = 0.20;
uniform bool color_grade_enabled = true;
uniform vec3 grade_tint : source_color = vec3(1.0, 0.985, 0.955);
uniform float grade_saturation = 1.04;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_texture, uv).rgb;

	// 1. Subtle Tilt-Shift miniature depth-of-field (top and bottom edge softening)
	if (tilt_shift_enabled && tilt_shift_strength > 0.001) {
		float dist_center = abs(uv.y - 0.52);
		float blur_amt = smoothstep(0.24, 0.52, dist_center) * tilt_shift_strength;
		if (blur_amt > 0.005) {
			vec2 px = SCREEN_PIXEL_SIZE * (2.6 * blur_amt);
			vec3 acc = col * 0.28;
			acc += texture(screen_texture, uv + vec2( px.x,  px.y)).rgb * 0.12;
			acc += texture(screen_texture, uv + vec2(-px.x,  px.y)).rgb * 0.12;
			acc += texture(screen_texture, uv + vec2( px.x, -px.y)).rgb * 0.12;
			acc += texture(screen_texture, uv + vec2(-px.x, -px.y)).rgb * 0.12;
			acc += texture(screen_texture, uv + vec2( px.x * 1.6, 0.0)).rgb * 0.06;
			acc += texture(screen_texture, uv + vec2(-px.x * 1.6, 0.0)).rgb * 0.06;
			acc += texture(screen_texture, uv + vec2(0.0,  px.y * 1.6)).rgb * 0.06;
			acc += texture(screen_texture, uv + vec2(0.0, -px.y * 1.6)).rgb * 0.06;
			col = mix(col, acc, clamp(blur_amt, 0.0, 0.85));
		}
	}

	// 2. Seasonal warm/cool pastel color grading
	if (color_grade_enabled) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma), col, grade_saturation);
		col *= grade_tint;
	}

	// 3. Soft warm miniature vignette
	if (vignette_enabled && vignette_strength > 0.001) {
		vec2 d = (uv - vec2(0.5)) * vec2(1.15, 1.0);
		float vig = smoothstep(0.38, 0.88, length(d));
		col = mix(col, col * vec3(0.82, 0.80, 0.84), vig * vignette_strength);
	}

	COLOR = vec4(col, 1.0);
}
