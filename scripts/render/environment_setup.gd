class_name TGEnvironment
extends RefCounted
## Sky, sun (with shadows), ambient light and the paper finishing pass. Shared by the game and the tools.

const SKY_SHADER := preload("res://shaders/sky.gdshader")
const POST_SHADER := preload("res://shaders/paper_post.gdshader")
const PENCIL_TEX := preload("res://assets/textures/pencil_strokes.png")

## Shared pencil / paper texture for every illustrated material.
static func pencil_texture() -> Texture2D:
	return PENCIL_TEX

static func create(parent: Node, with_post := true, shadows := true) -> Dictionary:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY    # static sky: radiance computed once
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.84, 0.78)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.93, 0.90, 0.82)
	env.fog_density = 0.0018
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_color = Color(1.0, 0.97, 0.90)
	sun.light_energy = 1.0
	sun.shadow_enabled = shadows
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 110.0
	sun.shadow_bias = 0.08
	parent.add_child(sun)
	var post: CanvasLayer = null
	if with_post:
		post = CanvasLayer.new()
		post.name = "PaperPost"
		post.layer = -2        # under the HUD and the drawn-character overlay (-1), over the 3D view
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = POST_SHADER
		rect.material = m
		post.add_child(rect)
		parent.add_child(post)
	return {"world": we, "sun": sun, "post": post}
