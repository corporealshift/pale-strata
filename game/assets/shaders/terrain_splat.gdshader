shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Multi-layer semi-arid Colorado-meets-Greece natural terrain shader.
// Blends winding dusty limestone footpaths (COLOR.r), olive-sage scrub grass (default),
// exposed stratified ochre-limestone cliffs (COLOR.g + slope auto-cliff), and lush
// creekside vegetation (COLOR.b) with macro variation so large expanses never look tiled.

uniform sampler2D soil_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_roughness : filter_linear_mipmap, repeat_enable;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_roughness : filter_linear_mipmap, repeat_enable;

uniform sampler2D cliff_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_roughness : filter_linear_mipmap, repeat_enable;

uniform float ground_uv_scale = 0.145;
uniform float cliff_uv_scale = 0.115;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 uv_g = wp * ground_uv_scale;
	// Subtle rotated secondary UV breaks up macro repetition across wide vistas
	vec2 uv_g2 = vec2(wp.x * 0.866 - wp.y * 0.5, wp.x * 0.5 + wp.y * 0.866) * (ground_uv_scale * 0.52);

	float n_macro = fbm(wp * 0.045);
	float n_mid = fbm(wp * 0.16);
	float n_edge = (n_mid - 0.5) * 0.36;

	// Sample soil & scrub grass with gentle dual-scale blend
	vec3 s_alb = mix(texture(soil_albedo, uv_g).rgb, texture(soil_albedo, uv_g2).rgb, 0.28);
	vec3 s_nrm = texture(soil_normal, uv_g).rgb;
	float s_rgh = texture(soil_roughness, uv_g).r;

	vec3 g_alb = mix(texture(grass_albedo, uv_g).rgb, texture(grass_albedo, uv_g2).rgb, 0.30);
	vec3 g_nrm = texture(grass_normal, uv_g).rgb;
	float g_rgh = texture(grass_roughness, uv_g).r;

	// Horizontal stratified cliff triplanar projection so rock layers run cleanly along cliffs!
	vec3 wn = abs(v_world_nrm);
	vec2 uv_cx = vec2(v_world_pos.z * cliff_uv_scale, v_world_pos.y * cliff_uv_scale * 1.45);
	vec2 uv_cz = vec2(v_world_pos.x * cliff_uv_scale, v_world_pos.y * cliff_uv_scale * 1.45);
	vec2 uv_cy = v_world_pos.xz * (cliff_uv_scale * 1.15);
	float side_w = clamp(wn.x / max(0.001, wn.x + wn.z), 0.0, 1.0);
	vec3 c_side_alb = mix(texture(cliff_albedo, uv_cz).rgb, texture(cliff_albedo, uv_cx).rgb, side_w);
	vec3 c_side_nrm = mix(texture(cliff_normal, uv_cz).rgb, texture(cliff_normal, uv_cx).rgb, side_w);
	float c_side_rgh = mix(texture(cliff_roughness, uv_cz).r, texture(cliff_roughness, uv_cx).r, side_w);

	float flat_rock = smoothstep(0.62, 0.92, wn.y);
	vec3 c_alb = mix(c_side_alb, texture(cliff_albedo, uv_cy).rgb, flat_rock);
	vec3 c_nrm = mix(c_side_nrm, texture(cliff_normal, uv_cy).rgb, flat_rock);
	float c_rgh = mix(c_side_rgh, texture(cliff_roughness, uv_cy).r, flat_rock);

	// Compute splat weights from vertex color + organic noise + natural terrain slope
	float trail_w = smoothstep(0.22, 0.72, COLOR.r + n_edge);
	float slope_rock = smoothstep(0.88, 0.62, v_world_nrm.y);
	float rock_w = clamp(max(smoothstep(0.24, 0.76, COLOR.g + n_edge), slope_rock), 0.0, 1.0);
	float creek_w = smoothstep(0.20, 0.78, COLOR.b + n_edge * 0.6);

	// Natural meadow variation: golden-olive dry highland patches vs dusty limestone earth
	float wild_soil = smoothstep(0.56, 0.78, n_macro + (n_mid - 0.5) * 0.25);
	vec3 meadow_alb = mix(g_alb, s_alb, wild_soil * 0.52);
	vec3 meadow_nrm = mix(g_nrm, s_nrm, wild_soil * 0.52);
	float meadow_rgh = mix(g_rgh, s_rgh, wild_soil * 0.52);

	// Warm sunlight macro variation (Colorado ochre warmth & olive meadow contrast)
	vec3 macro_tint = mix(vec3(0.95, 0.96, 0.90), vec3(1.07, 1.01, 0.92), n_macro);
	meadow_alb *= macro_tint;

	// Lush creekside olive-emerald enrichment near waterfalls & streams
	meadow_alb = mix(meadow_alb, meadow_alb * vec3(0.76, 1.08, 0.78), creek_w * 0.65);

	// Layer 1 -> Dusty footpath soil
	vec3 col = mix(meadow_alb, s_alb * vec3(1.05, 0.99, 0.92), trail_w);
	vec3 nrm = mix(meadow_nrm, s_nrm, trail_w);
	float rgh = mix(meadow_rgh, s_rgh, trail_w);

	// Layer 2 -> Stratified ochre-limestone cliffs & exposed rock outcrops
	col = mix(col, c_alb, rock_w);
	nrm = mix(nrm, c_nrm, rock_w);
	rgh = mix(rgh, c_rgh, rock_w);

	// Wet dark river-pebble rock on carved creek banks & submerged riverbed below y = -0.08
	float wet_w = smoothstep(-0.06, -0.42, v_world_pos.y);
	col = mix(col, c_alb * vec3(0.46, 0.52, 0.50), wet_w * 0.90);
	rgh = mix(rgh, 0.28, wet_w * 0.78);

	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.85;
	ROUGHNESS = clamp(rgh, 0.28, 0.98);
	METALLIC = 0.0;
}
