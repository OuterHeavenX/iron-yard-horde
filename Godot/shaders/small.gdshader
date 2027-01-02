shader_type spatial;
render_mode cull_back, ambient_light_disabled;
#include "world.gdshaderinc"
#include "air.gdshaderinc"

// The small things in the street: barriers, bins, benches. What somebody has driven over lies flat.
uniform vec4 smash[16];            // x, z, half as wide, height of the ground

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	for (int i = 0; i < 16; i++) {
		if (abs(at.x - smash[i].x) < smash[i].z && abs(at.z - smash[i].y) < smash[i].z && at.y > smash[i].w) {
			VERTEX.y += smash[i].w + 0.03 + 0.09 * fract(at.x * 3.7 + at.z * 5.1 + at.y * 2.3) - at.y;
		}
	}
	layer = floor(UV2.x + 0.001);
	baked_sun = clamp((UV2.x - layer) * 8.0 / 7.0, 0.0, 1.0);
	tint = unpack_tint(UV2.y);
	baked = vec4(COLOR.rgb * COLOR.rgb * 4.0, COLOR.a);
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = fract(o.x * 0.0137 + o.z * 0.0071);
	amb = sky_ambient(NORMAL);
	view_dist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec3 fw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 a = texture(albedo_arr, vec3(UV, layer));
	vec4 n = texture(nre_arr, vec3(UV, layer));
	vec3 fn = bumped(n.rg, NORMAL, TANGENT, BINORMAL, INV_VIEW_MATRIX);
	ALBEDO = a.rgb * tint;
	NORMAL_MAP = vec3(n.rg, 1.0);
	ROUGHNESS = n.b;
	METALLIC = n.a;
	AO = baked.a;
	vec3 e = ALBEDO * (baked.rgb / (1.0 + baked.rgb * 1.2) * lamp_power + sky_ambient(fn) * (0.34 + 0.86 * baked.a) * (1.0 - 0.6 * METALLIC));
	if (METALLIC > 0.25 || ROUGHNESS < 0.3) {
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		e += sky_mirror(r, ROUGHNESS * 7.0) * mix(vec3(0.04), ALBEDO, METALLIC) * (1.0 + 4.0 * f) * baked.a * 1.4;
	}
	if (layer > 15.5 && layer < 17.5) {
		// Signs. tint.r: power, tint.g: how badly it flickers
		float k = floor(TIME * 11.0) + floor(seed * 97.0 + dot(floor(fw.xz * 0.25), vec2(13.0, 7.0)));
		float f = tint.g > 1.05 ? step(0.45, hash12(vec2(k, 3.0))) * (0.75 + 0.25 * hash12(vec2(k, 9.0))) : 1.0 - 0.06 * sin(TIME * 47.0 + fw.x);
		vec3 paint = a.rgb * 0.75;
		ALBEDO = paint;
		e = paint * (baked.rgb / (1.0 + baked.rgb * 1.2) * lamp_power + sky_ambient(fn) * (0.34 + 0.86 * baked.a));
		e += a.rgb * a.a * (0.35 + 2.4 * a.a) * tint.r * f * (1.0 + 0.9 * step(0.92, a.a));
	} else if (layer > 21.5 && layer < 22.5) {
		e += a.rgb * a.a * 2.6;
	} else if (layer > 2.5 && layer < 3.5) {
		e += a.rgb * a.a * (0.9 + 0.4 * sin(TIME * 1.3 + UV.x * 1.7 + UV.y * 2.3));
	}
	EMISSION = frosted(e + ALBEDO * flashes(fw, fn, CAMERA_POSITION_WORLD), fw, fn);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
