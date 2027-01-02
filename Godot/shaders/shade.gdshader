shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 5;
// Shadows the horde throws in the light of the nearest street lamp, sign or fire - or of whatever has just blown up.
// Every body is drawn once more, flattened onto the street away from the light. The stencil lets no spot darken twice.
#include "bones.gdshaderinc"
#include "air.gdshaderinc"
uniform sampler2D lamp_cells : filter_nearest, repeat_disable;
uniform float strength = 0.62;
global uniform vec4 world_rect;
global uniform float lamp_power;
global uniform vec4 flash_a;
global uniform vec4 flash_a_col;
varying float dark;

void vertex() {
	ivec4 b = ivec4(CUSTOM0 + 0.5);
	vec4 w = CUSTOM1;
	w.w = 0.0;
	w /= (w.x + w.y + w.z);
	mat4 m = pose(INSTANCE_CUSTOM.x, b, w);
	vec4 v = vec4(VERTEX, 1.0);
	vec3 p = (MODEL_MATRIX * vec4(dot(m[0], v), dot(m[1], v), dot(m[2], v), 1.0)).xyz;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 q = (at.xz - world_rect.xy) * world_rect.zw * 128.0;
	vec2 c = floor(q);
	vec4 l = texelFetch(lamp_cells, ivec2(clamp(c, 0.0, 127.0)), 0);
	// how clearly one lamp rules here changes smoothly from square to square, so that no shadow ever jumps
	vec2 f = q - 0.5 - floor(q - 0.5);
	ivec2 i = ivec2(clamp(floor(q - 0.5), 0.0, 126.0));
	float share = mix(mix(texelFetch(lamp_cells, i, 0).a, texelFetch(lamp_cells, i + ivec2(1, 0), 0).a, f.x), mix(texelFetch(lamp_cells, i + ivec2(0, 1), 0).a, texelFetch(lamp_cells, i + ivec2(1, 1), 0).a, f.x), f.y);
	vec3 lamp = vec3(((c.x + 0.5) * 4.0 - 256.0) + (l.r - 0.5) * 64.0, l.b * 16.0, ((c.y + 0.5) * 4.0 - 256.0) + (l.g - 0.5) * 64.0);
	dark = share * min(1.0, lamp_power);
	float bang = max(flash_a_col.r, max(flash_a_col.g, flash_a_col.b));
	if (bang > 0.02) {
		float k = max(0.0, 1.0 - distance(flash_a.xyz, at) / flash_a.w);
		k = k * k * bang;
		if (k > dark * 0.35) {
			lamp = vec3(flash_a.x, max(flash_a.y, at.y + 2.3), flash_a.z);
			dark = min(1.0, k * 3.0);
		}
	}
	float g = at.y + 0.03;
	float t = (lamp.y - g) / max(lamp.y - p.y, 0.30);
	vec2 o = lamp.xz + (p.xz - lamp.xz) * t - at.xz;
	float far = length(o);
	o *= min(1.0, 6.5 / max(far, 0.001));
	dark *= strength * (1.0 - 0.75 * smoothstep(0.5, 6.0, far));
	vec4 e = VIEW_MATRIX * vec4(at.x + o.x, g, at.z + o.y, 1.0);
	dark *= air_view(e.xyz, PROJECTION_MATRIX).a * (1.0 - smoothstep(24.0, 34.0, -e.z));
	e.xyz *= 0.992;
	POSITION = PROJECTION_MATRIX * e;
}

void fragment() {
	if (dark < 0.01) discard;
	ALBEDO = vec3(0.004, 0.004, 0.010);
	ALPHA = dark;
}
