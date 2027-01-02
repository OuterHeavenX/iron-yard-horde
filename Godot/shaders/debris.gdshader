shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Doors, bonnets, wheels and rubble on their way through the air, and where they come to rest. See scripts/debris.gd
// instance matrix  x column: velocity   y column: what it spins about, and how fast
//                  z column: height of the ground where it lands, size, which piece   origin: where it was thrown
// COLOR            paint, a: how hot     INSTANCE_CUSTOM  born (whole seconds), life, when it lands, born (the rest)
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"
#include "born.gdshaderinc"
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
const float G = 14.0;
varying vec3 wp;
varying vec3 wn;
varying vec3 glow;
varying vec3 light;

vec3 turn(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

void vertex() {
	float age = age_of(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.w);
	vec3 v0 = MODEL_MATRIX[0].xyz;
	vec3 s = MODEL_MATRIX[2].xyz;
	if (age < 0.0 || age > INSTANCE_CUSTOM.y || abs(UV2.x - s.z) > 0.5) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		float t1 = INSTANCE_CUSTOM.z;
		float up = max(0.0, (G * t1 - v0.y) * 0.30);
		float t2 = 2.0 * up / G;
		vec3 p = MODEL_MATRIX[3].xyz;
		if (age < t1) {
			p += v0 * age - vec3(0.0, 0.5 * G * age * age, 0.0);
		} else {
			float b = min(age - t1, t2);
			p.xz += v0.xz * (t1 + b * 0.5 + 0.12 * (1.0 - exp(-4.0 * max(0.0, age - t1 - t2))));
			p.y = s.x + up * b - 0.5 * G * b * b;
		}
		float rate = length(MODEL_MATRIX[1].xyz) + 0.0001;
		vec3 k = MODEL_MATRIX[1].xyz / rate;
		float a1 = rate * t1;
		float rest = ceil(a1 / 6.2831853 + 0.3) * 6.2831853;       // it ends up lying flat
		float a = age < t1 ? rate * age : mix(a1, rest, smoothstep(0.0, t2 + 0.22, age - t1));
		float yaw = float(INSTANCE_ID) * 2.4;
		vec3 q = vec3(VERTEX.x * cos(yaw) - VERTEX.z * sin(yaw), VERTEX.y, VERTEX.x * sin(yaw) + VERTEX.z * cos(yaw));
		vec3 n = vec3(NORMAL.x * cos(yaw) - NORMAL.z * sin(yaw), NORMAL.y, NORMAL.x * sin(yaw) + NORMAL.z * cos(yaw));
		wp = p + turn(q, k, a) * s.y;
		wp.y -= 0.6 * smoothstep(INSTANCE_CUSTOM.y - 1.5, INSTANCE_CUSTOM.y, age);
		wn = turn(n, k, a);
		vec4 e = VIEW_MATRIX * vec4(wp, 1.0);
		VERTEX = e.xyz;
		POSITION = PROJECTION_MATRIX * e;
		vec4 lg = textureLod(light_grid, (p.xz - world_rect.xy) * world_rect.zw, 1.0);
		vec3 lamp = lg.rgb * lg.rgb * 4.0 * lamp_power;
		light = lamp / (1.0 + lamp * 0.85) * 0.8;
		float heat = COLOR.a * exp(-age * 0.55);
		glow = vec3(1.9, 0.42, 0.06) * heat * heat;
	}
	wn = normalize(wn + vec3(0.0001));
}

void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 n = normalize(wn);
	if (dot(n, v) < 0.0) n = -n;
	vec3 l = vec3(-0.835, 0.335, -0.436);
	vec3 col = COLOR.rgb * (sky_ambient(n) * 0.9 + light + sun_tone * max(0.0, dot(n, l)) * 0.8 + flashes(wp, n, CAMERA_POSITION_WORLD));
	float fr = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);
	col += sky_ambient(reflect(-v, n)) * (0.04 + 0.30 * fr) + torch(wp, v) * pow(clamp(dot(n, v), 0.0, 1.0), 18.0) * 0.20;
	ALBEDO = frosted(col, wp, n) + glow * (0.35 + 0.65 * fr);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
