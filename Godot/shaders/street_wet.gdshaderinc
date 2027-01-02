// Where the street is under water (x) and where it is merely wet (y). The ground, the pavements and the mirror that
// lies over both have to agree on this. s: surfaces (r pavers, g earth, b alien growth)
vec2 street_wet(vec2 p, float big, float mid, vec4 s, float tiled, float soaked, vec3 tone) {
	float low = mid * 0.62 + big * 0.38 - dot(tone, vec3(mix(0.20, 0.16, tiled)));
	if (tiled > 0.5) {
		float sheen = clamp(clamp(soaked, 0.0, 1.4) * smoothstep(0.15, 0.62, low), 0.0, 1.0);
		return vec2(smoothstep(0.76 - 0.13 * soaked, 0.83 - 0.12 * soaked, low) * sheen, sheen);
	}
	float tar = 1.0 - max(s.g, s.b);
	float damp = clamp(soaked, 0.0, 1.4) * mix(0.62, 1.0, tar) * (1.0 - s.b);
	return vec2(smoothstep(0.70 - 0.13 * soaked, 0.76 - 0.12 * soaked, low) * min(1.0, damp), clamp(damp * smoothstep(0.12, 0.60, low), 0.0, 1.0));
}

// Rings from raindrops
vec2 wet_rings(vec2 p, float t0) {
	vec2 n = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (1.9 + float(i) * 1.1) + float(i) * 5.3;
		vec2 c = floor(q);
		float h = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
		vec2 f = q - c - 0.5 - (vec2(fract(h * 17.0), fract(h * 41.0)) - 0.5) * 0.5;
		float t = fract(t0 * (0.9 + 0.4 * h) + h * 7.0);
		float d = length(f);
		n += f / (d + 0.01) * sin((d - t * 0.42) * 62.0) * smoothstep(0.07, 0.0, abs(d - t * 0.42)) * (1.0 - t);
	}
	return n;
}
