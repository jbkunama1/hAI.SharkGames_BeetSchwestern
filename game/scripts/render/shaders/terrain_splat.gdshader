shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Organic multi-layer terrain splatting (R = soil, G = gravel, B = stone path, remainder = meadow grass)
uniform sampler2D splat_map : filter_linear, repeat_disable;
uniform vec2 plot_size = vec2(20.0, 16.0);

uniform vec3 grass_base_color : source_color = vec3(0.48, 0.66, 0.40);
uniform vec3 grass_patch_color : source_color = vec3(0.43, 0.61, 0.37);
uniform vec3 surround_color : source_color = vec3(0.43, 0.60, 0.36);
uniform vec3 soil_color : source_color = vec3(0.52, 0.40, 0.30);
uniform vec3 gravel_color : source_color = vec3(0.81, 0.77, 0.70);
uniform vec3 path_color : source_color = vec3(0.75, 0.71, 0.65);

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.55 * value_noise(p);
	v += 0.30 * value_noise(p * 2.13 + vec2(7.3, 4.1));
	v += 0.15 * value_noise(p * 4.41 + vec2(19.2, 11.7));
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv_plot = (world_pos.xz / plot_size) + vec2(0.5);
	float inside_x = smoothstep(0.0, 0.04, uv_plot.x) * (1.0 - smoothstep(0.96, 1.0, uv_plot.x));
	float inside_z = smoothstep(0.0, 0.04, uv_plot.y) * (1.0 - smoothstep(0.96, 1.0, uv_plot.y));
	float in_plot = inside_x * inside_z;

	// Soft organic noise for natural grass patches and splat edge breakup
	float n_large = fbm(world_pos.xz * 0.22);
	float n_med = fbm(world_pos.xz * 1.15);
	float n_fine = value_noise(world_pos.xz * 5.2);

	// Meadow base with soft organic patches & gentle hill tinting outside the plot
	vec3 meadow = mix(grass_patch_color, grass_base_color, smoothstep(0.28, 0.72, n_large));
	meadow *= mix(0.95, 1.05, n_med);
	vec3 hills = mix(surround_color * 0.96, surround_color * 1.07, clamp(world_pos.y * 0.45 + n_large * 0.5, 0.0, 1.0));
	vec3 base_grass = mix(hills, meadow, in_plot);

	// Sample splatmap with slight noise offset for organic soft transitions
	vec2 splat_uv = clamp(uv_plot + (vec2(n_med, n_fine) - 0.5) * 0.012, vec2(0.002), vec2(0.998));
	vec4 splat = texture(splat_map, splat_uv) * in_plot;

	float w_soil = smoothstep(0.14, 0.62, splat.r + (n_med - 0.5) * 0.14);
	float w_gravel = smoothstep(0.14, 0.62, splat.g + (n_fine - 0.5) * 0.16);
	float w_path = smoothstep(0.16, 0.60, splat.b + (n_med - 0.5) * 0.12);

	vec3 soil_col = soil_color * mix(0.88, 1.08, n_fine);
	vec3 gravel_col = gravel_color * mix(0.91, 1.07, n_fine);
	vec3 path_col = path_color * mix(0.93, 1.06, n_med);

	vec3 col = base_grass;
	col = mix(col, gravel_col, w_gravel);
	col = mix(col, soil_col, w_soil);
	col = mix(col, path_col, w_path);

	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.84, max(w_path, w_gravel));
	SPECULAR = mix(0.18, 0.28, w_path);
}
