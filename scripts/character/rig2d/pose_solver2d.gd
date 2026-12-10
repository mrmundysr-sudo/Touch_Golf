class_name TGPoseSolver2D
extends RefCounted
## Poses any TGCharacter2D from a TGMotion2D pose. Retargeting is by angle: the animation stores global bone
## directions, the character supplies its own bone lengths, so different bodies play identical data.
##
## Constraints that keep the illustration believable (owner's direction: convincing over exact):
## * lead arm and prop (club) follow the data (forward kinematics);
## * trail hand is placed on the club grip by two-bone IK (both hands stay on the club);
## * feet are planted on the data's ankle targets by two-bone IK (no foot sliding beyond the reference's own steps);
## * the torso and pelvis are squashed across by the measured turn ratios (2.5D body turn) - or, for a character with
##   three-quarter / side views (touch-character2d/2), switch to the drawn view for the measured yaw (mirrored when
##   turned away from the target);
## * separately drawn hands (v2) sit on the club from the wrist; separately drawn feet stay flat on the ground and the
##   trail foot rolls onto its toe as its ankle rises after impact.

const FRONT_MAX_YAW := 22.0       # |yaw| below this: front view
const THREE_QUARTER_MAX_YAW := 60.0

var lead := "l"           # lead side (right-handed golfer: left arm leads)
var grip_offset := 0.06   # trail hand position along the club, fraction of its length
var stats := {}           # last solve: hand_gap_px, foot positions, views (for tests)

static func view_for_yaw(yaw: float) -> String:
	var a := absf(yaw)
	return "front" if a < FRONT_MAX_YAW else ("three_quarter" if a < THREE_QUARTER_MAX_YAW else "side")

## Pick the drawn view of torso / pelvis / head for the body's yaw. Returns the across-squash each still needs
## (the measured turn ratio while the front view is shown; a drawn turned view already shows the turn).
func _apply_views(c: TGCharacter2D, pose: Dictionary, tt: float, tp: float) -> Vector2:
	var yt := float(pose.get("yaw_torso", 0.0))
	var yp := float(pose.get("yaw_pelvis", yt))
	# the head stays on the ball through the backswing and turns with the body after impact
	var yh := yt * 0.25 if yt < 0.0 else yt
	c.set_view("torso", view_for_yaw(yt), yt < 0.0)
	c.set_view("pelvis", view_for_yaw(yp), yp < 0.0)
	c.set_view("head", view_for_yaw(yh), yh < 0.0)
	# in a turned view the far-side upper arm passes behind the torso (lead arm when facing the target, trail arm when
	# turned away from it)
	var turned: bool = c.current_view.get("torso", "front") != "front"
	var far := ("l" if yt > 0.0 else "r") if turned else ""
	for sd in ["l", "r"]:
		c.set_part_z("upper_arm_" + sd, int(c.base_z.get("torso", 4)) - 1 if sd == far else -1)
	return Vector2(tt if c.current_view.get("torso", "front") == "front" else 1.0,
		tp if c.current_view.get("pelvis", "front") == "front" else 1.0)

## Two-bone IK: returns the joint (elbow / knee) position for a chain root -> target with lengths a, b.
## `hint` picks between the two solutions (the one closer to the hint wins).
static func two_bone(root: Vector2, target: Vector2, a: float, b: float, hint: Vector2) -> Vector2:
	var d := root.distance_to(target)
	d = clampf(d, absf(a - b) + 0.001, a + b - 0.001)
	var dir := (target - root).normalized()
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var h := sqrt(maxf(a * a - x * x, 0.0))
	var base := root + dir * x
	var n := Vector2(-dir.y, dir.x)
	var p1 := base + n * h
	var p2 := base - n * h
	return p1 if p1.distance_squared_to(hint) <= p2.distance_squared_to(hint) else p2

