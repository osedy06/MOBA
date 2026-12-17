// Agujero negro del Núcleo de Singularidad: disco de acreción en espiral
// (azul hacia un lado, naranja hacia el otro), anillo de fotones y centro negro.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 blue : source_color = vec3(0.25, 0.65, 1.0);
uniform vec3 orange : source_color = vec3(1.0, 0.45, 0.12);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = a * 3.0 + 5.0 / (r + 0.2) - TIME * 2.2;
	float arms = 0.5 + 0.5 * sin(swirl);
	float fine = 0.5 + 0.5 * sin(swirl * 3.0 + r * 9.0);
	float disk = smoothstep(1.0, 0.45, r) * smoothstep(0.2, 0.34, r);
	vec3 col = mix(blue, orange, 0.5 + 0.5 * sin(a + 0.8));
	float photon = smoothstep(0.035, 0.0, abs(r - 0.29));
	float hole = smoothstep(0.27, 0.22, r);
	vec3 c = col * (0.6 + 1.8 * arms * (0.6 + 0.4 * fine)) * disk + vec3(1.0, 0.92, 0.8) * photon * 4.0;
	ALBEDO = mix(c, vec3(0.0), hole);
	ALPHA = clamp(max(disk * (0.35 + 0.65 * arms) + photon, hole), 0.0, 1.0);
}
