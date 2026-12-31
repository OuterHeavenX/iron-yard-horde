// Sky light: one colour from above, one from the glowing side of the sky, one bounced from below.
// Each night sets its own colours (see weather.gd).
global uniform sampler2D sky_small : source_color, filter_linear_mipmap, repeat_enable;
global uniform float ambient_power;
global uniform vec3 amb_up;
global uniform vec3 amb_down;
global uniform vec3 amb_side;
global uniform vec4 sky_grade;           // rgb tint, a how grey
global uniform vec3 sun_tone;

vec3 sky_ambient(vec3 n) {
	vec3 a = mix(amb_down, amb_up, n.y * 0.5 + 0.5);
	a += amb_side * max(dot(n, vec3(-0.886, 0.05, -0.463)), 0.0);
	return a * ambient_power;
}

vec3 sky_mirror(vec3 d, float lod) {
	float el = asin(clamp(abs(d.y), 0.0, 1.0));
	vec3 c = textureLod(sky_small, vec2(atan(d.x, -d.z) / 6.2831853 + 0.5, 1.0 - sqrt(el / 1.5707963)), lod).rgb;
	return mix(c, vec3(dot(c, vec3(0.3, 0.5, 0.2))), sky_grade.a) * sky_grade.rgb;
}
