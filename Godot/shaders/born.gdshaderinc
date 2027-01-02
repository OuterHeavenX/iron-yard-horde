// When something was born, to the millisecond. The engine keeps only half the digits of what a crowd is given, so a plain
// clock would be off by half a second after ten minutes of play, and a muzzle flash would be over before it is drawn.
uniform vec2 now;                      // whole seconds, and the rest of one

float age_of(float whole, float rest) {
	float a = (now.x - whole) + (now.y - rest);
	return a < -512.0 ? a + 1024.0 : a;
}
