shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Gerçek 3B bilardo topu: desen topun kendi koordinatında (top dönünce desen de döner), fenolik reçine cilası.
// Numara yok: 1-7 düz, 9-15 çizgili (kalın kuşak), 8 siyah. Desen kenarları fwidth ile yumuşar.
// Hareket bulanıklığı: hızlı topta (2-5 m/s'de karede 60°-170° dönüş) desen kareler arasında "strobe" yapıp
// geri/yana dönüyormuş gibi görünüyordu. blur_ang = bu karedeki dönüş açısı, blur_axis = yerel dönüş ekseni;
// desen bu açı boyunca örneklenip ortalanır (gerçek kamera pozlaması gibi). Yavaş topta blur_ang≈0 → keskin.

uniform vec3 base_col : source_color = vec3(1.0);
uniform int kind = 0;          // 0 beyaz, 1 düz, 2 çizgili, 3 siyah 8, 4 snooker (düz renk, yazısız)
uniform vec3 blur_axis = vec3(0.0, 1.0, 0.0);
uniform float blur_ang = 0.0;

varying vec3 lpos;

const vec3 IVORY = vec3(0.93, 0.9, 0.82);

void vertex() {
	lpos = normalize(VERTEX);
}

vec3 pattern(vec3 l, float aa) {
	if (kind == 0) {
		// beyaz topta küçük soluk noktalar (dönüş/falso okunsun)
		float m0 = max(max(abs(l.x), abs(l.y)), abs(l.z));
		float d = smoothstep(0.975 - aa * 0.3, 0.975 + aa * 0.3, m0);
		return mix(IVORY, vec3(0.55, 0.6, 0.72), d);
	}
	// Klasik top (rakamsız): ±y kutuplarında küçük fildişi "numara dairesi" (~22°; dizilişte tepede).
	// Düz: renkli top + daire. Çizgili: fildişi top + kalın renk kuşağı (yerel x ekseninde kapaklar) + kuşak üstünde daire.
	// 8: siyah + daire. Daire dönüşü de gösterir.
	float disc = smoothstep(0.927 - aa * 0.3, 0.927 + aa * 0.3, abs(l.y));
	vec3 c = base_col;
	if (kind == 2) {
		c = mix(base_col, IVORY, smoothstep(0.55 - aa, 0.55 + aa, abs(l.x)));
	} else if (kind == 3) {
		c = vec3(0.025);
	}
	if (kind == 1 || kind == 2 || kind == 3) {
		// hızlı dönüşte daire solar: bulanık ortalamada topun rengini griye/kahveye çekmesin (yavaşlayınca geri gelir)
		disc *= 1.0 - smoothstep(0.35, 1.0, blur_ang);
		return mix(c, IVORY, disc);
	}
	return base_col;
}

// Rodrigues: l'yi eksen a etrafında t radyan döndür
vec3 rot_about(vec3 l, vec3 a, float t) {
	float c = cos(t);
	float s = sin(t);
	return l * c + cross(a, l) * s + a * dot(a, l) * (1.0 - c);
}

void fragment() {
	vec3 l = normalize(lpos);
	float aa = max(0.004, 1.5 * length(fwidth(l)));
	vec3 col;
	if (kind == 4 || blur_ang < 0.08) {
		col = pattern(l, aa);
	} else {
		// geriye doğru pozlama: bu karenin başındaki yönden şimdiki yöne kadar ortalama
		int n = clamp(int(ceil(blur_ang / 0.1)), 3, 32);
		vec3 acc = vec3(0.0);
		for (int k = 0; k < n; k++) {
			float t = blur_ang * float(k) / float(n - 1);
			acc += pattern(rot_about(l, blur_axis, t), aa);
		}
		col = acc / float(n);
	}
	ALBEDO = col;
	ROUGHNESS = 0.2;
	SPECULAR = 0.55;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.1;
}