## Arm from the shoulder to a hand target: if the target is closer than the arm's length the arm first
## foreshortens (pointing towards / away from the camera), keeping only a natural elbow bend (`straightness`);
## the elbow bends away from the body's centre line. Returns where the hand ends up.
func _solve_arm(c: TGCharacter2D, side: String, sh: Vector2, target: Vector2, straightness: float, mid_x: float) -> Vector2:
	var ua := c.bone_length("upper_arm_" + side)
	var fa := c.bone_length("forearm_" + side)
	var d := sh.distance_to(target)
	# foreshorten when the target is near; stretch slightly (invisible in a drawing) when it is just out of reach
	var k := clampf(d / ((ua + fa) * straightness), 0.35, 1.2)
	if d > (ua + fa) * k:
		k = minf(d / (ua + fa) * 1.001, 1.2)
	var a := ua * k
	var b := fa * k
	var away := 1.0 if sh.x >= mid_x else -1.0
	var hint := (sh + target) * 0.5 + Vector2(away * (ua + fa), (ua + fa) * 0.6)
	var elbow := two_bone(sh, target, a, b, hint)
	# the forearm always ends exactly on the target (it foreshortens if the two segments cannot fold that short)
	var fl := elbow.distance_to(target) / maxf(fa, 1.0)
	c.set_bone("upper_arm_" + side, sh, (elbow - sh).angle(), 1.0, k)
	c.set_bone("forearm_" + side, elbow, (target - elbow).angle(), 1.0, fl)
	return target

static func _line_dist(p: Vector2, a: Vector2, d: Vector2) -> float:
	return absf((p - a).cross(d))

static func _dir(deg: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(deg))

