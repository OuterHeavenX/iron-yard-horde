shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Gate shield: walk through it, nothing else can.
uniform vec3 color : source_color = vec3(0.18, 0.62, 1.0);
uniform float pulse = 0.0;
uniform float down = 0.0;            // no power
uniform float shut = 0.0;            // jammed: red, and nobody gets through
uniform vec4 touch = vec4(0.0, 0.0, 0.0, -10.0);
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = vec2(wp.x + wp.z, wp.y) * 1.15;
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 q = abs(g);
	float e = 0.5 - max(dot(q, normalize(r)), q.x);
	vec2 id = p - g;
	float blink = 0.5 + 0.5 * sin(TIME * 1.7 + fract(sin(dot(id, vec2(12.9, 78.2))) * 437.5) * 40.0);
	float line = smoothstep(0.05, 0.0, e);
	float edge = smoothstep(0.42, 0.5, abs(UV.x - 0.5)) + smoothstep(0.36, 0.5, abs(UV.y - 0.5));
	float hit = exp(-pow(abs(distance(wp, touch.xyz) - (TIME - touch.w) * 7.0) * 1.6, 2.0)) * exp(-(TIME - touch.w) * 2.0);
	float sweep = pow(0.5 + 0.5 * sin(wp.y * 2.2 - TIME * 2.0), 8.0) * 0.12;
	float near = 0.12 + 0.88 * smoothstep(1.5, 11.0, distance(wp, CAMERA_POSITION_WORLD));
	vec3 tone = mix(color, vec3(1.0, 0.12, 0.05) * (0.9 + 0.5 * sin(TIME * 6.0)), shut);
	near = mix(near, 0.85, shut);
	ALBEDO = tone * (near * (line * 0.40 + 0.05 + 0.10 * blink * blink + edge * 0.30 + sweep + hit * 1.5) + pulse * 0.8 + shut * 0.10) * mix(1.0, 0.10 * step(0.93, fract(sin(floor(TIME * 13.0) * 12.9898) * 43758.5453)), down);
	ALPHA = 1.0;
}
