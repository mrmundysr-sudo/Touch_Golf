shader_type sky;
// Paper sky: warm paper near the horizon, a light blue pencil wash above, loose graphite-edged clouds.

#include "res://shaders/pencil.gdshaderinc"

uniform vec3 paper : source_color = vec3(0.95, 0.92, 0.84);
uniform vec3 wash : source_color = vec3(0.70, 0.80, 0.86);
uniform vec3 ink : source_color = vec3(0.35, 0.33, 0.30);

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(paper, wash, smoothstep(0.02, 0.55, up));
	if (EYEDIR.y > 0.0) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.15) * 2.2;   // static: no TIME, so the sky is drawn once, not every frame
		float c = tg_noise(p) * 0.6 + tg_noise(p * 2.3) * 0.3 + tg_noise(p * 5.1) * 0.1;
		float cloud = smoothstep(0.58, 0.68, c);
		float rim = smoothstep(0.55, 0.585, c) - smoothstep(0.585, 0.62, c);
		col = mix(col, paper * 1.02, cloud * 0.9 * smoothstep(0.0, 0.25, up));
		col = mix(col, ink, rim * 0.35 * smoothstep(0.0, 0.25, up));
	}
	COLOR = col;
}
