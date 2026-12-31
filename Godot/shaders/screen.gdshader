shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// One of the small screens on the dashboard
uniform sampler2D tex : source_color, filter_linear;
uniform vec2 part = vec2(0.0, 1.0);
#include "cabin.gdshaderinc"
void vertex() {
	POSITION = cabin_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
}
void fragment() {
	vec2 uv = vec2(part.x + UV.x * part.y, UV.y);
	vec3 c = texture(tex, uv).rgb;
	float line = 0.86 + 0.14 * sin(UV.y * 260.0);
	vec2 e = abs(UV - 0.5) * 2.0;
	float edge = 1.0 - 0.45 * pow(max(e.x, e.y), 6.0);
	float on = smoothstep(0.0, 0.6, cabin.z) * step(abs(UV.y - 0.5), 0.02 + cabin.z);
	ALBEDO = (c * line * edge * 1.35 + vec3(0.0, 0.02, 0.03)) * on;
}
