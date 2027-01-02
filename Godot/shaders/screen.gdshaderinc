// The finished solid part of the picture, and how far away each bit of it is. Only the ULTRA level asks for these.
uniform sampler2D shown : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D deep : hint_depth_texture, repeat_disable, filter_nearest;

uniform sampler2D noise : filter_nearest, repeat_enable;
float grain(vec2 px) { return texelFetch(noise, ivec2(mod(px, 64.0)), 0).b; }        // blue noise: no weave, no worms

// metres in front of the camera
float metres(float raw, mat4 p) { return p[3][2] / (raw * 2.0 - 1.0 + p[2][2]); }

vec3 shown_at(vec2 uv) { return textureLod(shown, uv, 0.0).rgb; }       // the engine hands it back as light, not as screen values

// Follow a ray through the picture until it goes behind something. xy: where in the picture, z: how far it went, w: how sure we are
vec4 trace(vec3 from, vec3 dir, mat4 p, float shake, float reach) {
	float k = pow(reach / 0.25, 1.0 / 15.0);
	float t = 0.25 * (0.88 + 0.24 * shake);
	float last = 0.0;
	for (int i = 0; i < 16; i++) {
		vec3 q = from + dir * t;
		if (q.z > -0.3) break;
		vec4 c = p * vec4(q, 1.0);
		vec2 uv = c.xy / c.w * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) break;
		float d = metres(textureLod(deep, uv, 0.0).r, p);
		float behind = -q.z - d;
		if (behind > 0.02 && d > 1.1 && behind < (t - last) * 1.3 + 0.35) {
			float a = last;
			float b = t;
			float fa = -1.0;
			float fb = behind;
			for (int j = 0; j < 5; j++) {
				float m = j < 4 ? (a + b) * 0.5 : mix(a, b, clamp(-fa / max(fb - fa, 0.001), 0.0, 1.0));       // halving, and then straight to where it must be
				q = from + dir * m;
				c = p * vec4(q, 1.0);
				uv = c.xy / c.w * 0.5 + 0.5;
				float f = -q.z - metres(textureLod(deep, uv, 0.0).r, p);
				if (f > 0.0) { b = m; fb = f; } else { a = m; fa = f; }
				behind = f;
			}
			// Met it, or only went past behind it? What is hidden there nobody knows, and guessing looks like static
			float off = abs(behind) / (0.10 + 0.05 * t);
			vec2 e = smoothstep(vec2(0.0), vec2(0.07, 0.10), uv) * smoothstep(vec2(0.0), vec2(0.07, 0.10), 1.0 - uv);
			return vec4(uv, t, e.x * e.y * (1.0 - smoothstep(0.6, 1.5, off)) * (1.0 - smoothstep(reach * 0.6, reach, t)));
		}
		last = t;
		t *= k;
	}
	return vec4(0.0);
}
