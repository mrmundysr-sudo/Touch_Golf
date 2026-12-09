shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, world_vertex_coords;
// A drawn golfer frame from the studio's sheets: upright card turned to the camera, alpha cut-out, the drawing's own
// shading kept. Optional shirt recolour (hue swap of the shirt's red) lets one drawn frame set dress a second golfer.

uniform sampler2D frame_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool recolor = false;
uniform float target_hue = 0.60;      // 0..1 (0.60 = blue)
uniform vec3 tint : source_color = vec3(0.96, 0.94, 0.90);

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	to_cam.y = 0.0;
	vec3 fwd = normalize(to_cam + vec3(1e-4, 0.0, 0.0));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	vec3 local = VERTEX - origin;
	VERTEX = origin + right * (UV.x - 0.5) * sx + vec3(0.0, local.y, 0.0);
}

void fragment() {
	vec4 c = texture(frame_tex, UV);
	if (c.a < 0.5) { discard; }
	vec3 col = c.rgb;
	if (recolor) {
		vec3 h = rgb2hsv(col);
		// the red shirt: reddish hue, clearly saturated (skin and tan trousers are far less saturated / more orange)
		float red = (1.0 - smoothstep(0.02, 0.06, min(h.x, 1.0 - h.x) )) * smoothstep(0.30, 0.45, h.y);
		col = mix(col, hsv2rgb(vec3(target_hue, h.y * 0.8, h.z * 0.95)), red);
	}
	ALBEDO = col * tint;
}
