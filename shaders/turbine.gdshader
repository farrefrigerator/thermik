shader_type spatial;
// Windrad: UV.x = 0 Turm, 1 Gondel (dreht in den Wind), 2 Rotorblätter (drehen sich um die Nabe)

uniform float yaw = 0.0;
uniform float spin = 0.8;        // Umlaufgeschwindigkeit (rad/s)

void vertex() {
	if (UV.x > 1.5) {
		float a = TIME * spin + COLOR.r * 6.283;
		vec2 p = VERTEX.xy - vec2(0.0, 101.0);
		VERTEX.xy = vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)) + vec2(0.0, 101.0);
		NORMAL.xy = vec2(NORMAL.x * cos(a) - NORMAL.y * sin(a), NORMAL.x * sin(a) + NORMAL.y * cos(a));
	}
	if (UV.x > 0.5) {
		float c = cos(yaw);
		float s = sin(yaw);
		VERTEX.xz = vec2(c * VERTEX.x + s * VERTEX.z, -s * VERTEX.x + c * VERTEX.z);
		NORMAL.xz = vec2(c * NORMAL.x + s * NORMAL.z, -s * NORMAL.x + c * NORMAL.z);
	}
}

void fragment() {
	ALBEDO = vec3(0.86, 0.87, 0.88);
	ROUGHNESS = 0.6;
}
