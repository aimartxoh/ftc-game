shader_type canvas_item;
// Fondo de menús en la línea de MIXTAPE: atardecer (morado arriba, magenta, naranja abajo),
// rayos de luz diagonales que se mueven despacio, medio tono (puntos) que se desvanece hacia
// arriba y grano de papel. Barato: sin texturas.
uniform vec4 top_color : source_color = vec4(0.10, 0.05, 0.17, 1.0);
uniform vec4 mid_color : source_color = vec4(0.30, 0.07, 0.30, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.85, 0.32, 0.22, 1.0);
uniform vec4 sun : source_color = vec4(1.0, 0.82, 0.25, 1.0);
uniform vec2 size = vec2(1600.0, 900.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	vec2 px = uv * size;
	float t = smoothstep(0.0, 1.0, uv.y);
	vec3 col = mix(top_color.rgb, mid_color.rgb, smoothstep(0.0, 0.65, t));
	col = mix(col, bottom_color.rgb, smoothstep(0.55, 1.15, t) * 0.75);
	// Sol bajo a la derecha.
	float d = distance(uv * vec2(size.x / size.y, 1.0), vec2(1.35, 1.05));
	col += sun.rgb * 0.35 * exp(-3.5 * d);
	// Rayos diagonales.
	float ray = sin((px.x * 0.7 - px.y) * 0.012 + TIME * 0.15) * 0.5 + 0.5;
	col += vec3(1.0, 0.6, 0.7) * pow(ray, 8.0) * 0.04 * (1.0 - uv.y * 0.3);
	// Medio tono: puntos que crecen hacia abajo.
	vec2 cell = fract(px / 9.0) - 0.5;
	float r = 0.12 + 0.3 * smoothstep(0.35, 1.0, uv.y);
	float dot_mask = 1.0 - smoothstep(r - 0.06, r, length(cell));
	col = mix(col, col * 1.18 + vec3(0.03, 0.0, 0.02), dot_mask * 0.35);
	// Grano de papel.
	float grain = hash(floor(px) + floor(TIME * 12.0)) - 0.5;
	col += grain * 0.035;
	// Viñeta.
	float v = smoothstep(1.25, 0.35, length((uv - 0.5) * vec2(1.3, 1.0)));
	col *= mix(0.65, 1.0, v);
	COLOR = vec4(col, 1.0);
}
