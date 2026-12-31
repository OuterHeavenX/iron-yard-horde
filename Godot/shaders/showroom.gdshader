shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// A gun on show in the shop: the same gun, but lit by three lamps in a dark room.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nre_tex : filter_linear_mipmap_anisotropic;
uniform float glow_scale = 1.0;
uniform vec3 element = vec3(0.0);
#include "camo.gdshaderinc"
varying vec3 wn;
varying vec3 wt;
varying vec3 wb;
varying vec3 wv;
varying vec3 mp;
varying vec3 mn;

void vertex() {
	mp = VERTEX;
	mn = NORMAL;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wt = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	wb = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	wv = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The room as the metal sees it: a long lamp above, a cool one behind, warm floor
vec3 room(vec3 d, float blur) {
	float w = 0.05 + blur * 0.35;
	vec3 c = mix(vec3(0.10, 0.065, 0.05), vec3(0.10, 0.12, 0.19), smoothstep(-0.4, 0.5, d.y));
	c += vec3(2.5, 2.35, 2.1) * smoothstep(0.62 - w, 0.62 + w, d.y) * (1.0 - smoothstep(0.86 - w, 0.90 + w, d.y)) / (1.0 + blur * 2.2);
	c += vec3(0.35, 0.62, 1.15) * smoothstep(0.55 - w, 0.62 + w, d.x) * smoothstep(-0.3, 0.2, d.y) / (1.0 + blur);
	c += vec3(1.0, 0.55, 0.25) * smoothstep(0.70 - w, 0.74 + w, -d.x) * (1.0 - smoothstep(0.1, 0.5, d.y)) * 0.6 / (1.0 + blur);
	return c;
}

vec3 lamp(vec3 n, vec3 v, vec3 l, vec3 c, vec3 base, vec3 f0, float rough, float metal) {
	float ndl = max(dot(n, l), 0.0);
	vec3 h = normalize(l + v);
	float r2 = rough * rough;
	float d = pow(max(dot(n, h), 0.0), 2.0) * (r2 * r2 - 1.0) + 1.0;
	return c * ndl * (base * (1.0 - metal) + f0 * min(r2 * r2 / (d * d * (r2 * 4.0 + 2.0) * 0.3 + 0.0001), 9.0));
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec4 q = texture(nre_tex, UV);
	vec2 t = q.rg * 2.0 - 1.0;
	vec3 n = normalize(wt * t.x + wb * t.y + wn * sqrt(max(0.0, 1.0 - dot(t, t))));
	vec3 v = normalize(wv);
	float rough = clamp(q.b, 0.08, 1.0);
	float metal = q.a;
	vec3 base = a.rgb * 1.1;
	vec3 shine = vec3(0.0);
	if (camo.x > 0.5) {
		paint(mp, mn, base, rough, metal, shine, a.a);
	}
	vec3 f0 = mix(vec3(0.045), base, metal);
	vec3 col = base * (1.0 - metal * 0.7) * mix(vec3(0.20, 0.15, 0.13), vec3(0.42, 0.46, 0.58), n.y * 0.5 + 0.5);
	col += lamp(n, v, normalize(vec3(-0.45, 0.85, 0.50)), vec3(1.75, 1.65, 1.5), base, f0, rough, metal);
	col += lamp(n, v, normalize(vec3(0.85, 0.30, 0.10)), vec3(0.55, 0.85, 1.40), base, f0, rough, metal);
	col += lamp(n, v, normalize(vec3(-0.10, -0.55, 0.85)), vec3(0.55, 0.36, 0.24), base, f0, rough, metal);
	float fr = pow(1.0 - max(dot(n, v), 0.0), 5.0);
	col += room(reflect(-v, n), rough) * (f0 + (1.0 - rough) * fr * 0.4) * 1.15;
	col += shine + a.rgb * a.a * glow_scale * 2.4 + element * smoothstep(0.45, 1.0, 1.0 - max(dot(n, v), 0.0)) * 0.8;
	ALBEDO = col;
}
