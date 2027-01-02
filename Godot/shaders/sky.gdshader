shader_type sky;
// Painted upper half of the sky (row = square root of elevation), graded for each night,
// with distant lightning and, some nights, a moon.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
#include "air.gdshaderinc"
global uniform float storm;
// The camera's axes, divided by how far it sees. Global, because touching a uniform of the sky itself makes the engine
// paint and blur its whole reflection again.
global uniform vec3 view_x;
global uniform vec3 view_y;
global uniform vec3 view_z;
global uniform vec4 sky_grade;
uniform vec3 haze : source_color = vec3(0.36, 0.25, 0.26);
uniform vec4 moon = vec4(0.0, 1.0, 0.0, 0.0);        // direction, size in radians
uniform vec3 moon_color : source_color = vec3(1.0, 0.5, 0.3);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void sky() {
	float el = asin(clamp(EYEDIR.y, -1.0, 1.0));
	vec2 uv = vec2(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5, 1.0 - sqrt(max(el, 0.0) / (PI * 0.5)));
	vec3 c = textureLod(panorama, vec2(uv.x, clamp(uv.y, 0.002, 0.996)), 0.0).rgb;
	float grey = dot(c, vec3(0.3, 0.5, 0.2));
	float side = smoothstep(0.35, 0.0, abs(fract(uv.x + 0.22) - 0.5));
	vec3 bolt = vec3(0.45, 0.42, 0.75) * storm * side * smoothstep(0.0, 0.5, c.b * 3.0) * exp(-max(el, 0.0) * 1.6);
	c = mix(c, vec3(grey), sky_grade.a) * sky_grade.rgb;
	if (moon.w > 0.0) {
		float d = acos(clamp(dot(EYEDIR, moon.xyz), -1.0, 1.0)) / moon.w;
		float cloud = smoothstep(0.05, 0.22, grey) * 0.55;
		if (d < 1.0) {
			vec3 r = normalize(cross(moon.xyz, vec3(0.0, 1.0, 0.0)));
			vec2 p = vec2(dot(EYEDIR, r), dot(EYEDIR, cross(r, moon.xyz))) / sin(moon.w);
			float seas = noise(p * 2.1 + 7.3) * 0.62 + noise(p * 4.7 + 1.9) * 0.38;
			float fine = noise(p * 13.0) * 0.6 + noise(p * 29.0) * 0.4;
			vec3 disc = moon_color * (0.55 + 0.45 * sqrt(max(0.0, 1.0 - dot(p, p)))) * mix(1.0, 0.50, smoothstep(0.46, 0.66, seas)) * (0.80 + 0.32 * fine);
			c = mix(c, mix(disc, c + disc * 0.35, cloud), smoothstep(1.0, 0.975, d));
		}
		c += moon_color * (exp(-max(d - 1.0, 0.0) * 1.6) * 0.16 + exp(-max(d - 1.0, 0.0) * 0.35) * 0.05);
	}
	c += bolt;
	c = mix(c, haze * 0.5, smoothstep(0.0, -0.08, el));
	c *= energy;
	if (!AT_CUBEMAP_PASS) {
		// Where on the screen this is, from the camera's own axes: the browser renderer hands a sky no screen position
		vec2 at = vec2(dot(EYEDIR, view_x), -dot(EYEDIR, view_y)) / max(dot(EYEDIR, view_z), 0.01) * 0.5 + 0.5;
		vec4 a = air_at(at, 1e5);
		// A sky speaks in screen colours here, the air in light: there and back again
		c = c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878) * a.a + a.rgb;
		c = max(1.055 * pow(max(c, vec3(0.0)), vec3(0.4166667)) - 0.055, vec3(0.0));
	}
	COLOR = c;
}
