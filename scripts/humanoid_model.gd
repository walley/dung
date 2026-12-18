class_name HumanoidModel
extends RefCounted

## Helpers for glTF humanoid models: repairing broken rigs and working out
## which way the character actually faces.
##
## Several Mixamo-sourced .glb files export their rig in centimetres with a
## 0.01 scale on the armature node. Godot applies that node scale to the
## skeleton but not to the skinned mesh, so the body collapses to ~1% of its
## intended size and the skinning collapses with it.
##
## Scaling every bone rest pose by the same factor and resetting the armature
## node scale puts bones and mesh back into the same space.
##
## The mismatch is detected by comparing the vertical extent of the skeleton
## against the vertical extent of the skinned mesh, both measured in the
## skeleton's own local space. In a healthy rig the two are the same order of
## magnitude; in a broken rig the bones are far larger than the body they
## are supposed to move.

## Detects and repairs every Skeleton3D under `root`.
## Returns the factor that was applied (1.0 when nothing needed fixing).
static func fix(root: Node) -> float:
	var factor := 1.0
	for skeleton in _find_skeletons(root):
		var detected := _detect_scale_factor(skeleton)
		if detected != 1.0:
			_apply(skeleton, detected)
			factor = detected
	return factor

## Compares the skeleton's extent with the mesh's extent in the same local
## space and returns the factor needed to bring them into agreement.
static func _detect_scale_factor(skeleton: Skeleton3D) -> float:
	skeleton.force_update_all_bone_transforms()

	var skeleton_extent := _skeleton_extent(skeleton)
	var mesh_extent := _skinned_mesh_extent(skeleton)
	if skeleton_extent < 0.001 or mesh_extent < 0.001:
		return 1.0

	var ratio := skeleton_extent / mesh_extent
	# A healthy rig has a skeleton roughly the same size as its mesh.
	if ratio < 3.0:
		return 1.0

	# The rig is far too large: shrink the bones to match the body.
	var factor := 1.0 / ratio
	if factor < 0.001 or factor > 0.5:
		return 1.0
	return snappedf(factor, 0.0001)

static func _apply(skeleton: Skeleton3D, factor: float) -> void:
	for i in range(skeleton.get_bone_count()):
		var rest := skeleton.get_bone_rest(i)
		rest.origin = rest.origin * factor
		skeleton.set_bone_rest(i, rest)
	skeleton.reset_bone_poses()

	var parent := skeleton.get_parent()
	if parent is Node3D:
		var node := parent as Node3D
		if node.scale != Vector3.ONE:
			node.scale = Vector3.ONE

## Vertical extent of all bones, measured in the skeleton's local space.
static func _skeleton_extent(skeleton: Skeleton3D) -> float:
	var max_y := -INF
	var min_y := INF
	for i in range(skeleton.get_bone_count()):
		var y := skeleton.get_bone_pose(i).origin.y
		max_y = max(max_y, y)
		min_y = min(min_y, y)
	return max_y - min_y

## Vertical extent of the skinned meshes, measured in the skeleton's local space.
static func _skinned_mesh_extent(skeleton: Skeleton3D) -> float:
	var max_y := -INF
	var min_y := INF
	for mesh in _find_meshes(skeleton):
		var aabb: AABB = mesh.get_aabb()
		max_y = max(max_y, aabb.position.y + aabb.size.y)
		min_y = min(min_y, aabb.position.y)
	return max_y - min_y

