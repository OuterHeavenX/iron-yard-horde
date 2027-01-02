// Crowd shader: every enemy of one kind is drawn in a single call. Animation comes from a
// texture of bone matrices (3 texels per bone, one row per frame).
//
// (flags: 1 headless, 2 ice, 4 marked, 8 gold, 16 32 64 128 a forearm or shin is gone, 256 only that one is left)
// INSTANCE_CUSTOM  x: animation row now   y: row fading out   z: how much of y   w: packed flags
//                  (1 no head, 2 ice, 4 marked, 8 gold, 16 / 32 no left / right forearm, 64 / 128 no left / right shin;
//                  what is left over: the white flash of a hit)
// COLOR (instance) rgb: cloth tint   a: dissolve 0..1, or below zero: how badly it has been shot up

#include "bones.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D nre_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 glow_color : source_color = vec3(1.0);
uniform float glow_power = 3.0;
uniform float paint = 0.84;                                             // how light its colours are
uniform float head_bone = -1.0;
uniform vec3 neck = vec3(0.0);
uniform float rim = 0.35;
uniform vec4 limb_at[4];                                                // elbows and knees at rest, and the bone below each
uniform vec3 blood : source_color = vec3(0.42, 0.02, 0.015);
uniform float blood_glow = 0.0;                                         // aliens bleed light
uniform float flesh = 1.0;                                              // 0: shell and plates instead of skin and cloth
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

global uniform sampler2D light_grid : filter_linear, repeat_disable;   // rgb: baked lamps and fires, a: open sky
global uniform vec4 world_rect;                                         // x0, z0, 1/width, 1/depth

global uniform float lamp_power;
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"

varying vec3 amb;
varying vec3 tint;
varying float dissolve;
varying float flash;
varying vec4 local_light;
varying vec3 lit;
varying vec3 wpos;
varying float ice;
varying float marked;
varying float gilt;
varying vec3 rest;                         // where this bit of it was before it moved
varying vec2 torn;                         // x: the raw end of a lost limb, y: how badly shot up
varying vec3 behind;                       // the light on the far side of it, which draws its outline
global uniform float thermal;              // looking through a heat scope

