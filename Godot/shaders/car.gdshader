shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, ambient_light_disabled;
// Vehicles. One page of the city's texture layers for each kind; its alpha says where the paint is, and COLOR which paint.
// Everything is worked out here in one pass: sun and sky as baked for this spot, neon from the wet street, lacquer, glass.
// INSTANCE_CUSTOM  x: sun on the front, y: sun on the back, z: how burnt, w: spare
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray nre_arr : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float page = 31.0;
uniform float mirrors = 1.0;
uniform float rusty = 0.0;              // 1: a burnt-out shell
uniform float cut = 0.0;                // 1: lettering, where the page's alpha is what to keep
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "street.gdshaderinc"
#include "air.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
varying vec3 wt;
varying vec3 wb;
varying flat vec3 lacquer;
varying float sunny;
varying float burnt;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wt = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	wb = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	lacquer = COLOR.rgb;
	sunny = mix(INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.x, clamp(VERTEX.z / 4.0 + 0.5, 0.0, 1.0));
	burnt = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec4 a = texture(albedo_arr, vec3(UV, page));
	vec4 q = texture(nre_arr, vec3(UV, page));
	if (cut > 0.5) {
		if (a.a < 0.45) discard;
		a.a = 0.0;
		q = vec4(0.5, 0.5, 0.5, 0.0);
	}
	vec3 base = a.rgb * mix(vec3(1.0), lacquer * 0.84, a.a);
	if (rusty > 0.5) base = mix(vec3(dot(base, vec3(0.35, 0.45, 0.20))), base, 0.38) * vec3(0.62, 0.60, 0.60);       // soot over rust
	vec2 d = (q.rg - 0.5) * 2.4;
	vec3 n = normalize(wt * d.x + wb * d.y + wn);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float rough = q.b;
	float metal = q.a;
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	vec4 lg = texture(light_grid, (wp.xz + n.xz * 1.1 - world_rect.xy) * world_rect.zw);
	vec3 lamps = lg.rgb * lg.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.85);
	vec3 l = normalize(vec3(-0.835, 0.335, -0.436));
	vec3 sunc = sun_tone * 2.0 * sunny;
	float ndl = max(dot(n, l), 0.0);
	vec3 air = sky_ambient(n) * (0.45 + 0.65 * lg.a);
	vec3 col = base * ((air + lamps * (0.72 + 0.28 * n.y)) * (1.0 - metal * 0.75) + sunc * ndl * (1.0 - metal) * 0.62 + flashes(wp, n, CAMERA_POSITION_WORLD));
	// White paint in a flashlight keeps its shape: the brightest parts are squeezed together
	float top = max(col.r, max(col.g, col.b)) - 0.42;
	if (top > 0.0) col *= (0.42 + top / (1.0 + top * 1.7)) / (0.42 + top);
	vec3 f0 = mix(vec3(0.045), base, metal);
	vec3 h = normalize(l + v);
	float r2 = max(rough * rough, 0.01);
	float ndh = max(dot(n, h), 0.0);
	float g = ndh * ndh * (r2 * r2 - 1.0) + 1.0;
	col += f0 * sunc * ndl * min(r2 * r2 / (g * g * (r2 * 4.0 + 2.0) * 0.3 + 0.0001), 14.0);
	// Lacquer and glass mirror the street
	vec3 r = reflect(-v, n);
	float shine = (1.0 - rough) * (1.0 - rough);
	vec3 seen;
	if (r.y > 0.02) {
		seen = mirrors > 0.5 && shine > 0.22 ? street_mirror(wp, r, 0.10 + rough * 0.6, air) : sky_mirror(r, rough * 6.0);
	} else {
		vec4 far = textureLod(light_grid, (wp.xz + r.xz * 2.6 - world_rect.xy) * world_rect.zw, 1.0);
		seen = far.rgb * far.rgb * 0.55 * lamp_power + sky_ambient(vec3(0.0, 1.0, 0.0)) * 0.10 * far.a;
	}
	col += seen * (f0 + (1.0 - f0) * pow(1.0 - ndv, 5.0) * shine) * mix(0.35, 1.35, shine) * (0.4 + 0.6 * lg.a);
	vec3 tr = torch(wp, v);
	col += tr * (f0 * 2.0 + 0.05) * pow(ndv, 4.0 + 90.0 * shine) * shine * 2.6;
	col = mix(col, col * vec3(0.10, 0.09, 0.085), burnt);
	ALBEDO = frosted(col, wp, n);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
