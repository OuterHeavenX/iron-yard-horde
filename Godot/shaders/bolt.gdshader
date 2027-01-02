shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
// Alien plasma: a white-hot ball in a coloured shell
varying vec3 c;
void vertex() {
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float s = length(MODEL_MATRIX[0].xyz);
	v.xy += VERTEX.xy * s * (1.0 + 0.12 * sin(TIME * 31.0 + MODEL_MATRIX[3].x * 3.0));
	c = COLOR.rgb;
	c *= 0.35 + 0.65 * air_view(v.xyz, PROJECTION_MATRIX).a;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float g = max(0.0, 1.0 - d);
	ALBEDO = c * (g * g * 1.6) + vec3(1.0) * smoothstep(0.32, 0.12, d) * 1.6;
	ALPHA = 1.0;
}
