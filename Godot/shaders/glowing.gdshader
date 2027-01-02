shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
#include "air.gdshaderinc"
// Neon, lamps and tanks on the buildings in the Yard. The vertex colour is the light: square root of an eighth of it.
uniform float power = 0.80;
varying vec3 c;
void vertex() {
	c = COLOR.rgb * COLOR.rgb * 8.0;
}
void fragment() {
	// Strong light turns white on the screen: keep the colour, and let only the hottest part burn out
	float m = max(c.r, max(c.g, c.b));
	ALBEDO = c / max(m, 0.001) * (m / (1.0 + m * 0.42)) * power;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
