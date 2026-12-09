class_name TGBallPhysics
extends RefCounted
## Golf ball flight, bounce and roll for Touch Golf.
##
## GDScript port of the OpenFairway physics model (https://github.com/digitalhand/openfairway, MIT License,
## Copyright (c) jesseincode / Jakobi; see licenses/OpenFairway-MIT.txt). Ported from upstream commit 4f3e11be
## (addons/openfairway/physics: FlightAerodynamicsModel, FlightProfile, BallPhysics, BounceCalculator, BounceProfile,
## RolloutProfile, SurfacePhysicsCatalog, ShotSetup). Nothing here comes from Heckle Golf Simulator (GPL-2.0).
##
## Differences from upstream (ours): wind (air-relative velocity), a bunker surface preset, arbitrary terrain normals
## supplied per contact, and a step API driven by the game. Units: metres, seconds, radians/second.

const MASS := 0.04592623
const RADIUS := 0.021335
const CROSS_SECTION := PI * RADIUS * RADIUS
const INERTIA := 0.4 * MASS * RADIUS * RADIUS
const SIM_HZ := 120.0
const DT := 1.0 / SIM_HZ
const SPIN_DECAY_TAU := 5.0
const G := 9.81
const MPS_PER_MPH := 0.44704
const RAD_PER_RPM := 0.10472
const YARDS_PER_METER := 1.09361

enum State { FLIGHT, ROLLOUT, REST }

# ---------------------------------------------------------------- surfaces (SurfacePhysicsCatalog + our bunker)
enum Surface { FAIRWAY, ROUGH, GREEN, FRINGE, TEE, BUNKER, WATER, DEEP_ROUGH }

const SURFACES := {
	Surface.FAIRWAY: {"kinetic": 0.50, "rolling": 0.050, "grass": 0.0017, "critical": 0.29, "spinback": 0.78, "theta_boost": 0.0},
	Surface.TEE: {"kinetic": 0.50, "rolling": 0.050, "grass": 0.0017, "critical": 0.29, "spinback": 0.78, "theta_boost": 0.0},
	Surface.FRINGE: {"kinetic": 0.56, "rolling": 0.070, "grass": 0.0024, "critical": 0.32, "spinback": 0.92, "theta_boost": 0.0},
	Surface.ROUGH: {"kinetic": 0.62, "rolling": 0.095, "grass": 0.0032, "critical": 0.35, "spinback": 0.70, "theta_boost": 0.0},
	Surface.DEEP_ROUGH: {"kinetic": 0.75, "rolling": 0.16, "grass": 0.0060, "critical": 0.40, "spinback": 0.50, "theta_boost": 0.0},
	Surface.GREEN: {"kinetic": 0.58, "rolling": 0.028, "grass": 0.0009, "critical": 0.36, "spinback": 1.12, "theta_boost": 0.12,
		"sb_spin0": 3500.0, "sb_spin1": 5500.0, "sb_speed0": 8.0, "sb_speed1": 20.0},
	# ours: sand grabs the ball (high friction, plugged landings), very little roll
	Surface.BUNKER: {"kinetic": 0.95, "rolling": 0.42, "grass": 0.0120, "critical": 0.50, "spinback": 0.30, "theta_boost": 0.0, "cor_scale": 0.25},
	Surface.WATER: {"kinetic": 1.0, "rolling": 1.0, "grass": 0.05, "critical": 0.6, "spinback": 0.0, "theta_boost": 0.0, "cor_scale": 0.0},
}

# ---------------------------------------------------------------- air
var air_density := 1.1883       # 75 F at sea level (upstream default)
var air_viscosity := 1.85e-05
var drag_scale := 1.01      # BallPhysicsProfile default
var lift_scale := 1.0
var wind := Vector3.ZERO        # m/s at 10 m height, horizontal

static func air_density_at(altitude_m: float, temp_c: float) -> float:
	var tk := temp_c + 273.15
	var p := 101325.0 * exp((-9.80665 * 0.0289644 * altitude_m) / (8.314462618 * tk))
	return p / (287.058 * tk)

static func viscosity_at(temp_c: float) -> float:
	var tk := temp_c + 273.15
	return 1.716e-05 * pow(tk / 273.15, 1.5) * (273.15 + 198.72) / (tk + 198.72)

## Wind felt by the ball at height h above the ground (simple log-like profile: calmer near the turf).
func wind_at(h: float) -> Vector3:
	return wind * clampf(0.35 + 0.65 * (h / 12.0), 0.35, 1.1)

