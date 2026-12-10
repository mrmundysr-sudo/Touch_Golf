shader_type canvas_item;
render_mode blend_premul_alpha;
// The skeletal character, drawn as a 2D overlay above the paper post pass (so its detailed art is not re-inked and
// sepia-flattened), with a light paper tint and a soft warm grade so it still sits in the pencil world.
// The SubViewport renders with premultiplied alpha at the edges; blend_premul_alpha keeps them clean.

uniform vec3 tint : source_color = vec3(1.0, 0.975, 0.93);
uniform float sepia = 0.10;
uniform float contrast = 1.04;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 col = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l) * vec3(1.07, 0.98, 0.82), sepia);
	col = (col - 0.5) * contrast + 0.5;
	col *= tint;
	COLOR = vec4(clamp(col, 0.0, 1.0) * c.a, c.a);
}
