shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
#include "air.gdshaderinc"
// Soft contact shadow under each enemy that is too far away for a real one
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.012, 0.010, 0.018);
	ALPHA = 0.62 * smoothstep(1.0, 0.15, d);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
