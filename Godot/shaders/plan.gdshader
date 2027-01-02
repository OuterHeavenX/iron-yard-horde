shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;
#include "air.gdshaderinc"
// A building that is not there yet: the plan of it in blue light, and the line that builds it going up.
uniform vec4 tint : source_color = vec4(0.14, 0.66, 1.0, 1.0);
uniform float strength = 1.0;
uniform float top = 99.0;          // metres above the ground that are finished
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float rim = pow(1.0 - abs(dot(v, normalize(wn))), 2.0);
	float lines = smoothstep(0.55, 1.0, sin(wp.y * 34.0 - TIME * 3.0) * 0.5 + 0.5);
	float sweep = exp(-abs(fract(TIME * 0.22) * 6.5 - 0.5 - wp.y) * 3.5);
	float k = (0.10 + rim * 0.55 + lines * 0.12 + sweep * 0.45) * strength;
	if (wp.y < top) {
		k = 0.0;
	}
	float line = exp(-abs(wp.y - top) * 9.0) * step(top, 90.0);
	ALBEDO = tint.rgb * (1.15 + rim * 0.9 + sweep * 0.8 + line * 2.0);
	ALPHA = clamp(k + line * 1.2, 0.0, 0.92);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
