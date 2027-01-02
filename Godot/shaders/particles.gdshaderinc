// Every spark, blood drop and puff of smoke in one draw call. The script writes an instance once,
// at birth; from then on this shader works out where it is.
//
// instance matrix  x column: velocity   y column: start size, end size, drag
//                  z column: gravity, spin, stretch along the velocity   origin: birthplace
// COLOR            rgb, a = opacity      INSTANCE_CUSTOM  born (whole seconds), life, tile + additive * 16, born (the rest)
//
// What does not glow by itself is lit by the street: sky, lamps, explosions, your flashlight. SOFT (ULTRA): smoke
// sinks into walls and ground instead of being cut off by them.
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"
#include "born.gdshaderinc"
#ifdef SOFT
uniform sampler2D deep : hint_depth_texture, repeat_disable, filter_nearest;
varying vec2 depth_soft;
#endif
uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform float lit = 1.0;
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
varying vec4 tint;
varying float add;
varying float worn;
varying vec2 uv;
varying vec4 haze;

// One short light on a round puff: n is which way this corner of it faces
vec3 lick(vec4 f, vec3 c, vec3 p, vec3 n) {
	if (c.r + c.g + c.b < 0.002) return vec3(0.0);
	vec3 d = f.xyz - p;
	float l = length(d) + 0.001;
	float k = max(0.0, 1.0 - l / f.w);
	return c * (k * k * (0.35 + 0.85 * max(0.0, dot(n, d / l))));
}

void vertex() {
	float age = age_of(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.w);
	float k = age / max(INSTANCE_CUSTOM.y, 0.001);
	add = step(15.5, INSTANCE_CUSTOM.z);
	if (k < 0.0 || k >= 1.0) {
		POSITION = vec4(0.0, 0.0, 9.0, 1.0);
	} else {
		vec3 vel = MODEL_MATRIX[0].xyz;
		vec3 sz = MODEL_MATRIX[1].xyz;
		vec3 ex = MODEL_MATRIX[2].xyz;
		float drag = max(sz.z, 0.001);
		float slow = (1.0 - exp(-drag * age)) / drag;
		vec3 p = MODEL_MATRIX[3].xyz + vel * slow + vec3(0.0, -0.5 * ex.x * age * age, 0.0);
		vec3 v = vel * exp(-drag * age) + vec3(0.0, -ex.x * age, 0.0);
		float s = mix(sz.x, sz.y, 1.0 - (1.0 - k) * (1.0 - k));
		vec4 q = VIEW_MATRIX * vec4(p, 1.0);
		vec2 c = VERTEX.xy * s;
		if (ex.z > 0.0) {
			vec3 vv = (VIEW_MATRIX * vec4(v, 0.0)).xyz;
			float l = length(vv.xy);
			vec2 d = l > 0.001 ? vv.xy / l : vec2(1.0, 0.0);
			c = d * VERTEX.x * (s + l * ex.z) + vec2(-d.y, d.x) * VERTEX.y * s;
		} else {
			float a = fract(float(INSTANCE_ID) * 0.61803 + INSTANCE_CUSTOM.w) * 6.283 + ex.y * age;
			c = vec2(c.x * cos(a) - c.y * sin(a), c.x * sin(a) + c.y * cos(a));
		}
		q.xy += c;
		POSITION = PROJECTION_MATRIX * q;
		VERTEX = q.xyz;
		haze = air_view(q.xyz, PROJECTION_MATRIX);
		float fade = k < 0.12 ? smoothstep(0.0, 0.12, k + 0.06) : 1.0 - smoothstep(0.45, 1.0, k);
		// nothing should fill the screen because it went off in your face
		fade *= smoothstep(0.35, 1.0 + s * 0.45, -q.z);
		tint = vec4(COLOR.rgb, COLOR.a * fade);
		if (add < 0.5 && lit > 0.5) {
			vec3 n = (INV_VIEW_MATRIX * vec4(normalize(vec3(c / (s * 0.5 + 0.0001), 0.8)), 0.0)).xyz;
			vec4 lg = textureLod(light_grid, (p.xz - world_rect.xy) * world_rect.zw, 1.0);
			vec3 lamp = lg.rgb * lg.rgb * 4.0 * lamp_power;
			vec3 light = sky_ambient(n) * (0.45 + 0.65 * lg.a) + sun_tone * (0.55 * lg.a * (0.4 + 0.6 * max(0.0, dot(n, vec3(-0.835, 0.335, -0.436))))) + lamp / (1.0 + lamp * 0.9) * 0.75;
			light += (lick(flash_a, flash_a_col.rgb, p, n) + lick(flash_b, flash_b_col.rgb, p, n) + lick(pyre, pyre_col.rgb, p, n)) * 0.30 + lick(vec4(CAMERA_POSITION_WORLD, flash_gun.w), flash_gun.rgb, p, n) * 0.5;
			light += torch(p, normalize(CAMERA_POSITION_WORLD - p)) * 0.8;
			tint.rgb *= clamp(light * 1.45, vec3(0.15), vec3(1.9));
		}
		worn = (1.0 - add) * lit * k * k * 0.55;
#ifdef SOFT
		depth_soft = vec2(-q.z, 1.0 / clamp(s * 0.45, 0.05, 1.6));
#endif
	}
	float t = INSTANCE_CUSTOM.z - add * 16.0;
	uv = (UV + vec2(mod(t, 4.0), floor(t / 4.0 + 0.01))) * 0.25;
}

void fragment() {
	vec4 c = texture(sheet, uv);
	float a = clamp((c.a - worn) / (1.0 - worn), 0.0, 1.0) * tint.a;      // old smoke tears where it was thin
#ifdef SOFT
	float raw = textureLod(deep, SCREEN_UV, 0.0).r;
	a *= clamp((PROJECTION_MATRIX[3][2] / (raw * 2.0 - 1.0 + PROJECTION_MATRIX[2][2]) - depth_soft.x) * depth_soft.y, 0.0, 1.0);
#endif
	ALPHA = a * (1.0 - add);
	ALBEDO = c.rgb * tint.rgb * a * mix(1.0, 1.7, add) * haze.a + haze.rgb * ALPHA;
}
