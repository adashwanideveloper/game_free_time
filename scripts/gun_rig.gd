## Carries a gun: slung on the back or low in the hand, and raised to wherever `aim` points.
## The legs keep their animation; the spine turns side-on and both arms reach for the gun.
extends SkeletonModifier3D

## Measured from the grip, with the barrel along +Z.
const GUNS := {
	"pistol": {"butt": Vector3(-0.10, -0.03, 0.46), "left": Vector3(0.02, -0.03, 0.01), "muzzle": Vector3(0, 0.07, 0.20), "turn": 0.15, "slung": false},
	"rifle": {"butt": Vector3(0, 0.05, 0.31), "left": Vector3(0, 0.01, 0.34), "muzzle": Vector3(0, 0.06, 0.92), "turn": 0.55, "slung": true},
	"launcher": {"butt": Vector3(0.02, -0.02, 0.26), "left": Vector3(0.0, 0.0, 0.24), "muzzle": Vector3(0, 0.14, 0.62), "turn": 0.45, "slung": true},
}

var id := ""
var shape := {}
var gun: Node3D
var aim := Vector3.FORWARD  ## in the world
var ready_to_fire := 0.0  ## 0 on the back, 1 at the shoulder
var raised := false
var loading := 0.0  ## seconds left of a reload
var _shot := 1.0
var _bones := {}
var _grips := {}


func setup(skeleton: Skeleton3D, clips: AnimationLibrary) -> void:
	skeleton.add_child(self)
	for bone in ["spine_01", "spine_02", "spine_03", "neck_01", "Head"]:
		_bones[bone] = skeleton.find_bone(bone)
	for side in ["l", "r"]:
		for bone in ["clavicle", "upperarm", "lowerarm", "hand"]:
			_bones[bone + "_" + side] = skeleton.find_bone(bone + "_" + side)
	# Closed fingers, borrowed from a pistol grip.
	var clip := clips.get_animation("Pistol_Aim_Neutral")
	for track in clip.get_track_count():
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := str(clip.track_get_path(track).get_concatenated_subnames())
		for finger in ["thumb", "index", "middle", "ring", "pinky"]:
			if bone.begins_with(finger):
				_grips[skeleton.find_bone(bone)] = clip.rotation_track_interpolate(track, 0.0)


## Takes another gun, or none.
func carry(gun_id: String, model: Node3D) -> void:
	if gun:
		gun.queue_free()
	id = gun_id
	gun = model
	shape = GUNS.get(gun_id, {})
	loading = 0.0
	if gun:
		get_skeleton().add_child(gun)


func recoil() -> void:
	_shot = 0.0


func muzzle() -> Vector3:
	return gun.global_transform * (shape["muzzle"] as Vector3)


