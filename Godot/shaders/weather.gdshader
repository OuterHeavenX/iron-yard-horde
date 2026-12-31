shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Rain, embers, spores or ash in a box that travels with you. All the movement is worked out here.
uniform vec3 box = vec3(26.0, 15.0, 26.0);
uniform vec3 fall = vec3(1.5, -21.0, 0.6);
uniform vec2 size = vec2(0.012, 0.75);
uniform float sway = 0.0;
uniform vec4 color : source_color = vec4(0.7, 0.8, 1.0, 0.2);
uniform float glow = 1.0;
uniform float dot_shape = 0.0;           // 1 soft dot, 0 streak
uniform float twinkle = 0.0;
varying float fade;

void vertex() {
	vec4 q = INSTANCE_CUSTOM;
	vec3 p = q.xyz * box + fall * TIME * (0.75 + 0.5 * q.w);
	p.x += sin(TIME * 0.7 + q.y * 40.0) * sway;
	p.z += cos(TIME * 0.6 + q.x * 40.0) * sway;
	p.y += sin(TIME * 0.9 + q.z * 40.0) * sway * 0.5;
	vec3 cam = CAMERA_POSITION_WORLD;
	p = mod(p - cam + box * 0.5, box) - box * 0.5 + cam;
	vec3 to = normalize(cam - p);
	vec3 axis = normalize(fall);
	vec3 side = normalize(cross(axis, to));
	vec3 up = dot_shape > 0.5 ? cross(to, side) : axis;
	float k = 0.6 + 0.8 * q.w;
	fade = smoothstep(0.5, 2.2, distance(cam, p)) * (1.0 - smoothstep(0.34, 0.5, length((p - cam).xz) / box.x));
	fade *= 1.0 - twinkle * (0.5 + 0.5 * sin(TIME * (1.5 + q.w * 3.0) + q.x * 60.0));
	VERTEX = p + (side * VERTEX.x * size.x + up * VERTEX.y * size.y) * k;
}

void fragment() {
	vec2 u = UV * 2.0 - 1.0;
	float a = dot_shape > 0.5 ? smoothstep(1.0, 0.1, length(u)) : (1.0 - abs(u.x)) * (1.0 - u.y * u.y);
	ALBEDO = color.rgb * glow;
	ALPHA = a * color.a * fade;
}
