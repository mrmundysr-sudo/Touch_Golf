class_name TGCourseView
extends Node3D
## Builds the visible hole from a TGCourse with the shared environment assets: one terrain mesh, pond surface,
## instanced vegetation (one draw call per tree kind), flag + cup, tee markers. Everything is generated in code so a
## downloadable hole needs no art of its own.

const TERRAIN_SHADER := preload("res://shaders/terrain.gdshader")
const FOLIAGE_SHADER := preload("res://shaders/foliage.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")
const WATER_SHADER := preload("res://shaders/water.gdshader")
const TOON_SHADER := preload("res://shaders/toon.gdshader")
const CARD_SHADER := preload("res://shaders/card.gdshader")
const TREE_ATLAS := preload("res://assets/env/trees_atlas.png")
const VEG_ATLAS := preload("res://assets/env/vegetation_atlas.png")
# studio drawings (assets/env/atlas_info.json): which atlas cells are broadleaf / conifer, bush / grass
const BROADLEAF_CELLS := [0, 1, 4, 5, 6, 7, 8, 9, 11]
const CONIFER_CELLS := [2, 10]
const BUSH_CELLS := [0, 1, 2, 3, 4, 5, 6, 7]
const GRASS_CELLS := [8, 9, 10, 11, 12, 13, 14, 15]

var course: TGCourse
var terrain: MeshInstance3D
var tree_outlines := true      # off in the Low quality tier (procedural trees only)
var drawn_trees := true        # studio art: tree cards + terrain swatches (false: procedural placeholders)
var art_saturation := 0.5     # graphite with subtle colour (art direction)
var flag_root: Node3D
var stats := {}

