shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
// Light hanging in the damp air round a neon sign. COLOR: its colour; the instance's scale: width and height
varying vec3 c;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 s = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec4 v = VIEW_MATRIX * vec4(at, 1.0);
	float d = length(v.xyz);
	v.xyz *= 1.0 - min(0.7 / d, 0.3);
	v.xy += VERTEX.xy * s * (1.0 + d * 0.006);
	c = COLOR.rgb * (1.0 - smoothstep(110.0, 200.0, d)) * smoothstep(0.6, 5.0, d);
	c *= air_view(v.xyz, PROJECTION_MATRIX).a;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float d = length(max(p - vec2(0.42, 0.42), 0.0)) / 0.58;
	float g = max(0.0, 1.0 - d);
	ALBEDO = c * g * g * 0.30;
	ALPHA = 1.0;
}
