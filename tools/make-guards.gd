extends SceneTree
## Makes the thin and the heavy guard from the usual one, by moving the body's surface in
## or out. Only needed again when the model or these numbers change.
##   godot --headless --xr-mode off --path quest --script "$PWD/tools/make-guards.gd"

## How far each part of the body moves outwards, in metres.
const GROWS := {
	"thin": {"Hips": -0.014, "Abdomen": -0.022, "Torso": -0.018, "Chest": -0.012, "Shoulder": -0.006, "UpperArm": -0.009, "LowerArm": -0.006, "UpperLeg": -0.017, "LowerLeg": -0.007},
	"heavy": {"Hips": 0.05, "Abdomen": 0.085, "Torso": 0.058, "Chest": 0.026, "Shoulder": 0.014, "UpperArm": 0.016, "LowerArm": 0.009, "UpperLeg": 0.024, "LowerLeg": 0.009, "Neck": 0.01},
}
const BELLY := 0.45  # how much more the front of a heavy one grows


func _initialize() -> void:
	var model: Node3D = load("res://models/guard.glb").instantiate()
	for which: String in GROWS:
		var out := Resource.new()
		_grow(model, GROWS[which], out)
		var file := "res://models/guard_%s.res" % which
		assert(ResourceSaver.save(out, file, ResourceSaver.FLAG_COMPRESS) == OK)
		print(file)
	model.free()
	quit()


static func _spot(p: Vector3) -> Vector3i:
	return Vector3i((p * 200000.0).round())


## Moves every corner outwards by as much as the bones it hangs on say.
static func _grow(model: Node3D, by: Dictionary, out: Resource) -> void:
	var parts := model.find_children("*", "MeshInstance3D")
	var outward := {}  # corners at the same spot have to stay together
	for part: MeshInstance3D in parts:
		for i in part.mesh.get_surface_count():
			var a := part.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for j in points.size():
				var k := _spot(points[j])
				outward[k] = outward.get(k, Vector3.ZERO) + normals[j]
	for part: MeshInstance3D in parts:
		var amount := PackedFloat32Array()  # by bone
		var skeleton: Skeleton3D = part.get_parent()
		for i in part.skin.get_bind_count():
			var bone := String(part.skin.get_bind_name(i))
			if bone == "":
				bone = skeleton.get_bone_name(part.skin.get_bind_bone(i))
			amount.append(by.get(bone.get_slice(".", 0), 0.0) / 100.0)  # the model is a hundred times smaller
		var made := ImporterMesh.new()
		for i in part.mesh.get_surface_count():
			var a := part.mesh.surface_get_arrays(i)
			var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			for j in points.size():
				var far := 0.0
				for k in 4:
					far += weights[j * 4 + k] * amount[bones[j * 4 + k]]
				if far != 0.0:
					var n: Vector3 = (outward[_spot(points[j])] as Vector3).normalized()
					if far > 0.0:
						far *= 1.0 + BELLY * maxf(-n.y, 0.0)
					points[j] += n * far
			a[Mesh.ARRAY_VERTEX] = points
			a[Mesh.ARRAY_TANGENT] = null
			a[Mesh.ARRAY_TEX_UV] = null
			var name_only := StandardMaterial3D.new()  # guard.gd paints it by this name
			name_only.resource_name = part.mesh.surface_get_material(i).resource_name
			made.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, name_only, name_only.resource_name)
		made.generate_lods(60.0, 25.0, [])  # simpler ones for further away
		out.set_meta(String(part.name), made.get_mesh())
