shader_type spatial;
// Gelände: ein flaches Gitter je Kachel, die Höhe kommt im Vertex-Shader aus der Höhentextur
// (dieselben Werte und Dreiecke wie Terrain.height_at). Farbe aus der Bodenbedeckung (Wald,
// Siedlung, Wasser, Industrie), dazwischen ein prozedurales Feldermuster und Wolkenschatten.
// Zwei Stile: klassisch (weich, blass) und Low-Poly (Facetten, Hecken, kräftige Farben).

const float HALF = 128000.0;
const float CELL = 125.0;

uniform sampler2D height_tex : filter_nearest, repeat_disable;
uniform sampler2D cover_tex : filter_linear_mipmap, repeat_disable;   // R Wald, G Siedlung, B Wasser, A Industrie/Tagebau
uniform bool lowpoly = false;
uniform sampler2D shadow_tex : filter_linear, repeat_disable, hint_default_black;  // Wolkenschatten (Bild)
uniform vec2 shadow_origin;       // Weltkoordinate der Bildecke
uniform float shadow_size = 48000.0;
uniform int season = 1;          // 0 Frühjahr, 1 Sommer, 2 Herbst

varying vec3 wpos;
varying vec3 wnrm;

// Ganzzahliger Hash, identisch mit Terrain.field_hash() im Spiel (Bewuchs der Felder)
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

// Gekrümmtes Feldkoordinatensystem, gleiche Rechnung wie Terrain.field_uv()
vec2 field_uv(vec2 p) {
	vec2 w = p + vec2(
		260.0 * sin(p.y / 1900.0 + 1.3) + 90.0 * sin(p.y / 610.0),
		240.0 * sin(p.x / 2300.0 + 0.4) + 80.0 * sin(p.x / 700.0 + 2.0));
	return vec2(0.825336 * w.x - 0.564642 * w.y, 0.564642 * w.x + 0.825336 * w.y);
}

vec3 crop_color(float h) {
	// Bewuchs wie Terrain.CROPS: Stoppel gelblich, Wiese grün, Acker braun, Mais dunkelgrün
	if (season == 0) {
		return h < 0.14 ? vec3(0.62, 0.47, 0.03) : (h < 0.62 ? vec3(0.105, 0.215, 0.035) : (h < 0.8 ? vec3(0.17, 0.10, 0.05) : vec3(0.07, 0.165, 0.03)));
	}
	if (season == 2) {
		return h < 0.35 ? vec3(0.29, 0.20, 0.085) : (h < 0.55 ? vec3(0.13, 0.17, 0.045) : vec3(0.155, 0.085, 0.045));
	}
	return h < 0.3 ? vec3(0.33, 0.255, 0.085) : (h < 0.62 ? vec3(0.110, 0.180, 0.042) : (h < 0.8 ? vec3(0.135, 0.092, 0.052) : vec3(0.055, 0.110, 0.024)));
}

float height_px(ivec2 g) {
	return texelFetch(height_tex, clamp(g, ivec2(0), ivec2(2048)), 0).r;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	ivec2 g = ivec2(round((w.xz + HALF) / CELL));
	float h = height_px(g);
	VERTEX.y = h - UV.x * 160.0;      // UV.x = 1: Schürze am Kachelrand
	wpos = vec3(w.x, h, w.z);
	wnrm = normalize(vec3(height_px(g - ivec2(1, 0)) - height_px(g + ivec2(1, 0)), 2.0 * CELL,
			height_px(g - ivec2(0, 1)) - height_px(g + ivec2(0, 1))));
	NORMAL = wnrm;
}

