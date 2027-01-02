shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Solid gold, for the trophies. Mirrors the sky, and a warm lamp over the shelf.
#include "ambient.gdshaderinc"
#include "air.gdshaderinc"
uniform float studio = 0.0;          // 1: for taking its picture, away from any sky
varying vec3 wn;
varying vec3 wp;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 r = reflect(-v, n);
	float fr = pow(1.0 - max(dot(n, v), 0.0), 3.0);
	vec3 tone = mix(vec3(1.0, 0.56, 0.125), vec3(1.0, 0.84, 0.46), fr);
	vec3 lamp = normalize(mix(vec3(0.25, 0.80, -0.55), vec3(-0.45, 0.75, 0.62), studio));
	float bar = smoothstep(0.45, 0.62, r.y) * (1.0 - smoothstep(0.80, 0.92, r.y));
	vec3 env = mix(sky_mirror(r, 1.6) * 0.95, mix(vec3(0.16, 0.10, 0.07), vec3(0.42, 0.45, 0.55), smoothstep(-0.3, 0.7, r.y)), studio);
	env += vec3(1.25, 1.05, 0.80) * bar;
	env += studio * (vec3(0.55) * smoothstep(-0.2, 0.9, r.z) + vec3(0.8) * smoothstep(0.55, 0.8, -r.x) * (1.0 - smoothstep(0.8, 0.95, -r.x)));
	float spec = pow(max(dot(n, normalize(lamp + v)), 0.0), 70.0);
	ALBEDO = tone * (env + 0.10 + 0.34 * max(dot(n, lamp), 0.0)) + vec3(1.0, 0.86, 0.60) * spec * 1.3;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
