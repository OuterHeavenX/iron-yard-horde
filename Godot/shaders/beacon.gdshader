shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
#include "air.gdshaderinc"
// Light bars on police cars and ambulances. COLOR.a  1: flashes, 0: always lit, 0.5: plastic. INSTANCE_CUSTOM.w: phase
varying vec3 c;
void vertex() {
	float t = fract(TIME * 1.5 + INSTANCE_CUSTOM.w);
	float mine = VERTEX.x < 0.0 ? step(t, 0.5) : step(0.5, t);
	float k = pow(sin(fract(t * 2.0) * 3.14159), 2.0) * mine;
	float up = 0.55 + 0.45 * NORMAL.y;
	c = COLOR.a > 0.75 ? COLOR.rgb * (0.10 + k * 7.0) * up : (COLOR.a < 0.25 ? COLOR.rgb * 1.6 * up : COLOR.rgb);
}
void fragment() {
	ALBEDO = c;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
