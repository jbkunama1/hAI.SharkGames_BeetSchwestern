shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Stylized cozy pond/birdbath water with waves, reflections, shoreline foam, and caustics
uniform vec3 deep_color : source_color = vec3(0.34, 0.60, 0.66);
uniform vec3 shallow_color : source_color = vec3(0.52, 0.77, 0.79);
uniform vec3 foam_color : source_color = vec3(0.94, 0.97, 0.96);
uniform vec3 sky_reflect_color : source_color = vec3(0.84, 0.92, 0.96);
uniform float water_time = 0.0;

varying vec2 local_uv;
varying float ripple_val;

float wave_pattern(vec2 p, float t) {
	float w1 = sin(p.x * 11.0 + t * 1.9) * cos(p.y * 9.5 - t * 1.4);
	float w2 = sin((p.x + p.y) * 16.0 - t * 2.4) * 0.5;
	return (w1 + w2) * 0.5;
}

void vertex() {
	local_uv = UV;
	float w = wave_pattern(VERTEX.xz * 2.4, water_time);
	VERTEX.y += w * 0.008;
	ripple_val = w;
}

void fragment() {
	vec2 centered = (local_uv - vec2(0.5)) * 2.0;
	float r = length(centered);

	// Soft animated caustics inside the pond
	float c1 = sin(centered.x * 10.0 + water_time * 1.7 + sin(centered.y * 7.0 - water_time));
	float c2 = cos(centered.y * 11.0 - water_time * 1.5 + cos(centered.x * 8.0 + water_time * 0.8));
	float caustic = smoothstep(0.55, 0.98, (c1 * c2) * 0.5 + 0.5) * (1.0 - smoothstep(0.65, 1.0, r));

	// Depth gradient from center (deep) to shore (shallow)
	float edge_t = smoothstep(0.25, 0.96, r);
	vec3 col = mix(deep_color, shallow_color, edge_t);
	col += vec3(0.14, 0.18, 0.16) * caustic;

	// Soft Fresnel sky reflection
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	col = mix(col, sky_reflect_color, fresnel * 0.42);

	// Animated shoreline foam ring
	float foam_wave = sin(atan(centered.y, centered.x) * 7.0 + water_time * 2.0) * 0.035;
	float foam = smoothstep(0.78 + foam_wave, 0.95 + foam_wave, r);
	col = mix(col, foam_color, foam * 0.78);

	// Subtle sun sparkle glints
	float sparkle = smoothstep(0.86, 0.99, ripple_val * 0.5 + 0.5) * (1.0 - foam);
	ALBEDO = col;
	EMISSION = foam_color * sparkle * 0.22;
	ROUGHNESS = mix(0.14, 0.45, foam);
	SPECULAR = 0.65;
	ALPHA = mix(0.90, 0.97, foam);
}