void vertex() {
	ivec4 b = ivec4(CUSTOM0 + 0.5);
	vec4 w = CUSTOM1;
#ifndef SMOOTH
	w.w = 0.0;
	w /= (w.x + w.y + w.z);
#endif
	mat4 m = pose(INSTANCE_CUSTOM.x, b, w);
#ifdef SMOOTH
	float mixing = INSTANCE_CUSTOM.z;
	if (mixing > 0.01) {
		m = m * (1.0 - mixing) + pose(INSTANCE_CUSTOM.y, b, w) * mixing;
	}
#endif
	vec4 r0 = m[0];
	vec4 r1 = m[1];
	vec4 r2 = m[2];
	float flags = INSTANCE_CUSTOM.w;
	vec4 gone;
	float piece = step(256.0, flags);          // this is only what came off somebody
	flags -= 256.0 * piece;
	gone.w = step(128.0, flags);
	flags -= 128.0 * gone.w;
	gone.z = step(64.0, flags);
	flags -= 64.0 * gone.z;
	gone.y = step(32.0, flags);
	flags -= 32.0 * gone.y;
	gone.x = step(16.0, flags);
	flags -= 16.0 * gone.x;
	gilt = step(8.0, flags);
	flags -= 8.0 * gilt;
	marked = step(4.0, flags);
	flags -= 4.0 * marked;
	ice = step(2.0, flags);
	flags -= 2.0 * ice;
	float headless = step(1.0, flags);
	flash = fract(flags);
	vec4 v = vec4(VERTEX, 1.0);
	rest = VERTEX;
	torn = vec2(0.0, clamp(-COLOR.a, 0.0, 1.0));
	// Head shot off: pull the head's vertices down into the neck
	if (headless > 0.5 && abs(float(b.x) - head_bone) < 0.5 && w.x > 0.5) {
		v.xyz = neck + (v.xyz - neck) * 0.12;
		torn.x = 1.0;
	}
	// The same for a forearm or a shin
	if (gone.x + gone.y + gone.z + gone.w > 0.5) {
		for (int i = 0; i < 4; i++) {
			if (gone[i] > 0.5) {
				float below = float(b.x) - limb_at[i].w;
				float d = distance(v.xyz, limb_at[i].xyz);
				bool part = below > -0.5 && below < 1.5;
				if (piece > 0.5) {
					// Everything else shrinks into the joint and closes the open end
					if (part) {
						torn.x = max(torn.x, smoothstep(0.15, 0.03, d));
					} else {
						v.xyz = limb_at[i].xyz + (v.xyz - limb_at[i].xyz) * 0.02;
						int j = int(limb_at[i].w + 0.5);
						mat4 k = bone_at(int(INSTANCE_CUSTOM.x), j, 1.0);
						r0 = k[0];
						r1 = k[1];
						r2 = k[2];
						torn.x = 1.0;
					}
				} else if (part) {
					v.xyz = limb_at[i].xyz + (v.xyz - limb_at[i].xyz) * 0.07;
					torn.x = 1.0;
				} else {
					torn.x = max(torn.x, smoothstep(0.17, 0.05, d));
				}
			}
		}
	}
	VERTEX = vec3(dot(r0, v), dot(r1, v), dot(r2, v));
	NORMAL = normalize(vec3(dot(r0.xyz, NORMAL), dot(r1.xyz, NORMAL), dot(r2.xyz, NORMAL)));
#ifdef NORMAL_MAPS
	TANGENT = normalize(vec3(dot(r0.xyz, TANGENT), dot(r1.xyz, TANGENT), dot(r2.xyz, TANGENT)));
#endif
	tint = COLOR.rgb;
	dissolve = max(COLOR.a, 0.0);
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	amb = sky_ambient(wn);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = flashes(wpos, wn, CAMERA_POSITION_WORLD);
	local_light = textureLod(light_grid, (at.xz - world_rect.xy) * world_rect.zw, 0.0);
	vec2 off = normalize(at.xz - CAMERA_POSITION_WORLD.xz + vec2(0.0001)) * 2.6;
	vec3 o1 = textureLod(light_grid, (at.xz + off - world_rect.xy) * world_rect.zw, 0.0).rgb;
	vec3 o2 = textureLod(light_grid, (at.xz + off * 2.4 - world_rect.xy) * world_rect.zw, 0.0).rgb;
	behind = (o1 * o1 + o2 * o2) * 2.0 * lamp_power;
	behind = behind / (1.0 + behind * 0.45) + sky_ambient(vec3(off.x, 0.35, off.y) * 0.36) * (0.2 + 0.5 * local_light.a);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec4 n = texture(nre_tex, UV);
	float eaten = 0.0;
	if (dissolve > 0.002) {
		float h = fract(sin(dot(floor(UV * 210.0), vec2(12.9898, 78.233))) * 43758.5453);
		float h2 = 0.5 + 0.5 * sin(UV.x * 47.0 + sin(UV.y * 31.0) * 3.0);
		float k = h * 0.35 + h2 * 0.65;
		if (k < dissolve) {
			discard;
		}
		eaten = smoothstep(dissolve + 0.16, dissolve, k);
	}
	float self_ = fract(dot(tint, vec3(7.13, 13.77, 3.31)));          // no two of them are quite the same
	vec3 skin = mix(vec3(1.0), mix(vec3(0.74, 0.86, 0.70), mix(vec3(0.92, 0.84, 0.76), vec3(0.66, 0.66, 0.74), step(0.66, self_)), step(0.33, self_)), flesh);
	vec3 base = a.rgb * mix(skin, tint, a.a) * paint;
	float rough = n.b;
	vec3 bleed = vec3(0.0);
#ifdef NORMAL_MAPS
	// Blood: what it was covered in to begin with, and more with every hit
	// It ran down from the mouth, the chest and the hands
	vec2 q0 = vec2((rest.x + rest.z * 0.35) * 0.95, rest.y * 0.42) + self_ * 7.0;
	float spots = textureLod(noise, q0, 0.0).r * 0.60 + texture(noise, q0 * vec2(4.3, 2.6) + 0.37).g * 0.40;
	float need = 0.735 - 0.10 * smoothstep(0.30, 0.05, abs(rest.x)) * step(0.0, rest.z) + 0.05 * step(self_, 0.3) - 0.165 * torn.y - 0.9 * torn.x;
	float gore = smoothstep(need, need + 0.10, spots) * (1.0 - 0.7 * ice);
	float fresh = clamp(torn.y * 0.8 + torn.x, 0.0, 1.0);
	base = mix(base, blood * mix(0.20, 0.46, fresh) * (0.5 + 0.8 * spots), gore * 0.94);
	rough = mix(rough, mix(0.42, 0.16, fresh), gore);
	bleed = blood * (gore * blood_glow * (0.4 + fresh));
	// The ends of bones and sinews
	float raw = smoothstep(0.55, 0.95, torn.x);
	base = mix(base, mix(blood * 0.8, vec3(0.62, 0.50, 0.38), smoothstep(0.62, 0.70, texture(noise, rest.xz * 9.0 + rest.y * 5.0).g)), raw * 0.85 * flesh);
#endif
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = 0.45;
#ifdef NORMAL_MAPS
	NORMAL_MAP = vec3(n.rg, 1.0);
#endif
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = (1.0 - ndv) * (1.0 - ndv) * (1.0 - ndv);
	vec3 lamps = local_light.rgb * local_light.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.55);      // right under a lamp skin levels off instead of burning out
	vec3 sky = amb * (0.3 + 0.7 * local_light.a);
	vec3 li = lit;
	vec3 wet = vec3(0.0);
