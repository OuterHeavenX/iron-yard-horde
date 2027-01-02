shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_back;
// Blood, slime, scorch marks and bullet holes, lying on the ground or stuck to a wall.
// INSTANCE_CUSTOM  x: born (whole seconds)  y: tile, + 8 wet  z: life  w: born (the rest)
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"
#include "born.gdshaderinc"
uniform sampler2D sheet : source_color, filter_linear_mipmap;
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
varying vec4 tint;
varying float wet;
varying float slime;
varying vec3 wp;
varying vec3 wn;
varying vec3 base;
void vertex() {
	float age = age_of(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.w);
	wet = step(7.5, INSTANCE_CUSTOM.y);
	float tile = INSTANCE_CUSTOM.y - wet * 8.0;
	slime = step(2.5, tile) * step(tile, 3.5);
	float grow = 1.0 - exp(-age * 7.0) * 0.5 * wet;
	VERTEX.xz *= grow;
	if (age < 0.0 || age > INSTANCE_CUSTOM.z) VERTEX = vec3(0.0);
	UV = (UV + vec2(mod(tile, 4.0), floor(tile * 0.25 + 0.01))) * vec2(0.25, 0.5);
	tint = vec4(COLOR.rgb, COLOR.a * (1.0 - smoothstep(INSTANCE_CUSTOM.z * 0.8, INSTANCE_CUSTOM.z, age)));
	wet *= 1.0 - 0.6 * smoothstep(4.0, 20.0, age);           // it dries
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_MATRIX[1].xyz);
	vec4 lg = textureLod(light_grid, (wp.xz + wn.xz * 1.2 - world_rect.xy) * world_rect.zw, 0.0);
	vec3 lamp = lg.rgb * lg.rgb * 4.0 * lamp_power;
	base = sky_ambient(wn) * (0.45 + 0.65 * lg.a) + lamp / (1.0 + lamp * 0.85) + sun_tone * 0.5 * lg.a * max(0.0, dot(wn, vec3(-0.835, 0.335, -0.436)));
}
void fragment() {
	vec4 c = texture(sheet, UV);
	float a = c.a * tint.a;
	if (a < 0.01) discard;
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	// What runs in the aliens is clear where it is thin, nearly black where it is deep, and threads of it still glow
	float pool = clamp(c.a * 1.35 - 0.35, 0.0, 1.0) * slime;
	float vein = smoothstep(0.83, 0.99, c.g);
	vec3 col = c.rgb * tint.rgb * mix(1.0, 0.16 + 0.30 * vein * vein, pool) * (base + flashes(wp, wn, CAMERA_POSITION_WORLD));
	col += tint.rgb * vein * vein * pool * 0.16 * wet;
	// Fresh blood is a dark mirror: it shows the sky, and your flashlight finds its edges
	float thick = clamp(c.a * 1.3 - 0.2, 0.0, 1.0) * wet;
	vec2 e = vec2(dFdx(c.a), dFdy(c.a)) * 2.0;
	vec3 n = normalize(wn + (INV_VIEW_MATRIX * vec4(-e.x, e.y, 0.0, 0.0)).xyz * 0.9 + vec3(c.r - 0.7, 0.0, c.g - 0.7) * 0.25);
	float fr = 0.04 + 0.96 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0);
	col += (sky_mirror(reflect(-v, n), 3.0) * base * 1.6 * fr + torch(wp, v) * pow(clamp(dot(n, v), 0.0, 1.0), 24.0) * 0.30) * thick;
	ALBEDO = col;
	ALPHA = a;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
