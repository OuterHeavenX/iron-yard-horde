// What a wet street shows: the sky, cut off by the houses along the reflected ray, and every lamp, drawn out
// towards you the way water on rough tar does it. Two small maps of the city seen from above are enough.
global uniform sampler2D lamp_map : filter_linear_mipmap, repeat_disable;     // rgb lamps (square root), a: height of the nearest one / 12
global uniform sampler2D tall_map : filter_linear, repeat_disable;            // roof height / 40
global uniform float rain;

float hash12s(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

vec3 street_mirror(vec3 p, vec3 r, float rough, vec3 air) {
	float up = max(r.y, 0.035);
	vec3 back = sky_mirror(vec3(r.x, up, r.z), 1.0 + rough * 6.0);
	float t = 1.9;
	for (int i = 0; i < 5; i++) {
		vec3 q = p + vec3(r.x, up, r.z) * t;
		float roof = textureLod(tall_map, (q.xz - world_rect.xy) * world_rect.zw, 0.0).r * 40.0;
		if (roof > q.y + 0.3) {
			vec2 c = floor(vec2((q.x + q.z) * 0.31, q.y * 0.31));
			float h = hash12s(c);
			back = air * 0.16 + mix(vec3(1.0, 0.60, 0.26), vec3(0.75, 0.90, 1.0), step(0.95, h)) * step(0.80, h) * 0.30 * step(2.6, q.y);
			break;
		}
		t *= 1.95;
	}
	vec2 dir = r.xz;
	float h0 = textureLod(lamp_map, (p.xz + dir * min(4.5 / up, 26.0) - world_rect.xy) * world_rect.zw, 2.0).a * 12.0;
	float tl = min((h0 - p.y) / up, 70.0);
	vec3 lamps = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float k = tl * (1.0 + (float(i) - 2.0) * (0.10 + rough * 0.55));
		vec3 s = textureLod(lamp_map, (p.xz + dir * k - world_rect.xy) * world_rect.zw, 0.6 + rough * 3.2).rgb;
		lamps += s * s * (i == 2 ? 0.34 : (i == 1 || i == 3 ? 0.22 : 0.11));
	}
	return back + lamps * lamp_power * 7.0;
}

// Rings from raindrops
vec2 ripples(vec2 p) {
	vec2 n = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (1.9 + float(i) * 1.1) + float(i) * 5.3;
		vec2 c = floor(q);
		float h = hash12s(c);
		vec2 f = q - c - 0.5 - (vec2(fract(h * 17.0), fract(h * 41.0)) - 0.5) * 0.5;
		float t = fract(TIME * (0.9 + 0.4 * h) + h * 7.0);
		float d = length(f);
		n += f / (d + 0.01) * sin((d - t * 0.42) * 62.0) * smoothstep(0.07, 0.0, abs(d - t * 0.42)) * (1.0 - t);
	}
	return n;
}
