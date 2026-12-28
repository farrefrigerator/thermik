shader_type spatial;
render_mode specular_disabled;
// Autos, Wagen, Schiffe: zwischen zwei Rechenschritten fährt die Instanz mit ihrer
// Geschwindigkeit (INSTANCE_CUSTOM, m/s) weiter.

uniform float age = 0.0;       // s seit dem letzten Rechenschritt
varying vec3 col;

void vertex() {
	VERTEX = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + INSTANCE_CUSTOM.xyz * age;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	col = COLOR.rgb * (NORMAL.y > 0.5 ? 1.0 : 0.8);
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
	ROUGHNESS = 0.7;
}
