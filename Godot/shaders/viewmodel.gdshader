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
global uniform vec4 vm_key;             // which way the strongest lamp is, and how clearly
global uniform vec4 vm_front;           // rgb the light in the street ahead
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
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

vec3 lit(vec3 n, vec3 v, vec3 l, vec3 c, vec3 base, vec3 f0, float rough, float metal) {
	float ndl = max(dot(n, l), 0.0);
	vec3 h = normalize(l + v);
	float r2 = rough * rough;
	float d = pow(max(dot(n, h), 0.0), 2.0) * (r2 * r2 - 1.0) + 1.0;
	return c * ndl * (base * (1.0 - metal) + f0 * min(r2 * r2 / (d * d * (r2 * 4.0 + 2.0) * 0.3 + 0.0001), 14.0));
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
	// Smears, fingerprints and fine scratches: nothing that has been carried all night is evenly clean
	vec2 g1 = vec2(mp.z, mp.y + mp.x * 0.6);
	float grime = texture(noise, g1 * 3.1).r * 0.6 + texture(noise, g1 * 11.0).g * 0.4;
	float scratch = smoothstep(0.60, 0.72, texture(noise, vec2(g1.x * 1.4 + g1.y * 3.0, g1.y * 46.0)).g);
	rough = clamp(rough + (grime - 0.5) * 0.42 - scratch * 0.10 * metal, 0.07, 1.0);
	base *= 0.84 + 0.34 * grime;
	base += vec3(0.055) * scratch * metal;
	vec3 f0 = mix(vec3(0.045), base + 0.05 * metal, metal);
	float ndv = max(dot(n, v), 0.0);
	float open_sky = 0.22 + 0.62 * vm_lamps.a;
	vec3 lamps = vm_lamps.rgb / (1.0 + vm_lamps.rgb * 0.8);
	// All around
	vec3 amb = sky_ambient(n) * open_sky + lamps * (0.34 + 0.22 * n.y);
	vec3 col = base * amb * (1.0 - metal * 0.75);
	// The sun
	col += lit(n, v, normalize(vec3(-0.835, 0.335, -0.436)), sun_tone * 2.2 * vm_state.y, base, f0, rough, metal);
	// The strongest lamp near you: turn round or walk past it, and the light travels along the barrel
	col += lit(n, v, normalize(vm_key.xyz), lamps * (1.1 + vm_key.w) + vec3(0.070, 0.076, 0.100), base, f0, rough, metal);
	// What shines on it from ahead: signs, fires, explosions, the lit street. It draws the edges
	vec3 fwd = -normalize(INV_VIEW_MATRIX[2].xyz);
	vec3 side = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 front = vm_front.rgb / (1.0 + vm_front.rgb * 0.5) + vec3(0.044, 0.050, 0.072);
	col += lit(n, v, normalize(fwd * 0.55 - side * 0.75 + vec3(0.0, 0.45, 0.0)), front * 1.5, base, f0, rough, metal);
	// The street mirrored in the metal: dark ground, a band of lights along the horizon, the sky above
	vec3 r = reflect(-v, n);
	float fr = pow(1.0 - ndv, 5.0);
	vec3 env = sky_mirror(r, rough * 7.0) * (0.35 + 0.65 * vm_lamps.a);
	float band = exp(-pow((r.y - 0.04) / (0.10 + rough * 0.45), 2.0));
	float spark = 0.45 + 1.1 * smoothstep(0.42, 0.66, textureLod(noise, vec2(atan(r.x, r.z) * 0.62, 0.3), rough * 6.0).r);
	env += mix(lamps, front * 1.2, smoothstep(-0.3, 0.6, dot(r, fwd))) * band * spark * 1.5 / (1.0 + rough * 1.6);
	col += env * (f0 + (1.0 - rough) * fr * 0.55) * (1.5 - rough) * 1.25;
	// muzzle flash from in front
	col += (base * 0.8 + f0) * vec3(1.0, 0.72, 0.42) * vm_state.z * max(0.0, dot(n, fwd) * 0.6 + 0.4) * 1.9;
	col += lit(n, v, normalize(fwd + vec3(0.0, 0.25, 0.0)), vec3(1.0, 0.70, 0.40) * vm_state.z * 2.2, base, f0, rough, metal);
	col += shine + base * glow * 2.4 + element * smoothstep(0.55, 1.0, 1.0 - ndv) * 0.55;
	// In full sun it levels off, rather than turning into a white hole in the picture
	float peak = max(col.r, max(col.g, col.b));
	col /= 1.0 + 0.55 * max(peak - 0.42, 0.0);
	ALBEDO = col;
}
