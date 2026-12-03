extends SkeletonModifier3D
## Preserve the original finger tracks while fitting the relaxed shoulder,
## forearm and wrist of each arm to its own contact on the held prop.

var long_gun:=false
var shoulders:=PackedInt32Array()
var elbows:=PackedInt32Array()
var twists:=PackedInt32Array()
var wrists:=PackedInt32Array()

func _ready() -> void:
	var rig:=get_skeleton()
	for side in ["L","R"]:
		shoulders.append(rig.find_bone(side+" UpperArm"))
		elbows.append(rig.find_bone(side+" Forearm"))
		twists.append(rig.find_bone(side+" ForeTwist"))
		wrists.append(rig.find_bone(side+" Hand"))

func _process_modification_with_delta(_delta:float) -> void:
	var rig:=get_skeleton()
	for side in 2:
		var shoulder:=rig.get_bone_global_pose(shoulders[side])
		var elbow:=rig.get_bone_global_pose(elbows[side])
		var twist:=rig.get_bone_global_pose(twists[side])
		var wrist:=rig.get_bone_global_pose(wrists[side])
		var target:=wrist.origin
		if side==0 and not long_gun:
			# Raise the heel of the support hand against the offside of the grip.
			target+=Vector3(.007,.038,-.003)
			# Turn the palm inward around the supporting wrist. This seats the
			# bent fingertips against the other glove instead of above it.
			wrist.basis=Basis(Vector3.UP,deg_to_rad(17.))*Basis(Vector3.BACK,deg_to_rad(-26.))*wrist.basis
		var reach:=target-shoulder.origin
		var upper:=elbow.origin-shoulder.origin
		var lower:=wrist.origin-elbow.origin
		var span:=clampf(reach.length(),absf(upper.length()-lower.length())+.0001,upper.length()+lower.length()-.0001)
		var axis:=reach.normalized()
		var along:=(upper.length_squared()-lower.length_squared()+span*span)/(2.*span)
		var bend:=sqrt(maxf(.0,upper.length_squared()-along*along))
		var outside:=Vector3(-1.,-.51,.05) if side==0 else Vector3(1.,-.63,.10)
		var pole:=upper.slide(axis).normalized().lerp(outside.slide(axis).normalized(),.49 if long_gun else .71).normalized()
		var joint:=shoulder.origin+axis*along+pole*bend
		var to_upper:=Basis(Quaternion(upper.normalized(),(joint-shoulder.origin).normalized()))
		var to_lower:=Basis(Quaternion(lower.normalized(),(target-joint).normalized()))
		shoulder.basis=to_upper*shoulder.basis
		var twist_offset:=twist.origin-elbow.origin
		elbow=Transform3D(to_lower*elbow.basis,joint)
		# The cloth is weighted along a forearm twist chain alongside the main
		# forearm bone. Both chains must follow the same bend.
		twist=Transform3D(to_lower*twist.basis,joint+to_lower*twist_offset)
		wrist.origin=target
		rig.set_bone_global_pose(shoulders[side],shoulder)
		rig.set_bone_global_pose(elbows[side],elbow)
		rig.set_bone_global_pose(twists[side],twist)
		rig.set_bone_global_pose(wrists[side],wrist)
