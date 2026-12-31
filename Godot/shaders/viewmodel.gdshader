shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
// Your weapon and hands. Lit in one pass from the sky, the sun (dimmed when you stand in shade),
// the lamps around you and your own muzzle flash. Squeezed towards the camera so it never
// pokes through walls, and drawn with its own field of view.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nre_tex : filter_linear_mipmap_anisotropic;
uniform float metal_scale = 1.0;
uniform float glow_scale = 1.0;
uniform vec3 element = vec3(0.0);        // glow of a fire / cryo / shock mod
#include "ambient.gdshaderinc"
#include "camo.gdshaderinc"
global uniform vec4 vm_state;            // x zoom ratio, y sun reaching you, z flash, w heat
global uniform vec4 vm_lamps;           // rgb lamps where you stand, a open sky
varying vec3 wn;
varying vec3 wt;
varying vec3 wb;
varying vec3 vw;
varying vec3 mp;
varying vec3 mn;

void vertex() {
	mp = VERTEX;
	mn = NORMAL;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wt = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	wb = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	vw = normalize((INV_VIEW_MATRIX * vec4(-v.xyz, 0.0)).xyz);
	vec4 p = PROJECTION_MATRIX * v;
	vec4 n = PROJECTION_MATRIX * vec4(0.0, 0.0, -0.06, 1.0);
	p.xy *= vm_state.x;
	p.z = mix(p.z, n.z / n.w * p.w, 0.92);
	POSITION = p;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec4 q = texture(nre_tex, UV);
	vec2 t = q.rg * 2.0 - 1.0;
	vec3 n = normalize(wt * t.x + wb * t.y + wn * sqrt(max(0.0, 1.0 - dot(t, t))));
	vec3 v = normalize(vw);
	float rough = clamp(q.b, 0.08, 1.0);
	float metal = q.a * metal_scale;
	vec3 base = a.rgb;
	float glow = a.a * glow_scale;
	vec3 shine = vec3(0.0);
	if (camo.x > 0.5) {
		paint(mp, mn, base, rough, metal, shine, a.a);
	}
	// sky
	float open_sky = 0.22 + 0.62 * vm_lamps.a;
	vec3 lamps = vm_lamps.rgb / (1.0 + vm_lamps.rgb * 0.8);
	vec3 amb = sky_ambient(n) * open_sky + lamps * (0.55 + 0.30 * n.y);
	vec3 col = base * amb * (1.0 - metal * 0.75);
	// sun
	vec3 l = normalize(vec3(-0.835, 0.335, -0.436));
	vec3 sunc = sun_tone * 2.2 * vm_state.y;
	float ndl = max(dot(n, l), 0.0);
	col += base * (1.0 - metal) * sunc * ndl;
	vec3 h = normalize(l + v);
	float r2 = rough * rough;
	float d = pow(max(dot(n, h), 0.0), 2.0) * (r2 * r2 - 1.0) + 1.0;
	vec3 f0 = mix(vec3(0.045), base, metal);
	col += f0 * sunc * ndl * min(r2 * r2 / (d * d * (r2 * 4.0 + 2.0) * 0.3 + 0.0001), 18.0);
	// mirrored sky, stronger at glancing angles
	float fr = pow(1.0 - max(dot(n, v), 0.0), 5.0);
	vec3 env = sky_mirror(reflect(-v, n), rough * 7.0);
	col += env * (f0 + (1.0 - rough) * fr * 0.5) * (1.5 - rough) * 1.15 * open_sky + lamps * f0 * 0.5;
	// muzzle flash from in front
	vec3 fwd = -normalize(INV_VIEW_MATRIX[2].xyz);
	col += (base * 0.8 + f0) * vec3(1.0, 0.72, 0.42) * vm_state.z * max(0.0, dot(n, fwd) * 0.6 + 0.4) * 1.6;
	col += shine + base * glow * 2.4 + element * smoothstep(0.55, 1.0, 1.0 - max(dot(n, v), 0.0)) * 0.55;
	ALBEDO = col;
}
