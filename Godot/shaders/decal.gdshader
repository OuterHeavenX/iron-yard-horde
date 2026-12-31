shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_back;
// Blood, slime and scorch marks lying on the ground
uniform sampler2D sheet : source_color, filter_linear_mipmap;
uniform float now;
varying vec4 tint;
varying float wet;
void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float grow = 1.0 - exp(-age * 6.0) * 0.5;
	VERTEX.xz *= grow;
	UV = (UV + vec2(mod(INSTANCE_CUSTOM.y, 2.0), floor(INSTANCE_CUSTOM.y * 0.5 + 0.01))) * 0.5;
	tint = vec4(COLOR.rgb, COLOR.a * (1.0 - smoothstep(INSTANCE_CUSTOM.z * 0.8, INSTANCE_CUSTOM.z, age)));
	wet = INSTANCE_CUSTOM.w;
}
void fragment() {
	vec4 c = texture(sheet, UV);
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a * tint.a;
	ROUGHNESS = mix(0.95, 0.22, wet);
	EMISSION = ALBEDO * 0.25;
}
