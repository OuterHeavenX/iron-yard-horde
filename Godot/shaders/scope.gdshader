shader_type canvas_item;
// Sniper scope: black outside, a fine cross inside, soft edge
uniform float aspect = 1.777;
uniform float heat = 0.0;      // the thermal eye: everything cold goes dark and blue
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float r = length(p);
	float out_ = smoothstep(0.90, 0.925, r);
	float ring = smoothstep(0.012, 0.004, abs(r - 0.905));
	float w = fwidth(p.x) * 1.1;
	float thin = max(smoothstep(w * 1.6, w * 0.4, abs(p.x)), smoothstep(w * 1.6, w * 0.4, abs(p.y))) * step(0.035, r);
	float thick = max(step(abs(p.x), w * 3.5) * step(0.45, abs(p.y)), step(abs(p.y), w * 3.5) * step(0.45, abs(p.x)));
	float ticks = 0.0;
	for (int i = 1; i < 5; i++) {
		float k = float(i) * 0.09;
		ticks = max(ticks, step(abs(abs(p.x) - k), w) * step(abs(p.y), 0.018));
		ticks = max(ticks, step(abs(p.y - k), w) * step(abs(p.x), 0.018 + float(i) * 0.004));
	}
	float dot_ = smoothstep(0.010, 0.005, r);
	float shade = smoothstep(0.55, 0.92, r) * 0.55;
	float line = clamp(max(max(thin * 0.85, thick), ticks), 0.0, 1.0) * (1.0 - out_);
	float a = max(max(out_, line), shade);
	COLOR = vec4(vec3(1.0, 0.12, 0.05) * dot_ + vec3(0.02) * ring, max(a, dot_));
	float cold = heat * 0.40 * (1.0 - out_);
	COLOR = vec4(mix(vec3(0.006, 0.020, 0.060) * cold, COLOR.rgb, COLOR.a) / max(COLOR.a + cold * (1.0 - COLOR.a), 0.001), COLOR.a + cold * (1.0 - COLOR.a));
}
