shader_type spatial;
render_mode cull_back, unshaded, shadows_disabled;
#include "world.gdshaderinc"
#include "air.gdshaderinc"

// The houses beyond the edge of the map: the same walls and windows, worked out the short way. Nobody gets near them.
varying flat vec4 fac;
varying vec3 lit;
uniform float walls = 1.0;              // 1: walls with windows, 0: roofs and the rest

void vertex() {
	layer = floor(UV2.x + 0.001);
	tint = unpack_tint(UV2.y);
	fac = walls > 0.5 ? CUSTOM0 : vec4(1.0);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lit = sky_ambient(n) * 1.15 + sun_tone * 2.8 / PI_ * max(0.0, dot(n, vec3(-0.835, 0.335, -0.436)));
}

void fragment() {
	vec2 m = UV;
	if (walls < 0.5) {
		ALBEDO = texture(albedo_arr, vec3(m, layer)).rgb * tint * lit;
	} else {
		vec2 cs = fac.xy;
		vec2 id = floor(m / cs);
		vec2 f = m - id * cs;
		float px = max(length(dFdx(m)), length(dFdy(m)));
		float house = fract(fac.w * 77.7);
		vec2 lo = vec2(0.70, 0.80);
		vec2 hi = vec2(cs.x - 0.70, 2.70);
		vec2 d = min(f - lo, hi - f);
		float glass = smoothstep(-px, px, min(d.x, d.y));
		vec2 h = vec2(hash12(id + vec2(fac.w * 61.7, fac.w * 17.3 + 5.0)));
		h.y = fract(h.x * 57.31 + 0.17);
		float on = step(h.y, 0.34 * (0.30 + 1.25 * house));
		vec3 wall = texture(albedo_arr, vec3(m.x * 0.33, -m.y * 0.33, layer)).rgb * tint * 1.05;
		vec3 room = mix(vec3(1.0, 0.58, 0.24), vec3(1.0, 0.76, 0.46), step(0.45, fract(h.x * 131.7))) * on * (0.32 + 0.30 * fract(h.x * 131.7));
		ALBEDO = mix(wall * lit, vec3(0.035, 0.036, 0.045) + lit * 0.05 + room, glass);
	}
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
