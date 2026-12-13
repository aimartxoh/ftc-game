shader_type spatial;
// Ropa de otro color sin texturas nuevas: los píxeles dentro de un rango de tono (la sudadera
// o la playera del modelo) cambian a otro tono, saturación y brillo. Piel y cabello quedan igual.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform bool recolor = false;
uniform float hue_min = 0.55;
uniform float hue_max = 0.75;
uniform float sat_min = 0.3;
uniform float target_hue = 0.0;
uniform float sat_scale = 1.0;
uniform float value_scale = 1.0;

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 color = texture(albedo_texture, UV).rgb;
	if (recolor) {
		vec3 hsv = rgb_to_hsv(color);
		float mask = smoothstep(hue_min - 0.03, hue_min, hsv.x) * (1.0 - smoothstep(hue_max, hue_max + 0.03, hsv.x));
		mask *= smoothstep(sat_min - 0.08, sat_min, hsv.y);
		vec3 shifted = hsv_to_rgb(vec3(target_hue, clamp(hsv.y * sat_scale, 0.0, 1.0), clamp(hsv.z * value_scale, 0.0, 1.0)));
		color = mix(color, shifted, mask);
	}
	ALBEDO = color;
	ROUGHNESS = 0.85;
}
