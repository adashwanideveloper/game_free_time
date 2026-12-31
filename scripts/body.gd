## An animated character. The look ("runner", "agent", "hollow"...) picks the model; every look
## shares one skeleton, so they all share one library of animations.
extends Node3D

const CLIPS := preload("res://assets/characters/animations.res")
const Surfaces := preload("res://scripts/surfaces.gd")
const Arms := preload("res://scripts/arms.gd")
const GunRig := preload("res://scripts/gun_rig.gd")

var player: AnimationPlayer
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var current := ""
var rig: GunRig
var weapon := "fists"
var _held: Node3D


func setup(look: String) -> void:
	var model: Node3D = load("res://assets/people/%s.glb" % look).instantiate()
	model.rotation.y = PI  # glTF characters face +Z; the game treats -Z as forward.
	add_child(model)
	Surfaces.dress(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	for part in skeleton.find_children("*", "MeshInstance3D", true, false):
		# Animated limbs leave the rest-pose box, so give culling some room.
		part.extra_cull_margin = 1.0
		part.layers = 3  # real lights only reach layer 2; the city lights itself
		mesh = part
	player = AnimationPlayer.new()
	model.add_child(player)
	player.add_animation_library("", CLIPS)
	play("Idle", 0.0)


## Plays a clip. When duration is given, the clip is stretched to last that long.
func play(clip: String, blend := 0.15, speed := 1.0, duration := 0.0, restart := false) -> void:
	if duration > 0.0:
		speed = player.get_animation(clip).length / duration
	if clip == current and not restart:
		player.speed_scale = speed
		return
	current = clip
	player.speed_scale = speed
	player.play(clip, blend)
	if restart:
		player.seek(0.0, true)


## Where in each clip the blow lands, measured from the path of the weapon.
const IMPACT := {"Sword_Regular_A": 0.52, "Sword_Regular_B": 0.46, "Sword_Regular_C": 0.35, "Sword_Attack": 0.30,
	"Punch_Jab": 0.22, "Punch_Cross": 0.22, "Melee_Hook": 0.54, "OverhandThrow": 0.29}

var _strike := 0.0


## Starts a blow that lands after exactly `strike` seconds. Call swing_at() while it lasts.
func swing(clip: String, strike: float) -> void:
	_strike = strike
	play(clip, 0.1, 1.0, 0.0, true)
	swing_at(0.0)


## The wind-up takes as long as it has to; the blow itself always comes down at full speed.
func swing_at(time: float) -> void:
	if not IMPACT.has(current):
		return
	var length := clip_length(current)
	var rush := 0.14 * length / 1.15
	if time < _strike - rush:
		player.speed_scale = (IMPACT[current] - 0.14) * length / maxf(0.02, _strike - rush)
	else:
		player.speed_scale = 1.15 if time < _strike else 0.9


func clip_length(clip: String) -> float:
	return player.get_animation(clip).length


## Puts a weapon in the hands, by its name in arms.gd.
func carry(id: String) -> void:
	if id == weapon:
		return
	weapon = id
	if _held:
		_held.get_parent().queue_free()
		_held = null
	if rig == null:
		rig = GunRig.new()
		rig.setup(skeleton, CLIPS)
	rig.raised = false
	if GunRig.GUNS.has(id):
		rig.carry(id, prop(id))
		return
	rig.carry("", null)
	if id != "fists":
		_held = Node3D.new()
		var model := prop(id)
		model.position.y = -float(Arms.ALL[id].get("grip", 0.0))
		_held.add_child(model)
		hold(_held)


## A weapon model lit like the hand that holds it.
static func prop(id: String) -> Node3D:
	var node: Node3D = load("res://assets/props/%s.glb" % id).instantiate()
	Surfaces.dress(node, "paint", false, true)
	for part in node.find_children("*", "MeshInstance3D", true, false):
		part.layers = 3
	return node


func bone_position(bone: String) -> Vector3:
	var index := skeleton.find_bone(bone)
	return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin


func attach(bone: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	skeleton.add_child(attachment)
	attachment.bone_name = bone
	return attachment


## Places a held item so its handle (+Y) runs through the closed fist and its edge faces outwards.
func hold(item: Node3D, side := "r") -> void:
	var index := skeleton.get_bone_rest(skeleton.find_bone("index_01_" + side)).origin
	var pinky := skeleton.get_bone_rest(skeleton.find_bone("pinky_01_" + side)).origin
	var up := (index - pinky).normalized()
	var knuckles := (index + pinky) * 0.5
	var out := (knuckles - up * knuckles.dot(up)).normalized()
	item.transform = Transform3D(Basis(out, up, out.cross(up)), knuckles * 0.82 + palm_offset(side))
	attach("hand_" + side).add_child(item)


func palm_offset(side: String) -> Vector3:
	# The palm lies a little below the finger bones (towards the thumb's side of the hand).
	var thumb := skeleton.get_bone_rest(skeleton.find_bone("thumb_01_" + side)).origin
	var index := skeleton.get_bone_rest(skeleton.find_bone("index_01_" + side)).origin
	var pinky := skeleton.get_bone_rest(skeleton.find_bone("pinky_01_" + side)).origin
	var normal := (index - pinky).cross((index + pinky) * 0.5).normalized()
	return normal * signf(normal.dot(thumb)) * 0.028
