shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, unshaded, shadows_disabled;
// Tufts of grass, weeds and reeds. One quad each, crossed with a second one; they lean in the wind and shrink into
// the ground far away. INSTANCE_CUSTOM.x: which plant, y: phase, z: baked sun there
uniform sampler2DArray albedo_arr : source_color, filter_linear_mipmap, repeat_disable;
uniform float page = 20.0;
uniform float reach = 42.0;
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"
varying vec3 wp;
varying vec3 lamps;
varying float up;
varying float sunny;

void vertex() {
	float k = floor(INSTANCE_CUSTOM.x * 15.99);
	vec3 at = MODEL_MATRIX[3].xyz;
	float d = distance(at, CAMERA_POSITION_WORLD);
	float keep = 1.0 - smoothstep(reach * 0.62, reach, d);
	up = VERTEX.y;
	vec3 v = VERTEX * keep;
	wp = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	float w = sin(TIME * 1.6 + at.x * 0.35 + at.z * 0.22) + 0.5 * sin(TIME * 3.7 + INSTANCE_CUSTOM.y * 6.28);
	float s = length(MODEL_MATRIX[1].xyz);
	wp.xz += vec2(0.07, 0.04) * w * up * up * s;
	vec2 aw = wp.xz - CAMERA_POSITION_WORLD.xz;          // it parts where you walk
	float near = 1.0 - smoothstep(0.2, 1.1, length(aw));
	wp.xz += normalize(aw + 0.001) * near * 0.45 * up;
	wp.y -= near * 0.35 * up * s;
	// 0-3 grass, 4-5 weeds, 8-11 reeds
	vec4 r = k < 3.5 ? vec4(k * 256.0, 0.0, 256.0, 256.0) : (k < 7.5 ? vec4((k - 4.0) * 256.0, 256.0, 256.0, 256.0) : vec4(512.0 + (k - 8.0) * 128.0, 768.0, 128.0, 256.0));
	UV = (r.xy + vec2(clamp(UV.x, 0.012, 0.988), clamp(UV.y, 0.012, 0.992)) * r.zw) / 1024.0;
	vec4 lg = textureLod(light_grid, (at.xz - world_rect.xy) * world_rect.zw, 0.0);
	vec3 l = lg.rgb * lg.rgb * 4.0 * lamp_power;
	lamps = l / (1.0 + l * 0.35) + sky_ambient(vec3(0.0, 0.9, 0.0)) * lg.a;
	sunny = INSTANCE_CUSTOM.z;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(wp, 1.0));
}

void fragment() {
	vec4 a = texture(albedo_arr, vec3(UV, page));
	if (a.a < 0.40) discard;
	vec3 leaf = mix(a.rgb, vec3(dot(a.rgb, vec3(0.3, 0.5, 0.2))) * vec3(1.05, 0.98, 0.74), 0.45) * 0.52;
	vec3 c = leaf * (lamps * (0.45 + 0.65 * up) + sun_tone * sunny * 0.55 * up + flashes(wp, vec3(0.0, 1.0, 0.0), CAMERA_POSITION_WORLD) * 0.9);
	ALBEDO = c;
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