func _process(delta: float) -> void:
	_shot += delta
	loading = maxf(0.0, loading - delta)
	ready_to_fire = move_toward(ready_to_fire, 1.0 if raised else 0.0, delta * 6.5)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or gun == null:
		return
	var weight := smoothstep(0.0, 1.0, ready_to_fire)
	var chest := skeleton.get_bone_global_pose(_bones["spine_03"])
	# Slung: muzzle up over the left shoulder, outside the cloak.
	var slung := chest * Transform3D(Basis(Vector3(0, 0, 1), 0.62) * Basis(Vector3(1, 0, 0), -PI / 2), Vector3(-0.13, -0.17, -0.235))
	if not shape["slung"]:
		# Low in the right hand.
		var hand := skeleton.get_bone_global_pose(_bones["hand_r"])
		var held := hand.basis.orthonormalized() * Basis(Vector3(-1, 0, 0), Vector3(0, -0.5, 0.866), Vector3(0, 0.866, 0.5)).inverse()
		slung = Transform3D(held, hand.origin + hand.basis.orthonormalized() * Vector3(-0.030, 0.088, 0))
	if weight <= 0.001:
		gun.transform = slung
		return
	var toward := (skeleton.global_transform.basis.inverse() * aim).normalized()
	var yaw := atan2(toward.x, toward.z)
	var pitch := asin(clampf(toward.y, -0.95, 0.95))
	_turn(skeleton, "spine_01", Basis(Vector3.UP, (yaw - float(shape["turn"])) * 0.4 * weight))
	_turn(skeleton, "spine_02", Basis(Vector3.UP, (yaw - float(shape["turn"])) * 0.3 * weight))
	_turn(skeleton, "spine_03", Basis(Vector3.UP, (yaw - float(shape["turn"])) * 0.3 * weight))
	# The head stays on the target, cheek down on the stock.
	var face := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch * 0.8) * Basis(Vector3(0, 0, 1), 0.16)
	var head := skeleton.get_bone_global_pose(_bones["Head"])
	head.basis = head.basis.orthonormalized().slerp(face * skeleton.get_bone_global_rest(_bones["Head"]).basis.orthonormalized(), weight)
	skeleton.set_bone_global_pose(_bones["Head"], head)

	var kick := exp(-_shot * 13.0) * minf(1.0, _shot * 60.0)
	var hold := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch - kick * 0.16)
	var tilt := 0.0
	if loading > 0.0:
		tilt = minf(1.0, loading * 5.0)
		hold = hold * Basis(Vector3.RIGHT, 0.45 * tilt) * Basis(Vector3(0, 0, 1), 0.5 * tilt)
	var shoulder := skeleton.get_bone_global_pose(_bones["upperarm_r"]).origin
	# The butt sits in the pocket of the shoulder; everything else follows from there.
	var butt := shoulder + Basis(Vector3.UP, yaw) * Vector3(0.045, 0.035 - 0.05 * tilt, 0.085 - kick * 0.05)
	var place := Transform3D(hold, butt + hold * (shape["butt"] as Vector3))
	place = slung.interpolate_with(place, weight)
	gun.transform = place

	# The right hand works the lever after a shot, or feeds rounds while reloading.
	var stroke := sin(PI * clampf((_shot - 0.2) / 0.6, 0.0, 1.0)) if id == "rifle" else 0.0
	var grip_at := Vector3(0, -0.006 - stroke * 0.055, -0.012 + stroke * 0.05)
	if loading > 0.0:
		grip_at += Vector3(-0.04, -0.05, 0.12) * absf(sin(loading * 9.0)) * tilt
	var right := Basis(-hold.x, hold * Vector3(0, -0.5, 0.866), hold * Vector3(0, 0.866, 0.5))
	_reach(skeleton, "r", place * grip_at, right, Vector3(-0.72, -0.62, -0.1), weight)
	var fingers := (hold * Vector3(-0.72, 0.12, 0.68)).normalized()
	var palm := (hold.y - fingers * hold.y.dot(fingers)).normalized()
	_reach(skeleton, "l", place * (shape["left"] as Vector3), Basis(palm, fingers, palm.cross(fingers)), Vector3(0.35, -0.93, 0.0), weight)
	for bone in _grips:
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(_grips[bone], weight * 0.92))


func _turn(skeleton: Skeleton3D, bone: String, by: Basis) -> void:
	var pose := skeleton.get_bone_global_pose(_bones[bone])
	pose.basis = by * pose.basis
	skeleton.set_bone_global_pose(_bones[bone], pose)


## Bends one arm so the palm closes on `grip`. In both hands +Y runs to the fingers and the
## elbow bends about +X; the palm faces -X on the right and +X on the left.
func _reach(skeleton: Skeleton3D, side: String, grip: Vector3, hand: Basis, elbow_way: Vector3, weight: float) -> void:
	var palm := hand.x * (-1.0 if side == "r" else 1.0)
	var wrist := grip - hand.y * 0.088 - palm * 0.030
	var upper: int = _bones["upperarm_" + side]
	var lower: int = _bones["lowerarm_" + side]
	var start := skeleton.get_bone_global_pose(upper)
	var fore := skeleton.get_bone_global_pose(lower)
	var end := skeleton.get_bone_global_pose(_bones["hand_" + side])
	var a := start.origin.distance_to(fore.origin)
	var b := fore.origin.distance_to(end.origin)
	var line := wrist - start.origin
	var reach := clampf(line.length(), 0.05, (a + b) * 0.995)
	line = line.normalized()
	wrist = start.origin + line * reach
	var along := (a * a - b * b + reach * reach) / (2.0 * reach)
	var out := (elbow_way - line * elbow_way.dot(line)).normalized()
	var elbow := start.origin + line * along + out * sqrt(maxf(0.0, a * a - along * along))
	var first := (elbow - start.origin).normalized()
	var second := (wrist - elbow).normalized()
	var hinge := first.cross(second).normalized()
	start.basis = start.basis.orthonormalized().slerp(Basis(hinge, first, hinge.cross(first)), weight)
	skeleton.set_bone_global_pose(upper, start)
	fore = skeleton.get_bone_global_pose(lower)
	fore.basis = fore.basis.orthonormalized().slerp(Basis(hinge, second, hinge.cross(second)), weight)
	skeleton.set_bone_global_pose(lower, fore)
	end = skeleton.get_bone_global_pose(_bones["hand_" + side])
	end.basis = end.basis.orthonormalized().slerp(hand.orthonormalized(), weight)
	skeleton.set_bone_global_pose(_bones["hand_" + side], end)
