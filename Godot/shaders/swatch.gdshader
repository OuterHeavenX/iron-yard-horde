shader_type canvas_item;
// A sample of a camo
#include "camo.gdshaderinc"
uniform vec2 span = vec2(0.24, 0.13);
void fragment() {
	vec3 c = vec3(0.022);
	float r = 0.5;
	float m = 0.0;
	vec3 g = vec3(0.0);
	paint(vec3(0.0, UV.y * span.y, UV.x * span.x + 0.05), vec3(1.0, 0.0, 0.0), c, r, m, g, 0.0);
	float light = 1.5 - 0.9 * UV.y;
	vec3 o = c * light * (m > 0.5 ? 0.55 : 1.5) + g;
	if (m > 0.5) {
		o += vec3(1.0, 0.80, 0.45) * exp(-pow((UV.x * 0.8 + UV.y * 0.5 - 0.55) * 6.0, 2.0)) * 0.9;
	}
	COLOR = vec4(pow(clamp(o, vec3(0.0), vec3(1.0)), vec3(0.4545)), COLOR.a);
}
