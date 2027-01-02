// A simulated explosion, played from a strip of 56 pictures (Tools/simulate_fire.py).
// COLOR: what burns (petrol, plasma ...), a: how much smoke   INSTANCE_CUSTOM  x: born (whole seconds)  y: how long  z: mirrored  w: born (the rest)
// The sheet it is drawn on bulges towards you like the near half of a ball, so its foot is a curve on the ground and what
// stands inside is swallowed. SOFT (ULTRA): it also melts into whatever it touches.
uniform sampler2D strip : filter_linear_mipmap, repeat_disable;
#ifdef SOFT
uniform sampler2D deep : hint_depth_texture, repeat_disable, filter_nearest;
varying vec2 depth_soft;
#endif
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
#include "ambient.gdshaderinc"
#include "flash.gdshaderinc"
#include "air.gdshaderinc"
#include "born.gdshaderinc"
const float LAST = 55.0;
varying float t;
varying float f;                       // which picture, and how far towards the next
varying float shows;                   // how much of the cloud's full width this sheet covers
varying vec4 burn;
varying vec3 above;
varying vec3 shade;
varying float side;
varying float from_you;
varying float close;                   // it went off in your face
varying vec4 haze;

// The pictures step back as the cloud grows
float wide(float i) { return 0.54 + 0.46 * smoothstep(0.0, 26.0, i); }

void vertex() {
	t = age_of(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.w) / INSTANCE_CUSTOM.y;
	side = INSTANCE_CUSTOM.z;
	burn = COLOR;
	vec3 at = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	if (t < 0.0 || t >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		f = pow(t, 0.86) * LAST;
		shows = wide(floor(f) + 1.0);
		vec3 to = CAMERA_POSITION_WORLD - at;
		float away = length(to.xz);
		close = smoothstep(0.62, 0.24, away / s);
		vec3 fw = vec3(to.x, 0.0, to.z) / (away + 0.0001);
		vec3 r = vec3(fw.z, 0.0, -fw.x);
		// Seen from above it leans back towards you
		float tilt = clamp(to.y / (away + 0.01), 0.0, 1.2);
		vec3 u = normalize(vec3(-fw.x * tilt, 1.0, -fw.z * tilt));
		vec2 p = vec2(VERTEX.x, (VERTEX.y + 0.5) * 254.0 / 290.0) * shows;
		float ball = 0.16 + 0.20 * smoothstep(0.0, 0.25, t);
		vec2 o = vec2(p.x, max(0.0, p.y - ball * 0.55)) / ball;
		float bulge = min(pow(max(0.0, 1.0 - dot(o, o)), 1.25) * ball * 0.80 * s, away * 0.6);
		vec3 w = at + (r * p.x + u * p.y) * s + fw * (bulge + min(s * 0.055, away * 0.2));
		vec4 lg = textureLod(light_grid, (at.xz - world_rect.xy) * world_rect.zw, 1.0);
		vec3 l = lg.rgb * lg.rgb * 4.0 * lamp_power;
		vec3 mid = at + vec3(0.0, s * 0.25, 0.0) + fw * s * 0.25;
		vec3 mine = torch(mid, fw) * 0.6;
		above = sky_ambient(vec3(-0.6, 0.8, -0.2)) * 1.1 + sun_tone * 0.75 * lg.a + l * 0.2 + mine;
		shade = sky_ambient(vec3(0.0, 0.3, 0.0)) * 0.95 + l * 0.45 + mine;
		// Smoke is grey whatever the sky: take half the colour out of its light
		above = mix(above, vec3(dot(above, vec3(0.35, 0.45, 0.20))), 0.55);
		shade = mix(shade, vec3(dot(shade, vec3(0.35, 0.45, 0.20))), 0.55);
		vec4 e = VIEW_MATRIX * vec4(w, 1.0);
		from_you = -e.z;
		haze = air_view(e.xyz, PROJECTION_MATRIX);
		POSITION = PROJECTION_MATRIX * e;
#ifdef SOFT
		depth_soft = vec2(-e.z, 1.0 / max(s * 0.055, 0.15));
#endif
	}
}

vec4 cell(float i, vec2 uv) {
	float k = shows / wide(i);
	uv = vec2(0.5 + (uv.x - 0.5) * k, 1.0 - (1.0 - uv.y) * k);
	vec2 c = vec2(mod(i, 7.0), floor(i / 7.0));
	return texture(strip, (c * vec2(290.0, 254.0) + 2.0 + clamp(uv, 0.006, 0.994) * vec2(290.0, 254.0)) / 2048.0);
}

void fragment() {
	vec2 uv = side > 0.5 ? vec2(1.0 - UV.x, UV.y) : UV;
	float i = min(floor(f), LAST - 1.0);
	vec4 a = mix(cell(i, uv), cell(i + 1.0, uv), f - i);
	float h = pow(a.r, 2.3);
	// What burns gives the colour; the cooler it is the deeper, the hotter the paler, like anything that glows
	vec3 fire = pow(burn.rgb, vec3(mix(1.38, 0.62, smoothstep(0.02, 0.80, h)))) * (h * 4.2 + smoothstep(0.30, 1.0, h) * 0.6);
	fire *= (1.0 + 1.2 * smoothstep(0.08, 0.0, t)) * (1.0 - 0.58 * close);
	// Oily and black at first, greyer as it spreads
	vec3 soot = mix(vec3(0.055, 0.050, 0.047), vec3(0.27, 0.258, 0.25), smoothstep(0.08, 0.60, t));
	vec3 smoke = (above * a.g + shade * a.b) * soot + shade * a.a * soot * 0.55;
	smoke += pow(burn.rgb, vec3(1.5)) * a.a * 0.07 * smoothstep(0.40, 0.0, t);
	float cut = (1.0 - 0.48 * smoothstep(0.20, 0.46, t)) * (1.0 - smoothstep(0.46, 0.96, t)) * smoothstep(0.4, 3.0, from_you);       // you must see through it again soon
#ifdef SOFT
	float raw = textureLod(deep, SCREEN_UV, 0.0).r;
	cut *= clamp((PROJECTION_MATRIX[3][2] / (raw * 2.0 - 1.0 + PROJECTION_MATRIX[2][2]) - depth_soft.x) * depth_soft.y, 0.0, 1.0);
#else
	cut *= smoothstep(0.0, 0.10, (1.0 - UV.y) * shows + 0.02 * sin(UV.x * 21.0 + t * 5.0 + side * 2.0));
#endif
	// Late on the cloud fills its frame: no straight edges
	vec2 rim = smoothstep(vec2(0.0), vec2(0.02 + 0.13 * t), vec2(0.5 - abs(UV.x - 0.5), UV.y));
	cut *= rim.x * rim.y * mix(1.0, smoothstep(1.0, 0.25, length(vec2(UV.x - 0.5, (UV.y - 0.62) * 0.9) * 2.0)) * 0.75, close);
	float k = a.a * burn.a;
	ALBEDO = ((fire + smoke * burn.a) * haze.a + haze.rgb * k) * cut;
	ALPHA = k * cut;
}
