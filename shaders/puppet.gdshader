// Animación procedural para los personajes de TRELLIS (una sola malla, sin huesos).
// Se separan brazos y cabeza por regiones del espacio del modelo (altura normalizada a 1,
// pies en y = -0.5, mirando a +Z) y se rotan alrededor del hombro y el cuello.
// La animación va a 12 cuadros por segundo, a saltos, como el estilo de MIXTAPE.
// Es una solución provisional hasta tener el personaje con huesos (Mixamo).
shader_type spatial;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform int pose = 0; // 0 quieto, 1 driver con control, 2 aplaudir, 3 festejar, 4 señalar
uniform float phase = 0.0;
uniform float frames_per_second = 12.0;
uniform bool red_team = false;

const float SHOULDER_Y = 0.28;
const float SHOULDER_X = 0.13;
const float NECK_Y = 0.33;
const float DEG = 0.0174533;

mat3 rot_x(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c)); }
mat3 rot_y(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(c, 0, -s), vec3(0, 1, 0), vec3(s, 0, c)); }
mat3 rot_z(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(c, s, 0), vec3(-s, c, 0), vec3(0, 0, 1)); }

void vertex() {
	float t = floor((TIME + phase) * frames_per_second) / frames_per_second;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float side = sign(v.x);

	// Ángulos del brazo: inclinación hacia adelante (pitch) y hacia el centro (yaw).
	float pitch = sin(t * 1.3 + phase) * 4.0 * DEG;
	float inward = 0.0;
	float other_pitch = pitch;
	if (pose == 1) {
		pitch = (-50.0 + sin(t * 9.0) * 2.0) * DEG;
		inward = 20.0 * DEG;
		other_pitch = pitch;
	} else if (pose == 2) {
		pitch = -70.0 * DEG;
		inward = (22.0 + 14.0 * sin(t * 10.0)) * DEG;
		other_pitch = pitch;
	} else if (pose == 3) {
		pitch = (-160.0 + 12.0 * sin(t * 6.0)) * DEG;
		inward = (-8.0 + 8.0 * sin(t * 6.0 + 1.5)) * DEG;
		other_pitch = (-160.0 + 12.0 * sin(t * 6.0 + 2.0)) * DEG;
	} else if (pose == 4) {
		pitch = (-85.0 + 4.0 * sin(t * 2.0)) * DEG;
		inward = -6.0 * DEG;
		other_pitch = sin(t * 1.3 + phase) * 4.0 * DEG;
	}
	float arm_pitch = side > 0.0 ? pitch : other_pitch;
	float arm_inward = side > 0.0 ? inward : (pose == 4 ? 0.0 : inward);

	// Región del brazo: fuera del torso, por debajo del hombro y no en la mochila (z < -0.07).
	float arm_w = smoothstep(0.098, 0.125, abs(v.x)) * (1.0 - smoothstep(SHOULDER_Y - 0.02, SHOULDER_Y + 0.03, v.y))
		* smoothstep(-0.09, -0.06, v.z) * smoothstep(-0.125, -0.09, v.y);
	vec3 pivot = vec3(side * SHOULDER_X, SHOULDER_Y, 0.0);
	mat3 arm_rot = rot_y(-side * arm_inward) * rot_x(arm_pitch);
	vec3 arm_v = pivot + arm_rot * (v - pivot);
	v = mix(v, arm_v, arm_w);
	n = normalize(mix(n, arm_rot * n, arm_w));

	// Cabeza: mira alrededor, sobre todo hacia la acción.
	float head_w = smoothstep(NECK_Y - 0.02, NECK_Y + 0.02, v.y);
	float look = sin(t * 0.7 + phase * 3.0) * 0.35 + (pose == 1 ? sin(t * 2.3) * 0.15 : 0.0);
	mat3 head_rot = rot_y(look) * rot_x((pose == 1 ? 12.0 : 4.0) * DEG);
	vec3 neck = vec3(0.0, NECK_Y, 0.0);
	v = mix(v, neck + head_rot * (v - neck), head_w);
	n = normalize(mix(n, head_rot * n, head_w));

	// Balanceo del cuerpo sobre los pies y respiración.
	float sway = sin(t * 1.1 + phase * 2.0) * 1.5 * DEG + (pose == 3 ? sin(t * 6.0) * 3.0 * DEG : 0.0);
	vec3 feet = vec3(0.0, -0.5, 0.0);
	mat3 body_rot = rot_z(sway);
	v = feet + body_rot * (v - feet);
	n = body_rot * n;
	v.y += (pose == 3 ? abs(sin(t * 6.0)) * 0.015 : 0.0);

	VERTEX = v;
	NORMAL = n;
}

void fragment() {
	vec3 col = texture(albedo_texture, UV).rgb;
	if (red_team && col.b > col.r + 0.04 && col.b > col.g) {
		col = vec3(col.b * 1.15, col.g * 0.55, col.r * 0.6);
	}
	ALBEDO = col;
	ROUGHNESS = 0.85;
}