func build(c: TGCourse) -> void:
	course = c
	var t := Time.get_ticks_usec()
	_build_terrain()
	stats["terrain_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	_build_water()
	if drawn_trees:
		_build_tree_cards()
	else:
		_build_trees()
	stats["trees_ms"] = (Time.get_ticks_usec() - t) / 1000.0
	_build_flag()
	if not drawn_trees:
		_build_tee_markers()     # placeholder spheres; the studio art set gets drawn markers later

static func toon(col: Color, outline := true, outline_w := 0.02) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("pencil_tex", TGEnvironment.pencil_texture())
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE_SHADER
		o.set_shader_parameter("width", outline_w)
		m.next_pass = o
	return m

# ------------------------------------------------------------------ terrain
func _build_terrain() -> void:
	var nx := course.hnx
	var nz := course.hnz
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	var o := course.origin
	var r := TGCourse.H_RES
	for iz in nz:
		for ix in nx:
			var i := iz * nx + ix
			verts[i] = Vector3(o.x + ix * r, course.h[i], o.y + iz * r)
	for iz in nz:
		for ix in nx:
			var i := iz * nx + ix
			var hl := course.h[iz * nx + maxi(ix - 1, 0)]
			var hr := course.h[iz * nx + mini(ix + 1, nx - 1)]
			var hd := course.h[maxi(iz - 1, 0) * nx + ix]
			var hu := course.h[mini(iz + 1, nz - 1) * nx + ix]
			norms[i] = Vector3(hl - hr, 2.0 * r, hd - hu).normalized()
	var idx := PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx[k] = a; idx[k + 1] = b; idx[k + 2] = c
			idx[k + 3] = b; idx[k + 4] = d; idx[k + 5] = c
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("surf_map", ImageTexture.create_from_image(course.surface_image()))
	mat.set_shader_parameter("mask_map", ImageTexture.create_from_image(course.mask_image()))
	mat.set_shader_parameter("surf_origin", course.origin)
	mat.set_shader_parameter("surf_res", TGCourse.SURF_RES)
	mat.set_shader_parameter("pencil_tex", TGEnvironment.pencil_texture())
	if drawn_trees:     # studio art look: drawn swatches, graphite treatment
		mat.set_shader_parameter("ground_packed", load("res://assets/env/ground_packed.png"))
		mat.set_shader_parameter("use_textures", true)
		mat.set_shader_parameter("saturation", art_saturation)
		mat.set_shader_parameter("contour_strength", 0.14)
	mesh.surface_set_material(0, mat)
	terrain = MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = mesh
	add_child(terrain)
	stats["terrain_tris"] = idx.size() / 3

# ------------------------------------------------------------------ water
func _build_water() -> void:
	for a in course.data.areas:
		if a.kind != TGHoleData.AREA_WATER:
			continue
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for p in a.pts:
			lo = lo.min(p)
			hi = hi.max(p)
		lo -= Vector2(8, 8)
		hi += Vector2(8, 8)
		var pm := PlaneMesh.new()
		pm.size = hi - lo
		pm.subdivide_width = 8
		pm.subdivide_depth = 8
		var m := ShaderMaterial.new()
		m.shader = WATER_SHADER
		m.set_shader_parameter("pencil_tex", TGEnvironment.pencil_texture())
		pm.material = m
		var mi := MeshInstance3D.new()
		mi.name = "Water"
		mi.mesh = pm
		mi.position = Vector3((lo.x + hi.x) * 0.5, course.data.water_level, (lo.y + hi.y) * 0.5)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

# ------------------------------------------------------------------ vegetation (shared, procedural meshes)
static func tree_mesh(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.45, 0.34, 0.24)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + kind
	match kind:
		0:  # round broadleaf: trunk + clustered crowns
			_cyl(st, Vector3.ZERO, 0.22, 0.16, 4.6, 6, bark)
			for b in [[Vector3(0, 6.2, 0), 2.9], [Vector3(1.4, 5.3, 0.6), 2.0], [Vector3(-1.2, 5.6, -0.7), 2.1], [Vector3(0.2, 7.6, 0.3), 1.9]]:
				_blob(st, b[0], b[1], Color(0.36, 0.52, 0.27).lerp(Color(0.50, 0.62, 0.32), rng.randf()), rng)
		1:  # conifer: trunk + stacked cones
			_cyl(st, Vector3.ZERO, 0.20, 0.12, 2.0, 6, bark)
			var green := Color(0.26, 0.42, 0.28)
			_cone(st, Vector3(0, 1.6, 0), 2.8, 3.6, 8, green)
			_cone(st, Vector3(0, 3.8, 0), 2.2, 3.2, 8, green.lightened(0.08))
			_cone(st, Vector3(0, 5.8, 0), 1.5, 3.0, 8, green.lightened(0.15))
		_:  # bush
			for b in [[Vector3(0, 0.8, 0), 1.2], [Vector3(0.8, 0.6, 0.3), 0.9], [Vector3(-0.7, 0.6, -0.2), 0.85]]:
				_blob(st, b[0], b[1], Color(0.40, 0.55, 0.30).lerp(Color(0.52, 0.60, 0.33), rng.randf()), rng)
	st.generate_normals()
	return st.commit()

static func _cyl(st: SurfaceTool, base: Vector3, r0: float, r1: float, hgt: float, seg: int, col: Color) -> void:
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var q0 := base + Vector3(cos(a0) * r1, hgt, sin(a0) * r1)
		var q1 := base + Vector3(cos(a1) * r1, hgt, sin(a1) * r1)
		for v in [p0, p1, q0, p1, q1, q0]:     # clockwise = front face in Godot
			st.set_color(col)
			st.add_vertex(v)

static func _cone(st: SurfaceTool, base: Vector3, r: float, hgt: float, seg: int, col: Color) -> void:
	var tip := base + Vector3(0, hgt, 0)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := base + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0, sin(a1) * r)
		for v in [p0, p1, tip, p1, p0, base]:
			st.set_color(col)
			st.add_vertex(v)

