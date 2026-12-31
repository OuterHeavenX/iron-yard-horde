shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// Dark blue glass with a grid, a slow sweep and a thin frame: the console by the generator and the sign over the gate.
uniform vec2 size = vec2(1.66, 0.80);     // metres
uniform float frame = 0.017;
void fragment() {
	vec2 u = UV;
	vec2 cells = floor(size / size.y * 10.0);
	vec2 g = abs(fract(u * cells) - 0.5);
	float grid = smoothstep(0.47, 0.5, max(g.x, g.y));
	float sweep = pow(1.0 - fract(u.y + TIME * 0.12), 14.0);
	vec2 e = min(u, 1.0 - u) * size;
	float edge = smoothstep(frame * 1.3, frame * 0.7, min(e.x, e.y));
	float lines = 0.9 + 0.1 * sin(u.y * 420.0);
	ALBEDO = (vec3(0.012, 0.045, 0.085) + vec3(0.05, 0.22, 0.32) * (grid * 0.28 + sweep * 0.5) + vec3(0.10, 0.62, 0.85) * edge) * lines;
}
