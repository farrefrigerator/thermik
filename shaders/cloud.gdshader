shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_disabled;
// Cumuluswolken. Klassisch: runde Ballen mit grauer Unterseite.
// Low-Poly: kantige Flächen, flach abgeschnittene Basis auf Kondensationshöhe.

uniform vec3 top_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 base_color : source_color = vec3(0.70, 0.73, 0.78);
uniform float base_height = 1900.0;
uniform bool lowpoly = false;

varying float wy;
varying vec3 wn;
varying vec3 tint;

float hash3(vec3 p) {
	return fract(sin(dot(floor(p * 6.0 + 0.37), vec3(12.99, 78.23, 37.72))) * 43758.5453);
}

void vertex() {
	if (lowpoly) {
		// Ecken je Ballen verschieden eindrücken (Instanz-Alpha = Zufallszahl des Ballens)
		VERTEX *= 0.80 + 0.36 * hash3(VERTEX + vec3(COLOR.a * 17.0));
		float oy = MODEL_MATRIX[3].y;
		float sy = length(MODEL_MATRIX[1].xyz);
		// Unterseite aller tiefen Ballen auf eine gemeinsame Ebene ziehen (Kondensationshöhe).
		// Rotorwolken (deutlich unter der Basis) und hohe Türme bleiben, wie sie sind.
		if (VERTEX.y < -0.05 && oy > base_height - 70.0 && oy < base_height + 1.1 * sy) {
			VERTEX.y = min((base_height - oy) / sy, -0.05);
		}
	}
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	tint = COLOR.rgb;   // Instanzfarbe: Schauerwolken mit dunkler Basis
}

void fragment() {
	vec3 c;
	if (lowpoly) {
		vec3 n = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
		NORMAL = n;
		float up = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
		c = mix(vec3(0.36, 0.38, 0.47), vec3(0.93, 0.92, 0.90), smoothstep(-0.8, 0.0, up)) * tint;
		if (OUTPUT_IS_SRGB) {
			// Einfache Grafik (OpenGL) rechnet in Bildschirmfarben statt in linearem Licht
			c = pow(c, vec3(1.0 / 2.2));
		}
		EMISSION = c * 0.10;
	} else {
		float t = smoothstep(base_height - 20.0, base_height + 350.0, wy);
		c = mix(base_color * tint, top_color, t);
		c = mix(c, top_color, clamp(wn.y, 0.0, 1.0) * 0.5);
		EMISSION = c * 0.22;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
