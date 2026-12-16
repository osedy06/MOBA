// Fondo espacial: nebulosa azul del lado de Aethel-Prime, roja del lado de Ignis-V
// y violeta alrededor, con estrellas.
shader_type sky;

uniform vec3 deep : source_color = vec3(0.004, 0.005, 0.018);
uniform vec3 blue_neb : source_color = vec3(0.05, 0.16, 0.42);
uniform vec3 red_neb : source_color = vec3(0.42, 0.09, 0.03);
uniform vec3 violet_neb : source_color = vec3(0.2, 0.06, 0.32);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float neb = fbm(d * 2.2);
	float wisp = fbm(d * 5.0 + neb * 1.5);
	float side = dot(d, normalize(vec3(1.0, 0.0, -1.0))); // +1 lado rojo, -1 lado azul
	vec3 tint = mix(blue_neb, red_neb, smoothstep(-0.6, 0.6, side));
	tint = mix(violet_neb, tint, smoothstep(0.0, 0.5, abs(side)));
	float dens = smoothstep(0.35, 0.85, neb) * (0.55 + 0.9 * wisp);
	vec3 col = deep + tint * dens * 1.3;
	// estrellas
	vec3 sp = d * 220.0;
	vec3 cellp = floor(sp);
	float h = hash(cellp);
	float star = 0.0;
	if (h > 0.985) {
		vec3 c = cellp + 0.5 + (vec3(hash(cellp + 3.1), hash(cellp + 7.7), hash(cellp + 1.3)) - 0.5) * 0.6;
		star = smoothstep(0.35, 0.0, length(sp - c)) * (h - 0.985) / 0.015;
	}
	col += vec3(0.85, 0.9, 1.0) * star * 3.0;
	COLOR = col;
}
