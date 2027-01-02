shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// A nest in the street: it breathes, lights up when it is shot, and sinks into itself when it dies.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D nre_tex : filter_linear_mipmap_anisotropic;
uniform float hurt = 0.0;          // 0..1, a hit just now
uniform float dying = 0.0;         // 0..1
uniform float phase = 0.0;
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
varying float beat;
void vertex() {
	float t = TIME * 2.3 + phase;
	float pulse = pow(0.5 + 0.5 * sin(t), 6.0) + 0.6 * pow(0.5 + 0.5 * sin(t + 0.9), 8.0);
	beat = pulse;
	float h = clamp(VERTEX.y / 2.4, 0.0, 1.0);
	VERTEX += NORMAL * (0.016 + 0.030 * h) * (sin(TIME * 1.4 + VERTEX.y * 2.6 + VERTEX.x * 1.7 + phase) * 0.6 + pulse * 0.8 + hurt * 1.6) * (1.0 - dying);
	float sink = dying * dying * (3.0 - 2.0 * dying);
	VERTEX.y *= 1.0 - 0.80 * sink;
	VERTEX.xz *= 1.0 + 0.16 * sink * (1.0 - h);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wt = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	wb = normalize((MODEL_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	vec3 l = textureLod(light_grid, (wp.xz - world_rect.xy) * world_rect.zw, 0.0).rgb;
	l = l * l * 4.0 * lamp_power;
	lamps = l / (1.0 + l);
}
void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec4 q = texture(nre_tex, UV);
	vec2 t = q.rg * 2.0 - 1.0;
	vec3 n = normalize(wt * t.x + wb * t.y + wn * sqrt(max(0.0, 1.0 - dot(t, t))));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float rough = clamp(q.b, 0.1, 1.0) * 0.8;
	vec3 l = normalize(vec3(-0.835, 0.335, -0.436));
	vec3 sunc = sun_tone * 2.0;
	float ndl = max(dot(n, l), 0.0);
	float dead = smoothstep(0.1, 0.8, dying);
	vec3 skin = mix(a.rgb, a.rgb * vec3(0.30, 0.26, 0.24), dead);
	vec3 col = skin * (sky_ambient(n) + lamps * (0.7 + 0.3 * n.y) + sunc * ndl + flashes(wp, n, CAMERA_POSITION_WORLD));
	vec3 h = normalize(l + v);
	float r2 = rough * rough;
	float d = pow(max(dot(n, h), 0.0), 2.0) * (r2 * r2 - 1.0) + 1.0;
	col += vec3(0.05) * sunc * ndl * min(r2 * r2 / (d * d * (r2 * 4.0 + 2.0) * 0.3 + 0.0001), 20.0);
	float rim = pow(1.0 - max(dot(n, v), 0.0), 3.0);
	col += sky_mirror(reflect(-v, n), rough * 7.0) * (0.05 + (1.0 - rough) * 0.5 * rim) * 1.3;
	// the light inside: brighter with every heartbeat
	col += a.rgb * q.a * (0.55 + 1.25 * beat + 1.6 * hurt) * (1.0 - dead);
	col += vec3(0.62, 0.16, 0.85) * rim * (0.10 + 0.22 * beat) * (1.0 - dead);
	col = mix(col, vec3(1.0, 0.75, 1.0), hurt * 0.30);
	ALBEDO = frosted(col, wp, n);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
