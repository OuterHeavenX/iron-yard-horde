shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// A gun lying in its beam: polished metal in the colour of its rarity, without any textures.
#include "ambient.gdshaderinc"
#include "air.gdshaderinc"
uniform vec3 tone : source_color = vec3(1.0, 0.6, 0.15);
varying vec3 wn;
varying vec3 wp;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float fr = pow(1.0 - max(dot(n, v), 0.0), 2.5);
	vec3 c = tone * (0.10 + 0.16 * (n.y * 0.5 + 0.5)) + sky_mirror(reflect(-v, n), 2.0) * mix(vec3(0.5), tone, 0.6) * 0.8;
	float band = smoothstep(0.90, 1.0, sin(wp.y * 7.0 - TIME * 3.2));
	ALBEDO = c + tone * (fr * 1.9 + band * 0.55);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
