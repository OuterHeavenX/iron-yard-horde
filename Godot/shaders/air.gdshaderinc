// The air between you and everything else: how much light hangs in it, and how much gets through.
// scripts/air.gd works it out once for the whole picture, in slices that get thicker with distance; this looks it up.
global uniform sampler2D air_tex : filter_linear, repeat_disable;
global uniform vec4 air_grid;        // tiles across, tiles down, slices - 1 (0: no air), 1 / log(how much deeper each slice is)
global uniform vec4 air_edge;        // half a texel of a tile in x and y, depth of the first slice, spare

vec4 air_slice(float k, vec2 uv) {
	return textureLod(air_tex, (vec2(mod(k, air_grid.x), floor(k / air_grid.x + 0.001)) + uv) / air_grid.xy, 0.0);
}

// rgb: light picked up on the way, a: how much of what lies behind still gets through
vec4 air_at(vec2 uv, float depth) {
	if (air_grid.z < 0.5) return vec4(0.0, 0.0, 0.0, 1.0);
	float s = clamp(log(max(depth, air_edge.z) / air_edge.z) * air_grid.w, 0.0, air_grid.z - 0.001);
	float k = floor(s);
	uv = clamp(uv, air_edge.xy, 1.0 - air_edge.xy);
	return mix(air_slice(k, uv), air_slice(k + 1.0, uv), s - k);
}

// The same, the way FOG wants it. A little noise hides the steps between two shades of dark
vec4 air_fog(vec2 uv, float depth, vec2 px) {
	vec4 a = air_at(uv, depth);
	float w = 1.0 - a.a;
	float n = fract(52.9829189 * fract(dot(px, vec2(0.06711056, 0.00583715)))) - 0.5;
	return vec4(max(a.rgb * (1.0 + n * 0.035) + n * 0.0006, vec3(0.0)) / max(w, 0.0008), w);
}

// For things made of light or smoke: looked up once for each corner. v: where it is, as the camera sees it
vec4 air_view(vec3 v, mat4 p) {
	return air_at(vec2(v.x * p[0][0], -v.y * abs(p[1][1])) / max(-v.z, 0.01) * 0.5 + 0.5, -v.z);
}
