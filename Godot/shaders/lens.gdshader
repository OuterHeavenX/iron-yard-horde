shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Corners, folds and the ground right under things are darker, because less light finds its way in. Worked out for the
// whole picture at once, from how deep everything is. Drawn after all solid things and before smoke, fire and glass.
#include "screen.gdshaderinc"
#include "air.gdshaderinc"
uniform float strength = 0.80;
uniform float size = 0.75;             // metres

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float raw = textureLod(deep, SCREEN_UV, 0.0).r;
	float d = metres(raw, PROJECTION_MATRIX);
	if (d > 75.0 || d < 0.55) discard;
	float to_m = d * d * 2.0 / PROJECTION_MATRIX[3][2];       // a step in the depth picture, in metres at this distance
	float px_m = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);          // how big a pixel is there
	float span = min(size / px_m, VIEWPORT_SIZE.y * 0.16);
	ivec2 at = ivec2(FRAGCOORD.xy);
	// How steeply the surface runs away from us: seen at a flat angle, a kerb is a big step in depth but still a small one
	float l0 = raw - texelFetch(deep, at - ivec2(1, 0), 0).r;
	float r0 = texelFetch(deep, at + ivec2(1, 0), 0).r - raw;
	float u0 = raw - texelFetch(deep, at - ivec2(0, 1), 0).r;
	float d0 = texelFetch(deep, at + ivec2(0, 1), 0).r - raw;
	vec2 slope = vec2(abs(l0) < abs(r0) ? l0 : r0, abs(u0) < abs(d0) ? u0 : d0) * to_m / px_m;
	float flat_on = inversesqrt(1.0 + dot(slope, slope));
	float a = grain(FRAGCOORD.xy) * 6.2831853;
	float dark = 0.0;
	for (int i = 0; i < 5; i++) {
		float r = (float(i) + 0.6) / 5.0;
		// Whole pixels, and the same step both ways: on anything flat the two cancel out exactly
		ivec2 o = ivec2(floor(vec2(cos(a), sin(a)) * span * r + 0.5));
		a += 2.3999632;
		float l = length(vec2(o)) * px_m;
		float u = (texelFetch(deep, at + o, 0).r - raw) * to_m;
		float v = (texelFetch(deep, at - o, 0).r - raw) * to_m;
		float w = size * 1.5 / flat_on;                   // something far in front of it says nothing about the light here
		if (u < w && v < w && l > 0.0) dark += clamp(((u + v) * 0.5 * flat_on - 0.015) / (l * 0.75 + 0.03), 0.0, 1.0) * (1.0 - 0.35 * r);
	}
	dark = dark / 5.0;
	// The neighbours tried other directions: take the average of four pixels
	vec2 odd = 1.0 - 2.0 * mod(floor(FRAGCOORD.xy), 2.0);
	dark += 0.5 * odd.x * dFdx(dark);
	dark += 0.5 * odd.y * dFdy(dark);
	float k = clamp((1.0 - exp(-dark * 2.4)) * strength, 0.0, 0.80) * air_at(SCREEN_UV, d).a * (1.0 - smoothstep(45.0, 75.0, d));
	if (k < 0.01) discard;
	vec3 c = shown_at(SCREEN_UV);
	float l = dot(c, vec3(0.3, 0.5, 0.2));
	ALBEDO = c * (1.0 - k * (1.0 - 0.75 * smoothstep(0.25, 1.1, l))) * mix(vec3(1.0), vec3(0.94, 0.96, 1.04), k);
	ALPHA = 1.0;
}
