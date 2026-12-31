shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A hole in the air: black in the middle, light bent round its rim, a spinning disc
uniform float size = 1.0;
void vertex() {
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	POSITION = PROJECTION_MATRIX * (mv * vec4(VERTEX * max(size, 0.001), 1.0));
}
void fragment() {
	vec2 p = (UV * 2.0 - 1.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = 0.5 + 0.5 * sin(a * 3.0 + 9.0 / (r + 0.12) - TIME * 9.0);
	float fine = 0.5 + 0.5 * sin(a * 11.0 + 16.0 / (r + 0.10) - TIME * 15.0);
	float disc = smoothstep(0.24, 0.30, r) * (1.0 - smoothstep(0.34, 0.98, r));
	vec3 c = mix(vec3(0.45, 0.16, 1.0), vec3(1.0, 0.55, 0.85), swirl) * disc * (0.35 + 0.9 * swirl * fine);
	c += vec3(0.95, 0.85, 1.0) * exp(-pow((r - 0.255) * 38.0, 2.0)) * 1.7;
	float dark = 1.0 - smoothstep(0.22, 0.26, r);
	ALBEDO = c * size;
	ALPHA = clamp(dark + disc * 0.45, 0.0, 1.0) * size;
}
