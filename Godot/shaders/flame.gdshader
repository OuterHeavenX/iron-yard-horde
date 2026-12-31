shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Barrel and wreck fires, from a simulated loop of 36 pictures (Tools/simulate_fire.py). INSTANCE_CUSTOM.x: phase
uniform sampler2D strip : filter_linear_mipmap, repeat_disable;
varying float phase;
varying float far_fade;
void vertex() {
	phase = INSTANCE_CUSTOM.x;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	to.y = 0.0;
	far_fade = 1.0 - smoothstep(150.0, 230.0, length(to));
	vec3 f = normalize(to + vec3(0.0001));
	vec3 r = vec3(f.z, 0.0, -f.x);
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 w = at + (r * VERTEX.x * 1.45 + vec3(0.0, VERTEX.y * 1.25, 0.0)) * s;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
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
	float h = a.r * a.r;
	vec3 c = vec3(1.0, 0.20, 0.03) * h * 2.6 + vec3(1.0, 0.46, 0.09) * smoothstep(0.10, 0.60, h) * 2.4 + vec3(1.0, 0.86, 0.55) * smoothstep(0.42, 1.0, h) * 2.6;
	ALBEDO = (c + vec3(0.03) * a.a) * far_fade;
	ALPHA = a.a * 0.75 * far_fade;
}
