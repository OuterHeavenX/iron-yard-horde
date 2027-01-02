shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, ambient_light_disabled;
#include "world.gdshaderinc"
#include "street.gdshaderinc"
#include "air.gdshaderinc"

// Cracks, blood, oil, papers and leaves on the ground; graffiti and posters on the walls. The page's alpha says how
// solid each one is. Lit from the ground's light image, a step away from the wall, and as wet as the street.
varying vec3 wp;
varying flat float wall;
uniform float wet = 0.8;

void vertex() {
	layer = floor(UV2.x + 0.001);
	baked_sun = 1.0;
	tint = unpack_tint(UV2.y);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall = NORMAL.y > 0.5 ? 0.0 : 1.0;
	view_dist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	// Nudge towards the eye, so it never fights with the surface under it
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - min(0.0025 + 0.00012 * view_dist, 0.012);
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec4 a = texture(albedo_arr, vec3(UV, layer));
	float gone = smoothstep(70.0, 110.0, view_dist);
	float solid = a.a * (1.0 - gone);
	if (solid < 0.02) discard;
	vec4 n = texture(nre_arr, vec3(UV, layer));
	vec3 nw = bumped(n.rg, NORMAL, TANGENT, BINORMAL, INV_VIEW_MATRIX);
	vec3 out_ = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec4 lg = texture(light_grid, (wp.xz + out_.xz * 0.9 - world_rect.xy) * world_rect.zw);
	ALBEDO = a.rgb * tint * (wall > 0.5 ? 0.8 : 1.0);
	NORMAL_MAP = vec3(n.rg, 1.0);
	ROUGHNESS = wall > 0.5 ? 0.8 : clamp(n.b * (1.15 - 0.35 * wet), 0.06, 1.0);
	METALLIC = n.a;
	AO = lg.a;
	ALPHA = solid;
	vec3 lamps = lg.rgb * lg.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.35);
	vec3 e = ALBEDO * (lamps * (wall > 0.5 ? 0.62 : 1.0) + sky_ambient(nw) * (wall > 0.5 ? 0.34 + 0.86 * lg.a : lg.a) + flashes(wp, nw, CAMERA_POSITION_WORLD));
	if (n.b < 0.3) {
		vec3 r = reflect(normalize(wp - CAMERA_POSITION_WORLD), nw);
		e += sky_mirror(vec3(r.x, max(r.y, 0.03), r.z), 1.5) * (0.04 + 0.7 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0)) * lg.a;
	}
	EMISSION = e;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
