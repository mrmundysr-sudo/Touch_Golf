shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Pond: a pencil wash with drifting ripple strokes.

#include "res://shaders/pencil.gdshaderinc"

uniform vec3 wash : source_color = vec3(0.42, 0.56, 0.64);
uniform vec3 deep : source_color = vec3(0.30, 0.42, 0.52);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz + vec2(TIME * 0.25, TIME * 0.11);
	float r = texture(pencil_tex, p * 0.08).r;
	float n = texture(pencil_tex, wpos.xz * 0.01).a;
	vec3 col = mix(deep, wash, n);
	col = mix(col, vec3(0.80, 0.86, 0.88), r * 0.30);
	ALBEDO = col;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.55, 1.0, ndl) / PI * 1.45;
}
