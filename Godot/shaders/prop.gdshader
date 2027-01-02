shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Machines that move about: relay, turrets, aircraft, crates. Same light as the city, in one pass.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nre_tex : filter_linear_mipmap_anisotropic;
uniform vec3 glow_tint = vec3(1.0);
uniform float glow_power = 1.5;
uniform float hologram = 0.0;
uniform float dim = 1.0;              // darker paint for the biggest things, which fill the screen
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
varying vec3 wn;
varying vec3 wt;
varying vec3 wb;
varying vec3 wp;
varying vec3 lamps;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wt = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	wb = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	vec3 l = textureLod(light_grid, (wp.xz - world_rect.xy) * world_rect.zw, 0.0).rgb;
	l = l * l * 4.0 * lamp_power;
	lamps = l / (1.0 + l) * exp(-max(0.0, wp.y - 6.0) * 0.25);
}
void fragment() {
	vec4 a = texture(albedo_tex, UV);
	a.rgb *= dim;
	vec4 q = texture(nre_tex, UV);
	vec2 t = q.rg * 2.0 - 1.0;
	vec3 n = normalize(wt * t.x + wb * t.y + wn * sqrt(max(0.0, 1.0 - dot(t, t))));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float rough = clamp(q.b, 0.1, 1.0);
	float metal = q.a;
	vec3 l = normalize(vec3(-0.835, 0.335, -0.436));
	vec3 sunc = sun_tone * 2.0;
	float ndl = max(dot(n, l), 0.0);
	vec3 col = a.rgb * ((sky_ambient(n) + lamps * (0.7 + 0.3 * n.y)) * (1.0 - metal * 0.7) + sunc * ndl * (1.0 - metal));
	vec3 h = normalize(l + v);
	float r2 = rough * rough;
	float d = pow(max(dot(n, h), 0.0), 2.0) * (r2 * r2 - 1.0) + 1.0;
	vec3 f0 = mix(vec3(0.045), a.rgb, metal);
	col += f0 * sunc * ndl * min(r2 * r2 / (d * d * (r2 * 4.0 + 2.0) * 0.3 + 0.0001), 5.0);
	col += sky_mirror(reflect(-v, n), rough * 7.0) * (f0 + (1.0 - rough) * 0.4 * pow(1.0 - max(dot(n, v), 0.0), 5.0)) * 1.3;
	col += a.rgb * (glow_tint * a.a * glow_power + flashes(wp, n, CAMERA_POSITION_WORLD));
	if (hologram > 0.0) {
		float s = 0.55 + 0.45 * sin(wp.y * 60.0 - TIME * 12.0);
		col = mix(col, vec3(0.25, 0.85, 1.0) * (0.3 + s * 0.5), hologram);
	}
	ALBEDO = col;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
