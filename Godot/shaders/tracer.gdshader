shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Bullet trails and lightning. x column: from, y column: to, origin unused. Drawn as a ribbon facing you.
#include "born.gdshaderinc"
uniform sampler2D sheet : source_color, filter_linear_mipmap;
varying vec4 c;
varying float style;
void vertex() {
	vec3 a = MODEL_MATRIX[0].xyz;
	vec3 b = MODEL_MATRIX[1].xyz;
	float width = MODEL_MATRIX[2].x;
	float age = age_of(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.w);
	float k = age / INSTANCE_CUSTOM.y;
	style = INSTANCE_CUSTOM.z;
	if (k < 0.0 || k > 1.0) {
		POSITION = vec4(0.0, 0.0, 9.0, 1.0);
	} else {
		float len = distance(a, b);
		if (style < 0.5) {
			// a short streak that races along the path
			float head = min(1.0, (k + 0.35) * 1.25);
			float tail = max(0.0, head - 14.0 / max(len, 14.0));
			vec3 a0 = mix(a, b, tail);
			b = mix(a, b, head);
			a = a0;
		}
		vec3 p = mix(a, b, UV.x);
		vec3 side = normalize(cross(b - a, p - CAMERA_POSITION_WORLD) + vec3(0.00001));
		float d = distance(p, CAMERA_POSITION_WORLD);
		p += side * (UV.y - 0.5) * width * (1.0 + d * 0.02);
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
	}
	c = vec4(COLOR.rgb, (1.0 - k) * COLOR.a);
}
void fragment() {
	float y = abs(UV.y - 0.5) * 2.0;
	if (style < 0.5) {
		float g = exp(-y * y * 9.0) * (0.25 + 0.75 * UV.x);
		ALBEDO = (c.rgb * g + vec3(1.0) * exp(-y * y * 60.0) * UV.x) * c.a;
	} else {
		vec2 u = vec2(fract(UV.x * style + now.y * 7.0), UV.y);
		float bolt = texture(sheet, vec2(0.25, 0.75) + (u * 0.96 + 0.02) * 0.25).a;
		ALBEDO = (c.rgb * bolt * 2.2 + vec3(1.0) * bolt * bolt * 0.8 + c.rgb * exp(-y * y * 7.0) * 0.22) * c.a;
	}
	ALPHA = 1.0;
}
