shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Every spark, blood drop and puff of smoke in one draw call. The script writes an instance once,
// at birth; from then on this shader works out where it is.
//
// instance matrix  x column: velocity   y column: start size, end size, drag
//                  z column: gravity, spin, stretch along the velocity   origin: birthplace
// COLOR            rgb, a = opacity      INSTANCE_CUSTOM  birth time, life, tile + additive * 16, random

uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform float now;
varying vec4 tint;
varying float add;
varying vec2 uv;

void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / max(INSTANCE_CUSTOM.y, 0.001);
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
			float a = INSTANCE_CUSTOM.w * 6.283 + ex.y * age;
			c = vec2(c.x * cos(a) - c.y * sin(a), c.x * sin(a) + c.y * cos(a));
		}
		q.xy += c;
		POSITION = PROJECTION_MATRIX * q;
		VERTEX = q.xyz;
		float fade = k < 0.12 ? smoothstep(0.0, 0.12, k + 0.06) : 1.0 - smoothstep(0.45, 1.0, k);
		// nothing should fill the screen because it went off in your face
		fade *= smoothstep(0.35, 1.0 + s * 0.45, -q.z);
		tint = vec4(COLOR.rgb, COLOR.a * fade);
	}
	add = step(15.5, INSTANCE_CUSTOM.z);
	float t = INSTANCE_CUSTOM.z - add * 16.0;
	uv = (UV + vec2(mod(t, 4.0), floor(t / 4.0 + 0.01))) * 0.25;
}

void fragment() {
	vec4 c = texture(sheet, uv);
	float a = c.a * tint.a;
	ALBEDO = c.rgb * tint.rgb * a * mix(1.0, 1.7, add);
	ALPHA = a * (1.0 - add);
}
