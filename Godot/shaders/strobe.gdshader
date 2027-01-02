shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
// The flare round a flashing light. INSTANCE_CUSTOM.x: phase, y: 0 first half, 0.5 second half
varying vec3 c;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec4 v = VIEW_MATRIX * vec4(at, 1.0);
	float d = length(v.xyz);
	float t = fract(TIME * 1.5 + INSTANCE_CUSTOM.x);
	float mine = INSTANCE_CUSTOM.y < 0.25 ? step(t, 0.5) : step(0.5, t);
	float k = pow(sin(fract(t * 2.0) * 3.14159), 2.0) * mine;
	v.xyz *= 1.0 - min(0.5 / d, 0.3);
	v.xy += VERTEX.xy * vec2(5.2, 3.0) * (0.5 + 0.5 * k) * (1.0 + d * 0.012);
	c = COLOR.rgb * k * (1.0 - smoothstep(150.0, 230.0, d));
	c *= air_view(v.xyz, PROJECTION_MATRIX).a;
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float g = max(0.0, 1.0 - d);
	float streak = max(0.0, 1.0 - abs(p.y) * 14.0) * max(0.0, 1.0 - abs(p.x));
	ALBEDO = c * (g * g * 0.5 + pow(g, 8.0) * 3.0 + streak * streak * 0.8);
	ALPHA = 1.0;
}
