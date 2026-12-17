// Terreno del mapa: caminos de piedra (carriles, puentes, núcleo, bases y plazas)
// y suelo alienígena fuera del camino. Fuera del camino también se camina.
// Lado azul: suelo frío con brillo cuántico. Lado rojo: roca quemada con grietas de lava.
// Centro: tierra violeta del núcleo. Borde del mapa: acantilados de roca.
// El tinte depende de (x - z), así que todo queda espejado igual que el juego.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 blue_color : source_color = vec3(0.25, 0.6, 1.0);
uniform vec3 red_color : source_color = vec3(1.0, 0.35, 0.12);
uniform vec3 core_color : source_color = vec3(0.6, 0.35, 1.0);
uniform vec3 stone_color : source_color = vec3(0.6, 0.59, 0.6);
uniform float wetness = 0.5;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D cell_tex : filter_linear_mipmap, repeat_enable;

// Caminos: segmentos (a.xz, b.xz) con medio ancho, y plazas circulares (centro, radio).
uniform int seg_count = 0;
uniform vec4 segs[24];
uniform float seg_hw[24];
uniform int circ_count = 0;
uniform vec3 circs[32];

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = wpos.xz;
	// Distancia con signo al camino más cercano, y datos del segmento más cercano.
	float sd = 1e5;
	float along = 0.0;
	float seg_edge = 1e5;
	for (int i = 0; i < seg_count; i++) {
		vec2 a = segs[i].xy;
		vec2 b = segs[i].zw;
		vec2 ab = b - a;
		float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
		float d = length(p - (a + ab * t)) - seg_hw[i];
		if (d < sd) {
			sd = d;
			along = t * length(ab);
			seg_edge = d;
		}
	}
	float circ_d = 1e5;
	for (int i = 0; i < circ_count; i++) {
		float d = length(p - circs[i].xy) - circs[i].z;
		circ_d = min(circ_d, d);
	}
	sd = min(sd, circ_d);

	float side = clamp((wpos.x - wpos.z) / 110.0, -1.0, 1.0);
	vec3 team = side < 0.0 ? blue_color : red_color;
	float team_amt = smoothstep(0.1, 0.6, abs(side));
	float core = 1.0 - smoothstep(13.0, 22.0, length(p));
	vec3 zone = mix(mix(core_color, team, team_amt), core_color, core);

	float big = texture(noise_tex, p * 0.02).r;
	float fine = texture(noise_tex, p * 0.21).r;
	float grit = texture(noise_tex, p * 1.6).r;
	float cell = texture(cell_tex, p * 0.06).r;

	// --- suelo fuera del camino
	vec3 soil_blue = vec3(0.07, 0.13, 0.14);
	vec3 soil_red = vec3(0.17, 0.09, 0.05);
	vec3 soil_core = vec3(0.11, 0.08, 0.15);
	vec3 soil = side < 0.0 ? soil_blue : soil_red;
	soil = mix(soil_core, soil, team_amt);
	soil = mix(soil, soil_core, core);
	soil *= 0.7 + 0.6 * fine + 0.2 * grit;
	vec3 moss = mix(vec3(0.1, 0.22, 0.2), vec3(0.24, 0.16, 0.08), step(0.0, side));
	soil = mix(soil, moss, smoothstep(0.5, 0.75, big) * 0.6);
	float vein = (1.0 - smoothstep(0.0, 0.04, cell)) * smoothstep(0.5, 0.7, texture(noise_tex, p * 0.035 + 0.5).r);
	vec3 soil_emit = zone * vein * 1.4;

	// --- piedra del camino: losas con juntas, grietas y charcos
	vec2 q = p / 2.6;
	q.x += step(1.0, mod(floor(q.y), 2.0)) * 0.5;
	vec2 g = abs(fract(q) - 0.5);
	float seam = smoothstep(0.46, 0.495, max(g.x, g.y));
	float crack = (1.0 - smoothstep(0.0, 0.03, cell)) * smoothstep(0.6, 0.72, texture(noise_tex, p * 0.04 + 0.31).r);
	vec3 stone = stone_color * (0.75 + 0.4 * fine + 0.12 * grit);
	stone = mix(stone, stone * (0.8 + zone * 0.5), 0.35);
	stone *= 1.0 - smoothstep(0.6, 0.85, big) * 0.35;
	stone *= 1.0 - seam * 0.55;
	stone *= 1.0 - crack * 0.6;
	float puddle = smoothstep(0.62, 0.69, texture(noise_tex, p * 0.012 + vec2(0.37, 0.71)).r) * wetness;
	stone *= 1.0 - puddle * 0.4;

	// --- mezcla camino / suelo, con borde de piedra oscura y línea de luz
	float on_path = 1.0 - smoothstep(-0.05, 0.25, sd);
	float curb = smoothstep(-0.9, -0.5, sd) * (1.0 - smoothstep(-0.05, 0.1, sd));
	float edge_line = 1.0 - smoothstep(0.0, 0.12, abs(sd + 0.35));
	// rayas de circuito a lo largo de los carriles
	float dash = (1.0 - smoothstep(0.0, 0.1, abs(seg_edge + 1.2))) * step(fract(along / 3.0), 0.45) * step(seg_edge, circ_d);

	vec3 col = mix(soil, stone, on_path);
	col *= 1.0 - curb * 0.45;

	// --- acantilados del borde (fuera del área jugable)
	float cliff = smoothstep(0.3, 2.0, wpos.y);
	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);
	vec3 rock = vec3(0.2, 0.19, 0.21) * (0.6 + 0.8 * fine) * (1.0 - slope * 0.3);
	col = mix(col, rock, cliff);

	ALBEDO = col;
	float r_stone = mix(0.75 - 0.3 * fine, 0.05, puddle) + crack * 0.2;
	float r_soil = 0.92 - 0.2 * fine;
	ROUGHNESS = clamp(mix(r_soil, r_stone, on_path), 0.0, 1.0);
	METALLIC = on_path * mix(0.25, 0.1, puddle);
	SPECULAR = 0.5 + on_path * puddle * 0.4;
	float pulse = 0.8 + 0.2 * sin(TIME * 1.4 + along * 0.15);
	vec3 emit = soil_emit * (1.0 - on_path) * (1.0 - cliff);
	emit += zone * (edge_line * 1.1 + dash * 1.6) * pulse * (1.0 - cliff);
	emit += zone * (seam * 0.12 + crack * 0.6) * on_path;
	EMISSION = emit;
}
