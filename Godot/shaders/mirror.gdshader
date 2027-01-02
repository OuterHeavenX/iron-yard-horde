shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// Puddles that show what really stands behind them: cars, signs, fires, whoever is coming for you. Drawn over the
// street once all solid things are in the picture (ULTRA). Where the picture has no answer, the street's own map of
// lamps and roofs (street.gdshaderinc) still shows through.
#include "screen.gdshaderinc"
#include "street_wet.gdshaderinc"
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray nre_arr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D splat : filter_linear, repeat_disable;
uniform float wet = 0.8;
uniform float paved = 0.0;             // 1: pavements and road paint, which have their own tiles
global uniform vec4 world_rect;
global uniform float rain;
varying vec3 wp;
varying flat float layer;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	layer = floor(UV2.x + 0.001);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 0.9994;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float d = -VERTEX.z;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float fr = 0.035 + 0.965 * pow(1.0 - clamp(dot(up, VIEW), 0.0, 1.0), 4.0);
	if (d > 70.0 || fr < 0.05 || dot(NORMAL, up) < 0.94) discard;
	vec4 s = textureLod(splat, (wp.xz - world_rect.xy) * world_rect.zw, 0.0);
	float big = smoothstep(0.13, 0.30, texture(albedo_arr, vec3(wp.xz * 0.0127, 5.0)).g);
	vec2 m = street_wet(wp.xz, big, smoothstep(0.12, 0.31, texture(albedo_arr, vec3(wp.zx * 0.047 + 0.3, 5.0)).g), s, paved, wet,
		paved > 0.5 ? texture(albedo_arr, vec3(UV, layer)).rgb : texture(albedo_arr, vec3(wp.xz * 0.31, s.r > 0.5 ? 1.0 : (s.g > 0.5 ? 2.0 : 0.0))).rgb);
	float shine = max(m.x, m.y * 0.42);
	float w = clamp(fr * shine * 1.25, 0.0, 1.0);
	if (w < 0.03) discard;
	// Water lies flat; wet tar breaks the picture up a little
	vec2 uv = paved > 0.5 ? UV : wp.xz * 0.31;
	vec2 b = textureGrad(nre_arr, vec3(uv, paved > 0.5 ? layer : 0.0), dFdx(uv) * 5.0, dFdy(uv) * 5.0).rg - 0.5;
	b *= mix(0.13, 0.045, m.x) / (1.0 + d * 0.05);
	if (rain > 0.01 && d < 24.0) b += wet_rings(wp.xz, TIME) * rain * 0.16 * m.x * (1.0 - d / 24.0);
	vec3 n = normalize(up + (VIEW_MATRIX * vec4(b.x, 0.0, b.y, 0.0)).xyz);
	vec3 r = reflect(-VIEW, n);
	if (dot(r, up) < 0.01) r = normalize(r + up * (0.02 - dot(r, up)));
	float g = grain(FRAGCOORD.xy);
	vec4 hit = trace(VERTEX + up * 0.02, r, PROJECTION_MATRIX, g, 46.0);
	if (hit.w < 0.01) discard;
	// On rough tar a light is not a picture but a streak towards you
	float soft = mix(0.085, 0.003, m.x) * hit.z / (d + hit.z) * PROJECTION_MATRIX[1][1] * 0.5;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float o = (float(i) + g - 2.5) * 0.5;
		c += min(shown_at(hit.xy + vec2(0.18 * (fract(g * 7.0 + float(i) * 0.38) - 0.5), o) * soft), vec3(4.0)) * (0.30 - 0.11 * abs(o));
	}
	ALBEDO = c * mix(0.72, 0.94, m.x);
	ALPHA = w * hit.w;
}
