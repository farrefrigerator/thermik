shader_type spatial;
render_mode specular_disabled;
// Bäume im Low-Poly-Stil: facettiert, Farbe je Baum aus der Instanzfarbe
// (r = Farbton, g = Helligkeit, b = 0 Nadelbaum / 1 Laubbaum) und der Jahreszeit.

uniform int season = 1;          // 0 Frühjahr, 1 Sommer, 2 Herbst

varying vec3 tint;

void vertex() {
	vec3 needle = mix(vec3(0.018, 0.050, 0.018), vec3(0.035, 0.080, 0.022), COLOR.r);
	vec3 a = vec3(0.036, 0.082, 0.018);
	vec3 b = vec3(0.085, 0.125, 0.026);
	if (season == 0) {
		a = vec3(0.080, 0.160, 0.025);
		b = vec3(0.170, 0.230, 0.050);
	} else if (season == 2) {
		a = vec3(0.110, 0.090, 0.018);
		b = vec3(0.400, 0.110, 0.012);
	}
	tint = mix(needle, mix(a, b, COLOR.r * COLOR.r), COLOR.b) * mix(0.8, 1.2, COLOR.g);
}

void fragment() {
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	// Einfache Grafik (OpenGL) rechnet in Bildschirmfarben statt in linearem Licht
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
	ROUGHNESS = 1.0;
}
