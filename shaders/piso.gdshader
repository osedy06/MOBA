// Piso de las plataformas (pasos 2, 3 y 4 del pipeline: color base, textura y shading).
// Paneles metálicos con juntas, mugre, grietas y charcos brillantes de refrigerante.
// El tinte depende de la posición: azul cerca de la base azul, rojo cerca de la roja,
// violeta en el núcleo. Como depende de (x - z), el mapa queda espejado igual que el juego.
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 base_color : source_color = vec3(0.46, 0.47, 0.52);
uniform vec3 blue_color : source_color = vec3(0.25, 0.6, 1.0);
uniform vec3 red_color : source_color = vec3(1.0, 0.35, 0.12);
uniform vec3 core_color : source_color = vec3(0.6, 0.35, 1.0);
uniform float tint_amount = 0.12;
uniform float panel_size = 3.0;
uniform float wetness = 0.55;
uniform float seam_glow = 0.35;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D cell_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 zone_tint() {
	float side = clamp((wpos.x - wpos.z) / 110.0, -1.0, 1.0);
	vec3 team = side < 0.0 ? blue_color : red_color;
	float core = 1.0 - smoothstep(10.0, 22.0, length(wpos.xz));
	return mix(team * smoothstep(0.15, 0.7, abs(side)), core_color, core);
}

void fragment() {
	vec2 uv = wpos.xz;
	bool top = wnrm.y > 0.5;
	if (!top) {
		uv = vec2(wpos.x + wpos.z, wpos.y * 2.0);
	}
	float big = texture(noise_tex, uv * 0.025).r;
	float fine = texture(noise_tex, uv * 0.23).r;
	float grit = texture(noise_tex, uv * 1.7).r;

	// Juntas entre paneles (desfasadas cada dos filas, como placas de casco).
	vec2 p = uv / panel_size;
	p.x += step(1.0, mod(floor(p.y), 2.0)) * 0.5;
	vec2 g = abs(fract(p) - 0.5);
	float seam = smoothstep(0.465, 0.495, max(g.x, g.y));

	// Grietas: bordes de celdas, sólo en algunas zonas.
	float cell = texture(cell_tex, uv * 0.06).r;
	float crack = (1.0 - smoothstep(0.0, 0.035, cell)) * smoothstep(0.55, 0.7, texture(noise_tex, uv * 0.04 + 0.31).r);

	vec3 tint = zone_tint();
	vec3 col = base_color * (0.72 + 0.45 * fine + 0.12 * grit);
	col = mix(col, col * (0.75 + tint), tint_amount * 2.0);
	col *= 1.0 - smoothstep(0.55, 0.85, big) * 0.45; // manchas de hollín
	col *= 1.0 - seam * 0.6;
	col *= 1.0 - crack * 0.7;

	// Charcos: zonas lisas, oscuras y casi espejo.
	float puddle = top ? smoothstep(0.6, 0.68, texture(noise_tex, uv * 0.011 + vec2(0.37, 0.71)).r) * wetness : 0.0;
	col *= 1.0 - puddle * 0.45;

	ALBEDO = col;
	METALLIC = mix(0.35, 0.15, puddle);
	ROUGHNESS = clamp(mix(0.78 - 0.3 * fine, 0.04, puddle) + crack * 0.2, 0.0, 1.0);
	SPECULAR = 0.5 + puddle * 0.4;
	// Las juntas y grietas dejan ver la energía de la facción, muy suave para no tapar el combate.
	float pulse = 0.75 + 0.25 * sin(TIME * 1.3 + (wpos.x + wpos.z) * 0.05);
	EMISSION = (tint + 0.04) * (seam * seam_glow * 0.5 + crack * seam_glow * 1.6) * pulse * (top ? 1.0 : 0.3);
}
