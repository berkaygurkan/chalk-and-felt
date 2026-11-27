shader_type canvas_item;
// Üstten bakılan 3B top: dönüş matrisiyle çizgi bandı ve numaralı daire döner; sıcak tepe lambası + parlama.

uniform vec3 base_col = vec3(1.0);
uniform int kind = 0;          // 0 beyaz, 1 düz, 2 çizgili, 3 siyah 8
uniform int num = 0;           // numara (rakam atlasındaki hücre)
uniform mat3 rot = mat3(1.0);  // dünya → topun kendi ekseni
uniform sampler2D digits : filter_linear_mipmap;  // 16 hücreli yatay atlas (0..15)

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = fwidth(r) * 1.2;
	float alpha = 1.0 - smoothstep(1.0 - aa, 1.0, r);
	if (alpha <= 0.0) discard;
	float r2 = min(dot(p, p), 1.0);
	vec3 n = vec3(p.x, p.y, -sqrt(1.0 - r2));   // görünen yarıküre (z masaya doğru)
	vec3 l = rot * n;
	vec3 ivory = vec3(0.96, 0.93, 0.85);
	vec3 col = base_col;
	if (kind == 0) {
		col = ivory;
		if (abs(l.z) > 0.965 || abs(l.x) > 0.965) col = vec3(0.6, 0.66, 0.78);   // dönüşü gösteren noktalar
	} else {
		if (kind == 2) {
			float band = smoothstep(0.64, 0.6, abs(l.y));
			col = mix(ivory, base_col, band);
			col = mix(col, base_col, smoothstep(0.86, 0.98, r) * 0.55);   // kenarda renk halkası: beyazla karışmasın
		}
		float az = abs(l.z);
		if (az > 0.74) {
			vec2 q = l.xy / az;                 // diske izdüşüm (|q| < 0.9 disk)
			float disc = smoothstep(0.93, 0.86, length(q));
			col = mix(col, ivory, disc);
			// numara ekranda hep dik: disk merkezinin ekrandaki yeri (dünya ekseni) referans alınır
			vec3 zc = vec3(rot[0][2], rot[1][2], rot[2][2]) * sign(l.z);
			float facing = clamp(-zc.z, 0.0, 1.0);
			vec2 uv = (p - zc.xy) / 1.2 + 0.5;
			if (uv.x > 0.0 && uv.x < 1.0 && uv.y > 0.0 && uv.y < 1.0) {
				vec2 auv = vec2((float(num) + uv.x) / 16.0, uv.y);
				float ink = texture(digits, auv).a * disc * smoothstep(0.55, 0.85, facing);   // yana dönünce solar
				col = mix(col, vec3(0.07, 0.06, 0.05), ink);
			}
		}
	}
	// ışık: sol üst sıcak lamba + ortam + kenar kararması + parlama
	vec3 L = normalize(vec3(-0.42, -0.5, -0.76));
	float diff = clamp(dot(n, L), 0.0, 1.0);
	float shade = 0.48 + 0.62 * diff;
	vec3 H = normalize(L + vec3(0.0, 0.0, -1.0));
	float spec = pow(clamp(dot(n, H), 0.0, 1.0), 36.0) * 0.6;
	float spec2 = pow(clamp(dot(n, H), 0.0, 1.0), 8.0) * 0.15;   // geniş yumuşak parlama
	float rim = smoothstep(0.62, 1.0, r) * 0.3;
	float bounce = smoothstep(0.3, 1.0, dot(p, normalize(vec2(0.6, 0.8)))) * 0.08;   // çuhadan yeşil yansıma
	vec3 c = col * shade * (1.0 - rim) + vec3(0.05, 0.3, 0.12) * bounce + vec3(1.0, 0.97, 0.9) * (spec + spec2);
	COLOR = vec4(c, alpha);
}
