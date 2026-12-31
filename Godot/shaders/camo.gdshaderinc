// Paint for guns. Painted along the gun itself, so it stays put when a slide or a magazine moves.
uniform vec4 camo = vec4(0.0);           // x which pattern (0 none), y how fine, z shine, w how much it glows
uniform vec3 camo_a = vec3(0.1);
uniform vec3 camo_b = vec3(0.2);
uniform vec3 camo_c = vec3(0.3);
uniform vec3 camo_d = vec3(0.05);
uniform sampler2D camo_tex : filter_linear_mipmap, repeat_enable;

vec3 camo_four(float v) {
	vec3 lo = mix(camo_a, camo_b, smoothstep(0.23, 0.27, v));
	vec3 hi = mix(camo_c, camo_d, smoothstep(0.75, 0.79, v));
	return mix(lo, hi, smoothstep(0.48, 0.52, v));
}

// p, n: place and direction on the gun; col, rough, metal: what it is made of; glow: light it gives off
void paint(vec3 p, vec3 n, inout vec3 col, inout float rough, inout float metal, inout vec3 glow, float lit) {
	// Along the gun, and round it: over a rounded edge the pattern runs on without a seam
	vec2 uv = abs(n.z) > 0.8 ? p.xy + vec2(0.13, 0.71) : vec2(p.z, p.y * n.x - p.x * n.y + 0.022 * atan(n.x, n.y));
	uv *= camo.y;
	float lum = dot(col, vec3(0.30, 0.50, 0.20));
	float bare = smoothstep(0.17, 0.30, lum) * (1.0 - 0.0 * metal);     // worn edges and bright parts stay as they are
	float shade = clamp(lum * 30.0, 0.32, 1.12);
	vec3 c;
	int kind = int(camo.x + 0.5);
	float r = 0.52;
	float m = 0.0;
	vec3 g = vec3(0.0);
	if (kind == 1) {
		c = camo_four(texture(camo_tex, uv).r);
	} else if (kind == 2) {
		c = camo_four(texture(camo_tex, uv).g);
	} else if (kind == 3) {
		c = camo_four(texture(camo_tex, uv).b);
	} else if (kind == 4) {                  // bars
		c = mix(camo_a, camo_b, smoothstep(0.47, 0.53, abs(fract(uv.x + uv.y) - 0.5) * 2.0));
	} else if (kind == 5) {                  // woven carbon
		vec2 q = uv * 4.0;
		float over = mod(floor(q.x) + floor(q.y), 2.0);
		vec2 f = fract(q) - 0.5;
		float curve = over > 0.5 ? f.x : f.y;
		c = mix(camo_a, camo_b, 0.5 + 0.5 * cos(curve * 5.4) * (over > 0.5 ? 1.0 : 0.45));
		r = 0.24;
	} else if (kind == 6) {                  // honeycomb with light in the seams
		float e = texture(camo_tex, uv).a;
		float beat = 0.55 + 0.45 * sin(TIME * 1.7 + texture(camo_tex, uv * 0.21).r * 14.0);
		c = mix(camo_b, camo_a, smoothstep(0.06, 0.30, e));
		g = camo_c * (1.0 - smoothstep(0.02, 0.13, e)) * (0.35 + 0.9 * beat) + camo_d * smoothstep(0.55, 1.0, e) * beat * 0.10;
		r = 0.30;
	} else if (kind == 7) {                  // cooling rock with fire in the cracks
		float v = texture(camo_tex, uv + vec2(TIME * 0.006, 0.0)).r;
		float w = texture(camo_tex, uv * 2.3 - vec2(0.0, TIME * 0.011)).r;
		float crack = 1.0 - smoothstep(0.0, 0.085, abs(v - 0.5) + (w - 0.5) * 0.05);
		c = mix(camo_a, camo_b, w);
		g = mix(camo_c, camo_d, crack * crack) * crack * (0.75 + 0.35 * sin(TIME * 2.1 + w * 9.0));
		r = 0.7;
	} else if (kind == 8) {                  // gold
		float v = texture(camo_tex, uv * 0.6).r;
		c = mix(camo_a, camo_b, v * 0.6) * (0.72 + 0.42 * smoothstep(-0.6, 0.9, n.y));
		g = camo_a * 0.10 * (0.4 + 0.6 * max(n.y, 0.0));
		r = 0.15 + 0.12 * v;
		m = 1.0;
		shade = clamp(0.50 + lum * 16.0, 0.50, 1.05);
		bare = 0.0;
	} else {                                 // a piece of the night sky, drifting
		float v = texture(camo_tex, uv * 0.42 + vec2(TIME * 0.010, TIME * 0.004)).r;
		float w = texture(camo_tex, uv * 0.80 - vec2(TIME * 0.007, 0.0)).r;
		float q = clamp(v * 0.65 + w * 0.45, 0.0, 1.0);
		c = mix(camo_a, camo_b, q) * 0.4;
		g = mix(camo_b, camo_c, smoothstep(0.45, 0.85, q)) * q * q * 0.55 + camo_d * pow(q, 7.0) * 1.1;
		vec2 s = uv * 34.0;
		vec2 id = floor(s);
		float h = fract(sin(dot(id, vec2(12.99, 78.23))) * 43758.5);
		g += vec3(0.9, 0.95, 1.0) * step(0.955, h) * (1.0 - smoothstep(0.05, 0.32, length(fract(s) - 0.5))) * (0.6 + 0.6 * sin(TIME * 3.0 + h * 90.0));
		r = 0.18;
	}
	float on = (1.0 - bare) * (1.0 - lit);
	col = mix(col, c * shade, on);
	rough = mix(rough, mix(r, rough, 0.25), on);
	metal = mix(metal, m, on);
	glow += g * camo.w * on * clamp(shade + 0.2, 0.0, 1.0);
}
