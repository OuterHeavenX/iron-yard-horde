// A body bent into the shape its animation has at this moment: three texels for each bone, one row for each frame.
uniform sampler2D bones : filter_nearest, repeat_disable;

// One bone at one frame: three rows of its matrix, scaled by weight
mat4 bone_at(int row, int b, float w) {
	return mat4(texelFetch(bones, ivec2(b * 3, row), 0),
		texelFetch(bones, ivec2(b * 3 + 1, row), 0),
		texelFetch(bones, ivec2(b * 3 + 2, row), 0), vec4(0.0)) * w;
}

mat4 pose(float row, ivec4 b, vec4 w) {
	int f = int(row);
#ifdef SMOOTH
	float t = fract(row);
	vec4 u = w * (1.0 - t);
	vec4 n = w * t;
	return bone_at(f, b.x, u.x) + bone_at(f, b.y, u.y) + bone_at(f, b.z, u.z) + bone_at(f, b.w, u.w)
		+ bone_at(f + 1, b.x, n.x) + bone_at(f + 1, b.y, n.y) + bone_at(f + 1, b.z, n.z) + bone_at(f + 1, b.w, n.w);
#else
	return bone_at(f, b.x, w.x) + bone_at(f, b.y, w.y) + bone_at(f, b.z, w.z);
#endif
}
