shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
#include "air.gdshaderinc"
// The dark under a parked car. The instance's scale is its size
varying vec2 half_;
varying float far;
void vertex() {
	half_ = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz)) * 0.5;
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	far = 1.0 - smoothstep(60.0, 100.0, -p.z);
	p.xyz *= 0.996;
	POSITION = PROJECTION_MATRIX * p;
}
void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0 * half_;
	float d = length(max(p - half_ + 0.75, 0.0)) - 0.35;
	ALBEDO = vec3(0.0);
	ALPHA = 0.80 * smoothstep(0.42, -0.28, d) * far;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
