// Paso 8, post-proceso final: viñeta y grano de película muy suaves.
// (El glow y el contraste los hace el Environment.)
shader_type canvas_item;

uniform float grain = 0.035;
uniform float vignette = 0.38;

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV - 0.5;
	float v = smoothstep(0.35, 0.95, length(uv * vec2(1.25, 1.0))) * vignette;
	float n = rand(SCREEN_UV * 731.0 + fract(TIME * 13.7)) - 0.5;
	// grano por debajo de la viñeta (composición "over" sobre negro)
	float a = abs(n) * grain * (1.0 - v);
	float alpha = a + v;
	vec3 rgb = n > 0.0 ? vec3(1.0) : vec3(0.0);
	COLOR = vec4(alpha > 0.0 ? rgb * a / alpha : vec3(0.0), clamp(alpha, 0.0, 1.0));
}