## The direction the character visually faces, expressed in the model's own
## local space.
##
## Mixamo exports are not consistent about which way the body points: the
## Soldier faces local -Z while the Xbot faces local +Z. Rather than hard
## coding a yaw per model, the direction is measured from the rig itself.
##
## The measurement uses the foot bones rather than the hips: the Xbot stands
## with its toes directly under its hips, so a hips-to-toe vector has almost
## no horizontal component and cannot tell us anything. The ankle-to-toe
## vector always points the way the feet are pointing.
##
## Returns Vector3.ZERO when the rig does not have the expected bones.
static func facing_direction(root: Node) -> Vector3:
	var skeleton := _find_skeleton(root)
	if skeleton == null:
		return Vector3.ZERO

	skeleton.force_update_all_bone_transforms()

	var head := skeleton.find_bone("mixamorig_Head")
	var left_foot := skeleton.find_bone("mixamorig_LeftFoot")
	var right_foot := skeleton.find_bone("mixamorig_RightFoot")
	var left_toe := skeleton.find_bone("mixamorig_LeftToeBase")
	var right_toe := skeleton.find_bone("mixamorig_RightToeBase")
	if head < 0 or left_foot < 0 or right_foot < 0 or left_toe < 0 or right_toe < 0:
		return Vector3.ZERO

	# The bones are measured in the skeleton's own space and then rotated into
	# the model's space. Doing it in two steps matters: the Soldier's
	# armature carries a 0.01 scale, and the inverse of the skeleton-to-model
	# transform cancels it out.
	var model := root as Node3D
	if model == null:
		return Vector3.ZERO

	var skeleton_to_model: Transform3D = (
		(model.global_transform.affine_inverse() * skeleton.global_transform).affine_inverse()
	)

	var head_model: Vector3 = skeleton_to_model * skeleton.get_bone_global_pose(head).origin

	# The up direction comes from the spine: head above hips.
	var hips := skeleton.find_bone("mixamorig_Hips")
	var hips_model: Vector3 = Vector3.ZERO
	if hips >= 0:
		hips_model = skeleton_to_model * skeleton.get_bone_global_pose(hips).origin
	var up := Vector3.UP
	if hips >= 0:
		up = (head_model - hips_model).normalized()
	if up.length() < 0.5:
		up = Vector3.UP

	# Average the two feet so a slightly turned pose does not skew the result.
	var left_foot_pos: Vector3 = skeleton_to_model * skeleton.get_bone_global_pose(left_foot).origin
	var right_foot_pos: Vector3 = skeleton_to_model * skeleton.get_bone_global_pose(right_foot).origin
	var left_toe_pos: Vector3 = skeleton_to_model * skeleton.get_bone_global_pose(left_toe).origin
	var right_toe_pos: Vector3 = skeleton_to_model * skeleton.get_bone_global_pose(right_toe).origin

	var left_dir := left_toe_pos - left_foot_pos
	var right_dir := right_toe_pos - right_foot_pos
	var forward := (left_dir + right_dir) * 0.5
	if forward.length() < 0.01:
		return Vector3.ZERO

	# Strip the vertical component: the foot bones point slightly down.
	forward = forward - up * forward.dot(up)
	if forward.length() < 0.01:
		return Vector3.ZERO
	return forward.normalized()

## The yaw (around Y) that has to be applied to the model so that it visually
## faces the same way as the body it is attached to.
##
## Godot's look_at points a node's -Z at the target, so a correctly facing
## model has its visual forward along local -Z. The returned angle is added
## to the model's current yaw.
static func facing_correction(root: Node) -> float:
	var forward := facing_direction(root)
	if forward.length() < 0.5:
		return 0.0
	# forward is in model space; the model's -Z is what should point the way
	# the character walks.
	var target_angle := atan2(forward.x, forward.z)
	return target_angle + PI

static func _find_skeletons(node: Node) -> Array:
	var found := []
	if node is Skeleton3D:
		found.append(node)
	for child in node.get_children():
		found.append_array(_find_skeletons(child))
	return found

static func _find_skeletons_typed(node: Node) -> Array:
	return _find_skeletons(node)

static func _find_skeleton(node: Node) -> Skeleton3D:
	for skeleton in _find_skeletons(node):
		return skeleton
	return null

static func _find_meshes(node: Node) -> Array:
	var found := []
	if node is MeshInstance3D:
		found.append(node)
	for child in node.get_children():
		found.append_array(_find_meshes(child))
	return found
