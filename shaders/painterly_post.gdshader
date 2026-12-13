// Postproceso pintado: filtro de Kuwahara (aspecto de pincelada) + gradación cálida/morada
// tomada de las referencias del usuario + grano de lienzo.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int radius : hint_range(1, 6) = 3;
uniform float paint_strength : hint_range(0.0, 1.0) = 1.0;
uniform vec3 shadow_tint = vec3(0.36, 0.28, 0.58);
uniform vec3 highlight_tint = vec3(1.0, 0.8, 0.58);
uniform float grade_strength : hint_range(0.0, 1.0) = 0.4;
uniform float grain_strength : hint_range(0.0, 0.2) = 0.035;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.35;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 original = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	vec3 mean[4];
	vec3 sq[4];
	for (int k = 0; k < 4; k++) {
		mean[k] = vec3(0.0);
		sq[k] = vec3(0.0);
	}
	for (int j = -radius; j <= radius; j++) {
		for (int i = -radius; i <= radius; i++) {
			vec3 c = textureLod(screen_texture, SCREEN_UV + vec2(float(i), float(j)) * px, 0.0).rgb;
			vec3 c2 = c * c;
			if (i <= 0 && j <= 0) { mean[0] += c; sq[0] += c2; }
			if (i >= 0 && j <= 0) { mean[1] += c; sq[1] += c2; }
			if (i <= 0 && j >= 0) { mean[2] += c; sq[2] += c2; }
			if (i >= 0 && j >= 0) { mean[3] += c; sq[3] += c2; }
		}
	}
	float n = float((radius + 1) * (radius + 1));
	vec3 painted = original;
	float best = 1e9;
	for (int k = 0; k < 4; k++) {
		vec3 m = mean[k] / n;
		vec3 v = abs(sq[k] / n - m * m);
		float variance = v.r + v.g + v.b;
		if (variance < best) {
			best = variance;
			painted = m;
		}
	}
	vec3 col = mix(original, painted, paint_strength);

	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 tint = mix(shadow_tint * 1.5, highlight_tint * 1.1, smoothstep(0.08, 0.75, luma));
	col = mix(col, col * tint, grade_strength);

	vec2 centered = SCREEN_UV - 0.5;
	col *= 1.0 - vignette_strength * dot(centered, centered) * 1.6;
	col += (hash(FRAGCOORD.xy + floor(TIME * 12.0)) - 0.5) * grain_strength;
	COLOR = vec4(col, 1.0);
}
