shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, unshaded, shadows_disabled;
#include "world.gdshaderinc"
#include "air.gdshaderinc"

// Ivy on the walls: cut-out leaves that stir a little
varying vec3 wp;
varying vec3 wn;

void vertex() {
	layer = floor(UV2.x + 0.001);
	tint = unpack_tint(UV2.y);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
	view_dist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 uv = UV + vec2(sin(TIME * 1.7 + wp.x * 3.1 + wp.y * 5.0), cos(TIME * 1.3 + wp.z * 2.7 + wp.y * 4.0)) * 0.0011;
	vec4 a = texture(albedo_arr, vec3(uv, layer));
	if (a.a < 0.42) discard;
	vec4 n = texture(nre_arr, vec3(uv, layer));
	vec3 nw = normalize(wn + vec3(wn.z, 0.0, -wn.x) * (n.r - 0.5) * 2.0 + vec3(0.0, 0.35 + (n.g - 0.5) * 2.0, 0.0));
	vec4 lg = texture(light_grid, (wp.xz + wn.xz * 1.0 - world_rect.xy) * world_rect.zw);
	vec3 lamps = lg.rgb * lg.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.35) * exp(-max(0.0, wp.y - 5.0) * 0.16);
	ALBEDO = a.rgb * tint * (lamps * 0.6 + sky_ambient(nw) * (0.4 + 0.7 * lg.a) + flashes(wp, nw, CAMERA_POSITION_WORLD));
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
