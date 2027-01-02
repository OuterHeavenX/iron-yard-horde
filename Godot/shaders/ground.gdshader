shader_type spatial;
render_mode cull_back, ambient_light_disabled;

// Streets and earth: five surfaces blended from a painted map, damp all over and flooded in the low spots.
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nre_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat : filter_linear, repeat_disable;        // r pavers, g earth, b creep, a baked sun
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float shadow_reach;
global uniform float lamp_power;
uniform float wet = 0.8;
uniform float mirrors = 1.0;            // 0: puddles show only the sky (weak phones)

#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "street.gdshaderinc"
#include "street_wet.gdshaderinc"
#include "air.gdshaderinc"
varying vec3 wp;
varying float view_dist;
varying float sun_here;                  // baked: does the sun reach this spot
const float PI_ = 3.14159265;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_dist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 wpos = wp.xz;
	vec2 g = (wpos - world_rect.xy) * world_rect.zw;
	vec4 s = texture(splat, g);
	vec4 lg = texture(light_grid, g);
	sun_here = s.a;
	// Slow variation, reused to break up the tiling and to place damaged road and puddles
	float big = smoothstep(0.13, 0.30, texture(albedo_arr, vec3(wpos * 0.0127, 5.0)).g);
	float mid = smoothstep(0.12, 0.31, texture(albedo_arr, vec3(wpos.yx * 0.047 + 0.3, 5.0)).g);
	float road = smoothstep(0.50, 0.62, big * 0.65 + mid * 0.35);
	float rest = max(0.0, 1.0 - s.r - s.g - s.b);
	float w0 = rest * (1.0 - road);
	float w4 = rest * road;
	// The two strongest surfaces are enough
	vec2 best = vec2(0.0, w0);
	vec2 next = vec2(4.0, w4);
	if (next.y > best.y) { vec2 t = best; best = next; next = t; }
	vec2 c = vec2(1.0, s.r);
	if (c.y > best.y) { next = best; best = c; } else if (c.y > next.y) { next = c; }
	c = vec2(2.0, s.g);
	if (c.y > best.y) { next = best; best = c; } else if (c.y > next.y) { next = c; }
	c = vec2(3.0, s.b);
	if (c.y > best.y) { next = best; best = c; } else if (c.y > next.y) { next = c; }
	vec2 gx = dFdx(wpos);
	vec2 gy = dFdy(wpos);
	float s1 = best.x < 0.5 ? 0.31 : (best.x > 3.5 ? 0.24 : 0.29);
	vec4 a = textureGrad(albedo_arr, vec3(wpos * s1, best.x), gx * s1, gy * s1);
	vec4 n = textureGrad(nre_arr, vec3(wpos * s1, best.x), gx * s1, gy * s1);
	if (best.y - next.y < 0.88) {              // elsewhere the second one could not show through anyway
		float s2 = next.x < 0.5 ? 0.31 : (next.x > 3.5 ? 0.24 : 0.29);
		vec4 a2 = textureGrad(albedo_arr, vec3(wpos * s2, next.x), gx * s2, gy * s2);
		vec4 n2 = textureGrad(nre_arr, vec3(wpos * s2, next.x), gx * s2, gy * s2);
		float k = smoothstep(-0.10, 0.10, (next.y - best.y) * 0.8 + (dot(a2.rgb, vec3(0.4)) - dot(a.rgb, vec3(0.4))) * 0.9);
		a = mix(a, a2, k);
		n = mix(n, n2, k);
	}
	// Up close: the same grit again, smaller
	float close = 1.0 - smoothstep(4.0, 16.0, view_dist);
	vec4 fine = vec4(0.0);
	vec4 fn2 = vec4(0.5);
	if (close > 0.001) {
		fine = textureGrad(albedo_arr, vec3(wpos.yx * 1.43, 0.0), gx.yx * 1.43, gy.yx * 1.43);
		fn2 = textureGrad(nre_arr, vec3(wpos.yx * 1.43, 0.0), gx.yx * 1.43, gy.yx * 1.43);
	}
	float tar = 1.0 - max(s.g, s.b);
	vec3 col = a.rgb * (0.70 + 0.75 * big) * mix(1.0, 0.55 + 2.2 * dot(fine.rgb, vec3(0.45)), close * 0.7);
	col = col / (1.0 + col * col * 2.2);        // keeps pale stones from blowing out in the sun
	col = mix(col, vec3(dot(col, vec3(0.3, 0.5, 0.2))) * vec3(0.86, 0.94, 1.06), 0.62 * tar);      // tar is grey, not brown
	vec3 mud = pow(max(col, vec3(0.0)), vec3(1.22)) * vec3(0.66, 0.58, 0.50) * (0.62 + 0.75 * mid);                    // the earth is trampled and damp
	col = mix(col, mud, s.g * (1.0 - s.b));
	vec2 water = street_wet(wpos, big, mid, s, 0.0, wet, a.rgb) * smoothstep(0.90, 0.985, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);      // no puddles on a slope
	float puddle = water.x;
	float sheen = water.y;
	col *= 1.0 - 0.40 * sheen - 0.22 * puddle;
	vec2 bump = (n.rg - 0.5) + (fn2.rg - 0.5) * 0.7 * close;
	if (rain > 0.01 && view_dist < 22.0) bump += ripples(wpos) * rain * 0.20 * puddle * (1.0 - view_dist / 22.0) / 0.12;
	vec2 flat_ = bump * mix(1.0, 0.12, puddle);
	vec3 nv = normalize(TANGENT * flat_.x * 2.4 + BINORMAL * flat_.y * 2.4 + NORMAL);
	vec3 nw = (INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz;
	float rough = mix(mix(n.b, 0.42, sheen), 0.05, puddle);
	ALBEDO = col;
	NORMAL_MAP = vec3(flat_ + 0.5, 1.0);
	ROUGHNESS = rough;
	AO = lg.a;
	vec3 air = sky_ambient(nw);
	vec3 lamps = lg.rgb * lg.rgb * 4.0 * lamp_power;
	lamps = lamps / (1.0 + lamps * 0.35);
	vec3 mir = vec3(0.0);
	float shine = max(puddle, sheen * 0.55);
	if (shine > 0.03) {
		// Water and wet tar blur what they show along the grain of the street, they do not chop it into dots
		vec2 soft = textureGrad(nre_arr, vec3(wpos * s1, best.x), gx * s1 * 7.0, gy * s1 * 7.0).rg - 0.5;
		soft = soft * mix(0.55, 0.10, puddle) + (rain > 0.01 ? (flat_ - (n.rg - 0.5) * 0.12) * puddle * 0.6 : vec2(0.0));
		vec3 nm = normalize(TANGENT * soft.x + BINORMAL * soft.y + NORMAL);
		float fr = 0.035 + 0.965 * pow(1.0 - clamp(dot(nm, VIEW), 0.0, 1.0), 4.2);
		float w = fr * shine * (0.35 + 0.65 * lg.a);
		vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, nm), 0.0)).xyz);
		// At your feet the street hardly mirrors anything: the plain sky will do there
		vec3 seen = mirrors > 0.5 && view_dist < 90.0 && w > 0.016 ? street_mirror(wp, r, mix(0.55, 0.06, puddle), air) : sky_mirror(vec3(r.x, max(r.y, 0.03), r.z), 2.0);
		mir = seen * w;
	}
	EMISSION = frosted(col * (lamps + air * lg.a + flashes(wp, nw, CAMERA_POSITION_WORLD)) + mir, wp, nw) + a.rgb * a.a * step(2.5, best.x) * step(best.x, 3.5) * (0.75 + 0.35 * sin(TIME * 1.3 + wpos.x * 0.5 + wpos.y * 0.4));
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float att = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		att = min(att, mix(1.0, sun_here, smoothstep(shadow_reach * 0.72, shadow_reach * 0.95 + 0.1, view_dist)));
	}
	vec3 lit = LIGHT_COLOR * (att * ndl / PI_);
	DIFFUSE_LIGHT += lit;
	vec3 h = normalize(VIEW + LIGHT);
	float a = max(ROUGHNESS * ROUGHNESS, 0.012);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float d = ndh * ndh * (a * a - 1.0) + 1.0;
	float ldh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float sp = a * a / (d * d * max(0.1, ldh * ldh) * (a * 4.0 + 2.0));
	SPECULAR_LIGHT += lit * (sp / (1.0 + sp * 0.11)) * 0.040;
}
