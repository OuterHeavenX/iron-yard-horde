shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
#include "air.gdshaderinc"
// Chain-link fence, drawn from its UVs (one unit = 2 m)
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
varying vec2 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 p = UV * 16.0;
	vec2 d = abs(fract(vec2(p.x + p.y, p.x - p.y)) - 0.5);
	float w = fwidth(p.x) + fwidth(p.y);
	float line = 0.44 - min(w * 0.35, 0.16);
	if (max(d.x, d.y) < line) {
		discard;
	}
	vec4 lg = texture(light_grid, (wpos - world_rect.xy) * world_rect.zw);
	ALBEDO = vec3(0.32, 0.33, 0.35);
	METALLIC = 0.6;
	ROUGHNESS = 0.5;
	AO = lg.a;
	EMISSION = ALBEDO * (lg.rgb * lg.rgb * 4.0 * lamp_power + vec3(0.30, 0.30, 0.45) * lg.a);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
