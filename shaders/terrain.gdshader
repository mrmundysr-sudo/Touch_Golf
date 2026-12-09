shader_type spatial;
render_mode specular_disabled, diffuse_lambert;
// Procedural golf terrain in a colored-pencil style. The 1 m surface map (one byte per texel: fairway, rough, green,
// fringe, tee, bunker, water, deep rough) drives colour, pencil outlines and mowing texture; lighting and shadows
// become crosshatching in light().

#include "res://shaders/pencil.gdshaderinc"

uniform sampler2D surf_map : filter_nearest, repeat_disable;   // ids (kept for tools / debugging)
uniform sampler2D mask_map : filter_linear, repeat_disable;
uniform vec2 surf_origin;
uniform float surf_res = 1.0;
uniform vec3 c_fairway : source_color = vec3(0.52, 0.68, 0.33);
uniform vec3 c_rough : source_color = vec3(0.38, 0.52, 0.26);
uniform vec3 c_deep : source_color = vec3(0.32, 0.43, 0.24);
uniform vec3 c_green : source_color = vec3(0.50, 0.76, 0.40);
uniform vec3 c_fringe : source_color = vec3(0.46, 0.64, 0.31);
uniform vec3 c_tee : source_color = vec3(0.55, 0.72, 0.36);
uniform vec3 c_bunker : source_color = vec3(0.93, 0.83, 0.60);
uniform vec3 c_water : source_color = vec3(0.45, 0.58, 0.62);
uniform vec3 graphite : source_color = vec3(0.20, 0.18, 0.16);
uniform float contour_step = 1.0;
uniform float contour_strength = 0.22;
uniform float hatch_scale = 1.0;
// studio terrain swatches (assets/env/terrain, seamless) and the graphite treatment of the art direction
// one sample: greyscale swatches packed as R fairway, G rough, B green, A sand (assets/env/ground_packed.png)
uniform sampler2D ground_packed : filter_linear_mipmap, repeat_enable;
uniform bool use_textures = false;
uniform float saturation = 1.0;              // 0 = monochrome graphite, 1 = full colour
uniform vec3 paper_tone : source_color = vec3(0.90, 0.87, 0.80);

varying vec3 wpos;

vec3 surf_color(int id) {
	if (id == 0) return c_fairway;
	if (id == 1) return c_rough;
	if (id == 2) return c_green;
	if (id == 3) return c_fringe;
	if (id == 4) return c_tee;
	if (id == 5) return c_bunker;
	if (id == 6) return c_water;
	return c_deep;
}

int sid(ivec2 t) {
	ivec2 sz = textureSize(surf_map, 0);
	t = clamp(t, ivec2(0), sz - 1);
	return int(texelFetch(surf_map, t, 0).r * 255.0 + 0.5);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float edge_of(float m) {
	// pencil line where a smoothed area mask crosses 0.5, constant width in pixels
	float w = fwidth(m) * 1.4 + 1e-4;
	return 1.0 - smoothstep(0.0, w, abs(m - 0.5));
}

void fragment() {
	// one linear sample of the blend mask (R fairway/tee, G green (+ fringe at ~0.43), B bunker, A deep rough)
	vec2 uv = ((wpos.xz - surf_origin) / surf_res + 0.5) / vec2(textureSize(mask_map, 0));
	vec4 m = texture(mask_map, uv);
	float m_green = smoothstep(0.55, 0.75, m.g);
	float m_fringe = clamp(m.g / 0.43, 0.0, 1.0) * (1.0 - m_green);
	vec3 col;
	if (use_textures) {
		vec4 g = texture(ground_packed, wpos.xz / 7.0);
		float v_rough = g.g;
		col = c_rough * v_rough * 1.6;
		col = mix(col, c_deep * v_rough * 1.6, m.a);
		col = mix(col, c_fairway * g.r * 1.55, m.r);
		col = mix(col, c_fringe * mix(g.r, g.b, 0.5) * 1.55, m_fringe);
		col = mix(col, c_green * g.b * 1.5, m_green);
		col = mix(col, c_bunker * g.a * 1.15, m.b);
	} else {
		col = mix(c_rough, c_deep, m.a);
		col = mix(col, c_fairway, m.r);
		col = mix(col, c_fringe, m_fringe);
		col = mix(col, c_green, m_green);
		col = mix(col, c_bunker, m.b);
	}
	float m_play = clamp(m.r + m.g * 1.5 + m.b, 0.0, 1.0);
	float lines = max(max(edge_of(m_green), edge_of(m.b)), max(edge_of(m.r) * 0.8, edge_of(m_play) * 0.6));
	float stripe = step(0.5, fract((wpos.x * 0.6 + wpos.z * 0.8) / 7.0));
	col *= 1.0 + 0.05 * (stripe - 0.5) * (m.r + m_green);
	col *= 1.0 - 0.10 * tg_grass_t(wpos.xz * 0.35) * (1.0 - m_play);
	col *= 1.0 - 0.12 * tg_grass_t(wpos.zx * 0.9) * m.b;
	float ch = wpos.y / contour_step;
	float cw = fwidth(ch) * 1.2 + 1e-4;
	float contour = (1.0 - smoothstep(0.0, cw, abs(fract(ch) - 0.5) - 0.5 + cw)) * contour_strength;
	col = mix(col, graphite, clamp(lines * 0.85 + contour, 0.0, 1.0));
	// graphite: surfaces read by VALUE (pale fairway / green, mid rough, darker deep rough, warm pale sand)
	float value = 1.0;
	value = mix(value, 0.80, 1.0 - m_play);
	value = mix(value, 0.66, m.a * (1.0 - m_play));
	value = mix(value, 1.06, m_green);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(paper_tone * lum * 1.15, col, saturation) * value;
	ALBEDO = col * tg_paper_t(wpos.xz * 0.2);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	float tone = smoothstep(0.0, 0.85, ndl);
	float hatch = tg_hatch_t(wpos.xz * 0.12 * hatch_scale, tone);
	// posterised light with pencil hatching in the darker steps
	float lit = mix(0.35, 1.0, tone) * (1.0 - 0.45 * hatch);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit / PI * 1.25;
}
