global uniform vec4 art02_breeze;

// Low-frequency gusts travel across the whole scene, including a streamed join.
float gust(vec2 position) {
	return sin(art02_breeze.x * 1.53 - dot(position, vec2(0.011, 0.006)) )
		* (0.68 + 0.32 * sin(art02_breeze.x * 0.48 - position.x * 0.003));
}
