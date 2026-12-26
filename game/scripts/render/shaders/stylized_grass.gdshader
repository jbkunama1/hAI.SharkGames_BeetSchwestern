shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Instanced stylized grass shader with wind waves, cursor/dog bend-away, and distance fade
uniform vec3 base_color : source_color = vec3(0.44, 0.63, 0.37);
uniform vec3 tip_color : source_color = vec3(0.67, 0.82, 0.49);
uniform float wind_time = 0.0;
uniform float wind_strength = 0.14;
uniform vec3 interactor_a = vec3(999.0, 0.0, 999.0);
uniform vec3 interactor_b = vec3(999.0, 0.0, 999.0);
uniform float fade_start = 26.0;
uniform float fade_end = 44.0;

varying float blade_h;
varying float color_var;
varying float cam_dist;

void vertex() {
	blade_h = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 inst_world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	color_var = fract(sin(dot(inst_world.xz, vec2(12.9898, 78.233))) * 43758.5453);

	// Dual-frequency organic wind wave
	float wave_a = sin(wind_time * 1.9 + inst_world.x * 0.55 + inst_world.z * 0.38);
	float wave_b = cos(wind_time * 3.1 + inst_world.x * 1.15 - inst_world.z * 0.92) * 0.4;
	float sway = (wave_a + wave_b) * wind_strength * blade_h * blade_h;

	vec3 world_offset = vec3(sway, -abs(sway) * 0.18, sway * 0.65);

	// Bend away from cursor (interactor_a) and garden dog (interactor_b)
	vec2 to_a = inst_world.xz - interactor_a.xz;
	float dist_a = length(to_a);
	if (dist_a < 1.35 && dist_a > 0.001) {
		float push_a = (1.0 - dist_a / 1.35);
		push_a = push_a * push_a * 0.28 * blade_h;
		vec2 dir_a = to_a / dist_a;
		world_offset.x += dir_a.x * push_a;
		world_offset.z += dir_a.y * push_a;
		world_offset.y -= push_a * 0.45;
	}

	vec2 to_b = inst_world.xz - interactor_b.xz;
	float dist_b = length(to_b);
	if (dist_b < 1.1 && dist_b > 0.001) {
		float push_b = (1.0 - dist_b / 1.1);
		push_b = push_b * push_b * 0.34 * blade_h;
		vec2 dir_b = to_b / dist_b;
		world_offset.x += dir_b.x * push_b;
		world_offset.z += dir_b.y * push_b;
		world_offset.y -= push_b * 0.5;
	}

	// Distance LOD scale-down so far grass vanishes seamlessly
	vec3 cam_pos = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	cam_dist = length(inst_world - cam_pos);
	float lod_scale = 1.0 - smoothstep(fade_start, fade_end, cam_dist);

	// Transform world offset into local space safely
	vec3 local_pos = VERTEX * max(lod_scale, 0.001);
	vec3 w_pos = (MODEL_MATRIX * vec4(local_pos, 1.0)).xyz + world_offset * lod_scale;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w_pos, 1.0)).xyz;

	// Soft upward-biased normal for fluffy pastel look (Tiny Glade style)
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.72));
}

void fragment() {
	if (cam_dist > fade_end) {
		discard;
	}
	vec3 col = mix(base_color, tip_color, smoothstep(0.08, 0.95, blade_h));
	// ±5% subtle per-tuft pastel variation
	col *= mix(0.94, 1.06, color_var);
	ALBEDO = col;
	ROUGHNESS = 0.86;
	SPECULAR = 0.16;
}