# ---------------------------------------------------------------- FlightAerodynamicsModel (FlightProfile.Default)
static func _ss01(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)

static func _sss(v: float, a: float, b: float) -> float:
	var r := b - a
	if absf(r) < 1e-6:
		return 1.0 if v >= b else 0.0
	return _ss01((v - a) / r)

static func get_cd(re: float) -> float:
	if re > 200000.0:
		return 0.2
	if re >= 50000.0:
		return 1.1948 - 0.0000209661 * re + 1.42472e-10 * re * re - 3.14383e-16 * re * re * re
	if re <= 30000.0:
		return 0.38
	return lerpf(0.38, 0.4632, _sss(re, 30000.0, 50000.0))

static func cl_max(sr: float) -> float:
	if sr <= 0.35:
		return 0.268
	if sr >= 0.50:
		return 0.32
	return lerpf(0.268, 0.32, _sss(sr, 0.35, 0.50))

static func _high_re_gain(sr: float) -> float:
	return 16.0   # upstream mid/high gains are equal in the default profile

static func _cl_high_re(sr: float) -> float:
	var g := _high_re_gain(sr)
	return cl_max(sr) * sr * g / (1.0 + sr * g)

static func _cl_at(i: int, s: float) -> float:
	match i:
		0: return 0.0472121 + 2.84795 * s - 23.4342 * s * s + 45.4849 * s * s * s
		1: return 0.320524 - 4.7032 * s + 14.0613 * s * s
		2: return 0.266667 - 4.0 * s + 13.3333 * s * s
		3: return 0.0496189 + 0.00211396 * s + 2.34201 * s * s
	return _cl_high_re(s)

static func _atten_high(sr: float, cl: float) -> float:
	var a := 1.0 - 0.09 * _sss(sr, 0.45, 0.55)
	var u := 1.0 - 0.10 * _sss(sr, 0.58, 0.85)
	return cl * a * u

static func _atten_low_re(sr: float, cl: float) -> float:
	var a := 1.0 - 0.10 * _sss(sr, 0.45, 0.55)
	var u := 1.0 - 0.06 * _sss(sr, 0.58, 0.85)
	return cl * a * u

static func get_cl(re: float, sr: float) -> float:
	var s := maxf(0.0, sr)
	if s <= 0.0:
		return 0.0
	var mx := cl_max(s)
	if re < 50000.0:
		if re <= 30000.0:
			return 0.0
		var t := _ss01((re - 30000.0) / 20000.0)
		return _atten_low_re(s, clampf(_cl_at(0, s), 0.0, mx) * t)
	if re >= 75000.0:
		return _atten_high(s, clampf(_cl_high_re(s), 0.0, mx))
	var res: Array[float] = [50000.0, 60000.0, 65000.0, 70000.0, 75000.0]
	var hi := res.size() - 1
	for i in res.size():
		if re <= res[i]:
			hi = i
			break
	var lo := maxi(hi - 1, 0)
	var w: float = (re - res[lo]) / (res[hi] - res[lo]) if hi != lo else 0.0
	var cl := lerpf(maxf(0.0, _cl_at(lo, s)), maxf(0.0, _cl_at(hi, s)), w)
	return _atten_low_re(s, clampf(cl, 0.0, mx))

static func spin_drag_mult(sr: float, re: float) -> float:
	if sr <= 0.0:
		return 1.0
	var relief := _sss(sr, 0.30, 0.48) * (1.0 - _sss(re, 90000.0, 105000.0))
	var cap := lerpf(1.20, 1.03, relief)
	cap += 0.25 * _sss(sr, 0.33, 0.50)
	cap = lerpf(cap, 1.21, _sss(sr, 0.57, 0.77))
	return minf(1.0 + 4.0 * sr * sr, cap)

static func low_launch_lift(vla_deg: float, sr: float, re: float) -> float:
	var lf := _sss(9.5 - vla_deg, 0.0, 3.0)
	if lf <= 0.0:
		return 1.0
	var rf := _sss(re, 85000.0, 110000.0)
	var sf := 1.0 - _sss(sr, 0.18, 0.22)
	return lerpf(1.0, 1.08, lf * rf * sf)

