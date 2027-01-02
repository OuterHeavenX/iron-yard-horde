shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Light hanging in the air. The picture is cut into slices, each a little deeper than the last, laid out side by side.
// Every pixel walks from your eye to its slice and adds up what it meets: the sun where no house is in the way, every
// lamp and sign, the fires, explosions, your own flashlight - all of it swimming in mist that drifts with the wind.
uniform sampler2D air_map : filter_linear_mipmap, repeat_disable;         // sun height / 48, mist, (ground + 10) / 24, open sky
uniform sampler2D air_light : filter_linear_mipmap, repeat_disable;       // lamps (square root, 6), how high they hang / 14
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 grid;                     // tiles across, tiles down, slices, how much deeper each slice is
uniform vec2 tile;                     // size of a tile in pixels
uniform float first = 0.8;             // depth of the first slice
uniform vec3 eye;
uniform vec3 ray_x;
uniform vec3 ray_y;
uniform vec3 ray_z;
uniform vec3 sun_col = vec3(1.0, 0.6, 0.35);
uniform vec3 sun_dir = vec3(-0.835, 0.335, -0.436);
uniform vec3 fog_col = vec3(0.3, 0.25, 0.33);
uniform float thick = 0.0036;          // the haze that is everywhere
uniform float mist = 0.02;             // what lies on the ground
uniform float mist_top = 2.2;
uniform float lamps = 1.0;
uniform float glow_from = 0.72;        // how much brighter the haze is towards the sun
uniform vec3 wind = vec3(0.0);
global uniform vec4 world_rect;
global uniform float lamp_power;
global uniform float storm;
global uniform vec4 flash_a;
global uniform vec4 flash_a_col;
global uniform vec4 flash_b;
global uniform vec4 flash_b_col;
global uniform vec4 beacon;
global uniform vec4 beacon_col;
global uniform vec4 pyre;
global uniform vec4 pyre_col;
global uniform vec4 torch_pos;
global uniform vec4 torch_dir;
global uniform vec4 flash_gun;

// The light a lamp leaves in the air along a stretch of the way, exactly: no steps, no flicker
float along(vec3 o, vec3 d, vec3 l, float a, float b) {
	vec3 q = l - o;
	float t = dot(q, d);
	float h = sqrt(max(dot(q, q) - t * t, 0.0) + 0.25);
	return (atan((b - t) / h) - atan((a - t) / h)) / h;
}

void fragment() {
	vec2 px = FRAGCOORD.xy;
	vec2 cell = floor(px / tile);
	float slice = cell.x + cell.y * grid.x;
	vec2 uv = (px - cell * tile) / tile;
	vec3 ray = ray_z + ray_x * (uv.x * 2.0 - 1.0) + ray_y * (1.0 - uv.y * 2.0);
	float len = length(ray);
	vec3 dir = ray / len;
	float c = dot(dir, sun_dir);
	// Haze scatters mostly forwards: looking towards the sun it blazes
	float g = glow_from;
	float phase = mix(0.30, (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5), 0.62);
	phase = phase / (1.0 + phase * 0.20);          // bright, not blinding
	vec3 got = vec3(0.0);
	float through = 1.0;
	float a = 0.0;
	float b = first;
	for (int i = 0; i < int(slice + 0.5); i++) {
		if (i > 0) { a = b; b *= grid.w; }
		float mid = a + (b - a) * 0.5;
		vec3 p = eye + ray * mid;
		vec2 q = (p.xz - world_rect.xy) * world_rect.zw;
		float step_ = (b - a) * len;
		float lod = clamp(log2(step_ * 0.55), 0.0, 5.0);
		vec4 m = textureLod(air_map, q, lod);
		float up = p.y - (m.b * 24.0 - 10.0);
		// How much of it there is here
		float wisps = 1.0;
		if (b < 70.0) {
			float n = textureLod(noise, p.xz * 0.021 + wind.xy + p.y * vec2(0.013, 0.021), lod * 0.5).r * 0.62 + textureLod(noise, p.zx * 0.057 - wind.yx * 1.7 + p.y * vec2(0.04, -0.03), lod * 0.7).g * 0.38;
			wisps = mix(smoothstep(0.30, 0.68, n) * 1.9 + 0.08, 1.0, smoothstep(30.0, 70.0, b));
		}
		float low = exp(-max(up, 0.0) / mist_top);
		float d = thick * (0.10 + 0.90 * exp(-max(up, 0.0) * 0.030)) * (0.72 + 0.28 * wisps) + mist * m.g * low * wisps;
		d *= smoothstep(-4.0, 0.0, up) * mix(0.30, 1.0, smoothstep(3.0, 30.0, mid));      // you can always see what is about to bite you
		float part = exp(-d * step_);
		// What shines on it
		float s0 = smoothstep(-0.9, 0.9 + step_ * 0.10, p.y - m.r * 48.0);
		vec3 p2 = eye + ray * (a + (b - a) * 0.18);
		float s1 = smoothstep(-0.9, 0.9 + step_ * 0.10, p2.y - textureLod(air_map, (p2.xz - world_rect.xy) * world_rect.zw, lod).r * 48.0);
		vec3 light = fog_col * (0.45 + 0.55 * m.a) + sun_col * (phase * (s0 * 0.5 + s1 * 0.5));
		vec4 l = textureLod(air_light, q, lod);
		float over = up - l.a * 14.0;
		vec3 lit = l.rgb * l.rgb * 6.0;
		lit = lit / (1.0 + 0.35 * max(lit.r, max(lit.g, lit.b)));
		light += lit * (lamps * lamp_power) * exp(-max(over, 0.0) * 0.9) * (0.55 + 0.45 * exp(-abs(over) * 0.5));
		got += light * (through * (1.0 - part));
		// Short-lived lights
		float share = d * through;
		if (flash_a_col.r + flash_a_col.g + flash_a_col.b > 0.002) got += flash_a_col.rgb * (share * 1.6 * along(eye, dir, flash_a.xyz, a * len, b * len));
		if (flash_b_col.r + flash_b_col.g + flash_b_col.b > 0.002) got += flash_b_col.rgb * (share * 1.6 * along(eye, dir, flash_b.xyz, a * len, b * len));
		if (beacon_col.r + beacon_col.g + beacon_col.b > 0.002) got += beacon_col.rgb * (share * 1.1 * along(eye, dir, beacon.xyz, a * len, b * len));
		if (pyre_col.r + pyre_col.g + pyre_col.b > 0.002) got += pyre_col.rgb * (share * 1.3 * along(eye, dir, pyre.xyz, a * len, b * len));
		if (torch_dir.w > 0.01) {
			vec3 to = p - torch_pos.xyz;
			float far = length(to) + 0.001;
			float k = smoothstep(0.90, 0.985, dot(to / far, torch_dir.xyz)) * max(0.0, 1.0 - far / torch_pos.w);
			got += vec3(1.0, 0.94, 0.82) * (share * step_ * torch_dir.w * k * k * smoothstep(0.5, 4.0, far) * 0.16 / (0.7 + far * 0.16));
		}
		got += flash_gun.rgb * (share * step_ * 0.9 * max(0.0, 1.0 - mid / max(flash_gun.w, 0.1)));
		got += vec3(0.55, 0.62, 1.0) * (storm * (0.25 + 0.75 * m.a) * through * (1.0 - part) * 0.9);
		through *= part;
	}
	COLOR = vec4(got, through);
}
