shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "air.gdshaderinc"
// Barrel and wreck fires, from a simulated loop of 36 pictures (Tools/simulate_fire.py). INSTANCE_CUSTOM  x: phase  y: how far it has died down
uniform sampler2D strip : filter_linear_mipmap, repeat_disable;
varying float phase;
varying float far_fade;
varying float low;
varying vec4 haze;
void vertex() {
	phase = INSTANCE_CUSTOM.x;
	low = INSTANCE_CUSTOM.y;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	to.y = 0.0;
	far_fade = 1.0 - smoothstep(150.0, 230.0, length(to));
	vec3 f = normalize(to + vec3(0.0001));
	vec3 r = vec3(f.z, 0.0, -f.x);
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 w = at + (r * VERTEX.x * 1.45 + vec3(0.0, VERTEX.y * 1.25 * (1.0 - low * 0.6), 0.0)) * s;
	vec4 e = VIEW_MATRIX * vec4(w, 1.0);
	haze = air_view(e.xyz, PROJECTION_MATRIX);
	POSITION = PROJECTION_MATRIX * e;
}
vec4 cell(float i, vec2 uv) {
	vec2 c = vec2(mod(i, 6.0), floor(i / 6.0));
	return texture(strip, (c * 170.0 + 2.0 + clamp(uv, 0.008, 0.992) * 170.0) / 1024.0);
}
void fragment() {
	float f = fract(TIME * 0.48 + phase * 7.3) * 36.0;
	float i = floor(f);
	vec2 uv = fract(phase * 13.7) > 0.5 ? vec2(1.0 - UV.x, UV.y) : UV;
	vec4 a = mix(cell(i, uv), cell(mod(i + 1.0, 36.0), uv), fract(f));
	a *= clamp((1.0 - low) * 2.2, 0.0, 1.0);
	float h = a.r * a.r;
	vec3 c = pow(vec3(1.0, 0.42, 0.10), vec3(mix(1.9, 0.60, smoothstep(0.02, 0.85, h)))) * (h * 2.3 + smoothstep(0.35, 1.0, h) * 1.1);
	ALBEDO = ((c + vec3(0.03) * a.a) * haze.a + haze.rgb * a.a * 0.75) * far_fade;
	ALPHA = a.a * 0.75 * far_fade;
}