static func high_launch_drag(vla_deg: float, sr: float) -> float:
	var lf := _sss(vla_deg, 24.5, 31.5)
	if lf <= 0.0:
		return 1.0
	return lerpf(1.0, 1.24, lf * _sss(sr, 0.50, 0.70))

static func mid_spin_boost(sr: float) -> float:
	var t := _sss(sr, 0.17, 0.31)
	return 1.0 + 0.45 * t * (1.0 - t) * 4.0

# ---------------------------------------------------------------- forces (BallPhysics)
func air_forces(vel_air: Vector3, omega: Vector3, launch_vla: float) -> Vector3:
	var speed := vel_air.length()
	if speed < 0.5:
		return Vector3.ZERO
	var sr := omega.length() * RADIUS / speed
	var re := air_density * speed * RADIUS * 2.0 / air_viscosity
	var cd := get_cd(re) * spin_drag_mult(sr, re) * drag_scale * high_launch_drag(launch_vla, sr)
	var cl := get_cl(re, sr) * lift_scale * low_launch_lift(launch_vla, sr, re) * mid_spin_boost(sr)
	var drag := -0.5 * cd * air_density * CROSS_SECTION * vel_air * speed
	var magnus := Vector3.ZERO
	var ol := omega.length()
	if ol > 0.1:
		magnus = 0.5 * cl * air_density * CROSS_SECTION * omega.cross(vel_air) * speed / ol
	return drag + magnus

static func spin_friction_mult(omega: Vector3, impact_spin_rpm: float, speed: float) -> float:
	var eff := maxf(omega.length() / RAD_PER_RPM, impact_spin_rpm)
	var vs := 1.0
	if speed < 20.0:
		vs = lerpf(0.60, 0.87, speed / 20.0)
	elif speed < 35.0:
		vs = lerpf(0.87, 1.0, (speed - 20.0) / 15.0)
	var sm: float
	if eff < 1750.0:
		sm = 1.0 + (eff / 1750.0) * 0.15
	else:
		sm = 2.25 + minf((eff - 1750.0) / 1000.0, 1.0) * 0.25
	return 1.0 + (sm - 1.0) * vs

func friction_force(vel: Vector3, omega: Vector3, n: Vector3, surf: Dictionary, impact_spin_rpm: float) -> Vector3:
	var contact := vel + omega.cross(-n * RADIUS)
	var tang := contact - n * contact.dot(n)
	var sm := spin_friction_mult(omega, impact_spin_rpm, vel.length())
	var tl := tang.length()
	if tl < 0.05:
		var flat := vel - n * vel.dot(n)
		var dir := flat.normalized() if flat.length() > 0.01 else Vector3.ZERO
		return dir * (-float(surf.rolling) * sm * MASS * G)
	var vm := vel.length()
	var base: float = surf.kinetic
	if vm < 15.0:
		var b := clampf(vm / 15.0, 0.0, 1.0)
		base = lerpf(surf.rolling, surf.kinetic, b * b)
	var sdir := tang.normalized() if tl > 0.01 else Vector3.ZERO
	return sdir * (-base * sm * MASS * G)

func ground_forces(vel: Vector3, omega: Vector3, n: Vector3, surf: Dictionary, impact_spin_rpm: float) -> Vector3:
	var grav := Vector3(0, -G * MASS, 0)
	var along := grav - n * grav.dot(n)
	var grass := vel * (-6.0 * PI * RADIUS * float(surf.grass))
	var f := grass + friction_force(vel, omega, n, surf, impact_spin_rpm) + along
	# keep the ball on the surface: remove the component into/out of the ground plane
	return f - n * f.dot(n)

func ground_torque(vel: Vector3, omega: Vector3, n: Vector3, surf: Dictionary, impact_spin_rpm: float) -> Vector3:
	var grass_t := -6.0 * PI * float(surf.grass) * RADIUS * omega
	var ff := friction_force(vel, omega, n, surf, impact_spin_rpm)
	var ft := (-n * RADIUS).cross(ff) if ff.length() > 0.001 else Vector3.ZERO
	return ft + grass_t

# ---------------------------------------------------------------- bounce (BounceCalculator + BounceProfile.Default)
static func cor(speed_n: float) -> float:
	if speed_n > 20.0:
		return 0.25
	if speed_n < 2.0:
		return 0.0
	return 0.45 - 0.01 * speed_n + 0.0002 * speed_n * speed_n

