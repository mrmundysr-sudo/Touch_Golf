// Shared colored-pencil / graphite helpers for Touch Golf (temporary art direction; final palette and paper
// textures come from the Mundy Morning Studios artists). Works in the GL Compatibility renderer.

float tg_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float tg_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(tg_hash(i), tg_hash(i + vec2(1.0, 0.0)), u.x), mix(tg_hash(i + vec2(0.0, 1.0)), tg_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// One family of pencil strokes along direction `dir` (world units, `freq` lines per metre). Strokes wobble and
// break up like hand-drawn lines; fade out when they get finer than a pixel (no shimmering in the distance).
float tg_strokes(vec2 p, vec2 dir, float freq, float width) {
	vec2 n = vec2(-dir.y, dir.x);
	float along = dot(p, dir);
	float across = dot(p, n) * freq + tg_noise(vec2(along * 0.6, 0.0)) * 0.35;
	float id = floor(across);
	float f = abs(fract(across) - 0.5) * 2.0;           // 0 at the line centre
	float w = width * (0.75 + 0.5 * tg_hash(vec2(id, 3.1)));
	float aa = fwidth(across) * 1.5;
	float line = 1.0 - smoothstep(w, w + aa, 1.0 - f);
	// broken strokes: gaps along the line
	float gap = step(0.18, tg_noise(vec2(along * 0.9 + id * 7.3, id)));
	float fade = 1.0 - smoothstep(0.35, 0.9, aa);        // too fine to draw -> becomes tone
	return line * gap * fade;
}

// Crosshatch darkness 0..1 for a light level (1 = fully lit). Mid tones get one direction, shadows add a second.
float tg_hatch(vec2 p, float light, float scale) {
	float h = 0.0;
	h += tg_strokes(p, normalize(vec2(1.0, 0.35)), 1.6 * scale, 0.18) * (1.0 - smoothstep(0.45, 0.75, light));
	h += tg_strokes(p, normalize(vec2(-0.3, 1.0)), 1.9 * scale, 0.16) * (1.0 - smoothstep(0.15, 0.42, light));
	return clamp(h, 0.0, 1.0);
}

// Paper grain multiplier (subtle).
float tg_paper(vec2 p) {
	return 0.94 + 0.06 * tg_noise(p * 3.0) + 0.03 * (tg_hash(floor(p * 40.0)) - 0.5);
}

// ---- texture-based strokes (cheap on phones): RGBA = hatch, cross-hatch, grass, paper grain.
// Supplied by TGEnvironment.pencil_texture(); artists can replace the texture with scanned pencil work.
uniform sampler2D pencil_tex : hint_default_black, filter_linear_mipmap, repeat_enable;

float tg_hatch_t(vec2 uv, float light) {
	vec4 t = texture(pencil_tex, uv);
	return clamp(t.r * (1.0 - smoothstep(0.45, 0.75, light)) + t.g * (1.0 - smoothstep(0.15, 0.42, light)), 0.0, 1.0);
}

float tg_paper_t(vec2 uv) {
	return 0.95 + 0.10 * (texture(pencil_tex, uv * 0.37).a - 0.5);
}

float tg_grass_t(vec2 uv) {
	return texture(pencil_tex, uv).b;
}
