shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
// Soft glow around lamps and alien light. COLOR: light colour
varying vec3 c;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec4 v = VIEW_MATRIX * vec4(at, 1.0);
	float d = length(v.xyz);
	v.xyz *= 1.0 - min(0.6 / d, 0.4);        // step in front of the lamp glass
	v.xy += VERTEX.xy * s * (0.7 + d * 0.012);
	c = COLOR.rgb * (1.0 - smoothstep(160.0, 260.0, d)) * smoothstep(1.0, 6.0, d);
	c *= air_view(v.xyz, PROJECTION_MATRIX).a;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float g = max(0.0, 1.0 - d);
	ALBEDO = c * (g * g * 0.30 + pow(g, 7.0) * 1.6);
	ALPHA = 1.0;
}
