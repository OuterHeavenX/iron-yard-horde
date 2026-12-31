shader_type canvas_item;
// Edges of the screen: red when hurt, amber in overdrive, blue under the Yard's shield, white for the nuke
uniform float hurt = 0.0;
uniform float low = 0.0;
uniform float drive = 0.0;
uniform float shield = 0.0;
uniform float white = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float e = smoothstep(0.55, 1.45, length(p));
	float beat = 0.75 + 0.25 * sin(TIME * 6.5);
	float r = e * (hurt * 0.85 + low * 0.55 * beat);
	float d = e * drive * 0.45 * (0.85 + 0.15 * sin(TIME * 9.0));
	float s = e * shield * 0.7;
	vec3 c = vec3(0.62, 0.02, 0.01) * r + vec3(1.0, 0.55, 0.1) * d + vec3(0.2, 0.7, 1.0) * s;
	float a = clamp(r + d + s, 0.0, 0.95);
	COLOR = vec4(mix(a > 0.001 ? c / max(a, 0.001) : c, vec3(1.0), white), max(a, white));
}
