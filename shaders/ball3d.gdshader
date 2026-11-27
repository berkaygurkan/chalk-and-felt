shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Gerçek 3B bilardo topu: desen topun kendi koordinatında (top dönünce desen de döner), fenolik reçine cilası.
// Numara yok: 1-7 düz, 9-15 çizgili (kalın kuşak), 8 siyah. Desen kenarları fwidth ile yumuşar.

uniform vec3 base_col : source_color = vec3(1.0);
uniform int kind = 0;          // 0 beyaz, 1 düz, 2 çizgili, 3 siyah 8, 4 snooker (düz renk, yazısız)

varying vec3 lpos;

void vertex() {
	lpos = normalize(VERTEX);
}

void fragment() {
	vec3 l = normalize(lpos);
	vec3 ivory = vec3(0.93, 0.9, 0.82);
	vec3 col = base_col;
	float az = abs(l.z);
	if (kind == 0) {
		col = ivory;
		// beyaz topta küçük soluk noktalar (dönüş/falso okunsun)
		float m0 = max(max(abs(l.x), abs(l.y)), az);
		float w0 = max(0.004, 1.5 * fwidth(m0));
		float dot0 = smoothstep(0.975 - w0, 0.975 + w0, m0);
		col = mix(col, vec3(0.55, 0.6, 0.72), dot0);
	} else if (kind == 4) {
		col = base_col;
	} else if (kind == 1) {
		// düz: ±y kutbunda (dizilişte tepe) koyu ton lekesi (~20 derece), dönüş izlensin
		float w = max(0.004, 1.5 * fwidth(abs(l.y)));
		float spot = smoothstep(0.94 - w, 0.94 + w, abs(l.y));
		col = mix(base_col, base_col * 0.72, spot);
	} else if (kind == 2) {
		// çizgili: fildişi top, ortada renkli kuşak (tepeden topun ~%55i), uçlarda fildişi kapak.
		// Yandan: kalın bant; tepeden kutup görünse bile çevrede renkli halka kalır (beyazla karışmaz).
		// Kapak ekseni yerel x (yatay; dönüşsüz topta yerel y = dünya dikeyi): dizilişte bant tepeden düz görünür.
		float ay = abs(l.x);
		float w = max(0.004, 1.5 * fwidth(ay));
		float cap = smoothstep(0.55 - w, 0.55 + w, ay);
		col = mix(base_col, ivory, cap);
	} else if (kind == 3) {
		col = vec3(0.086, 0.086, 0.086);
		float w = max(0.004, 1.5 * fwidth(abs(l.y)));
		float spot = smoothstep(0.94 - w, 0.94 + w, abs(l.y));
		col = mix(col, vec3(0.227, 0.227, 0.227), spot);
	}
	ALBEDO = col;
	ROUGHNESS = 0.2;
	SPECULAR = 0.55;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.1;
}
