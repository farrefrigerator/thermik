shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
// Fallstreifen: dichter in der Mitte, weiche Ränder, nach unten ausfasernd
varying float v_h;
varying vec4 v_col;
varying vec3 v_obj;

void vertex() {
	v_h = VERTEX.y + 0.5;
	v_obj = VERTEX;
	v_col = COLOR;
}

void fragment() {
	float edge = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.6);
	float ang = atan(v_obj.x, v_obj.z);
	float streak = 0.8 + 0.2 * sin(ang * 23.0 + v_h * 2.0) * sin(ang * 11.0 + 1.3);
	ALBEDO = v_col.rgb;
	ALPHA = v_col.a * edge * streak * smoothstep(0.0, 0.25, v_h) * (0.55 + 0.45 * v_h);
}