func apply(c: TGCharacter2D, pose: Dictionary, origin := Vector2.ZERO) -> void:
	var A: Dictionary = pose.angles
	var Lr: Dictionary = pose.get("lengths", {})
	var leg := c.leg_length()
	var tt := clampf(float(pose.turn_torso), 0.42, 1.05)
	var tp := clampf(float(pose.turn_pelvis), 0.50, 1.05)
	var hip := origin + Vector2(pose.root) * leg
	var sq := _apply_views(c, pose, tt, tp)
	# torso / spine (foreshortened when the golfer bends towards the camera)
	var spine_deg: float = A.spine
	var ls := clampf(float(Lr.get("spine", 1.0)), 0.6, 1.05)
	var torso_len := c.bone_length("torso") * ls
	var shoulder_c := hip + _dir(spine_deg) * torso_len
	c.set_bone("hips", hip, deg_to_rad(90.0 + (spine_deg + 90.0) * 0.35), sq.y)
	c.set_bone("torso", hip, deg_to_rad(spine_deg), sq.x, ls)
	var rot := deg_to_rad(spine_deg + 90.0)
	# shoulders: front view narrows them by the measured turn; a drawn turned view says where its shoulders are
	# ("shoulders": [scale of the front offsets, shift in px towards the facing side]), with defaults for any character
	var sk := tt
	var shift := 0.0
	var tv: String = c.current_view.get("torso", "front")
	if tv != "front":
		var sd: Array = c.view_data.get("torso", {}).get(tv, {}).get("shoulders", [0.65 if tv == "three_quarter" else 0.25, 0.0])
		sk = float(sd[0])
		shift = float(sd[1]) * (-1.0 if c.is_mirrored("torso") else 1.0)
	var sh_l := shoulder_c + Vector2((c.J("shoulder_l") - c.J("shoulder_c")).x * sk + shift, 0).rotated(rot)
	var sh_r := shoulder_c + Vector2((c.J("shoulder_r") - c.J("shoulder_c")).x * sk + shift, 0).rotated(rot)
	var neck := shoulder_c + Vector2(0, (c.J("neck") - c.J("shoulder_c")).y).rotated(rot)
	c.set_bone("head", neck, deg_to_rad(float(A.neck) * 0.5 + spine_deg * 0.5))
	# arms: both hands are on the club, so both arms are solved to the hands (the tracker loses whichever arm
	# crosses the body; one hand position is reliable). Arms pointing at / away from the camera foreshorten.
	var hands := origin + Vector2(pose.hands) * leg
	var club_deg: float = pose.prop
	var grip := hands + _dir(club_deg) * c.prop_length() * grip_offset
	var mid_x := shoulder_c.x
	var hand_r_actual := grip
	var hand_on_shaft := 0.0
	if c.separate("hand_l") and c.separate("hand_r"):
		# v2: drawn hands lie ALONG the club (fingers wrapped round the shaft, as in a real grip): the lead hand
		# covers the top of the grip, the trail hand sits just below it; each forearm ends at its hand's wrist end
		var cd := _dir(club_deg)
		var hl := c.bone_length("hand_l")
		var hr := c.bone_length("hand_r")
		var w := {"l": hands - cd * hl * 0.35, "r": hands + cd * hl * 0.55}
		for side in ["l", "r"]:
			_solve_arm(c, side, sh_l if side == "l" else sh_r, w[side], 0.97 if side == "l" else 0.86, mid_x)
			c.set_bone("hand_" + side, w[side], deg_to_rad(club_deg))
		grip = w.r + cd * hr
		hand_r_actual = c.part_end("hand_r")
		hand_on_shaft = maxf(_line_dist(c.part_end("hand_l"), hands, cd), _line_dist(c.part_end("hand_r"), hands, cd))
		hand_on_shaft = maxf(hand_on_shaft, c.part_end("forearm_l").distance_to(w.l))
	else:
		_solve_arm(c, "l", sh_l, hands, 0.97, mid_x)
		_solve_arm(c, "r", sh_r, grip, 0.86, mid_x)
		# drawn hand position: end of the trail forearm part as actually laid out (should equal the grip)
		hand_r_actual = c.part_end("forearm_r")
		for side in ["l", "r"]:
			c.set_bone("hand_" + side, c.part_end("forearm_" + side), 0.0)
	c.set_prop(hands, deg_to_rad(club_deg))
	var hand_l := hands
	# legs: knee from the data (foreshortened thigh), ankle exactly on the data's planted target
	var prot := deg_to_rad((spine_deg + 90.0) * 0.35)
	var foot_roll := {"l": 0.0, "r": 0.0}
	var ank := {"l": origin + Vector2(pose.ankle_l) * leg, "r": origin + Vector2(pose.ankle_r) * leg}
	for side in ["l", "r"]:
		var h: Vector2 = hip + Vector2((c.J("hip_" + side) - c.J("hip_c")).x * tp, (c.J("hip_" + side) - c.J("hip_c")).y).rotated(prot)
		var lt := clampf(float(Lr.get("thigh_" + side, 1.0)), 0.4, 1.05)
		var knee := h + _dir(A["thigh_" + side]) * c.bone_length("thigh_" + side) * lt
		var t: Vector2 = ank[side]
		var sl := knee.distance_to(t) / maxf(c.bone_length("shin_" + side), 1.0)
		if sl > 1.06:
			# the foreshortened thigh cannot reach: lengthen it just enough, then bend the knee to the ankle
			var th := c.bone_length("thigh_" + side)
			var sh := c.bone_length("shin_" + side) * 1.04
			lt = clampf(maxf(lt, (h.distance_to(t) - sh) / maxf(th, 1.0) + 0.01), 0.4, 1.05)
			knee = two_bone(h, t, th * lt, sh, knee)
			sl = knee.distance_to(t) / maxf(c.bone_length("shin_" + side), 1.0)
		c.set_bone("thigh_" + side, h, (knee - h).angle(), 1.0, h.distance_to(knee) / maxf(c.bone_length("thigh_" + side), 1.0))
		# a separately drawn foot hangs at the ankle, so the shin must end exactly there
		c.set_bone("shin_" + side, knee, (t - knee).angle(), 1.0, clampf(sl, 0.4, 1.25 if c.separate("foot_" + side) else 1.1))
		# foot: flat on the ground (its rest direction); the trail foot rolls onto the toe as its ankle rises
		var rest := (c.J("toe_" + side) - c.J("ankle_" + side)).angle()
		var rise := maxf(ank.l.y - t.y, 0.0) if side == "r" else 0.0
		var roll := asin(clampf(rise / maxf(c.bone_length("foot_" + side), 1.0), 0.0, 0.9))
		if absf(cos(rest)) < 0.5:
			# a foot drawn from the front (toe towards the camera): rolling onto the toe lifts the heel towards the
			# viewer, which reads as the shoe getting shorter, with a slight tip towards the target
			c.set_bone("foot_" + side, t, rest - roll * 0.25, 1.0, lerpf(1.0, 0.6, roll / asin(0.9)))
		else:
			c.set_bone("foot_" + side, t, rest + (roll if cos(rest) < 0.0 else -roll))
		foot_roll[side] = rad_to_deg(roll)
	stats = {"hand_gap_px": hand_r_actual.distance_to(grip), "ankle_l": ank.l, "ankle_r": ank.r,
		"club_tip": hand_l + _dir(club_deg) * c.prop_length(), "hand_l": hand_l, "grip": grip,
		"views": c.current_view.duplicate(), "foot_roll": foot_roll, "hand_on_shaft_px": hand_on_shaft}
