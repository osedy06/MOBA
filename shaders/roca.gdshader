// Casco rocoso bajo cada plataforma flotante, con vetas de energía de su facción:
// forja (lava) del lado rojo, cuántica (cian) del lado azul.
shader_type spatial;

uniform vec3 blue_vein : source_color = vec3(0.2, 0.75, 1.0);
uniform vec3 red_vein : source_color = vec3(1.0, 0.4, 0.08);
uniform vec3 core_vein : source_color = vec3(0.65, 0.35, 1.0);
uniform float vein_energy = 3.5;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D cell_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 b = pow(abs(wnrm), vec3(4.0));
	b /= (b.x + b.y + b.z);
	float n = texture(noise_tex, wpos.yz * 0.08).r * b.x + texture(noise_tex, wpos.xz * 0.08).r * b.y + texture(noise_tex, wpos.xy * 0.08).r * b.z;
	float c = texture(cell_tex, wpos.yz * 0.05).r * b.x + texture(cell_tex, wpos.xz * 0.05).r * b.y + texture(cell_tex, wpos.xy * 0.05).r * b.z;
	float vein = 1.0 - smoothstep(0.0, 0.05, c);
	float side = clamp((wpos.x - wpos.z) / 110.0, -1.0, 1.0);
	vec3 vc = side < 0.0 ? blue_vein : red_vein;
	vc = mix(core_vein, vc, smoothstep(15.0, 30.0, length(wpos.xz)));
	float depth = smoothstep(-0.5, -6.0, wpos.y); // más brillo hacia abajo
	ALBEDO = vec3(0.16, 0.15, 0.17) * (0.6 + n * 0.8);
	ROUGHNESS = 0.9;
	METALLIC = 0.1;
	EMISSION = vc * vein * vein_energy * (0.3 + depth) * smoothstep(0.3, 0.55, n);
}
