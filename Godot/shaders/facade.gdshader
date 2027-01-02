shader_type spatial;
render_mode cull_back, ambient_light_disabled;
#include "world.gdshaderinc"
#include "air.gdshaderinc"

// Walls with windows. Nothing here is a picture of a window: each one is worked out where you look, as a recess
// with a frame and glass, and a room behind it. UV is in metres from the wall's lower left corner.
// CUSTOM0  bay width, storey height, style * 16 + metres per wall tile * 4, seed

varying flat vec4 fac;
uniform float rooms = 1.0;              // 0: plain dark or lit panes (weak phones)
uniform float power = 1.0;              // how much of the city still has electricity

// width (negative: bay minus this), height, sill, recess
const vec4 WIN[6] = vec4[6](vec4(1.18, 1.82, 0.70, 0.20), vec4(1.22, 2.02, 0.42, 0.16), vec4(-0.34, 1.92, 0.78, 0.11), vec4(-0.62, 2.30, 0.46, 0.13), vec4(-1.70, 2.02, 0.42, 0.24), vec4(-1.40, 1.90, 0.80, 0.12));

float line(float d, float w, float px) { return 1.0 - smoothstep(w - px, w + px, abs(d)); }
float box2(vec2 p, vec2 lo, vec2 hi, float px) { vec2 d = min(p - lo, hi - p); return smoothstep(-px, px, min(d.x, d.y)); }

