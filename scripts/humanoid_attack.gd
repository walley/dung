class_name HumanoidAttack
extends RefCounted

## Builds a punch animation for a Mixamo-rigged humanoid.
##
## Neither the Soldier nor the Xbot model ships a punch clip, so the swing is
## generated procedurally: a short low cock of the right arm (fist pulled back
## near the chest), a fast straight extension in front of the body and a
## recovery. Only the right arm is driven; everything else stays at rest.
##
## Bone rotations are authored as *directions* rather than Euler angles.
## Mixamo bones carry arbitrary local orientations that differ between
## exports (the Soldier's spine runs along +Z, the Xbot's along +Y), so a
## hand-written angle table produces a raise on one rig and a punch on the
## other. Instead each bone is rotated so that the limb points at a target
## direction expressed in the rig's own up/right/forward basis, which is
## derived from the skeleton itself and therefore works for any rig.

const DURATION := 0.55
const WINDUP := 0.10
const STRIKE := 0.24
const RECOVER := 0.55

## The bones driven by the punch, in parent-to-child order.
const ARM_BONES := [
	"mixamorig_RightArm",
	"mixamorig_RightForeArm",
]

## Bones that get a smaller supporting rotation.
const SUPPORT_BONES := [
	"mixamorig_Spine2",
	"mixamorig_RightShoulder",
]

## Builds the punch and installs it in the model's AnimationPlayer.
## Returns the animation, or null when the model has no usable rig.
static func install(model_root: Node) -> Animation:
	var skeleton: Skeleton3D = _find_skeleton(model_root)
	var player: AnimationPlayer = _find_animation_player(model_root)
	if skeleton == null or player == null:
		return null

	var anim := _build(skeleton)
	if anim == null:
		return null

	var library_name := ""
	var library: AnimationLibrary = player.get_animation_library(library_name)
	if library == null:
		library = AnimationLibrary.new()
		player.add_animation_library(library_name, library)
	else:
		# The library comes from the imported .glb and is shared by every
		# instance of that resource. Mutating it in place would leak this
		# character's animation into every other instance, so give this
		# character its own copy first.
		library = library.duplicate(true)
		player.remove_animation_library(library_name)
		player.add_animation_library(library_name, library)

	if library.has_animation("Attack"):
		library.remove_animation("Attack")
	library.add_animation("Attack", anim)
	return anim

static func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found:
			return found
	return null

static func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null

static func _build(skeleton: Skeleton3D) -> Animation:
	var rig: _RigInfo = _RigInfo.from_skeleton(skeleton)
	if rig == null:
		return null

	var anim := Animation.new()
	anim.length = DURATION
	anim.loop_mode = Animation.LOOP_NONE

	for bone_name in ARM_BONES + SUPPORT_BONES:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		# Paths are relative to the AnimationPlayer's root node (its parent).
		# Absolute paths would capture the node names that existed when the
		# animation was built and break as soon as the scene is instanced under
		# a different name.
		var node_path := NodePath("%s:%s" % [rig.skeleton_relative_path, bone_name])
		anim.track_set_path(track, node_path)
		anim.track_set_interpolation_type(track, Animation.INTERPOLATION_CUBIC)

		var rest := skeleton.get_bone_rest(bone)
		for phase in ["rest", "windup", "strike"]:
			var basis := rest.basis
			var swing: Basis = rig.bone_swing(skeleton, bone_name, rest, phase)
			if swing != Basis.IDENTITY:
				basis = basis * swing
			var time := 0.0
			match phase:
				"windup":
					time = WINDUP
				"strike":
					time = STRIKE
			anim.rotation_track_insert_key(track, time, basis)

		# Return to rest at the end of the animation.
		anim.rotation_track_insert_key(track, RECOVER, rest.basis)

	return anim


