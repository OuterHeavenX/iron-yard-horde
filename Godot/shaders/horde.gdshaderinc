// Crowd shader: every enemy of one kind is drawn in a single call. Animation comes from a
// texture of bone matrices (3 texels per bone, one row per frame).
//
// INSTANCE_CUSTOM  x: animation row now   y: row fading out   z: how much of y   w: packed flags
// COLOR (instance) rgb: cloth tint / hit flash   a: dissolve 0..1

uniform sampler2D bones : filter_nearest, repeat_disable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D nre_tex : filter_linear_mipmap, repeat_disable;
uniform vec3 glow_color : source_color = vec3(1.0);
uniform float glow_power = 3.0;
uniform float paint = 0.84;                                             // how light its colours are
uniform float head_bone = -1.0;
uniform vec3 neck = vec3(0.0);
uniform float rim = 0.35;

global uniform sampler2D light_grid : filter_linear, repeat_disable;   // rgb: baked lamps and fires, a: open sky
global uniform vec4 world_rect;                                         // x0, z0, 1/width, 1/depth

global uniform float lamp_power;
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"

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
global uniform float thermal;              // looking through a heat scope

// One bone at one frame: three rows of its matrix, scaled by weight
mat4 bone_at(int row, int b, float w) {
	return mat4(texelFetch(bones, ivec2(b * 3, row), 0),
		texelFetch(bones, ivec2(b * 3 + 1, row), 0),
		texelFetch(bones, ivec2(b * 3 + 2, row), 0), vec4(0.0)) * w;
}

mat4 pose(float row, ivec4 b, vec4 w) {
	int f = int(row);
#ifdef SMOOTH
	float t = fract(row);
	vec4 u = w * (1.0 - t);
	vec4 n = w * t;
	return bone_at(f, b.x, u.x) + bone_at(f, b.y, u.y) + bone_at(f, b.z, u.z) + bone_at(f, b.w, u.w)
		+ bone_at(f + 1, b.x, n.x) + bone_at(f + 1, b.y, n.y) + bone_at(f + 1, b.z, n.z) + bone_at(f + 1, b.w, n.w);
#else
	return bone_at(f, b.x, w.x) + bone_at(f, b.y, w.y) + bone_at(f, b.z, w.z);
#endif
}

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
	gilt = step(8.0, flags);
	flags -= 8.0 * gilt;
	marked = step(4.0, flags);
	flags -= 4.0 * marked;
	ice = step(2.0, flags);
	flags -= 2.0 * ice;
	float headless = step(1.0, flags);
	flash = fract(flags);
	vec4 v = vec4(VERTEX, 1.0);
	// Head shot off: pull the head's vertices down into the neck
	if (headless > 0.5 && abs(float(b.x) - head_bone) < 0.5 && w.x > 0.5) {
		v.xyz = neck + (v.xyz - neck) * 0.12;
	}
	VERTEX = vec3(dot(r0, v), dot(r1, v), dot(r2, v));
	NORMAL = normalize(vec3(dot(r0.xyz, NORMAL), dot(r1.xyz, NORMAL), dot(r2.xyz, NORMAL)));
#ifdef NORMAL_MAPS
	TANGENT = normalize(vec3(dot(r0.xyz, TANGENT), dot(r1.xyz, TANGENT), dot(r2.xyz, TANGENT)));
#endif
	tint = COLOR.rgb;
	dissolve = COLOR.a;
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	amb = sky_ambient(wn);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = flashes(wpos, wn, CAMERA_POSITION_WORLD);
	local_light = textureLod(light_grid, (at.xz - world_rect.xy) * world_rect.zw, 0.0);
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
	vec3 base = a.rgb * mix(vec3(1.0), tint, a.a) * paint;
	ALBEDO = base;
	ROUGHNESS = n.b;
	SPECULAR = 0.4;
#ifdef NORMAL_MAPS
	NORMAL_MAP = vec3(n.rg, 1.0);
#endif
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 lamps = local_light.rgb * local_light.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.55);      // right under a lamp skin levels off instead of burning out
	vec3 sky = amb * (0.3 + 0.7 * local_light.a);
	vec3 li = lit;
	vec3 wet = vec3(0.0);
#ifdef NORMAL_MAPS
	// Up close every fold and wound catches your flashlight
	vec3 nv = normalize(TANGENT * (n.r - 0.5) * 2.6 + BINORMAL * (n.g - 0.5) * 2.6 + NORMAL);
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	li = flashes(wpos, nw, CAMERA_POSITION_WORLD);
	sky = sky_ambient(nw) * (0.3 + 0.7 * local_light.a);
	float gloss = 1.0 - n.b;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - wpos);
	wet = torch(wpos, eye) * pow(clamp(dot(nv, VIEW), 0.0, 1.0), 6.0 + 50.0 * gloss) * (0.02 + 0.30 * gloss * gloss);
	wet += (lamps * 0.22 + sky * 0.35) * gloss * pow(1.0 - clamp(dot(nv, VIEW), 0.0, 1.0), 3.0);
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
	EMISSION = base * (lamps * (0.65 + 0.35 * NORMAL.y) + sky * 1.0 + li * 0.72) + wet + (lamps * 0.25 + sky * 0.5) * edge * rim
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
}
