shader_type spatial;
render_mode specular_disabled, cull_back;
// Trees and bushes: vertex-coloured low-poly shapes, gently swaying, shaded as colored pencil with crosshatched
// shadow sides. Paired with outline.gdshader as next_pass for graphite contours.

#include "res://shaders/pencil.gdshaderinc"

uniform float sway = 0.12;
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 wpos;
varying vec3 opos;

void vertex() {
	opos = VERTEX;
	float hgt = max(VERTEX.y, 0.0);
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 1.3 + base.x * 0.13 + base.z * 0.07;
	VERTEX.x += sin(t) * sway * hgt * 0.08;
	VERTEX.z += cos(t * 0.8) * sway * hgt * 0.05;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb * tint;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float tone = smoothstep(0.05, 0.8, ndl);
	// strokes follow the object, not the screen
	float hatch = tg_hatch_t(opos.xy * 0.35 + opos.zz * 0.2, tone);
	float lit = mix(0.38, 1.0, tone) * (1.0 - 0.5 * hatch);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit / PI * 1.45;
}