## Captures a model's axis conventions and computes bone rotations for the
## punch poses.
class _RigInfo:
	extends RefCounted

	var skeleton_relative_path := ""
	var up := Vector3.UP
	var right := Vector3.RIGHT
	## Direction the character faces, expressed in the skeleton's local space.
	var forward := Vector3.FORWARD

	static func from_skeleton(skeleton: Skeleton3D) -> _RigInfo:
		var info := _RigInfo.new()
		info.skeleton_relative_path = _relative_skeleton_path(skeleton)

		var hips := skeleton.find_bone("mixamorig_Hips")
		var head := skeleton.find_bone("mixamorig_Head")
		if hips < 0 or head < 0:
			return null

		skeleton.force_update_all_bone_transforms()
		var hips_pos := skeleton.get_bone_global_pose(hips).origin
		var head_pos := skeleton.get_bone_global_pose(head).origin
		info.up = (head_pos - hips_pos).normalized()
		if info.up.length() < 0.5:
			return null

		var lshoulder := skeleton.find_bone("mixamorig_LeftShoulder")
		var rshoulder := skeleton.find_bone("mixamorig_RightShoulder")
		if lshoulder >= 0 and rshoulder >= 0:
			var lpos := skeleton.get_bone_global_pose(lshoulder).origin
			var rpos := skeleton.get_bone_global_pose(rshoulder).origin
			info.right = (lpos - rpos).normalized()

		# The character's facing direction is much easier to trust than an
		# anatomical guess: Godot's look_at points the body's -Z at the
		# target, so the facing vector is simply -Z of the body transform.
		var body := _find_body(skeleton)
		if body != null:
			var facing_world := -body.global_transform.basis.z
			info.forward = (skeleton.global_transform.basis.inverse() * facing_world).normalized()
		if info.forward.length() < 0.5:
			info.forward = info.up.cross(info.right).normalized()
		if info.forward.length() < 0.5:
			info.forward = Vector3.FORWARD
		return info

	## Finds the CharacterBody3D that owns the skeleton.
	static func _find_body(node: Node) -> Node3D:
		var current := node
		while current != null:
			if current is CharacterBody3D:
				return current as CharacterBody3D
			current = current.get_parent()
		return null

	## Computes the extra rotation applied to a bone for a given punch phase.
	##
	## `rest` is the bone's rest transform; the returned basis is meant to be
	## multiplied onto it.
	func bone_swing(skeleton: Skeleton3D, bone_name: String, rest: Transform3D, phase: String) -> Basis:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			return Basis.IDENTITY
		var parent := skeleton.get_bone_parent(bone)
		if parent < 0:
			return Basis.IDENTITY

		var direction := _target_direction(bone_name, phase)
		if direction == Vector3.ZERO:
			return Basis.IDENTITY

		# The direction the limb currently points in.
		var child := _first_child_bone(skeleton, bone)
		if child < 0:
			return Basis.IDENTITY
		skeleton.force_update_all_bone_transforms()
		var bone_pos := skeleton.get_bone_global_pose(bone).origin
		var child_pos := skeleton.get_bone_global_pose(child).origin
		var current := (child_pos - bone_pos).normalized()
		if current.length() < 0.5:
			return Basis.IDENTITY

		var desired := _mix(current, direction, phase)
		if desired.length() < 0.5:
			return Basis.IDENTITY

		# Rotation taking `current` onto `desired`, expressed in the parent's
		# space so it can be applied to the bone's rest transform.
		var axis := current.cross(desired)
		var angle := current.angle_to(desired)
		if axis.length() < 0.0001 or angle < 0.001:
			return Basis.IDENTITY
		var q := Basis(axis.normalized(), angle)

		var parent_basis := skeleton.get_bone_global_pose(parent).basis
		var local := parent_basis.inverse() * q * parent_basis
		return local

	## Direction the limb should point for a phase, in rig space.
	func _target_direction(bone_name: String, phase: String) -> Vector3:
		match phase:
			"windup":
				# Cock the arm back low, forearm bent with the fist near the waist -
				# a low wind-up, not a high raise.
				if bone_name == "mixamorig_RightArm":
					return (forward * -0.45 + up * -0.05 + right * 0.1).normalized()
				if bone_name == "mixamorig_RightForeArm":
					return (forward * 0.55 + up * -0.1 + right * 0.15).normalized()
				if bone_name == "mixamorig_RightShoulder":
					return (forward * -0.2 + up * -0.05).normalized()
				if bone_name == "mixamorig_Spine2":
					return (right * 0.25 - forward * 0.05).normalized()
			"strike":
				# Drive the fist straight out in front of the body, below shoulder
				# height - chest/stomach level, not a high jab.
				if bone_name == "mixamorig_RightArm":
					return (forward * 0.93 + up * -0.3).normalized()
				if bone_name == "mixamorig_RightForeArm":
					return (forward * 0.94 + up * -0.32).normalized()
				if bone_name == "mixamorig_RightShoulder":
					return (forward * 0.25 + up * -0.1).normalized()
				if bone_name == "mixamorig_Spine2":
					return (-right * 0.3 + forward * 0.08 + up * -0.1).normalized()
		return Vector3.ZERO

	## Blends the current direction with the target, so the wind-up only
	## partially rotates the limb and the strike completes the movement.
	func _mix(current: Vector3, target: Vector3, phase: String) -> Vector3:
		var amount := 0.0
		match phase:
			"windup":
				amount = 0.55
			"strike":
				amount = 1.0
		if amount <= 0.0:
			return current
		return current.slerp(target, amount).normalized()

	func _first_child_bone(skeleton: Skeleton3D, bone: int) -> int:
		for i in range(skeleton.get_bone_count()):
			if skeleton.get_bone_parent(i) == bone:
				return i
		return -1

	## Path of the skeleton relative to the AnimationPlayer's root node.
	##
	## AnimationPlayer.root_node is a NodePath relative to the player itself
	## (usually "..", meaning the player's parent). Track paths are resolved
	## against that node, so the skeleton path has to be expressed relative to
	## it as well - an absolute path would bake in whatever names the scene
	## happened to have when the animation was generated.
	static func _relative_skeleton_path(skeleton: Skeleton3D) -> String:
		var player := _find_animation_player(skeleton)
		if player == null:
			return str(skeleton.get_path())

		var root_path := player.root_node
		if root_path.is_empty():
			root_path = NodePath("..")
		var root := player.get_node_or_null(root_path)
		if root == null:
			root = player.get_parent()
		if root == null:
			return str(player.get_path_to(skeleton))
		return str(root.get_path_to(skeleton))

	static func _find_animation_player(node: Node) -> AnimationPlayer:
		if node is AnimationPlayer:
			return node
		for child in node.get_children():
			var found := _find_animation_player(child)
			if found:
				return found
		return null
