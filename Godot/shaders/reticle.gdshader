shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Reflex sight picture: ring and dot
uniform vec3 color : source_color = vec3(1.0, 0.16, 0.06);
uniform float strength = 1.0;
global uniform vec4 vm_state;
void vertex() {
	vec4 p = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	p.xy *= vm_state.x;
	POSITION = p;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ring = smoothstep(0.055, 0.02, abs(r - 0.72));
	float cut = step(0.16, min(abs(p.x), abs(p.y)));
	float tick = smoothstep(0.045, 0.015, min(abs(p.x), abs(p.y))) * step(0.72, r) * step(r, 0.96);
	float dotc = smoothstep(0.10, 0.05, r);
	ALBEDO = color * (ring * cut * 0.8 + tick * 0.8 + dotc * 1.8 + exp(-r * r * 6.0) * 0.12) * strength;
	ALPHA = 1.0;
}
