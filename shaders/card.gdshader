shader_type spatial;
render_mode specular_disabled, cull_disabled, depth_draw_opaque, world_vertex_coords;
// Hand-drawn tree / bush cards from the studio's graphite sheets, packed in one atlas (one draw call for every card
// of a kind). Cylindrical billboard (stays upright, turns to the camera), alpha cut-out so no sorting is needed and
// shadows still work, a little wind sway at the top, and the drawing's own shading kept (lighting only tints it).

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(4.0, 3.0);
uniform float sway = 0.06;
uniform float light_mix = 0.55;   // 0 = pure drawing, 1 = fully lit by the scene

varying vec2 cell;

void vertex() {
	// INSTANCE_CUSTOM.x = atlas cell index, .y = mirror (0/1). world_vertex_coords: VERTEX arrives in world space.
	float idx = INSTANCE_CUSTOM.x;
	cell = vec2(mod(idx, grid.x), floor(idx / grid.x));
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 local = VERTEX - origin;                     // scaled quad corner, before turning to the camera
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	to_cam.y = 0.0;
	vec3 fwd = normalize(to_cam + vec3(1e-4, 0.0, 0.0));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	float u = (UV.x - 0.5) * sx;                    // quad x from the UV (robust to the instance's rotation)
	float h = local.y;
	float t = TIME * 1.2 + origin.x * 0.11 + origin.z * 0.07;
	VERTEX = origin + right * (u + sin(t) * sway * h * h / max(sy, 0.01) * 0.5) + vec3(0.0, h, 0.0);
	NORMAL = fwd;
	if (INSTANCE_CUSTOM.y > 0.5) { UV.x = 1.0 - UV.x; }
}

void fragment() {
	vec2 uv = (cell + UV) / grid;
	vec4 c = texture(atlas, uv);
	if (c.a < 0.5) { discard; }
	ALBEDO = c.rgb;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * 0.5 + 0.5;   // cards are flat: soften
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(1.0, ndl * ATTENUATION, light_mix) / PI * 0.95;
}
