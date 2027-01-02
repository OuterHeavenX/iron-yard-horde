shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Small plain things: missiles, shells, supplies. One colour and a glow round the edge.
uniform vec3 color : source_color = vec3(0.3);
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_power = 1.0;
#include "ambient.gdshaderinc"
#include "air.gdshaderinc"
varying vec3 wn;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float rim = pow(1.0 - max(dot(normalize(wn), v), 0.0), 2.0);
	ALBEDO = color * (sky_ambient(wn) + sun_tone * max(dot(wn, vec3(-0.835, 0.335, -0.436)), 0.0) * 1.8) + glow * glow_power * (0.45 + rim * 0.9);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
