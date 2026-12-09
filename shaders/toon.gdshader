shader_type spatial;
render_mode specular_disabled;
// Characters, flag, ball, tee markers: flat colour + pencil crosshatch shading in object space.

#include "res://shaders/pencil.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.8);
uniform float hatch_density = 6.0;
uniform bool use_vertex_color = false;
varying vec3 opos;

void vertex() {
	opos = VERTEX;
}

void fragment() {
	ALBEDO = use_vertex_color ? COLOR.rgb : albedo;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float tone = smoothstep(0.05, 0.8, ndl);
	float hatch = tg_hatch_t(opos.xy * hatch_density * 0.15 + opos.zz * hatch_density * 0.09, tone);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.4, 1.0, tone) * (1.0 - 0.45 * hatch) / PI * 1.45;
}