void fragment() {
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dist = length(cam - wpos);
	vec4 cov = texture(cover_tex, (wpos.xz + HALF) / (2.0 * HALF));
	float slope_y = wnrm.y;

	// Feld: Reihen von 143 m, je Reihe eigene Feldlänge und eigener Versatz (wie Terrain.field_cell)
	vec2 q = field_uv(wpos.xz);
	float px = length(fwidth(q));    // Meter je Bildpunkt, vor den Sprüngen an den Feldgrenzen
	int row = int(floor(q.y / 143.0));
	float len = 170.0 + 230.0 * h01(ivec2(row, 7919));
	float qx = q.x + 400.0 * h01(ivec2(row, 104729));
	int cx = int(floor(qx / len));
	float h = h01(ivec2(cx, row));
	vec2 f = vec2(fract(qx / len) * len, fract(q.y / 143.0) * 143.0);
	float rim = min(min(f.x, len - f.x), min(f.y, 143.0 - f.y));   // Meter bis zum Feldrand
	// Rand wird mit der Entfernung breiter und schwächer, damit nichts flimmert
	float hw = max(5.0, px * 0.8);
	float hedge = (1.0 - smoothstep(hw * 0.6, hw, rim)) * clamp(5.0 / hw, 0.0, 1.0);

	// ---- Felder und offenes Land ----
	float vary = 0.84 + 0.32 * h01(ivec2(cx + 31, row + 57));
	vec3 field = crop_color(h) * vary;
	float furrow = 0.5 + 0.5 * sin(f.y * 0.9);        // Bearbeitungsspuren, nur aus der Nähe
	field *= mix(1.0, 0.90 + 0.14 * furrow, 1.0 - smoothstep(0.6, 2.5, px));
	// Flecken und Fahrspuren im Nahbereich: geben beim Tiefflug Fahrt- und Höhengefühl
	float near = 1.0 - smoothstep(0.25, 1.4, px);
	if (near > 0.0) {
		float spot = h01(ivec2(floor(q / 3.1))) * 0.6 + h01(ivec2(floor(q / 0.9))) * 0.4;
		field *= mix(1.0, 0.78 + 0.44 * spot, near);
		float lane = abs(fract(f.y / 21.0) - 0.5) * 21.0;       // Fahrgassen alle 21 m, zwei Spuren
		float rut = 1.0 - smoothstep(0.25, 0.5, abs(lane - 0.95));
		field = mix(field, field * 0.55, rut * near * step(h, 0.3) + rut * near * step(0.8, h));
	}
	field = mix(field, vec3(0.030, 0.060, 0.014), hedge * 0.9);
	vec3 mean = season == 2 ? vec3(0.17, 0.13, 0.05) : vec3(0.155, 0.165, 0.045);
	field = mix(field, mean, smoothstep(9000.0, 26000.0, dist) * 0.7);
	// Bergwiesen und Heide statt Acker, wo es steil oder hoch ist
	float wild = max(1.0 - smoothstep(0.80, 0.92, slope_y), smoothstep(650.0, 900.0, wpos.y));
	vec3 alm = mix(vec3(0.105, 0.165, 0.045), vec3(0.19, 0.18, 0.085), smoothstep(700.0, 1250.0, wpos.y));
	vec3 rock = mix(vec3(0.23, 0.21, 0.18), vec3(0.31, 0.29, 0.26), h01(ivec2(floor(wpos.xz / 60.0))));
	alm = mix(alm, rock, (1.0 - smoothstep(0.70, 0.82, slope_y)) * 0.8);
	vec3 col = mix(field, alm, wild);

	// ---- Wald ----
	float wood = smoothstep(0.25, 0.75, cov.r);
	vec3 forest = vec3(0.030, 0.062, 0.018) * (0.85 + 0.3 * h01(ivec2(floor(wpos.xz / 90.0))));
	forest = mix(forest, vec3(0.022, 0.046, 0.020), smoothstep(250.0, 650.0, wpos.y));
	if (season == 2) {
		forest = mix(forest, vec3(0.12, 0.055, 0.014), 0.55 * (1.0 - smoothstep(300.0, 700.0, wpos.y)));
	}
	col = mix(col, forest, wood);

	// ---- Siedlung: Straßenraster und Dächer, von weitem gemittelt ----
	float town = smoothstep(0.18, 0.55, cov.g);
	vec2 s = mat2(vec2(0.87, 0.5), vec2(-0.5, 0.87)) * wpos.xz;
	vec2 blk = abs(fract(s / vec2(140.0, 84.0)) - 0.5) * vec2(140.0, 84.0);
	float street = 1.0 - smoothstep(4.0, 6.5, min(70.0 - blk.x, 42.0 - blk.y));
	float roofv = h01(ivec2(floor(s / 17.0)));
	vec3 garden = mix(vec3(0.085, 0.120, 0.045), vec3(0.13, 0.125, 0.095), 0.5);
	vec3 roof = roofv < 0.5 ? vec3(0.24, 0.085, 0.045) : (roofv < 0.75 ? vec3(0.12, 0.105, 0.10) : vec3(0.31, 0.27, 0.22));
	float far = smoothstep(2500.0, 6500.0, dist);     // Häuser stehen nah als Körper, fern als Muster
	vec3 city = mix(garden, mix(garden, roof, step(0.42, h01(ivec2(floor(s / 17.0)) + 91))), far);
	city = mix(city, vec3(0.17, 0.165, 0.16), street * (1.0 - smoothstep(4.0, 12.0, px)));
	city = mix(city, vec3(0.185, 0.130, 0.095), smoothstep(6.0, 22.0, px) * 0.85);
	col = mix(col, city, town);

	// ---- Industrie (hellgrau) und Tagebau (Abraumstufen) ----
	float ind = smoothstep(0.08, 0.30, cov.a) * (1.0 - smoothstep(0.50, 0.62, cov.a));
	float hall = h01(ivec2(floor(s / vec2(75.0, 48.0))));
	vec3 plant = mix(vec3(0.20, 0.195, 0.185), hall < 0.55 ? vec3(0.34, 0.35, 0.36) : vec3(0.15, 0.17, 0.20), 0.7 * far);
	col = mix(col, plant, ind);
	float pit = smoothstep(0.50, 0.70, cov.a);
	float band = h01(ivec2(int(floor(wpos.y / 14.0)), 77));
	col = mix(col, mix(vec3(0.30, 0.215, 0.120), vec3(0.17, 0.125, 0.085), band), pit);

	// ---- Wasser ----
	float water = smoothstep(0.35, 0.55, cov.b);

	float n = h01(ivec2(floor(wpos.xz / 12.0)));
	col *= mix(1.0, 0.92 + 0.12 * n, 1.0 - smoothstep(400.0, 2500.0, dist));
	float fine = h01(ivec2(floor(wpos.xz / 2.3)));
	col *= mix(1.0, 0.86 + 0.28 * fine, (1.0 - smoothstep(0.3, 1.6, px)) * max(wild, wood));
	col = mix(col, vec3(0.018, 0.075, 0.125), water);

	if (!lowpoly) {
		// klassischer Stil: dieselbe Landschaft, heller und blasser
		col = mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 0.72) * 1.35 + vec3(0.13, 0.15, 0.12);
	}
	vec2 suv = (wpos.xz - shadow_origin) / shadow_size;
	float inside = step(0.0, suv.x) * step(suv.x, 1.0) * step(0.0, suv.y) * step(suv.y, 1.0);
	float sh = textureLod(shadow_tex, suv, 0.0).r * inside;
	col *= 1.0 - (lowpoly ? 0.55 : 0.42) * sh;
	if (lowpoly && water < 0.5) {
		NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	} else if (water >= 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	}
	if (OUTPUT_IS_SRGB) {
		// Einfache Grafik (OpenGL) rechnet in Bildschirmfarben statt in linearem Licht
		col = pow(col, vec3(1.0 / 2.2));
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.22, water);
	SPECULAR = mix(lowpoly ? 0.05 : 0.2, 0.5, water);
}