static func _critical_angle(surf: Dictionary, spin_rpm: float, impact_speed: float, in_flight: bool) -> float:
	var boost: float = surf.get("theta_boost", 0.0)
	if not in_flight or boost <= 0.0:
		return surf.critical
	var st := _ss01((spin_rpm - float(surf.sb_spin0)) / (float(surf.sb_spin1) - float(surf.sb_spin0)))
	var vt := _ss01((impact_speed - float(surf.sb_speed0)) / (float(surf.sb_speed1) - float(surf.sb_speed0)))
	return float(surf.critical) + boost * st * vt

## Returns [new_velocity, new_omega, new_state].
func bounce(vel: Vector3, omega: Vector3, n: Vector3, state: int, surf: Dictionary) -> Array:
	var in_flight := state == State.FLIGHT
	var new_state := State.ROLLOUT if in_flight else state
	var vn := n * vel.dot(n)
	var sn := vn.length()
	var vt := vel - vn
	var st := vt.length()
	var on := n * omega.dot(n)
	var ot := omega - on
	var impact_angle := absf(vel.angle_to(n) - PI / 2.0)
	var spin_rpm := omega.length() / RAD_PER_RPM
	var retention: float
	if in_flight:
		retention = 0.55 * clampf(1.0 - spin_rpm / 8000.0, 0.40, 1.0)
	else:
		var bs := vel.length()
		var sr := (omega.length() * RADIUS) / bs if bs > 0.1 else 0.0
		retention = lerpf(0.85, 0.70, sr / 0.20) if sr < 0.20 else 0.70
	var new_t: float
	if in_flight:
		var impact_speed := vel.length()
		var spinback_surface: bool = float(surf.get("theta_boost", 0.0)) > 0.0 or float(surf.spinback) > 1.0
		var crit := _critical_angle(surf, spin_rpm, impact_speed, true)
		var steep := impact_angle >= crit
		var penner_v := 20.0
		if spin_rpm > 4000.0:
			penner_v = lerpf(20.0, 12.0, clampf((spin_rpm - 4000.0) / 4000.0, 0.0, 1.0))
		if steep and (impact_speed >= penner_v or spinback_surface):
			var spinback_term := 2.0 * RADIUS * ot.length() * maxf(float(surf.spinback), 0.0) / 7.0
			new_t = retention * impact_speed * sin(impact_angle - crit) - spinback_term
		else:
			new_t = st * retention
	else:
		new_t = st * retention
	if st < 0.01 and absf(new_t) < 0.01:
		vt = Vector3.ZERO
	elif new_t < 0.0:
		vt = -vt.normalized() * absf(new_t)
	else:
		vt = vt.limit_length(new_t)
	if in_flight:
		var new_ot := absf(new_t) / RADIUS
		if ot.length() < 0.1 or new_ot < 0.01:
			ot = Vector3.ZERO
		elif new_t < 0.0:
			ot = -ot.normalized() * new_ot
		else:
			ot = ot.limit_length(new_ot)
	else:
		if new_t > 0.05 and ot.length() > 0.05:
			var tdir := vt.normalized() if vt.length() > 0.01 else Vector3.RIGHT
			ot = n.cross(tdir).normalized() * ot.length()
		else:
			ot = Vector3.ZERO
	var c: float
	if in_flight:
		var base := cor(sn)
		var vscale := 1.0
		if sn < 12.0:
			vscale = lerpf(0.0, 0.5, sn / 12.0)
		elif sn < 25.0:
			vscale = lerpf(0.5, 1.0, (sn - 12.0) / 13.0)
		var red: float
		if spin_rpm < 1500.0:
			red = (spin_rpm / 1500.0) * 0.30
		else:
			red = (0.30 + minf((spin_rpm - 1500.0) / 1500.0, 1.0) * 0.40) * vscale
		c = base * (1.0 - red)
	else:
		c = 0.0 if sn < 4.0 else cor(sn) * 0.5
	c *= float(surf.get("cor_scale", 1.0))
	return [vn * -c + vt, on + ot, new_state]

