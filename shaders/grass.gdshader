shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Gras, Halme und Kraut im Nahbereich: ein festes Raster aus Büscheln, das mit der Kamera
// mitläuft (Position wird auf die Rasterweite gerundet, jedes Büschel bleibt in der Welt
// stehen). Höhe und Farbe kommen aus denselben Texturen wie das Gelände. Gibt beim Tiefflug
// das Gefühl für Höhe und Fahrt, kostet keine Rechenzeit auf dem Prozessor.

const float HALF = 128000.0;
const float CELL = 125.0;

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D cover_tex : filter_linear_mipmap, repeat_disable;
uniform vec2 center;              // Kameraort (x, z)
uniform float extent = 360.0;     // Kantenlänge des Rasters (m)
uniform int season = 1;
uniform vec4 strip = vec4(0.0);   // nächste Bahn: Mitte x, z, Richtung sin, cos
uniform vec2 strip_size = vec2(0.0);

varying vec3 tint;

uint ihash(ivec2 c) {
	uint h = (uint(c.x) * 0x8da6b343u) ^ (uint(c.y) * 0xd8163841u);
	h ^= h >> 15u;
	h *= 0x2c1b3c6du;
	h ^= h >> 12u;
	return h;
}

float h01(ivec2 c) {
	return float(ihash(c) & 0xFFFFFFu) / 16777216.0;
}

vec2 field_uv(vec2 p) {
	vec2 w = p + vec2(
		260.0 * sin(p.y / 1900.0 + 1.3) + 90.0 * sin(p.y / 610.0),
		240.0 * sin(p.x / 2300.0 + 0.4) + 80.0 * sin(p.x / 700.0 + 2.0));
	return vec2(0.825336 * w.x - 0.564642 * w.y, 0.564642 * w.x + 0.825336 * w.y);
}

float hpx(ivec2 g) {
	return texelFetch(height_tex, clamp(g, ivec2(0), ivec2(2048)), 0).r;
}

// Höhe auf den Dreiecken des Geländes, wie Terrain.height_at
float ground(vec2 p) {
	vec2 q = (p + HALF) / CELL;
	ivec2 i = ivec2(floor(q));
	vec2 f = q - vec2(i);
	float a = hpx(i);
	float d = hpx(i + ivec2(1, 1));
	if (f.x >= f.y) {
		float b = hpx(i + ivec2(1, 0));
		return a + f.x * (b - a) + f.y * (d - b);
	}
	float c = hpx(i + ivec2(0, 1));
	return a + f.y * (c - a) + f.x * (d - c);
}

void vertex() {
	// INSTANCE_CUSTOM.xy: Platz im Raster 0..1, z: Zufall, w: Drehung
	vec2 slot = INSTANCE_CUSTOM.xy * extent;
	vec2 org = center - extent * 0.5;
	vec2 p = org + mod(slot - org, vec2(extent));
	float d = length(p - center) / (extent * 0.5);
	vec4 cov = textureLod(cover_tex, (p + HALF) / (2.0 * HALF), 0.0);
	float open = (1.0 - smoothstep(0.35, 0.6, cov.r)) * (1.0 - smoothstep(0.15, 0.4, cov.g)) * (1.0 - smoothstep(0.2, 0.4, cov.b)) * (1.0 - smoothstep(0.1, 0.3, cov.a));
	vec2 q = field_uv(p);
	int row = int(floor(q.y / 143.0));
	float len = 170.0 + 230.0 * h01(ivec2(row, 7919));
	float qx = q.x + 400.0 * h01(ivec2(row, 104729));
	float crop = h01(ivec2(int(floor(qx / len)), row));
	vec2 fr = vec2(fract(qx / len) * len, fract(q.y / 143.0) * 143.0);
	float rim = min(min(fr.x, len - fr.x), min(fr.y, 143.0 - fr.y));
	// Bewuchs: Stoppel kurz, Wiese mittel, Acker fast kahl, Mais hoch
	float tall = crop < 0.3 ? 0.35 : (crop < 0.62 ? 0.55 : (crop < 0.8 ? 0.16 : 1.7));
	vec3 col = crop < 0.3 ? vec3(0.42, 0.33, 0.12) : (crop < 0.62 ? vec3(0.13, 0.23, 0.05) : (crop < 0.8 ? vec3(0.17, 0.12, 0.07) : vec3(0.07, 0.15, 0.03)));
	if (season == 0) {
		tall *= crop < 0.8 ? 0.8 : 0.2;
		col = mix(col, vec3(0.12, 0.25, 0.04), 0.6);
	} else if (season == 2) {
		tall *= 0.6;
		col = mix(col, vec3(0.24, 0.17, 0.07), 0.6);
	}
	// Feldrain: hohes Kraut
	float edge = 1.0 - smoothstep(3.0, 7.0, rim);
	tall = mix(tall, 1.5, edge);
	col = mix(col, vec3(0.10, 0.17, 0.04), edge);
	// Bergwiese und Heide
	float gh = ground(p);
	float wild = smoothstep(650.0, 900.0, gh);
	tall = mix(tall, 0.6, wild);
	col = mix(col, vec3(0.20, 0.19, 0.08), wild);
	// Landebahn: kurz gemäht
	vec2 r = p - strip.xy;
	vec2 l = abs(vec2(r.x * strip.w + r.y * strip.z, r.x * strip.z - r.y * strip.w));
	if (l.x < strip_size.x * 0.5 + 1.0 && l.y < strip_size.y * 0.5) {
		tall = 0.22;
		gh += 0.24;                       // auf der Pistenfläche
		col = vec3(0.30, 0.38, 0.14);
	}
	float s = tall * (0.65 + 0.7 * INSTANCE_CUSTOM.z) * open * (1.0 - smoothstep(0.72, 1.0, d));
	float a = INSTANCE_CUSTOM.w * 6.28318;
	vec3 v = VERTEX;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	v.xz *= 0.35 + s * 0.65;
	v.y *= s;
	v.x += v.y * 0.18 * sin(TIME * 1.7 + p.x * 0.05 + p.y * 0.07);
	if (s < 0.03) {
		v = vec3(0.0, -2.0, 0.0);
	}
	VERTEX = v + vec3(p.x, gh, p.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	tint = col * (0.75 + 0.5 * INSTANCE_CUSTOM.z) * (0.95 + 0.45 * clamp(VERTEX.y - gh, 0.0, 1.0));
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(1.0 / 2.2)) : tint;
	ROUGHNESS = 1.0;
}
