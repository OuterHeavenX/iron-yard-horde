// The whole map is painted from two texture arrays, so each 64 m block of city is one draw call.
//
// UV2.x  texture layer + baked sun (eighths)     UV2.y  tint, 8 bits a channel, 0..2
// COLOR  rgb: baked lamps, fires, alien glow (square root)   a: open sky

// Pavements are always seen at a flat angle and need the good filter. Walls do without: it costs a third of the picture time.
#ifdef FLAT_ANGLE
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nre_arr : filter_linear_mipmap_anisotropic, repeat_enable;
#else
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray nre_arr : filter_linear_mipmap, repeat_enable;
#endif
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float shadow_reach;      // where real shadows hand over to baked ones
global uniform float lamp_power;

#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"

varying vec3 amb;
varying flat float layer;
varying flat vec3 tint;
varying float baked_sun;
varying vec4 baked;
varying flat float seed;
varying float view_dist;

const float PI_ = 3.14159265;

float hash12(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// The bump map's normal, in world space
vec3 bumped(vec2 rg, vec3 n, vec3 t, vec3 b, mat4 to_world) {
	vec2 d = (rg - 0.5) * 2.4;
	return normalize((to_world * vec4(t * d.x + b * d.y + n, 0.0)).xyz);
}

vec3 unpack_tint(float c) {
	float r = floor(c / 65536.0);
	float g = floor((c - r * 65536.0) / 256.0);
	return vec3(r, g, c - r * 65536.0 - g * 256.0) / 128.0;
}

// Lambert + a small GGX highlight. Far away the sun's shadow comes from the bake.
void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float att = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		att = min(att, mix(1.0, baked_sun, smoothstep(shadow_reach * 0.72, shadow_reach * 0.95 + 0.1, view_dist)));
	}
	vec3 lit = LIGHT_COLOR * (att * ndl / PI_);
	DIFFUSE_LIGHT += lit * (1.0 - METALLIC);
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, 0.02);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float d = ndh * ndh * (a * a - 1.0) + 1.0;
	float ldh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float spec = a * a / (d * d * max(0.1, ldh * ldh) * (a * 4.0 + 2.0));
	SPECULAR_LIGHT += lit * min(spec, 24.0) * mix(vec3(0.04), ALBEDO, METALLIC);
}
