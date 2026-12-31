shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A power-up: an icon that always faces you, turning in its own light
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform float tile = 0.0;
uniform vec3 tone : source_color = vec3(1.0);
uniform float halo = 0.0;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = normalize(CAMERA_POSITION_WORLD - at);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	vec3 u = cross(to, r);
	float s = 1.0 + 0.05 * sin(TIME * 5.0);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at + (r * VERTEX.x + u * VERTEX.y) * s, 1.0));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (halo > 0.5) {
		float a = atan(p.y, p.x);
		float rays = 0.55 + 0.45 * sin(a * 9.0 + TIME * 1.3) * sin(a * 5.0 - TIME * 0.8);
		ALBEDO = tone * (exp(-r * r * 5.0) * 0.55 + rays * smoothstep(1.0, 0.25, r) * 0.30) * step(r, 1.0);
	} else {
		float k = texture(sheet, vec2((UV.x + tile) / 5.0, UV.y)).r;
		float ring = smoothstep(0.80, 0.84, r) * smoothstep(0.96, 0.92, r);
		ALBEDO = mix(tone, vec3(1.0), 0.45) * k * 1.25 + tone * (ring * 1.1 + step(r, 0.82) * 0.16);
	}
	ALPHA = 1.0;
}
