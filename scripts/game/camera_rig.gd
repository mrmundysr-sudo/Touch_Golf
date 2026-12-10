class_name TGCameraRig
extends Camera3D
## Golf camera: address view behind the player, ball-follow during flight, landing view, high and overhead
## perspectives the player can cycle, and a low putting view. Smoothly interpolated; portrait keeps the width.

enum Mode { ADDRESS, FOLLOW, OVERHEAD, GREEN }
const VIEW_NAMES := ["Behind", "High", "Overhead"]

var mode := Mode.ADDRESS
var view := 0                         # player's choice for aiming: 0 behind, 1 high, 2 overhead
var _target_pos := Vector3.ZERO
var _target_look := Vector3.ZERO
var _look := Vector3.ZERO
var _speed := 3.0
var course: TGCourse

func _ready() -> void:
	fov = 52.0
	near = 0.05
	far = 1500.0
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()

func _on_resize() -> void:
	var s := get_viewport().get_visible_rect().size
	keep_aspect = Camera3D.KEEP_WIDTH if s.y > s.x else Camera3D.KEEP_HEIGHT
	fov = 72.0 if s.y > s.x else 52.0

func _ground_clear(p: Vector3, clearance: float) -> Vector3:
	if course:
		p.y = maxf(p.y, course.height(p.x, p.z) + clearance)
	return p

## Aiming views. aim_point: where the shot is going (landing marker / cup).
func address(ball: Vector3, aim_dir: Vector3, aim_point: Vector3, putting: bool, snap := false) -> void:
	var fwd := Vector3(aim_dir.x, 0, aim_dir.z).normalized()
	var right := fwd.cross(Vector3.UP)
	mode = Mode.GREEN if putting else Mode.ADDRESS
	if putting:
		_target_pos = ball - fwd * 3.2 + Vector3.UP * 1.25 + right * 0.25
		_target_look = ball.lerp(aim_point, 0.35) + Vector3.UP * 0.1
	elif view == 0:
		_target_pos = ball - fwd * 5.2 + Vector3.UP * 1.9 + right * 0.6
		_target_look = ball + fwd * 35.0 + Vector3.UP * 3.0
	elif view == 1:
		_target_pos = ball - fwd * 16.0 + Vector3.UP * 11.0
		_target_look = ball.lerp(aim_point, 0.6)
	else:
		mode = Mode.OVERHEAD
		var mid := ball.lerp(aim_point, 0.5)
		var span := ball.distance_to(aim_point)
		_target_pos = mid + Vector3.UP * maxf(60.0, span * 1.05) - fwd * maxf(10.0, span * 0.25)
		_target_look = mid
	_target_pos = _ground_clear(_target_pos, 1.0)
	_speed = 4.0
	if snap:
		global_position = _target_pos
		_look = _target_look
		look_at(_look, Vector3.UP)

## Face-on "broadcast" view of the swing: the camera faces the golfer across the ball, target to screen right.
func swing_view(ball: Vector3, aim_dir: Vector3, putting: bool, snap := true) -> void:
	var fwd := Vector3(aim_dir.x, 0, aim_dir.z).normalized()
	var right := fwd.cross(Vector3.UP)
	mode = Mode.ADDRESS
	# close enough that the golfer fills most of the screen height while the whole swing stays in view
	# (top of the backswing about 2.5 m up, club arcs about 1.5 m to each side)
	var d := 2.8 if putting else 3.4
	# portrait: the field of view is fixed across the (narrow) width, so come closer still; about 3.3 m stays visible
	var vs := get_viewport().get_visible_rect().size
	if vs.y > vs.x:
		d *= 0.66
	_target_pos = _ground_clear(ball + right * d + Vector3.UP * (0.85 if putting else 1.05) + fwd * 0.15, 0.5)
	_target_look = ball + Vector3.UP * (0.62 if putting else 0.78) + fwd * 0.15
	_speed = 6.0
	if snap:
		global_position = _target_pos
		_look = _target_look
		look_at(_look, Vector3.UP)

## Follow a moving ball.
func follow(ball: Vector3, vel: Vector3, start: Vector3) -> void:
	mode = Mode.FOLLOW
	var flat := Vector3(vel.x, 0, vel.z)
	var dir := flat.normalized() if flat.length() > 0.5 else (ball - start).normalized()
	if dir.length() < 0.1:
		dir = Vector3.FORWARD
	var travelled := Vector2(ball.x - start.x, ball.z - start.z).length()
	var back := clampf(8.0 + travelled * 0.06, 8.0, 22.0)
	_target_pos = ball - dir * back + Vector3.UP * clampf(3.0 + (ball.y - start.y) * 0.25, 2.5, 14.0)
	_target_pos = _ground_clear(_target_pos, 1.5)
	_target_look = ball
	_speed = 2.2

func _process(delta: float) -> void:
	var k := 1.0 - exp(-_speed * delta)
	global_position = global_position.lerp(_target_pos, k)
	_look = _look.lerp(_target_look, 1.0 - exp(-_speed * 2.0 * delta))
	if global_position.distance_to(_look) > 0.01:
		look_at(_look, Vector3.UP)
