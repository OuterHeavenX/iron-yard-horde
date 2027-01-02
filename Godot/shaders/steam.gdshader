shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Steam from a drain, or smoke above a fire. INSTANCE_CUSTOM.x: phase, y: 0 steam, 1 smoke. Coloured by the lamps around it
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
#include "ambient.gdshaderinc"
#include "air.gdshaderinc"
varying float phase;
varying float smoke;
varying vec3 light_;
varying float fade;
void vertex() {
	phase = INSTANCE_CUSTOM.x;
	smoke = INSTANCE_CUSTOM.y;
	vec3 at = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 to = CAMERA_POSITION_WORLD - at;
	to.y = 0.0;
	float d = length(to);
	fade = smoothstep(1.5, 5.0, d) * (1.0 - smoothstep(mix(60.0, 150.0, smoke), mix(95.0, 230.0, smoke), d));
	vec3 f = normalize(to + vec3(0.0001));
	vec3 r = vec3(f.z, 0.0, -f.x);
	float tall = mix(3.6, 9.0, smoke);
	float v = VERTEX.y + 0.5;
	vec3 w = at + r * VERTEX.x * s * mix(1.5, 3.4, v) * mix(1.0, 1.5, smoke) + vec3(0.35 * v * v, v, 0.18 * v * v) * tall * s * vec3(0.35 * tall, 1.0, 0.35 * tall);
	vec4 lg = textureLod(light_grid, (at.xz - world_rect.xy) * world_rect.zw, 1.5);
	vec3 l = lg.rgb * lg.rgb * 4.0 * lamp_power;
	light_ = l / (1.0 + l * 0.35) * 0.75 + sky_ambient(vec3(0.0, 1.0, 0.0)) * 0.55;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
}
float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(12.99, 78.23)), dot(i + vec2(1, 0), vec2(12.99, 78.23)), dot(i + vec2(0, 1), vec2(12.99, 78.23)), dot(i + vec2(1), vec2(12.99, 78.23)))) * 43758.5);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
void fragment() {
	if (fade < 0.01) discard;
	float t = TIME * mix(0.55, 0.38, smoke) + phase * 23.0;
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	vec2 q = vec2(p.x * mix(2.6, 3.4, p.y) + phase * 9.0, p.y * 2.2 - t);
	float n = n2(q * 1.6) * 0.5 + n2(q * 3.7 + 3.1) * 0.3 + n2(q * 8.0 + 7.7) * 0.2;
	float d = abs(p.x + (n - 0.5) * 0.45 * p.y) * 2.0;
	float body = smoothstep(1.0, 0.15, d + 0.12) * smoothstep(0.0, 0.10, p.y) * smoothstep(1.0, 0.35, p.y);
	body *= smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float a = clamp(body * smoothstep(0.30, 0.72, n + 0.12), 0.0, 1.0) * fade;
	vec3 fire = vec3(1.0, 0.36, 0.10) * smoothstep(0.35, 0.0, p.y) * 0.8 * smoke;
	ALBEDO = mix(light_ * 0.85, light_ * 0.14 + fire, smoke);
	ALPHA = a * mix(0.42, 0.62, smoke);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