# ---------------------------------------------------------------- launch (ShotSetup)
## Launch vectors for a shot aimed along `forward` (unit, horizontal). Positive hla = right of target,
## positive spin axis = fade / slice (curves right). Returns [velocity, omega].
static func launch(speed_mph: float, vla_deg: float, hla_deg: float, total_spin_rpm: float, axis_deg: float, forward: Vector3) -> Array:
	var back := total_spin_rpm * cos(deg_to_rad(axis_deg))
	var side := total_spin_rpm * sin(deg_to_rad(axis_deg))
	var fwd := Vector3(forward.x, 0, forward.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()          # right-hand side when looking along fwd
	var yaw := deg_to_rad(hla_deg)
	var dir := (fwd * cos(yaw) + right * sin(yaw)).normalized()
	var v := (dir * cos(deg_to_rad(vla_deg)) + Vector3.UP * sin(deg_to_rad(vla_deg))) * speed_mph * MPS_PER_MPH
	# backspin axis points to the RIGHT of travel (omega x v = lift, as upstream's +Z for a +X shot);
	# sidespin about -Y curves the ball right
	var axis_right := dir.cross(Vector3.UP).normalized()
	var omega := axis_right * (back * RAD_PER_RPM) + Vector3.DOWN * (side * RAD_PER_RPM)
	return [v, omega]

# ---------------------------------------------------------------- regime calibration (ShotRegimeKey + BallPhysicsProfile)
## Upstream's measured per-regime drag / lift multipliers: [drag, lift] keyed by family-speed-launch-spin bins.
const REGIME_OVERRIDES := {
	"C-S0": [0.70, 1.20], "C-S0-V1-P0": [0.55, 1.15], "C-S0-V4-P3": [0.65, 1.25],
	"I-S1a-V0-P1": [0.94, 1.04], "I-S1a-V2-P1": [0.80, 1.14], "I-S1a-V2-P2": [0.82, 1.13], "I-S1a-V2-P3": [0.82, 1.12],
	"I-S1a-V3-P2": [0.79, 1.14], "I-S1a-V3-P3": [0.94, 1.04], "I-S1a-V1-P2": [0.92, 1.05],
	"I-S1b-V0-P0": [0.97, 1.02], "I-S1b-V2-P2": [0.94, 1.03], "I-S1b-V2-P3": [0.97, 1.01], "I-S1b-V3-P2": [0.88, 1.06],
	"I-S1b-V3-P3": [0.97, 1.02], "I-S1b-V1-P2": [0.98, 1.01], "W-S1a-V3-P3": [0.83, 1.10],
	"I-S3-V2-P3": [1.11, 0.94], "I-S3-V1-P2": [1.04, 0.98], "I-S2-V2-P3": [1.05, 1.0], "I-S2-V2-P4": [1.06, 0.95],
	"I-S2-V1-P2": [1.03, 0.99], "I-S2-V0-P2": [1.06, 0.96], "I-S2-V1-P0": [0.96, 1.03], "I-S2-V1-P1": [0.97, 1.02],
	"D-S3-V1": [1.04, 0.99], "D-S4-V0-P1": [1.03, 0.98], "D-S4-V0-P2": [1.09, 0.94], "D-S4-V1-P0": [0.98, 1.02],
	"D-S4-V1-P1": [1.04, 1.0], "D-S4-V1-P2": [1.04, 1.0], "W-S2-V3-P4": [1.06, 0.97],
}

static func regime_scale(speed_mph: float, vla: float, spin: float) -> Array:
	var fam := "C" if speed_mph < 60.0 else ("D" if speed_mph > 110.0 and vla < 18.0 else ("W" if vla > 30.0 else "I"))
	var sb := "S0" if speed_mph < 60 else ("S1a" if speed_mph < 72 else ("S1b" if speed_mph < 85 else ("S2" if speed_mph < 105 else ("S3" if speed_mph < 120 else "S4"))))
	var lb := "V0" if vla < 10 else ("V1" if vla < 18 else ("V2" if vla < 25 else ("V3" if vla < 33 else "V4")))
	var pb := "P0" if spin < 2500 else ("P1" if spin < 4000 else ("P2" if spin < 5500 else ("P3" if spin < 7500 else "P4")))
	for k in ["%s-%s-%s-%s" % [fam, sb, lb, pb], "%s-%s-%s" % [fam, sb, lb], "%s-%s" % [fam, sb], fam]:
		if REGIME_OVERRIDES.has(k):
			return REGIME_OVERRIDES[k]
	return [1.0, 1.0]

## Set drag / lift for a new shot from its launch numbers (call before TGBallSim.hit for a full shot).
func configure_for_launch(speed_mph: float, vla: float, spin: float) -> void:
	var r := regime_scale(speed_mph, vla, spin)
	drag_scale = 1.01 * float(r[0])
	lift_scale = float(r[1])
