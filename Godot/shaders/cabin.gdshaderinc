// The inside of the cabin has its own field of view and is squeezed towards the eye, so that nothing outside pokes in.
global uniform vec4 cabin;            // x zoom, y how far it stretches sideways, z power 0..1, w alarm
vec4 cabin_place(vec4 v, mat4 proj) {
	vec4 p = proj * v;
	vec4 n = proj * vec4(0.0, 0.0, -0.06, 1.0);
	float own = 1.0 / tan(radians(30.0));
	p.x = v.x * own * cabin.x * cabin.y / 1.78;
	// the dashboard sinks towards the lower edge, so that more of the street shows; the pillars bow a little, like a canopy
	float y = v.y * own * cabin.x / max(p.w, 0.001);
	y -= 0.20 * max(0.0, 1.0 - y * y);
	p.y = y * p.w * sign(proj[1][1]);
	p.z = mix(p.z, n.z / n.w * p.w, 0.96);
	return p;
}