void vertex() {
	layer = floor(UV2.x + 0.001);
	baked_sun = clamp((UV2.x - layer) * 8.0 / 7.0, 0.0, 1.0);
	tint = unpack_tint(UV2.y);
	baked = vec4(COLOR.rgb * COLOR.rgb * 4.0, COLOR.a);
	fac = CUSTOM0;
	amb = sky_ambient(NORMAL);
	seed = CUSTOM0.w;
	view_dist = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

// What you see through the glass: a box of a room with a lamp, some furniture, now and then somebody
vec3 room(vec2 q, vec2 par, vec2 cs, float deep, float h1, float h2, vec3 lamp, float shop) {
	vec2 lo = vec2(0.10, 0.04);
	vec2 hi = cs - vec2(0.10, 0.28);
	vec2 sp = vec2(abs(par.x) < 0.001 ? 0.001 : par.x, abs(par.y) < 0.001 ? 0.001 : par.y);
	vec2 rt = (mix(lo, hi, step(0.0, sp)) - q) / sp;
	float t = min(min(rt.x, rt.y), deep);
	vec3 p = vec3(q + sp * t, t);
	vec3 base = mix(vec3(0.42, 0.36, 0.28), vec3(0.30, 0.38, 0.40), h2) * (0.7 + 0.5 * h1);
	if (t == rt.y) {
		base = sp.y > 0.0 ? vec3(0.62) : vec3(0.20, 0.15, 0.11);
	} else if (t == deep) {
		// Back wall: a cupboard, a picture, a doorway
		float x = p.x / cs.x;
		float a = 0.12 + 0.35 * h2;
		if (x > a && x < a + 0.30 && p.y < 1.1 + h1 * 0.9) base = vec3(0.16, 0.10, 0.06) * (1.0 + 0.6 * step(0.5, fract(p.y * 2.2)));
		else if (abs(x - 0.72) < 0.09 && abs(p.y - 1.65) < 0.24) base = mix(vec3(0.5, 0.2, 0.12), vec3(0.12, 0.25, 0.4), h1);
		else if (h1 > 0.55 && abs(x - 0.88) < 0.10 && p.y < 2.05) base *= 0.18;
	}
	if (shop > 0.5) {
		// Two rows of shelves full of small coloured things
		for (int i = 0; i < 2; i++) {
			float z = 1.7 + float(i) * 1.6;
			vec2 s = q + sp * z;
			if (z < t && s.y < 1.55 && s.y > 0.0 && fract(s.x / cs.x * 1.6 + h2 * 3.0 + float(i) * 0.4) > 0.26) {
				vec2 c = floor(s * vec2(8.0, 3.2) + float(i) * 7.0);
				float k = hash12(c + h1 * 31.0);
				base = fract(s.y * 3.2) < 0.12 ? vec3(0.45) : (k > 0.34 ? mix(vec3(0.7, 0.25, 0.12), vec3(0.15, 0.4, 0.6), fract(k * 7.0)) * (0.4 + k) : vec3(0.05));
				p = vec3(s, z);
				break;
			}
		}
	}
	float d = distance(p, vec3(cs.x * 0.5, cs.y - 0.42, deep * 0.45));
	return base * lamp * (1.6 / (1.0 + d * d * 0.42)) + lamp * smoothstep(0.17, 0.10, d) * 2.0;
}

// Somebody behind the curtain, swaying
float figure(vec2 p) {
	float h = length((p - vec2(0.02, 1.60)) * vec2(1.0, 0.84)) - 0.115;
	float s = length((p - vec2(0.0, 1.20)) * vec2(0.62, 1.0)) - 0.155;
	float b = max(abs(p.x) - 0.17 + 0.03 * p.y, abs(p.y - 0.65) - 0.62);
	float a = max(abs(p.x - 0.22 - (p.y - 1.0) * 0.12) - 0.045, abs(p.y - 0.90) - 0.38);
	return min(min(h, s), min(b, a));
}

void fragment() {
	vec3 fw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 m = UV;
	float px = max(length(dFdx(m)), length(dFdy(m)));
	int st = int(fac.z / 16.0 + 0.001);
	float tile = (fac.z - float(st) * 16.0) * 0.25;
	vec2 wu = vec2(m.x, -m.y) / tile + seed * 3.0;
	vec4 a = texture(albedo_arr, vec3(wu, layer));
	vec4 n = texture(nre_arr, vec3(wu, layer));
	float grime = 0.62 * smoothstep(0.12, 0.31, texture(albedo_arr, vec3(m * 0.071 + seed * 7.0, 5.0)).g);
	vec3 alb = a.rgb * tint * (0.62 + 0.95 * grime);
	vec3 nm = vec3(n.rg, 1.0);
	float rough = n.b;
	float ao = 1.0;
	vec3 emit = vec3(0.0);
	vec3 trim = vec3(0.46, 0.44, 0.40) * (0.7 + 0.7 * grime);

	vec4 win = WIN[st];
	vec2 cs = fac.xy;
	vec2 id = floor(m / cs);
	vec2 f = m - id * cs;
	float W = win.x > 0.0 ? win.x : cs.x + win.x;
	vec2 lo = vec2((cs.x - W) * 0.5, win.z);
	if (st == 4) lo.x = 0.35;
	vec2 hi = lo + vec2(W, win.y);
	float h1 = hash12(id + vec2(seed * 61.7, seed * 17.3 + float(st)));
	float h2 = fract(h1 * 57.31 + 0.17);
	float h3 = fract(h1 * 131.7 + 0.41);
	float h4 = fract(h1 * 317.9 + 0.73);
	float house = fract(seed * 77.7);
	float on = step(h2, (st == 4 ? 0.72 : (st == 2 ? 0.40 : 0.34)) * power * (0.30 + 1.25 * house));
	vec2 dd = min(f - lo, hi - f);
	float ins = min(dd.x, dd.y);

	if (ins > 0.0) {
		vec3 e = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), dot(VIEW, NORMAL));
		vec2 par = -e.xy / max(e.z, 0.06);
		vec2 sp = vec2(abs(par.x) < 0.001 ? 0.001 : par.x, abs(par.y) < 0.001 ? 0.001 : par.y);
		vec2 tt = (mix(lo, hi, step(0.0, sp)) - f) / sp;
		float ts = min(tt.x, tt.y);
		float D = win.w;
		bool shut = st == 4 && h4 < 0.34;
		bool boards = !shut && h4 < (st == 4 ? 0.48 : 0.10 + (id.y < 0.5 ? 0.25 : 0.0)) && st != 2;
		float planks = 0.0;
		if (boards) {
			// Planks nailed across, each at its own angle
			float row = floor((f.y - lo.y) / 0.34);
			float hr = hash12(vec2(row, h1 * 91.0));
			float yy = f.y - lo.y - (row + 0.5) * 0.34 - (f.x - cs.x * 0.5) * (hr - 0.5) * 0.18;
			planks = step(abs(yy), 0.125) * step(0.12, hr);
			if (planks > 0.5) {
				vec4 wd = textureLod(albedo_arr, vec3(f.x * 0.5 + hr * 3.0, (yy + 0.2) * 1.6 + hr, 5.0), 0.0);
				alb = mix(vec3(0.30, 0.19, 0.10), vec3(0.42, 0.33, 0.24), hr) * (0.25 + 3.0 * wd.g);
				nm = vec3(0.5, 0.5 + clamp(yy * 3.4, -0.45, 0.45), 1.0);
				rough = 0.9;
				ao = 0.95 - 0.4 * smoothstep(0.09, 0.125, abs(yy));
			}
		}
		if (planks < 0.5) {
			if (ts < D) {
				bool side = tt.x < tt.y;
				alb = trim * 0.85;
				nm = side ? vec3(sp.x > 0.0 ? 0.02 : 0.98, 0.5, 1.0) : vec3(0.5, sp.y > 0.0 ? 0.02 : 0.98, 1.0);
				ao = mix(0.80, 0.34, ts / D);
				rough = 0.85;
			} else if (shut) {
				vec2 q = f + sp * D;
				vec4 sh = textureLod(albedo_arr, vec3(q * vec2(0.5, -0.5) + h1, 15.0), clamp(log2(px * 500.0), 0.0, 8.0));
				alb = sh.rgb * (0.7 + 0.5 * h3);
				nm = vec3(0.5, 0.5 + 0.34 * sin(q.y * 70.0) * smoothstep(0.06, 0.01, px), 1.0);
				rough = 0.55;
				ao = 0.75 * smoothstep(0.0, 0.35, min(hi.y - q.y + 0.10, 0.35));
			} else {
				vec2 q = f + sp * D;
				vec2 gd = min(q - lo, hi - q);
				vec2 g = (q - lo) / (hi - lo);
				float fr = 1.0 - smoothstep(0.055 - px, 0.055 + px, min(gd.x, gd.y));
				if (st == 0) fr = max(fr, max(line(g.y - 0.5, 0.035 / win.y, px / win.y), line(q.x - cs.x * 0.5, 0.012, px)));
				else if (st == 1) fr = max(fr, max(line(q.x - cs.x * 0.5, 0.045, px), line(fract(g.y * 3.0 + 0.5) - 0.5, 0.014 * 3.0 / win.y, px * 1.5)));
				else if (st == 2 || st == 5) fr = max(fr, line(fract(g.x * 2.0 + 0.5) - 0.5, 0.03 * 2.0 / W, px * 2.0 / W));
				else if (st == 3) fr = max(fr, max(line(fract(g.x * 5.0 + 0.5) - 0.5, 0.018 * 5.0 / W, px * 5.0 / W), line(fract(g.y * 4.0 + 0.5) - 0.5, 0.018 * 4.0 / win.y, px * 4.0 / win.y)));
				else fr = max(fr, max(line(fract(g.x * 3.0 + 0.5) - 0.5, 0.025 * 3.0 / W, px * 3.0 / W), line(q.y - lo.y - 1.62, 0.03, px)));
				// Broken panes
				vec2 pane = st == 3 ? floor(g * vec2(5.0, 4.0)) : (st == 0 ? floor(g * vec2(1.0, 2.0)) : vec2(0.0));
				float hp = hash12(pane + h1 * 77.0);
				vec2 pc = st == 3 ? (fract(g * vec2(5.0, 4.0)) - 0.5) * vec2(0.5, 0.55) : (g - (pane + 0.5) / (st == 0 ? vec2(1.0, 2.0) : vec2(1.0))) * vec2(W, win.y);
				pc -= (vec2(fract(hp * 9.0), fract(hp * 23.0)) - 0.5) * (st == 3 ? 0.1 : 0.4);
				float an = atan(pc.y, pc.x);
				float jag = (st == 3 ? 0.20 : 0.42) * (0.50 + 0.30 * abs(fract(an * 0.7957747 + hp * 5.0) * 2.0 - 1.0) + 0.42 * hash12(vec2(floor(an * 2.2281692 + hp * 9.0), hp * 51.0)));
				float rad = length(pc);
				bool broke = hp < (st == 3 ? 0.42 : 0.30) && h3 < 0.75;
				float hole = broke ? 1.0 - smoothstep(jag - px, jag + px, rad) : 0.0;
				float edge = broke ? smoothstep(0.05, 0.0, abs(rad - jag)) * 0.35 * smoothstep(0.04, 0.008, px) : 0.0;
				// Behind the glass
				vec3 lamp = mix(vec3(1.0, 0.58, 0.24), st == 2 || st == 4 ? vec3(0.72, 0.92, 1.0) : vec3(1.0, 0.76, 0.46), step(0.45, h3)) * on;
				float tv = step(h3, 0.05) * step(on, 0.5) * power * (1.0 - step(3.5, float(st)));
				lamp += vec3(0.30, 0.50, 1.0) * tv * (0.35 + 0.5 * hash12(vec2(floor(TIME * 7.0), h1 * 50.0)));
				lamp *= 1.7;
				vec3 in_ = lamp * 0.42 * (0.6 + 0.4 * h3);
				if (rooms > 0.5 && px < 0.12) in_ = mix(room(q, sp, cs, st == 4 ? 5.5 : 3.2 + 2.0 * h3, h1, h3, lamp + vec3(0.008, 0.010, 0.016), st == 4 ? 1.0 : 0.0), in_, smoothstep(0.07, 0.12, px));
				// Curtains, blinds
				if (st < 2 && h4 > 0.42) {
					vec2 c = q + sp * 0.12;
					float half_ = h4 > 0.80 ? 0.5 : 0.24 + 0.16 * h3;
					float cx = abs(c.x - cs.x * 0.5) / W;
					if (cx > 0.5 - half_ && c.y > lo.y - 0.1) {
						vec3 cc = mix(vec3(0.55, 0.46, 0.34), mix(vec3(0.42, 0.13, 0.10), vec3(0.18, 0.28, 0.36), fract(h3 * 5.0)), step(0.4, h3));
						float fold = 0.72 + 0.28 * sin(c.x * 46.0 + h1 * 9.0) * smoothstep(0.05, 0.01, px);
						in_ = cc * fold * (lamp * 0.62 + 0.012);
						if (h4 > 0.93) in_ *= 0.06 + 0.94 * smoothstep(-0.02, 0.03, figure(vec2(c.x - cs.x * 0.5 + 0.10 * sin(TIME * 0.5 + h1 * 30.0), c.y)));
					}
				} else if (st == 2 && h4 > 0.35) {
					vec2 c = q + sp * 0.06;
					if (c.y > hi.y - win.y * (h4 - 0.25)) in_ = mix(vec3(0.75, 0.74, 0.68) * (lamp * 0.55 + 0.02), in_, 0.18 + 0.5 * (0.5 + 0.5 * sin(c.y * 110.0)) * smoothstep(0.03, 0.006, px));
				}
				float dirt = clamp(0.10 + 0.9 * smoothstep(0.30, 0.62, grime + 0.12 * (1.0 - g.y) - 0.05), 0.0, 0.85) * (1.0 - hole);
				vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
				float fres = 0.10 + 0.90 * pow(1.0 - clamp(e.z, 0.0, 1.0), 3.6);
				vec3 mir = r.y > 0.0 ? sky_mirror(r, 1.0) : vec3(0.02, 0.018, 0.022);
				emit = in_ * (1.0 - dirt * 0.65) + mir * fres * 1.5 * baked.a * (1.0 - hole) * (1.0 - dirt * 0.8) + edge * (baked.rgb + amb) * 0.35;
				alb = vec3(0.10, 0.095, 0.085) * dirt;
				rough = 0.12 + 0.6 * dirt;
				nm = vec3(0.5, 0.5, 1.0);
				ao = 0.6;
				if (fr > 0.0) {
					vec3 fc = st == 2 || st == 5 ? vec3(0.10, 0.10, 0.11) : (st == 3 ? vec3(0.16, 0.11, 0.08) : mix(vec3(0.52, 0.50, 0.45), vec3(0.16, 0.22, 0.18), step(0.55, house)));
					alb = mix(alb, fc * (0.6 + 0.8 * grime), fr);
					emit *= 1.0 - fr;
					rough = mix(rough, 0.6, fr);
				}
			}
		}
	} else {
		// Stone over and under the opening, shutters beside it, and the dirt that runs down from it
		vec2 o = max(lo - f, f - hi);
		float near = max(o.x, o.y);
		ao = mix(0.62, 1.0, smoothstep(0.0, 0.16, near));
		if (st < 2 || st == 3) {
			float lin = box2(f, vec2(lo.x - 0.14, hi.y), vec2(hi.x + 0.14, hi.y + (st == 1 ? 0.12 : 0.25)), px * 0.7);
			float sil = box2(f, vec2(lo.x - 0.12, lo.y - 0.13), vec2(hi.x + 0.12, lo.y), px * 0.7);
			float s = max(lin, sil);
			alb = mix(alb, trim * (sil > 0.5 ? 1.25 : 1.0), s);
			float top = sil > 0.5 ? (f.y - lo.y + 0.13) / 0.13 : (f.y - hi.y) / 0.25;
			nm = mix(nm, vec3(0.5, 0.5 + 0.42 * smoothstep(0.7, 1.0, top) - 0.42 * smoothstep(0.3, 0.0, top), 1.0), s);
			ao = mix(ao, 1.0, s);
			float under = smoothstep(0.85, 0.0, lo.y - 0.13 - f.y) * step(f.y, lo.y - 0.13) * step(lo.x - 0.12, f.x) * step(f.x, hi.x + 0.12);
			float run = 0.62 * smoothstep(0.12, 0.31, texture(albedo_arr, vec3(m.x * 0.9, m.y * 0.05 + seed, 5.0)).g);
			alb *= 1.0 - 0.62 * under * smoothstep(0.30, 0.62, run + 0.12);
			ao *= 1.0 - 0.45 * smoothstep(0.16, 0.0, lo.y - 0.13 - f.y) * step(f.y, lo.y - 0.13) * step(o.x, 0.12);
		}
		if (st == 1 && f.y > lo.y && f.y < hi.y) {
			float sw = W * 0.5;
			float sx = f.x < lo.x ? lo.x - f.x : f.x - hi.x;
			float sid = f.x < lo.x ? h3 : h4;
			if (sx > 0.0 && sx < sw && sid > 0.18) {
				vec3 pc = mix(vec3(0.10, 0.20, 0.15), mix(vec3(0.24, 0.10, 0.08), vec3(0.12, 0.17, 0.25), step(0.66, house)), step(0.33, house));
				float lou = fract(f.y * 13.0);
				float rim = min(min(sx, sw - sx), min(f.y - lo.y, hi.y - f.y));
				bool rimmed = rim < 0.05;
				alb = pc * (0.55 + 0.9 * grime) * (rimmed ? 1.15 : 0.55 + 0.6 * lou);
				nm = vec3(0.5, rimmed ? 0.5 : 0.24, 1.0);
				rough = 0.62;
				ao = rimmed ? 1.0 : 0.8;
			}
		}
		if (st == 2 || st == 5) {
			// Panels between the glass bands
			float j = max(line(f.x, 0.02, px), line(f.x - cs.x, 0.02, px));
			j = max(j, max(line(f.y, 0.02, px), line(f.y - lo.y + 0.10, 0.012, px)));
			ao *= 1.0 - 0.7 * j;
		}
	}
	// Damp and dirt from the street and from the roof
	float low = smoothstep(2.6, 0.0, m.y + grime * 1.6 - 0.8) * step(float(st), 4.5);
	alb *= 1.0 - 0.45 * low;

	ALBEDO = alb;
	NORMAL_MAP = nm;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	AO = baked.a * ao;
	vec3 fn = bumped(nm.rg, NORMAL, TANGENT, BINORMAL, INV_VIEW_MATRIX);
	vec3 e2 = alb * ao * (baked.rgb / (1.0 + baked.rgb * 1.2) * lamp_power + sky_ambient(fn) * (0.34 + 0.86 * baked.a));
	EMISSION = e2 + emit + alb * ao * flashes(fw, fn, CAMERA_POSITION_WORLD);
	FOG = air_fog(SCREEN_UV, -VERTEX.z, FRAGCOORD.xy);
}