static func _blob(st: SurfaceTool, c: Vector3, r: float, col: Color, rng: RandomNumberGenerator) -> void:
	# low-poly lumpy sphere (icosphere-like lat/long with jitter)
	var rings := 5
	var seg := 8
	var pts := []
	for j in rings + 1:
		var row := []
		var phi := PI * j / rings
		for i in seg:
			var th := TAU * i / seg
			var k := 1.0 + (rng.randf() - 0.5) * 0.22 if j > 0 and j < rings else 1.0
			row.append(c + Vector3(sin(phi) * cos(th), cos(phi) * 0.85, sin(phi) * sin(th)) * r * k)
		pts.append(row)
	for j in rings:
		for i in seg:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][(i + 1) % seg]
			var cc: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][(i + 1) % seg]
			for v in [a, cc, b, b, cc, d]:
				st.set_color(col)
				st.add_vertex(v)

func _build_trees() -> void:
	var by_kind := {}
	for t in course.trees:
		var k: int = t[4]
		if not by_kind.has(k):
			by_kind[k] = []
		by_kind[k].append(t)
	var rng := RandomNumberGenerator.new()
	rng.seed = course.data.tree_seed
	var tri_total := 0
	for k in by_kind:
		var mesh := tree_mesh(k)
		var mat := ShaderMaterial.new()
		mat.shader = FOLIAGE_SHADER
		mat.set_shader_parameter("pencil_tex", TGEnvironment.pencil_texture())
		mesh.surface_set_material(0, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = by_kind[k].size()
		for i in by_kind[k].size():
			var t: Array = by_kind[k][i]
			var s: float = t[5]
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s))
			mm.set_instance_transform(i, Transform3D(b, t[0] + Vector3(0, -0.1, 0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Trees_%d" % k
		mmi.multimesh = mm
		add_child(mmi)
		# graphite contours for trees come from the paper pass (screen-space edges): an outline hull per tree
		# measured ~19 ms/frame on the test GPU (docs/PERFORMANCE.md), so hulls are kept for small objects only.
		if tree_outlines:
			var out := ShaderMaterial.new()
			out.shader = OUTLINE_SHADER
			out.set_shader_parameter("width", 0.05)
			out.set_shader_parameter("sway", 0.12)
			var omi := MultiMeshInstance3D.new()
			omi.name = "TreeOutlines_%d" % k
			omi.multimesh = mm
			omi.material_override = out
			omi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(omi)
		tri_total += mesh.surface_get_array_len(0) / 3 * mm.instance_count
	stats["tree_tris"] = tri_total
	stats["trees"] = course.trees.size()

# ------------------------------------------------------------------ drawn vegetation (studio art)
static func _card_aspects() -> Dictionary:
	var f := FileAccess.open("res://assets/env/atlas_info.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text()) if f else {}
	var out := {"trees": [], "vegetation": []}
	for k in out:
		for e in d.get(k, []):
			out[k].append(float(e.h_frac) / maxf(float(e.w_frac), 0.01))   # drawing height / width
	return out

func _build_tree_cards() -> void:
	var asp := _card_aspects()
	var rng := RandomNumberGenerator.new()
	rng.seed = course.data.tree_seed
	var trees := []
	var bushes := []
	for t in course.trees:
		var kind: int = t[4]
		var s: float = t[5]
		var cell: int
		var height: float
		if kind == 2:
			cell = BUSH_CELLS[rng.randi() % BUSH_CELLS.size()] if rng.randf() < 0.6 else GRASS_CELLS[rng.randi() % GRASS_CELLS.size()]
			height = 1.7 * s
			bushes.append([t[0], cell, height, rng.randf() < 0.5])
		else:
			cell = (CONIFER_CELLS if kind == 1 else BROADLEAF_CELLS)[rng.randi() % (CONIFER_CELLS.size() if kind == 1 else BROADLEAF_CELLS.size())]
			height = (13.0 if kind == 1 else 11.0) * s
			trees.append([t[0], cell, height, rng.randf() < 0.5])
	_card_layer("TreeCards", trees, TREE_ATLAS, Vector2(4, 3), asp.trees, true)
	_card_layer("BushCards", bushes, VEG_ATLAS, Vector2(4, 4), asp.vegetation, false)
	stats["trees"] = course.trees.size()
	stats["tree_tris"] = (trees.size() + bushes.size()) * 2

func _card_layer(name: String, items: Array, atlas: Texture2D, grid: Vector2, aspects: Array, shadows: bool) -> void:
	if items.is_empty():
		return
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.center_offset = Vector3(0, 0.5, 0)
	var mat := ShaderMaterial.new()
	mat.shader = CARD_SHADER
	mat.set_shader_parameter("atlas", atlas)
	mat.set_shader_parameter("grid", grid)
	q.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = items.size()
	for i in items.size():
		var it: Array = items[i]
		var cell: int = it[1]
		var h: float = it[2]
		# the atlas cell is square; the drawing fills the cell's width or height
		var w := h
		var b := Basis.from_scale(Vector3(w, h, w))
		mm.set_instance_transform(i, Transform3D(b, it[0] + Vector3(0, -0.15, 0)))
		mm.set_instance_custom_data(i, Color(cell, 1.0 if it[3] else 0.0, 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# ------------------------------------------------------------------ flag, cup, tee markers
func _build_flag() -> void:
	flag_root = Node3D.new()
	flag_root.name = "Flag"
	flag_root.position = course.cup
	add_child(flag_root)
	var cupm := CylinderMesh.new()
	cupm.top_radius = 0.054
	cupm.bottom_radius = 0.054
	cupm.height = 0.02
	var cup := MeshInstance3D.new()
	cup.mesh = cupm
	cup.material_override = toon(Color(0.12, 0.11, 0.1), false)
	cup.position.y = 0.002
	flag_root.add_child(cup)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.012
	pole.bottom_radius = 0.012
	pole.height = 2.3
	var pmi := MeshInstance3D.new()
	pmi.mesh = pole
	pmi.material_override = toon(Color(0.95, 0.93, 0.88), true, 0.01)
	pmi.position.y = 1.15
	flag_root.add_child(pmi)
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new()          # thin box: visible from both sides with the back-face-culled toon shader
	fm.size = Vector3(0.75, 0.5, 0.012)
	flag.mesh = fm
	flag.material_override = toon(Color(0.86, 0.30, 0.22), true, 0.008)
	flag.position = Vector3(0.38, 2.05, 0)
	flag.name = "Cloth"
	flag_root.add_child(flag)

func _build_tee_markers() -> void:
	var d := course.data
	for a in d.areas:
		if a.kind != TGHoleData.AREA_TEE:
			continue
		var c := TGCourse._centroid(a.pts)
		var fwd := (d.spine[mini(6, d.spine.size() - 1)] - d.tee).normalized()
		var side := Vector2(-fwd.y, fwd.x)
		for s: float in [-1.0, 1.0]:
			var p := d.tee + side * s * 2.5 + fwd * 1.0
			var sm := SphereMesh.new()
			sm.radius = 0.11
			sm.height = 0.22
			var mi := MeshInstance3D.new()
			mi.mesh = sm
			mi.material_override = toon(Color(0.25, 0.45, 0.75))
			mi.position = Vector3(p.x, course.height(p.x, p.y) + 0.1, p.y)
			add_child(mi)

## Point the flag away from the wind (called by the game each frame).
func set_wind(w: Vector3) -> void:
	if flag_root == null:
		return
	var cloth := flag_root.get_node("Cloth") as Node3D
	var dir := Vector2(w.x, w.z)
	if dir.length() > 0.2:
		flag_root.rotation.y = -dir.angle()
	cloth.rotation.y = sin(Time.get_ticks_msec() * 0.006) * 0.15 * clampf(dir.length() / 5.0, 0.2, 1.0)
