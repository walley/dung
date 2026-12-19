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
##
## The skeleton is in armature space (scaled by armature), the mesh is in
## model space. We must account for the armature and model scales to compare
## in the same coordinate space.
static func _detect_scale_factor(skeleton: Skeleton3D) -> float:
	skeleton.force_update_all_bone_transforms()

	var armature := skeleton.get_parent() as Node3D
	if armature == null:
		return 1.0

	var model := armature.get_parent() as Node3D
	if model == null:
		return 1.0

	# Skeleton extent is in armature space (affected by armature.scale)
	var skeleton_extent := _skeleton_extent(skeleton)
	# Mesh extent is in model space (affected by model.scale)
	var mesh_extent := _skinned_mesh_extent(skeleton)

	# Convert both to world space for comparison.
	# Armature scale applies to skeleton, model scale applies to mesh.
	var armature_scale := armature.scale.y
	var model_scale := model.scale.y
	var skeleton_extent_world := skeleton_extent * armature_scale
	var mesh_extent_world := mesh_extent * model_scale

	if skeleton_extent_world < 0.001 or mesh_extent_world < 0.001:
		return 1.0

	var ratio := skeleton_extent_world / mesh_extent_world
	# A healthy rig has a skeleton roughly the same size as its mesh.
	if ratio > 0.33 and ratio < 3.0:
		return 1.0

	# The rig is too large (ratio > 3) or too small (ratio < 0.33):
	# scale bones to match the mesh.
	var factor := 1.0 / ratio
	if factor < 0.001 or factor > 10.0:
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

## The yaw (around Y, in radians) that rotates the model so its toes point
## along the body's forward direction (-Z, matching Godot's look_at).
##
## The rigs disagree on which local axis the character faces, so the toe
## direction is measured from the feet bones instead of assumed. Call this
## with the model at identity rotation; the result is absolute, not a delta.
## Returns 0.0 when the rig does not have the expected bones.
static func facing_yaw(root: Node) -> float:
	var skeleton := _find_skeleton(root)
	if skeleton == null:
		return 0.0
	var model := root as Node3D
	if model == null:
		return 0.0

	skeleton.force_update_all_bone_transforms()
	var left_foot := skeleton.find_bone("mixamorig_LeftFoot")
	var right_foot := skeleton.find_bone("mixamorig_RightFoot")
	var left_toe := skeleton.find_bone("mixamorig_LeftToeBase")
	var right_toe := skeleton.find_bone("mixamorig_RightToeBase")
	if left_foot < 0 or right_foot < 0 or left_toe < 0 or right_toe < 0:
		return 0.0

	# Bone pose origins are in skeleton space; bring them into the model's
	# local space so the measured yaw can be applied to the model directly.
	var to_model := model.global_transform.affine_inverse() * skeleton.global_transform
	var left_foot_pos: Vector3 = to_model * skeleton.get_bone_global_pose(left_foot).origin
	var right_foot_pos: Vector3 = to_model * skeleton.get_bone_global_pose(right_foot).origin
	var left_toe_pos: Vector3 = to_model * skeleton.get_bone_global_pose(left_toe).origin
	var right_toe_pos: Vector3 = to_model * skeleton.get_bone_global_pose(right_toe).origin

	var toe := (left_toe_pos - left_foot_pos) + (right_toe_pos - right_foot_pos)
	toe.y = 0.0
	if toe.length() < 0.0001:
		return 0.0
	toe = toe.normalized()

	var forward := Vector3(0.0, 0.0, -1.0)
	# Signed angle from the toe direction to the body forward around +Y.
	return atan2(toe.cross(forward).y, toe.dot(forward))

static func _find_skeletons(node: Node) -> Array:
	var found := []
	if node is Skeleton3D:
		found.append(node)
	for child in node.get_children():
		found.append_array(_find_skeletons(child))
	return found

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
