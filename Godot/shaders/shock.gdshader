shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Air being pushed: the wave of a blast, and the shimmer over a fire, bend the picture behind them (ULTRA).
// origin: where   x column length: how wide   INSTANCE_CUSTOM  x: born (whole seconds)  y: how long  z: 0 a wave, 1 heat  w: born (the rest)
#include "screen.gdshaderinc"
#include "born.gdshaderinc"
varying float t;
varying float style;
varying float from_you;
void vertex() {
	t = age_of(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.w) / INSTANCE_CUSTOM.y;
	style = INSTANCE_CUSTOM.z;
	float s = length(MODEL_MATRIX[0].xyz);
	if (t < 0.0 || t >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		if (style < 0.5) s *= 0.12 + 0.88 * (1.0 - pow(1.0 - t, 2.2));
		vec4 e = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
		e.xy += VERTEX.xy * s;
		e.z += min(s * 0.25, -e.z * 0.4);
		from_you = -e.z;
		POSITION = PROJECTION_MATRIX * e;
	}
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 0.999) discard;
	vec2 push;
	float a;
	if (style < 0.5) {
		float ring = exp(-pow((r - 0.80) / 0.11, 2.0));
		push = p / max(r, 0.01) * ring * 0.050 * (1.0 - t);
		a = ring * (1.0 - t);
	} else {
		float n = textureLod(noise, UV * 0.06 + vec2(0.0, TIME * 0.11), 0.0).b;
		vec2 w = vec2(sin(UV.y * 34.0 - TIME * 9.0 + UV.x * 9.0), cos(UV.y * 23.0 - TIME * 7.0 + UV.x * 21.0));
		a = smoothstep(1.0, 0.35, r) * smoothstep(0.0, 0.15, t) * smoothstep(1.0, 0.8, t) * (0.9 + 0.1 * n);
		push = w * 0.0035 * a;
	}
	if (a < 0.02) discard;
	push *= vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0);
	vec2 uv = SCREEN_UV - push;
	// Never smear in something that stands in front of the wave
	if (metres(textureLod(deep, uv, 0.0).r, PROJECTION_MATRIX) < from_you) uv = SCREEN_UV;
	ALBEDO = shown_at(uv) * (1.0 + (style < 0.5 ? a * 0.25 : 0.0));
	ALPHA = clamp(a * 3.0, 0.0, 1.0);
}
