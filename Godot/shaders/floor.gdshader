shader_type spatial;
render_mode cull_back, ambient_light_disabled;
#define FLAT_ANGLE
#include "world.gdshaderinc"
#include "street.gdshaderinc"
#include "street_wet.gdshaderinc"
#include "air.gdshaderinc"

// Pavements and road paint: lit from the same image as the ground they lie on, and just as wet
varying vec3 wp;
uniform sampler2D splat : filter_linear, repeat_disable;
uniform float wet = 0.8;
uniform float mirrors = 1.0;

void vertex() {
	layer = floor(UV2.x + 0.001);
	baked_sun = clamp((UV2.x - layer) * 8.0 / 7.0, 0.0, 1.0);
	tint = unpack_tint(UV2.y);
	baked = vec4(COLOR.rgb * COLOR.rgb * 4.0, COLOR.a);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_dist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec4 a = texture(albedo_arr, vec3(UV, layer));
	vec4 n = texture(nre_arr, vec3(UV, layer));
	vec2 g = (wp.xz - world_rect.xy) * world_rect.zw;
	vec4 lg = texture(light_grid, g);
	float big = smoothstep(0.13, 0.30, texture(albedo_arr, vec3(wp.xz * 0.0127, 5.0)).g);
	float mid = smoothstep(0.12, 0.31, texture(albedo_arr, vec3(wp.zx * 0.047 + 0.3, 5.0)).g);
	vec3 col = a.rgb * tint * (0.60 + 0.42 * mid);
	col = col / (1.0 + col * col * 1.6);
	vec2 water = street_wet(wp.xz, big, mid, vec4(0.0), 1.0, wet, a.rgb) * step(0.9, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	float sheen = water.y;
	float puddle = water.x;
	col *= 1.0 - 0.38 * sheen;
	vec2 bump = mix(n.rg, vec2(0.5), puddle * 0.85);
	vec3 nw = bumped(bump, NORMAL, TANGENT, BINORMAL, INV_VIEW_MATRIX);
	ALBEDO = col;
	NORMAL_MAP = vec3(bump, 1.0);
	ROUGHNESS = mix(mix(n.b, 0.4, sheen), 0.06, puddle);
	METALLIC = n.a;
	AO = lg.a;
	vec3 air = sky_ambient(nw);
	vec3 lamps = lg.rgb * lg.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.35);
	vec3 mir = vec3(0.0);
	float shine = max(puddle, sheen * 0.45);
	if (shine > 0.03) {
		vec2 soft = (textureGrad(nre_arr, vec3(UV, layer), dFdx(UV) * 7.0, dFdy(UV) * 7.0).rg - 0.5) * mix(0.45, 0.10, puddle);
		vec3 r = reflect(normalize(wp - CAMERA_POSITION_WORLD), normalize(vec3(soft.x, 1.0, soft.y)));
		float fr = 0.035 + 0.965 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.2);
		vec3 seen = mirrors > 0.5 && view_dist < 70.0 && fr * shine > 0.018 ? street_mirror(wp, r, mix(0.55, 0.08, puddle), air) : sky_mirror(vec3(r.x, max(r.y, 0.03), r.z), 2.0);
		mir = seen * fr * shine * (0.35 + 0.65 * lg.a);
	}
	EMISSION = frosted(col * (lamps + air * lg.a + flashes(wp, nw, CAMERA_POSITION_WORLD)) + mir, wp, nw);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
