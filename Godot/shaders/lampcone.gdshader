shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
// Light caught in the damp air under a street lamp. A flat picture that turns to face you
varying vec3 c;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	float d = length(to);
	vec3 f = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0001));
	vec3 r = vec3(f.z, 0.0, -f.x);
	float v = 0.5 - VERTEX.y;
	vec3 w = at + r * VERTEX.x * 6.4 + vec3(0.0, -v * 5.1, 0.0);
	c = COLOR.rgb * (1.0 - smoothstep(70.0, 130.0, d)) * smoothstep(3.0, 9.0, d);
	vec4 e = VIEW_MATRIX * vec4(w, 1.0);
	c *= air_view(e.xyz, PROJECTION_MATRIX).a;
	POSITION = PROJECTION_MATRIX * e;
}
void fragment() {
	float v = UV.y;
	float x = abs(UV.x - 0.5) * 2.0;
	float wide = 0.05 + 0.95 * v;
	float g = max(0.0, 1.0 - x / wide);
	ALBEDO = c * g * g * (1.0 - v) * (1.0 - v) * 0.20;
	ALPHA = 1.0;
}
