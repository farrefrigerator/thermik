shader_type spatial;
render_mode specular_disabled, diffuse_lambert_wrap;
// Dampf: jeder Ballen steigt in einer Schleife auf, wächst, driftet mit dem Wind und vergeht.
// COLOR.r = Versatz in der Schleife, COLOR.g = Zufall.

uniform vec2 wind = vec2(3.0, 0.0);

void vertex() {
	float life = fract(TIME / 64.0 + COLOR.r);
	float grow = (0.75 + 3.0 * life) * smoothstep(0.0, 0.06, life) * (1.0 - smoothstep(0.72, 1.0, life));
	float t = life * 64.0;
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz));
	vec3 move = vec3(wind.x * t * (0.4 + 0.6 * life), 430.0 * pow(life, 0.7), wind.y * t * (0.4 + 0.6 * life));
	move.xz += (vec2(COLOR.g, fract(COLOR.g * 7.3)) - 0.5) * 34.0 * (0.4 + life);
	VERTEX = VERTEX * grow * (0.8 + 0.5 * COLOR.g) + move / scale;
}

void fragment() {
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	ALBEDO = vec3(0.92, 0.93, 0.95);
	EMISSION = vec3(0.06);
	ROUGHNESS = 1.0;
}
