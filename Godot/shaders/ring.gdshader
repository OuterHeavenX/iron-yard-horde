shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Rings on the ground. style 0: a warning that fills up, 1: stand here (fills as you do), 2: a wide dashed circle
varying vec3 tone;
varying vec2 how;
void vertex() {
	tone = COLOR.rgb;
	how = INSTANCE_CUSTOM.xy;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float e = max(fwidth(r), 0.002);
	float k = 0.0;
	if (how.y < 0.5) {
		float edge = smoothstep(0.90 - e, 0.92, r) * (1.0 - smoothstep(0.98, 1.0 + e, r));
		float fill = step(r, how.x) * 0.30;
		float cross = step(0.55, r) * step(abs(sin(a * 2.0)), 0.10) * step(r, 0.9);
		k = edge * (0.8 + 0.4 * sin(TIME * 22.0)) + fill + cross * 0.7;
	} else if (how.y < 1.5) {
		float edge = smoothstep(0.88 - e, 0.90, r) * (1.0 - smoothstep(0.94, 0.96 + e, r));
		float done = step(a / 6.2831853 + 0.5, how.x);
		k = edge * (0.45 + 0.9 * done) + exp(-pow((r - 0.9) * 9.0, 2.0)) * 0.12 + 0.05 * (1.0 - r) * step(r, 0.9);
	} else {
		float edge = smoothstep(0.985 - e, 0.989, r) * (1.0 - smoothstep(0.996, 1.0 + e, r));
		k = edge * step(0.5, fract(a * 12.0 + TIME * 0.25)) * 0.8 + exp(-pow((r - 0.985) * 40.0, 2.0)) * 0.10;
	}
	ALBEDO = tone * k * step(r, 1.0 + e);
	ALPHA = 1.0;
}
