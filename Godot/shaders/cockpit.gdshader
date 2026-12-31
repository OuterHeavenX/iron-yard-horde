shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nre_tex : filter_linear_mipmap_anisotropic;
#include "ambient.gdshaderinc"
#include "cabin.gdshaderinc"
varying vec3 vn;
varying vec3 vt;
varying vec3 vb;
varying vec3 vp;
varying vec3 at;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	at = VERTEX;
	vp = v.xyz;
	vn = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vt = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	vb = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	POSITION = cabin_place(v, PROJECTION_MATRIX);
}
void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec4 q = texture(nre_tex, UV);
	vec2 t = q.rg * 2.0 - 1.0;
	vec3 n = normalize(vt * t.x + vb * t.y + vn * sqrt(max(0.0, 1.0 - dot(t, t))));
	vec3 v = normalize(-vp);
	float rough = clamp(q.b, 0.12, 1.0);
	vec3 f0 = mix(vec3(0.045), a.rgb, q.a);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 wv = normalize((INV_VIEW_MATRIX * vec4(v, 0.0)).xyz);
	// daylight through the glass, the glow of the screens from below, a red lamp when things go wrong
	vec3 day = sky_ambient(wn) * (0.30 + 0.55 * smoothstep(-0.75, 0.35, at.y)) + sun_tone * 0.35 * max(dot(wn, normalize(vec3(-0.835, 0.335, -0.436))), 0.0);
	vec3 low = normalize(vec3(0.0, -0.38, -0.60) - vp * vec3(1.0));
	float near = 1.0 / (0.35 + dot(at - vec3(0.0, -0.36, -0.68), at - vec3(0.0, -0.36, -0.68)) * 9.0);
	vec3 teal = vec3(0.10, 0.42, 0.50) * near * (0.35 + 0.65 * max(dot(n, low), 0.0)) * cabin.z;
	vec3 red = vec3(1.0, 0.10, 0.05) * cabin.w * (0.35 + 0.65 * max(n.y, 0.0));
	vec3 light = day + teal + red;
	vec3 col = a.rgb * light * (1.0 - q.a * 0.55) + f0 * (sky_mirror(reflect(-wv, wn), rough * 7.0) * 0.55 + teal * 0.8 + red * 0.8);
	col += a.rgb * a.a * 1.9 * cabin.z;
	ALBEDO = col * (0.25 + 0.75 * cabin.z);
}
