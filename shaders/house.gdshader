shader_type spatial;
render_mode specular_disabled;
// Häuser: Wände und Dach (UV.x = 1) aus der Instanzfarbe (r Dachton, g Wandton, b Industrie)

varying vec3 inst;
varying float roof;
varying vec3 wp;

void vertex() {
	inst = COLOR.rgb;
	roof = UV.x;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 tile = inst.r < 0.6 ? mix(vec3(0.30, 0.085, 0.045), vec3(0.20, 0.060, 0.040), inst.g) : mix(vec3(0.085, 0.080, 0.085), vec3(0.16, 0.13, 0.12), inst.g);
	vec3 wall = inst.g < 0.55 ? mix(vec3(0.62, 0.58, 0.50), vec3(0.72, 0.68, 0.60), inst.r) : mix(vec3(0.36, 0.17, 0.11), vec3(0.45, 0.25, 0.17), inst.r);
	if (inst.b > 0.5) {
		tile = mix(vec3(0.30, 0.31, 0.33), vec3(0.52, 0.53, 0.54), inst.r);
		wall = mix(vec3(0.38, 0.42, 0.47), vec3(0.58, 0.57, 0.53), inst.g);
	}
	// Fensterbänder, nur aus der Nähe
	float d = length(VERTEX);
	float win = step(0.45, fract(wp.y / 3.0)) * step(0.5, fract((wp.x + wp.z) / 3.4));
	wall = mix(wall, vec3(0.10, 0.13, 0.17), win * 0.65 * (1.0 - smoothstep(500.0, 1400.0, d)));
	vec3 col = mix(wall, tile, step(0.5, roof));
	ALBEDO = OUTPUT_IS_SRGB ? pow(col, vec3(1.0 / 2.2)) : col;
	ROUGHNESS = 1.0;
}
