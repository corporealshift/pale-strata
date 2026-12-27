shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Sunlit Colorado-meets-Greece mountain stream shader (lightweight for Android Forward Mobile).
// Uses domain-warped dual-angle ripples & true tangent-space normal perturbation (zero grid lines!).
// UV.x = across stream width (0 = left bank, 1 = right bank), UV.y = downstream distance.

uniform vec3 shallow_color : source_color = vec3(0.22, 0.62, 0.64);
uniform vec3 deep_color : source_color = vec3(0.06, 0.28, 0.42);
uniform vec3 foam_color : source_color = vec3(0.88, 0.95, 0.98);
uniform float flow_speed = 0.85;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.12);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0); // quintic C2 smoothstep (zero grid creases!)
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.06 + vec2(11.3, 5.7);
		a *= 0.5;
	}
	return v;
}

float wave_height(vec2 p, float t) {
	// Organic domain-warped mountain current ripples (rotated angles eliminate any axis banding!)
	vec2 warp = vec2(fbm(p * 0.75 + vec2(0.0, -t * 0.6)), fbm(p * 0.75 + vec2(5.2, -t * 0.8)));
	vec2 q = p + (warp - 0.5) * 0.85;
	float w1 = fbm(vec2(q.x * 1.7 + q.y * 0.28, q.y * 1.15 - t * 1.15));
	float w2 = fbm(vec2(q.x * 2.6 - q.y * 0.35 + 7.1, q.y * 1.85 - t * 1.65));
	return w1 * 0.62 + w2 * 0.38;
}

void fragment() {
	float t = TIME * flow_speed;
	float bank_d = abs(UV.x * 2.0 - 1.0);
	float depth_w = clamp(1.0 - bank_d * bank_d, 0.0, 1.0);

	// World-proportioned stream coordinates (width ~ 6.3m, downstream UV.y in scaled meters)
	vec2 sp = vec2(UV.x * 4.5, UV.y * 1.35);
	float h0 = wave_height(sp, t);
	float eps = 0.07;
	float hx = (wave_height(sp + vec2(eps, 0.0), t) - h0) / eps;
	float hy = (wave_height(sp + vec2(0.0, eps), t) - h0) / eps;

	// True tangent-space water ripples so sunlight glints naturally across the stream!
	vec3 ts_nrm = normalize(vec3(-hx * 0.42, -hy * 0.42, 1.0));
	NORMAL_MAP = ts_nrm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.85;

	// Organic swirling bank foam & sparkling whitewater current streaks!
	float edge_foam = smoothstep(0.62, 0.90, bank_d + (h0 - 0.5) * 0.32);
	float rapid_foam = smoothstep(0.62, 0.80, h0) * depth_w * 0.65;
	float foam = clamp(edge_foam * 0.78 + rapid_foam, 0.0, 1.0);

	// Rich sunlit Aegean/Colorado creek palette: bright turquoise shallows -> deep emerald-teal center
	vec3 water_col = mix(shallow_color, deep_color, smoothstep(0.10, 0.82, depth_w));
	water_col += vec3(0.12, 0.22, 0.24) * smoothstep(0.50, 0.76, h0);
	vec3 final_col = mix(water_col, foam_color, foam);

	ALBEDO = final_col;
	ROUGHNESS = mix(0.07, 0.42, foam);
	METALLIC = mix(0.14, 0.0, foam);
	SPECULAR = 0.90;
	ALPHA = mix(0.82, 0.96, clamp(depth_w * 0.72 + foam * 0.55, 0.0, 1.0));
}
