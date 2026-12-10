class_name TGPoseSolver2D
extends RefCounted
## Poses any TGCharacter2D from a TGMotion2D pose. Retargeting is by angle: the animation stores global bone
## directions, the character supplies its own bone lengths, so different bodies play identical data.
##
## Constraints that keep the illustration believable (owner's direction: convincing over exact):
## * lead arm and prop (club) follow the data (forward kinematics);
## * trail hand is placed on the club grip by two-bone IK (both hands stay on the club);
## * feet are planted on the data's ankle targets by two-bone IK (no foot sliding beyond the reference's own steps);
## * the torso and pelvis are squashed across by the measured turn ratios (2.5D body turn).

var lead := "l"           # lead side (right-handed golfer: left arm leads)
var grip_offset := 0.06   # trail hand position along the club, fraction of its length
var stats := {}           # last solve: hand_gap_px, foot positions (for tests)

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

static func _dir(deg: float) -> Vector2:
	return Vector2.from_angle(deg_to_rad(deg))

func apply(c: TGCharacter2D, pose: Dictionary, origin := Vector2.ZERO) -> void:
	var A: Dictionary = pose.angles
	var Lr: Dictionary = pose.get("lengths", {})
	var leg := c.leg_length()
	var tt := clampf(float(pose.turn_torso), 0.42, 1.05)
	var tp := clampf(float(pose.turn_pelvis), 0.50, 1.05)
	var hip := origin + Vector2(pose.root) * leg
	# torso / spine (foreshortened when the golfer bends towards the camera)
	var spine_deg: float = A.spine
	var ls := clampf(float(Lr.get("spine", 1.0)), 0.6, 1.05)
	var torso_len := c.bone_length("torso") * ls
	var shoulder_c := hip + _dir(spine_deg) * torso_len
	c.set_bone("hips", hip, deg_to_rad(90.0 + (spine_deg + 90.0) * 0.35), tp)
	c.set_bone("torso", hip, deg_to_rad(spine_deg), tt, ls)
	var rot := deg_to_rad(spine_deg + 90.0)
	var sh_l := shoulder_c + Vector2((c.J("shoulder_l") - c.J("shoulder_c")).x * tt, 0).rotated(rot)
	var sh_r := shoulder_c + Vector2((c.J("shoulder_r") - c.J("shoulder_c")).x * tt, 0).rotated(rot)
	var neck := shoulder_c + Vector2(0, (c.J("neck") - c.J("shoulder_c")).y).rotated(rot)
	c.set_bone("head", neck, deg_to_rad(float(A.neck) * 0.5 + spine_deg * 0.5))
	# arms: both hands are on the club, so both arms are solved to the hands (the tracker loses whichever arm
	# crosses the body; one hand position is reliable). Arms pointing at / away from the camera foreshorten.
	var hands := origin + Vector2(pose.hands) * leg
	var club_deg: float = pose.prop
	var grip := hands + _dir(club_deg) * c.prop_length() * grip_offset
	var mid_x := shoulder_c.x
	_solve_arm(c, "l", sh_l, hands, 0.97, mid_x)
	var hand_r_actual := _solve_arm(c, "r", sh_r, grip, 0.86, mid_x)
	# drawn hand position: end of the trail forearm part as actually laid out (should equal the grip)
	hand_r_actual = c.part_end("forearm_r")
	c.set_prop(hands, deg_to_rad(club_deg))
	var hand_l := hands
	# legs: knee from the data (foreshortened thigh), ankle exactly on the data's planted target
	var prot := deg_to_rad((spine_deg + 90.0) * 0.35)
	var ank := {"l": origin + Vector2(pose.ankle_l) * leg, "r": origin + Vector2(pose.ankle_r) * leg}
	for side in ["l", "r"]:
		var h: Vector2 = hip + Vector2((c.J("hip_" + side) - c.J("hip_c")).x * tp, (c.J("hip_" + side) - c.J("hip_c")).y).rotated(prot)
		var lt := clampf(float(Lr.get("thigh_" + side, 1.0)), 0.4, 1.05)
		var knee := h + _dir(A["thigh_" + side]) * c.bone_length("thigh_" + side) * lt
		var t: Vector2 = ank[side]
		var sl := knee.distance_to(t) / maxf(c.bone_length("shin_" + side), 1.0)
		if sl > 1.06:
			knee = two_bone(h, t, c.bone_length("thigh_" + side) * lt, c.bone_length("shin_" + side) * 1.04, knee)
			sl = knee.distance_to(t) / maxf(c.bone_length("shin_" + side), 1.0)
		c.set_bone("thigh_" + side, h, (knee - h).angle(), 1.0, h.distance_to(knee) / maxf(c.bone_length("thigh_" + side), 1.0))
		c.set_bone("shin_" + side, knee, (t - knee).angle(), 1.0, clampf(sl, 0.4, 1.1))
	stats = {"hand_gap_px": hand_r_actual.distance_to(grip), "ankle_l": ank.l, "ankle_r": ank.r,
		"club_tip": hand_l + _dir(club_deg) * c.prop_length(), "hand_l": hand_l, "grip": grip}
