shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// Subtle build-mode grid overlay (invisible outside build/plant modes)
uniform vec2 plot_size = vec2(20.0, 16.0);
uniform float grid_alpha = 0.0;
uniform vec3 line_color : source_color = vec3(0.98, 0.96, 0.90);
uniform vec2 hover_world_xz = vec2(999.0, 999.0);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (grid_alpha <= 0.005) {
		discard;
	}
	vec2 local = world_pos.xz + plot_size * 0.5;
	vec2 cell = fract(local);
	vec2 edge = min(cell, 1.0 - cell);
	float line_dist = min(edge.x, edge.y);
	float line = 1.0 - smoothstep(0.015, 0.042, line_dist);

	// Soft radial emphasis near the hovered tile
	float d_hover = length(world_pos.xz - hover_world_xz);
	float focus = mix(0.42, 1.0, exp(-d_hover * d_hover * 0.055));

	// Gentle fade near plot edges
	vec2 uv_plot = local / plot_size;
	float border_fade = smoothstep(0.0, 0.02, uv_plot.x) * (1.0 - smoothstep(0.98, 1.0, uv_plot.x))
		* smoothstep(0.0, 0.02, uv_plot.y) * (1.0 - smoothstep(0.98, 1.0, uv_plot.y));

	ALBEDO = line_color;
	ALPHA = line * grid_alpha * focus * border_fade;
}
