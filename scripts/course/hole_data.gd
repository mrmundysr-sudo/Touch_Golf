class_name TGHoleData
extends RefCounted
## One golf hole as compact data. Everything visual is rebuilt by the game from shared environment assets, so a
## hole is a few kilobytes instead of a rendered asset package (docs/COURSE_FORMAT.md).
##
## Coordinates: metres, X east / Z south, Y up. The hole normally runs from the tee towards -Z.

const MAGIC := "TGH1"
const VERSION := 1

# area kinds (numeric identifiers; also the physics surfaces of TGBallPhysics.Surface)
const AREA_FAIRWAY := 0
const AREA_GREEN := 2
const AREA_TEE := 4
const AREA_BUNKER := 5
const AREA_WATER := 6

var id := 0                    # numeric hole id (course id * 100 + hole number for real courses)
var name := ""
var par := 4
var seed := 0                  # drives procedural details (green micro-undulation, vegetation placement)
var origin := Vector2.ZERO     # world X/Z of height sample [0, 0]
var step := 4.0                # metres between height samples
var nx := 0
var nz := 0
var heights := PackedFloat32Array()   # nx * nz, row-major (z rows)
var areas: Array = []                 # [{kind:int, pts:PackedVector2Array}]
var tee := Vector2.ZERO
var pin := Vector2.ZERO
var spine := PackedVector2Array()     # playing line tee -> green (aim assistance, camera, AI)
var water_level := -100.0
var wind_dir_deg := 0.0               # direction the wind blows TOWARDS (0 = -Z / "north")
var wind_speed := 0.0                 # m/s
var tree_seed := 0
var tree_density := 1.0
var tree_kinds := PackedByteArray([0, 1, 2])   # asset ids from the shared vegetation set
var palette_id := 0                   # shared environment look (season, light)
var attribution := ""                 # e.g. "© OpenStreetMap contributors (ODbL)" for imported holes

func size_m() -> Vector2:
	return Vector2((nx - 1) * step, (nz - 1) * step)

func height_at_sample(ix: int, iz: int) -> float:
	return heights[clampi(iz, 0, nz - 1) * nx + clampi(ix, 0, nx - 1)]

# ------------------------------------------------------------------ binary encoding
func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_data(MAGIC.to_ascii_buffer())
	b.put_u8(VERSION)
	b.put_u32(id)
	b.put_u8(par)
	b.put_u32(seed)
	var nm := name.to_utf8_buffer()
	b.put_u8(nm.size())
	b.put_data(nm)
	var at := attribution.to_utf8_buffer()
	b.put_u16(at.size())
	b.put_data(at)
	b.put_float(origin.x)
	b.put_float(origin.y)
	b.put_u8(int(step * 10.0))
	b.put_u16(nx)
	b.put_u16(nz)
	# heights: centimetres, delta-coded along each row (then deflated below)
	var base := 1e9
	for h in heights:
		base = minf(base, h)
	b.put_float(base)
	var hb := StreamPeerBuffer.new()
	for iz in nz:
		var prev := 0
		for ix in nx:
			var cm := int(round((heights[iz * nx + ix] - base) * 100.0))
			var d := cm - prev
			prev = cm
			hb.put_16(clampi(d, -32768, 32767))
	var hc := hb.data_array.compress(FileAccess.COMPRESSION_DEFLATE)
	b.put_u32(hb.data_array.size())
	b.put_u32(hc.size())
	b.put_data(hc)
	# areas: quarter-metre points, delta-coded
	b.put_u8(areas.size())
	for a in areas:
		var pts: PackedVector2Array = a.pts
		b.put_u8(a.kind)
		b.put_u16(pts.size())
		var px := 0
		var pz := 0
		for i in pts.size():
			var qx := int(round(pts[i].x * 4.0))
			var qz := int(round(pts[i].y * 4.0))
			b.put_16(qx - px)
			b.put_16(qz - pz)
			px = qx
			pz = qz
	for v in [tee, pin]:
		b.put_float(v.x)
		b.put_float(v.y)
	b.put_u8(spine.size())
	for v in spine:
		b.put_float(v.x)
		b.put_float(v.y)
	b.put_float(water_level)
	b.put_u16(int(fposmod(wind_dir_deg, 360.0)))
	b.put_u8(int(wind_speed * 10.0))
	b.put_u32(tree_seed)
	b.put_u8(int(tree_density * 100.0))
	b.put_u8(tree_kinds.size())
	b.put_data(tree_kinds)
	b.put_u8(palette_id)
	return b.data_array

static func decode(data: PackedByteArray) -> TGHoleData:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.data_array = data
	var magic := (b.get_data(4)[1] as PackedByteArray).get_string_from_ascii()
	if magic != MAGIC:
		push_error("not a Touch Golf hole")
		return null
	var ver := b.get_u8()
	if ver > VERSION:
		push_error("hole format %d is newer than this app" % ver)
		return null
	var h := TGHoleData.new()
	h.id = b.get_u32()
	h.par = b.get_u8()
	h.seed = b.get_u32()
	h.name = (b.get_data(b.get_u8())[1] as PackedByteArray).get_string_from_utf8()
	h.attribution = (b.get_data(b.get_u16())[1] as PackedByteArray).get_string_from_utf8()
	h.origin = Vector2(b.get_float(), b.get_float())
	h.step = b.get_u8() / 10.0
	h.nx = b.get_u16()
	h.nz = b.get_u16()
	var base := b.get_float()
	var raw_size := b.get_u32()
	var comp: PackedByteArray = b.get_data(b.get_u32())[1]
	var hb := StreamPeerBuffer.new()
	hb.big_endian = false
	hb.data_array = comp.decompress(raw_size, FileAccess.COMPRESSION_DEFLATE)
	h.heights.resize(h.nx * h.nz)
	for iz in h.nz:
		var cm := 0
		for ix in h.nx:
			cm += hb.get_16()
			h.heights[iz * h.nx + ix] = base + cm / 100.0
	var na := b.get_u8()
	for i in na:
		var kind := b.get_u8()
		var n := b.get_u16()
		var pts := PackedVector2Array()
		pts.resize(n)
		var px := 0
		var pz := 0
		for j in n:
			px += b.get_16()
			pz += b.get_16()
			pts[j] = Vector2(px / 4.0, pz / 4.0)
		h.areas.append({"kind": kind, "pts": pts})
	h.tee = Vector2(b.get_float(), b.get_float())
	h.pin = Vector2(b.get_float(), b.get_float())
	var ns := b.get_u8()
	for i in ns:
		h.spine.append(Vector2(b.get_float(), b.get_float()))
	h.water_level = b.get_float()
	h.wind_dir_deg = b.get_u16()
	h.wind_speed = b.get_u8() / 10.0
	h.tree_seed = b.get_u32()
	h.tree_density = b.get_u8() / 100.0
	h.tree_kinds = b.get_data(b.get_u8())[1]
	h.palette_id = b.get_u8()
	return h

func save(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(encode())
	return OK

static func load_file(path: String) -> TGHoleData:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return decode(f.get_buffer(f.get_length()))
