shader_type spatial;
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A simulated explosion, played from a strip of 36 pictures (Tools/simulate_fire.py).
// COLOR: what burns (petrol, plasma ...), a: how much smoke   INSTANCE_CUSTOM  x: started  y: seconds  z: mirrored  w: spare
uniform sampler2D strip : filter_linear_mipmap, repeat_disable;
uniform float now = 0.0;
global uniform sampler2D light_grid : filter_linear, repeat_disable;
global uniform vec4 world_rect;
global uniform float lamp_power;
#include "ambient.gdshaderinc"
varying float t;
varying vec4 burn;
varying vec3 above;
varying vec3 shade;
varying float side;

void vertex() {
	t = (now - INSTANCE_CUSTOM.x) / INSTANCE_CUSTOM.y;
	side = INSTANCE_CUSTOM.z;
	burn = COLOR;
	vec3 at = MODEL_MATRIX[3].xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	if (t < 0.0 || t >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		vec3 to = CAMERA_POSITION_WORLD - at;
		vec3 f = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0001));
		vec3 r = vec3(f.z, 0.0, -f.x);
		// Seen from above it leans back towards you
		float tilt = clamp(to.y / (length(to.xz) + 0.01), 0.0, 1.2);
		vec3 u = normalize(vec3(-f.x * tilt, 1.0, -f.z * tilt));
		vec3 w = at + r * VERTEX.x * s + u * (VERTEX.y + 0.46) * s + f * s * 0.10;
		vec4 lg = textureLod(light_grid, (at.xz - world_rect.xy) * world_rect.zw, 1.0);
		vec3 l = lg.rgb * lg.rgb * 4.0 * lamp_power;
		above = sky_ambient(vec3(-0.6, 0.8, -0.2)) * 1.1 + sun_tone * 0.55 * lg.a + l * 0.2;
		shade = sky_ambient(vec3(0.0, 0.3, 0.0)) * 0.95 + l * 0.45;
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
	}
}

vec4 cell(float i, vec2 uv) {
	vec2 c = vec2(mod(i, 6.0), floor(i / 6.0));
	return texture(strip, (c * 170.0 + 2.0 + clamp(uv, 0.008, 0.992) * 170.0) / 1024.0);
}

void fragment() {
	vec2 uv = side > 0.5 ? vec2(1.0 - UV.x, UV.y) : UV;
	float f = pow(clamp(t, 0.0, 0.999), 1.12) * 35.0;
	vec4 a = mix(cell(floor(f), uv), cell(min(35.0, floor(f) + 1.0), uv), fract(f));
	float h = a.r * a.r;
	// Cool gas is deep red, hot gas the fire's own colour, the hottest nearly white
	vec3 fire = burn.rgb * burn.rgb * h * 3.4 + burn.rgb * smoothstep(0.10, 0.55, h) * h * 4.6 + vec3(1.0, 0.92, 0.80) * smoothstep(0.45, 1.0, h) * 3.2;
	fire *= 1.0 + 1.6 * smoothstep(0.12, 0.0, t);
	vec3 smoke = (above * a.g + shade * a.b) * vec3(0.235, 0.218, 0.212) + (shade * 0.050 + above * 0.022) * a.a + burn.rgb * a.a * 0.10 * smoothstep(0.5, 0.0, t);
	float k = a.a * burn.a;
	// Where it stands on the ground it is round, not cut off along a ruler
	float x = UV.x * 2.0 - 1.0;
	float lip = 0.012 + 0.13 * x * x + 0.020 * sin(UV.x * 21.0 + t * 5.0 + side * 2.0) + 0.014 * sin(UV.x * 47.0 - t * 7.0);
	float cut = smoothstep(lip, lip + 0.10, 1.0 - UV.y);
	cut *= 1.0 - smoothstep(0.42, 0.97, t);          // and it thins out, rather than being switched off
	ALBEDO = (fire + smoke * burn.a) * cut;
	ALPHA = k * cut;
}
