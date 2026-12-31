shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Tall marker beam, visible from anywhere on the map
uniform vec3 color : source_color = vec3(0.2, 0.9, 1.0);
uniform float strength = 1.0;
varying float dist;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - at;
	to.y = 0.0;
	dist = length(to);
	vec3 f = to / max(dist, 0.01);
	vec3 r = vec3(f.z, 0.0, -f.x);
	float w = 0.35 + dist * 0.012;
	vec3 p = at + r * VERTEX.x * w + vec3(0.0, VERTEX.y, 0.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
}
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float core = exp(-x * x * 40.0) * 1.1 + exp(-x * x * 5.0) * 0.28 * (1.0 - x);
	float up = 1.0 - UV.y;
	float flow = 0.75 + 0.25 * sin(up * 90.0 - TIME * 7.0);
	ALBEDO = color * core * flow * pow(1.0 - up, 1.4) * strength * smoothstep(3.0, 14.0, dist);
	ALPHA = 1.0;
}