#ifdef NORMAL_MAPS
	// Up close every fold and wound catches your flashlight, and the side nearer to a lamp is brighter
	vec3 nv = normalize(TANGENT * (n.r - 0.5) * 2.6 + BINORMAL * (n.g - 0.5) * 2.6 + NORMAL);
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 tr = torch(wpos, nw);
	li = flashes(wpos, nw, CAMERA_POSITION_WORLD) + tr * 0.55;
	sky = sky_ambient(nw) * (0.3 + 0.7 * local_light.a);
	vec3 near = texture(light_grid, (wpos.xz + nw.xz * 1.6 - world_rect.xy) * world_rect.zw).rgb;
	near = near * near * 4.0 * lamp_power;
	lamps = mix(lamps, near / (1.0 + near * 0.50), 0.72) * 1.15;
	float ndn = clamp(dot(nv, VIEW), 0.0, 1.0);
	edge = pow(1.0 - ndn, 2.6);
	float gloss = 1.0 - rough;
	wet = torch(wpos, eye) * pow(ndn, 6.0 + 60.0 * gloss) * (0.02 + 0.42 * gloss * gloss);
	wet += (lamps * 0.30 + sky * 0.35) * gloss * pow(1.0 - ndn, 3.0);
	// Light from behind runs along its outline, and shines red through thin skin
	wet += behind * edge * (0.10 + 0.55 * gloss + base * 1.4) * rim * 2.6;
	wet += behind * vec3(0.55, 0.10, 0.05) * pow(1.0 - ndn, 1.6) * 0.16 * flesh * (1.0 - a.a);
#else
	wet = behind * edge * (0.14 + base) * rim * 2.2;
#endif
	if (ice > 0.5) {
		// Frozen solid: pale blue glass over what is left of the colours, cracks, and a cold light inside
		float l = dot(a.rgb, vec3(0.33));
		base = mix(base * 0.35, vec3(0.33, 0.55, 0.80) * (0.30 + l), 0.80);
		vec2 q = UV * 34.0;
		float crack = abs(sin(q.x + sin(q.y * 1.7) * 1.3) * sin(q.y * 1.3 + sin(q.x * 0.9) * 1.9));
		base += vec3(0.28, 0.46, 0.66) * smoothstep(0.10, 0.0, crack) * 0.42;
		wet += (sky * 1.0 + lamps * 0.45 + li * 0.16) * vec3(0.7, 0.9, 1.0) * (0.10 + edge) + vec3(0.05, 0.16, 0.30) * (0.35 + 0.9 * edge);
		ALBEDO = base;
		ROUGHNESS = 0.16;
	}
	EMISSION = base * (lamps * (0.72 + 0.28 * NORMAL.y) + sky * 1.0 + li * 0.86) + wet + bleed + (lamps * 0.20 + sky * 0.35) * edge * rim
		+ tint * marked * (edge * 1.9 + 0.07) * (0.75 + 0.25 * sin(TIME * 5.0 + wpos.y * 3.0))
		+ a.rgb * n.a * glow_power * (1.0 - 0.75 * ice) + vec3(1.0, 0.75, 0.6) * flash * 0.55 + glow_color * eaten * 4.0;
	if (gilt > 0.5) {
		// Turned to gold
		vec3 g = NORMAL;
#ifdef NORMAL_MAPS
		g = normalize(TANGENT * (n.r - 0.5) * 1.6 + BINORMAL * (n.g - 0.5) * 1.6 + NORMAL);
#endif
		vec3 up = (INV_VIEW_MATRIX * vec4(g, 0.0)).xyz;
		vec3 look = normalize(CAMERA_POSITION_WORLD - wpos);
		vec3 gold = mix(vec3(1.0, 0.50, 0.085), vec3(1.0, 0.80, 0.36), edge) * (0.72 + 0.5 * dot(a.rgb, vec3(0.33)));
		float sun = pow(max(dot(up, normalize(normalize(vec3(-0.835, 0.335, -0.436)) + look)), 0.0), 60.0);
		ALBEDO = gold * 0.14;
		ROUGHNESS = 0.25;
		EMISSION = gold * (sky_mirror(reflect(-look, up), 2.4) * 1.05 + sky_ambient(up) * 0.22 + lamps * 0.55 + li * 0.45 + sun_tone * sun * 1.5 + 0.04) + glow_color * eaten * 3.0;
	}
	if (thermal > 0.01) {
		float h = clamp(dot(a.rgb, vec3(0.9)) + 0.75 * pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6), 0.0, 1.0);
		vec3 warm = mix(vec3(0.42, 0.02, 0.05), vec3(1.0, 0.26, 0.015), smoothstep(0.05, 0.45, h));
		EMISSION = mix(EMISSION, mix(warm, vec3(1.0, 0.72, 0.16), smoothstep(0.45, 0.95, h)) * 2.1, thermal);
		ALBEDO *= 1.0 - thermal;
	}
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
