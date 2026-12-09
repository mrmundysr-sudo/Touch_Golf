class_name TGSwingInput
extends RefCounted
## Touchscreen swing: put a finger down anywhere on the course, pull DOWN to wind up (power = how far you pull),
## then flick UP through the starting point to swing. The direction of the flick sets accuracy: straight up is
## straight, angled flicks push / pull the ball. Let go without flicking to cancel.
## One-button alternative (accessibility / keyboard): hold to wind up, release to swing straight.

signal wound(power: float)                         # while pulling back
signal swung(power: float, accuracy: float)        # the swing happened
signal cancelled

const MAX_POWER := 1.12

var view_size := Vector2(1280, 720)
var state := "idle"            # idle | pressed | back
var power := 0.0
var _start := Vector2.ZERO
var _low := Vector2.ZERO
var _index := -1
var _hold_t := -1.0

func pull_px() -> float:
	return clampf(view_size.y * 0.30, 140.0, 420.0)

## Feed touch events (InputEventScreenTouch / InputEventScreenDrag). Returns true when consumed.
func handle(ev: InputEvent) -> bool:
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed and state == "idle":
			state = "pressed"
			_index = t.index
			_start = t.position
			_low = t.position
			power = 0.0
			return true
		if not t.pressed and t.index == _index:
			if state == "back":
				cancelled.emit()
			state = "idle"
			_index = -1
			return true
	elif ev is InputEventScreenDrag:
		var d := ev as InputEventScreenDrag
		if d.index != _index or state == "idle":
			return false
		var dy := d.position.y - _start.y
		if state == "pressed" and dy > 8.0:
			state = "back"
		if state == "back":
			if d.position.y >= _low.y:
				_low = d.position
				power = clampf(dy / pull_px(), 0.0, MAX_POWER)
				wound.emit(power)
			# forward swing: the finger comes back up past the start line
			elif d.position.y < _start.y - 6.0 and power > 0.03:
				var up := _low - d.position
				var ang := rad_to_deg(atan2(d.position.x - _low.x, maxf(up.y, 1.0)))
				var acc := clampf(ang / 28.0, -1.0, 1.0)
				state = "idle"
				_index = -1
				swung.emit(power, acc)
			return true
	return false

## One-button mode: call with pressed=true / false; call tick(delta) every frame.
func hold(pressed: bool) -> void:
	if pressed and state == "idle":
		state = "back"
		_hold_t = 0.0
		power = 0.0
	elif not pressed and _hold_t >= 0.0:
		_hold_t = -1.0
		state = "idle"
		if power > 0.03:
			swung.emit(power, 0.0)
		else:
			cancelled.emit()

func tick(delta: float) -> void:
	if _hold_t >= 0.0:
		_hold_t += delta
		# ramps to full in 1.1 s, then over-swings to 112 %, then starts again (the meter "breathes")
		var t := fmod(_hold_t, 1.6) / 1.1
		power = clampf(t, 0.0, MAX_POWER)
		wound.emit(power)
