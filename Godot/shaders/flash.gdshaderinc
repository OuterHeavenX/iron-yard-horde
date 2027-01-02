// Explosions and gunfire light the city from here. They are not real lights on purpose: a real one makes
// the browser rebuild every shader the first time it comes on, in the middle of a fight.
global uniform vec4 flash_a;          // where, and how far it reaches
global uniform vec4 flash_a_col;
global uniform vec4 flash_b;
global uniform vec4 flash_b_col;
global uniform vec4 beacon;           // the nearest police light, turning
global uniform vec4 beacon_col;
global uniform vec4 flash_gun;        // your own muzzle: colour, reach
global uniform vec4 pyre;             // the nearest burning wreck, flickering (see blaze.gd)
global uniform vec4 pyre_col;

vec3 flash_at(vec4 f, vec3 c, vec3 p, vec3 n) {
	if (c.r + c.g + c.b < 0.002) return vec3(0.0);        // off, as most of them are most of the time
	vec3 d = f.xyz - p;
	float l = length(d) + 0.001;
	float k = max(0.0, 1.0 - l / f.w);
	return c * (k * k * max(0.0, dot(n, d) / l * 0.8 + 0.2));
}

// The light on your gun. It sits right by your eye, so nothing you can see is ever in its shadow.
global uniform vec4 torch_pos;        // where, and how far it reaches
global uniform vec4 torch_dir;        // which way, and how strong
vec3 torch(vec3 p, vec3 n) {
	if (torch_dir.w < 0.01) return vec3(0.0);
	vec3 d = p - torch_pos.xyz;
	float l = length(d) + 0.001;
	d /= l;
	float c = dot(d, torch_dir.xyz);
	if (c < 0.80 || l > torch_pos.w) return vec3(0.0);
	float k = smoothstep(0.80, 0.95, c);
	float beam = k * k * 0.55 + smoothstep(0.962, 0.990, c) * 0.60;
	beam *= 0.93 + 0.07 * sin(acos(min(c, 1.0)) * 150.0);          // the rings of a cheap reflector
	float far = 1.0 - l / torch_pos.w;
	float close = 0.30 + 0.70 * smoothstep(0.5, 5.5, l);           // your eyes get used to a wall right in front of you
	float s = torch_dir.w * close * beam * far * far / (0.45 + l * 0.085) * (0.12 + 0.88 * max(0.0, -dot(n, d)));
	return vec3(1.0, 0.94, 0.82) * (s / (1.0 + 0.78 * s));          // never bleaches what it shines on
}

// Deep Freeze: hoar frost spreading over everything around a point
global uniform vec4 frost;            // x, z, how far, how thick
vec3 frosted(vec3 col, vec3 p, vec3 n) {
	if (frost.w < 0.01) return col;
	float d = distance(p.xz, frost.xy);
	if (d > frost.z + 1.0) return col;
	float grain = fract(sin(dot(floor(p.xz * 7.0 + p.y * 5.0), vec2(12.9898, 78.233))) * 43758.5453);
	float vein = abs(sin(p.x * 2.3 + sin(p.z * 1.7) * 2.0) * sin(p.z * 2.9 + sin(p.x * 1.3 + p.y) * 2.0));
	float edge = smoothstep(frost.z, frost.z - 5.0, d + vein * 2.5);
	float k = frost.w * edge * (0.45 + 0.35 * smoothstep(0.35, 0.0, vein) + 0.20 * grain) * (0.35 + 0.65 * smoothstep(-0.1, 0.7, n.y));
	float brink = frost.w * smoothstep(2.2, 0.0, abs(d - frost.z + 1.2));
	return mix(col, vec3(0.50, 0.66, 0.84) * (0.30 + 0.35 * dot(col, vec3(0.6))) + vec3(0.02, 0.05, 0.09), k) + vec3(0.10, 0.35, 0.70) * brink * 0.9;
}

// Everything in world space
vec3 flashes(vec3 p, vec3 n, vec3 eye) {
	return torch(p, n) + flash_at(flash_a, flash_a_col.rgb, p, n) + flash_at(flash_b, flash_b_col.rgb, p, n) + flash_at(beacon, beacon_col.rgb, p, n) + flash_at(pyre, pyre_col.rgb, p, n) + flash_at(vec4(eye, flash_gun.w), flash_gun.rgb, p, n);
}
