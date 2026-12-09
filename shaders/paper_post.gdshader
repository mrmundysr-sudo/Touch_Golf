shader_type canvas_item;
// Full-screen finishing pass: graphite edges on every silhouette (luminance edge detect), paper grain, warm sepia
// toning and a soft vignette. One pass, 5 texture reads per pixel; can be switched off on very old phones.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float sepia = 0.16;
uniform float edge_strength = 0.9;
uniform float grain = 0.05;
uniform vec3 paper_tint : source_color = vec3(1.0, 0.97, 0.90);
uniform vec3 ink : source_color = vec3(0.20, 0.17, 0.14);

float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * 1.25;
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = lum(c);
	float lx = lum(texture(screen_tex, SCREEN_UV + vec2(px.x, 0.0)).rgb) - lum(texture(screen_tex, SCREEN_UV - vec2(px.x, 0.0)).rgb);
	float ly = lum(texture(screen_tex, SCREEN_UV + vec2(0.0, px.y)).rgb) - lum(texture(screen_tex, SCREEN_UV - vec2(0.0, px.y)).rgb);
	float e = smoothstep(0.10, 0.32, length(vec2(lx, ly))) * edge_strength;
	vec3 toned = mix(c, vec3(l) * vec3(1.07, 0.98, 0.82), sepia);
	toned *= paper_tint;
	float g = (hash(floor(FRAGCOORD.xy * 0.75)) - 0.5) * grain;
	toned += g;
	toned = mix(toned, ink, e * 0.75);
	vec2 v = SCREEN_UV - 0.5;
	toned *= 1.0 - dot(v, v) * 0.45;
	COLOR = vec4(toned, 1.0);
}
