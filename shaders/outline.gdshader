shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
// Graphite contour line (inverted hull). Width grows a little with distance so silhouettes stay readable.

uniform vec3 ink : source_color = vec3(0.18, 0.16, 0.14);
uniform float width = 0.035;
uniform float sway = 0.0;

void vertex() {
	float hgt = max(VERTEX.y, 0.0);
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 1.3 + base.x * 0.13 + base.z * 0.07;
	VERTEX.x += sin(t) * sway * hgt * 0.08;
	VERTEX.z += cos(t * 0.8) * sway * hgt * 0.05;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = length(wp - CAMERA_POSITION_WORLD);
	VERTEX += NORMAL * width * clamp(dist * 0.04, 0.6, 3.0);
}

void fragment() {
	ALBEDO = ink;
}
