shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Light standing over something worth picking up
uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 1.0;
varying float near;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	to.y = 0.0;
	float dist = length(to);
	near = 0.35 + 0.65 * smoothstep(1.5, 8.0, dist);
	vec3 f = to / max(dist, 0.01);
	vec3 p = at + vec3(f.z, 0.0, -f.x) * VERTEX.x * (0.6 + dist * 0.012) + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float up = 1.0 - UV.y;
	float core = exp(-x * x * 90.0) * 0.9 + exp(-x * x * 9.0) * 0.35 * (1.0 - x);
	float flow = 0.7 + 0.3 * sin(up * 40.0 - TIME * 6.0 + x * 3.0);
	ALBEDO = near * color * core * flow * pow(1.0 - up, 1.6) * strength + color * exp(-x * x * 4.0 - up * 26.0) * 0.5 * strength * (1.0 - x);
	ALPHA = 1.0;
}
