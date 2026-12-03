extends Node3D

const SAMARA := preload("res://relay/assets/samara.glb")
const CABIN := preload("res://relay/assets/samara_cabin.glb")
const GRAIN := preload("res://relay/assets/samara_cabin_grain.png")
const MIRROR_GLASS := preload("res://relay/samara_mirrors.gdshader")
const Car := preload("res://world/winter_car.gd")
var car: Car
var skeleton: Skeleton3D
var arms: MeshInstance3D
var poses: Dictionary
var values: PackedFloat32Array
var eye_idx: int
var side := -1.
var opening := 0.
var shift_clock := 1.
var last_gear := 1
var gear_from := Vector2.ZERO
var gear_to := Vector2.ZERO
var lever_position := Vector2.ZERO
var visual_steer := 0.
var door_angles := Vector3.ZERO
var gauge_readings := Vector2.ZERO
var tach_pointer: Node3D
var speed_pointer: Node3D
var dial_face: StandardMaterial3D
var dial_bounce: SpotLight3D
var cluster_power := -1
var mirror_view: SubViewport
var rear_observer: Camera3D
var mirror_wait := 0.
var driver_clothing: Array[Node3D] = []
var wheels: Array
var passenger_door := 0.
var driver_door := 0.
var trunk := 0.

func attach(vehicle: Car) -> void:
	car=vehicle
	car.add_child(self)
	position.y=-.495
	car.get_node("Visual").hide()
	car.cockpit.hide()
	wheels=[car.front_left_wheel,car.front_right_wheel,car.rear_left_wheel,car.rear_right_wheel]
	for wheel in wheels:
		wheel.wheel_node.hide()
	var samara:=SAMARA.instantiate()
	add_child(samara)
	skeleton=samara.find_children("*","Skeleton3D",true,false)[0]
	arms=samara.find_child("DriverArms",true,false)
	arms.hide()
	var gloves := _fabric(1,Color("#242a2c"),Color("#706759"),true)
	# The continuous fitted jacket replaces the original short uniform sleeves,
	# which otherwise intersect the gloves when the wrists flex.
	var removed:=StandardMaterial3D.new()
	removed.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	removed.alpha_scissor_threshold=.5
	removed.albedo_color=Color(0,0,0,0)
	for surface in arms.mesh.get_surface_count():
		var original := arms.mesh.surface_get_material(surface)
		arms.set_surface_override_material(surface,gloves if original.resource_name=="v_hands_us" else removed)
	var dash_finish := _trim(Color("#383a3b"),.31)
	var rim_finish := _trim(Color("#2e3031"),.83)
	var body:=samara.find_child("SamaraBody",true,false) as MeshInstance3D
	# Reserve a close vehicle layer so the rear camera cannot sample its own viewport.
	body.layers = 2
	for i in body.mesh.get_surface_count():
		var mat:=body.mesh.surface_get_material(i) as StandardMaterial3D
		if mat.resource_name in ["samara_04","samara_09"]:
			var enamel:=ShaderMaterial.new()
			enamel.shader=preload("res://visual_lab/vaz_finish.gdshader")
			enamel.set_shader_parameter("moving_body",true)
			enamel.set_shader_parameter("grit",preload("res://world/winter_surface_channels.png"))
			enamel.set_shader_parameter("base_tint",Color("#a3a29b") if mat.resource_name=="samara_04" else Color("#30302e"))
			body.set_surface_override_material(i,enamel)
		if mat.resource_name in ["samara_10","samara_11"]:
			var plate:=ShaderMaterial.new()
			plate.shader=preload("res://relay/samara_plate.gdshader")
			plate.set_shader_parameter("plate_print",preload("res://relay/assets/samara_registration.png"))
			body.set_surface_override_material(i,plate)
		if mat.resource_name == "samara_00":
			body.set_surface_override_material(i, dash_finish)
		if mat.resource_name == "samara_05":
			body.set_surface_override_material(i, rim_finish)
		if mat.resource_name == "samara_17":
			# This native slot consists only of the old headliner and two torn visors.
			# Their replacement shares the same window and door seal positions.
			body.set_surface_override_material(i,removed)
		if mat.resource_name == "samara_02":
			var glass:=ShaderMaterial.new()
			glass.shader=preload("res://relay/samara_glazing.gdshader")
			glass.set_shader_parameter(&"deposits",preload("res://fiction/materials/winter_concrete_surface.png"))
			glass.set_shader_parameter(&"grain_map",GRAIN)
			glass.set_shader_parameter(&"rim_crystals",preload("res://relay/assets/samara_windscreen_frost.png"))
			body.set_surface_override_material(i, glass)
		if mat.resource_name in ["samara_01","samara_instruments","samara_needles"]:
			var inside:=mat.duplicate() as StandardMaterial3D
			if mat.resource_name=="samara_01":
				if DisplayServer.get_name() != "headless":
					body.set_surface_override_material(i, _make_mirrors())
					continue
				inside.albedo_color=Color("#778591")
				inside.metallic=.75
				inside.roughness=.21
			else:
				inside.emission_energy_multiplier=.17
				inside.albedo_color=Color("#b2bcba")
			body.set_surface_override_material(i,inside)
	var cabin := CABIN.instantiate()
	add_child(cabin)
	var coat:=_fabric(2,Color("#4f5956"),Color("#87938a"))
	coat.set_shader_parameter(&"jacket_panel",true)
	coat.set_shader_parameter(&"jacket_cloth",preload("res://relay/assets/relay_jacket_color.webp"))
	var molded:Dictionary={
		"Grained graphite ABS":dash_finish, "Worn mould lip":_trim(Color("#51504a"),.69),
		"Air register vanes":_trim(Color("#353633"),.29), "Used rubber buttons":rim_finish,
		"Wheel stitched leather":_fabric(1,Color("#2f302c"),Color("#61594c")),
		"Headliner felt":_fabric(0,Color("#676765"),Color("#99988f")),
		"Headliner hem":_fabric(0,Color("#5b5c59"),Color("#84857d")),
		"Quilted glove pads":_fabric(1,Color("#303538"),Color("#817664"),true),
		"Black stretch gusset":_fabric(3,Color("#2b2e2a"),Color("#52554c")),
		"Worn goatskin piping":_fabric(1,Color("#696758"),Color("#a6977f"),true),
		"Oiled olive cotton twill":coat,
		"Ribbed wool cuff":_fabric(3,Color("#454f4c"),Color("#7c877d")),
		"Weathered seam binding":_fabric(2,Color("#636459"),Color("#8d8a78"))}
	for detail:MeshInstance3D in cabin.find_children("*","MeshInstance3D",true,false):
		for i in detail.mesh.get_surface_count():
			var source:=detail.mesh.surface_get_material(i)
			if source and molded.has(source.resource_name):
				detail.set_surface_override_material(i,molded[source.resource_name])
	_fit_to_bone(cabin, "LeatherHorn", "steering_wheel")
	for hand in ["Left","Right"]:
		driver_clothing.append(_fit_sleeve(cabin, hand))
		driver_clothing.append(_fit_to_bone(cabin, "GlovePads"+hand, "grip_"+hand))
		driver_clothing.append(_fit_to_bone(cabin, "GloveGauntlet"+hand, "cuff_"+hand))
		for finger in ["Thumb","Index","Middle","Ring","Pinky"]:
			driver_clothing.append(_fit_to_bone(cabin, "Glove"+hand+finger, hand+"_"+finger+"0"))
	for garment in driver_clothing:
		garment.hide()
	tach_pointer = cabin.find_child("NeedleRpm", true, false)
	speed_pointer = cabin.find_child("NeedleKmh", true, false)
	var cluster := cabin.find_child("BacklitCluster", true, false) as MeshInstance3D
	dial_face = cluster.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	cluster.set_surface_override_material(0, dial_face)
	# Only the small area behind the wheel receives the light of the powered dials.
	dial_bounce=SpotLight3D.new()
	add_child(dial_bounce)
	dial_bounce.position=Vector3(-.299,.901,-.589)
	dial_bounce.rotation.y=PI
	dial_bounce.light_color=Color("#b2cbab")
	dial_bounce.light_specular=.075
	dial_bounce.light_volumetric_fog_energy=0.
	dial_bounce.light_energy=0.
	dial_bounce.light_size=.089
	dial_bounce.spot_range=.53
	dial_bounce.spot_angle=68.
	dial_bounce.shadow_enabled=true
	eye_idx=skeleton.find_bone("eyes")
	poses=JSON.parse_string(FileAccess.get_file_as_string("res://relay/assets/cockpit_poses.json"))
	values=FileAccess.get_file_as_bytes("res://relay/assets/cockpit_poses.bin").to_float32_array()
	for clip: Dictionary in poses.values():
		var ids:=PackedInt32Array()
		for bone: String in clip.bones:
			ids.append(skeleton.find_bone(bone))
		clip.indices=ids
	gear_to=_gear(car.current_gear)
	gear_from=gear_to
	lever_position=gear_to

func _fit_to_bone(cabin: Node, mesh_name: String, bone_name: String) -> Node3D:
	var mount := BoneAttachment3D.new()
	skeleton.add_child(mount)
	mount.bone_name = bone_name
	var piece := cabin.find_child(mesh_name, true, false) as Node3D
	piece.reparent(mount, false)
	piece.transform = Transform3D.IDENTITY
	return piece

func _fit_sleeve(cabin: Node, hand: String) -> MeshInstance3D:
	var sleeve:=cabin.find_child("WinterCuff"+hand,true,false) as MeshInstance3D
	var source:=sleeve.mesh
	var garment:=ArrayMesh.new()
	var binding:=Skin.new()
	var points:=PackedVector3Array()
	for joint in ["cuff_","elbow_","shoulder_"]:
		var bone:=skeleton.find_bone(joint+hand)
		var rest:=skeleton.get_bone_global_rest(bone)
		binding.add_bind(bone,rest.affine_inverse())
		points.append(rest.origin)
	var forearm:=(points[1]-points[0]).normalized()
	var upper_arm:=(points[2]-points[1]).normalized()
	for slot in source.get_surface_count():
		var arrays:=source.surface_get_arrays(slot)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var joints:=PackedInt32Array()
		var weights:=PackedFloat32Array()
		for k in vertices.size():
			vertices[k]+=points[0]
			var elbow_distance:=(vertices[k]-points[1]).dot((forearm+upper_arm).normalized())
			var elbow_weight:=smoothstep(-.19,.025,elbow_distance)
			var shoulder_weight:=smoothstep(.01,.29,elbow_distance)
			joints.append_array(PackedInt32Array([0,1,2,0]))
			weights.append_array(PackedFloat32Array([1.-elbow_weight,elbow_weight*(1.-shoulder_weight),
					elbow_weight*shoulder_weight,0.]))
		arrays[Mesh.ARRAY_VERTEX]=vertices
		arrays[Mesh.ARRAY_BONES]=joints
		arrays[Mesh.ARRAY_WEIGHTS]=weights
		garment.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var fabric:=sleeve.get_surface_override_material(slot)
		garment.surface_set_material(slot,fabric if fabric else source.surface_get_material(slot))
	sleeve.reparent(skeleton,false)
	sleeve.transform=Transform3D.IDENTITY
	sleeve.mesh=garment
	sleeve.skin=binding
	sleeve.skeleton=NodePath("..")
	return sleeve

func _trim(tint:Color, handled:float) -> ShaderMaterial:
	var material:=ShaderMaterial.new()
	material.shader=preload("res://relay/samara_trim.gdshader")
	material.set_shader_parameter(&"grain_map",GRAIN)
	material.set_shader_parameter(&"dust_map",preload("res://fiction/materials/winter_concrete_surface.png"))
	material.set_shader_parameter(&"tint",tint)
	material.set_shader_parameter(&"handled",handled)
	return material

func _fabric(weave:int,dye:Color,worn_fiber:Color,glove_leather:=false) -> ShaderMaterial:
	var fabric:=ShaderMaterial.new()
	fabric.shader=preload("res://relay/samara_fabric.gdshader")
	fabric.set_shader_parameter(&"finish_map",GRAIN)
	fabric.set_shader_parameter(&"stain_map",preload("res://fiction/materials/winter_concrete_surface.png"))
	fabric.set_shader_parameter(&"hide_and_canvas",preload("res://relay/assets/samara_driver_wardrobe.png"))
	fabric.set_shader_parameter(&"weave",weave)
	fabric.set_shader_parameter(&"glove_leather",glove_leather)
	fabric.set_shader_parameter(&"dye",dye)
	fabric.set_shader_parameter(&"worn_fiber",worn_fiber)
	return fabric

func _make_mirrors() -> ShaderMaterial:
	mirror_view = SubViewport.new()
	mirror_view.name = "RearView"
	mirror_view.size = Vector2i(320, 112)
	mirror_view.world_3d = get_world_3d()
	mirror_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	mirror_view.positional_shadow_atlas_size = 0
	add_child(mirror_view)
	rear_observer = Camera3D.new()
	rear_observer.keep_aspect = Camera3D.KEEP_WIDTH
	rear_observer.fov = 90.
	rear_observer.far = 105.
	rear_observer.set_cull_mask_value(2, false)
	mirror_view.add_child(rear_observer)
	var silver := ShaderMaterial.new()
	silver.shader = MIRROR_GLASS
	silver.set_shader_parameter("rear_view", mirror_view.get_texture())
	return silver

func _refresh_mirrors(dt: float, seated: bool) -> void:
	if not mirror_view:
		return
	if not seated:
		mirror_wait = 0.
		return
	mirror_wait -= dt
	if mirror_wait > 0.:
		return
	mirror_wait = .17
	rear_observer.global_transform = Transform3D(global_basis.orthonormalized() *
			Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -.06), to_global(Vector3(0., 1.27, 1.75)))
	mirror_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _frame(clip: Dictionary,frame: int,i: int) -> Transform3D:
	var k: int=int(clip.offset)+(frame*clip.indices.size()+i)*7
	var q:=Quaternion(values[k+3],values[k+4],values[k+5],values[k+6]).normalized()
	return Transform3D(Basis(q),Vector3(values[k],values[k+1],values[k+2]))

func _sample(clip: Dictionary,t: float,i: int) -> Transform3D:
	var f:=clampf(t,0.,1.)*(int(clip.frames)-1)
	var a:=floori(f)
	if f-a<.00001 or a==int(clip.frames)-1:
		return _frame(clip,a,i)
	return _frame(clip,a,i).interpolate_with(_frame(clip,a+1,i),f-a)

func _pose(a: String,b: String,between: float,t: float=0.,second_a: String="",second_b: String="",reach:=0.,hand: String="") -> void:
	var ca: Dictionary=poses[a]
	var cb: Dictionary=poses[b]
	for i in ca.indices.size():
		if not hand.is_empty() and not (ca.bones[i] as String).contains(hand):
			continue
		var idx: int=ca.indices[i]
		var v:=_sample(ca,t,i).interpolate_with(_sample(cb,t,i),between)
		if second_a:
			var shifted:=_sample(poses[second_a],0.,i).interpolate_with(_sample(poses[second_b],0.,i),between)
			v=v.interpolate_with(shifted,reach)
		skeleton.set_bone_pose_position(idx,skeleton.get_bone_rest(idx).origin+v.origin)
		skeleton.set_bone_pose_rotation(idx,v.basis.get_rotation_quaternion())

func _grip_pose(turn: float, low: int, high: int, reach: float, hand: String) -> void:
	var a := floori(turn)
	var b := mini(a+1, 14)
	_pose("right_hand_travel"+str(low+a),"right_hand_travel"+str(low+b),turn-a,0.,
		"right_hand_travel"+str(high+a),"right_hand_travel"+str(high+b),reach,hand)

func _rotate(id: String,axis: Vector3,angle: float) -> void:
	skeleton.set_bone_pose_rotation(skeleton.find_bone(id),Quaternion(axis,angle))

func _gear(number: int) -> Vector2:
	var gates: Array[Vector2]=[Vector2(-.99,.82),Vector2(-.69,.84),Vector2(-.69,-.84),
		Vector2(0.,.84),Vector2(0.,-.84),Vector2(.69,.84)]
	return gates[clampi(number,0,5)]

func pose_vehicle(dt: float,seat_phase: float,seat_side: float,start_door: float) -> void:
	var visible_hands:=car.occupied or seat_phase>=0.
	_refresh_mirrors(dt, visible_hands)
	arms.visible=visible_hands
	for garment in driver_clothing:
		garment.visible = visible_hands
	for i in wheels.size():
		var w=wheels[i]
		var suffix: String=["fl","fr","rl","rr"][i]
		var hub:=skeleton.find_bone("hub_"+suffix)
		var pivot:=skeleton.get_bone_rest(hub).origin
		pivot.y=to_local(w.wheel_node.global_position).y
		skeleton.set_bone_pose_position(hub,pivot)
		_rotate("hub_"+suffix,Vector3.UP,w.rotation.y)
		_rotate("tire_"+suffix,Vector3.RIGHT,w.wheel_node.rotation.x)
	if seat_phase>=0.:
		var inward:=lerpf(start_door,1.,clampf((seat_phase-.16)/.25,0.,1.))
		var outward:=1.-clampf((seat_phase-.69)/.21,0.,1.)
		opening=smoothstep(0.,1.,minf(inward,outward))
		var prefix:="enter_left" if seat_side<0. else "enter_right"
		var k:=opening*4.
		_pose(prefix+str(floori(k)),prefix+str(mini(ceili(k),4)),fmod(k,1.),seat_phase)
		if seat_side<0.:
			driver_door=opening
		else:
			passenger_door=opening
	elif visible_hands:
		var steer:=clampf((car.front_left_wheel.rotation.y+car.front_right_wheel.rotation.y)*.5/car.max_steering_angle,-1.,1.)
		visual_steer=lerpf(visual_steer,steer,1.-exp(-dt*12.))
		var k:=(-visual_steer+1.)*7.
		var a:=floori(k)
		var b:=mini(a+1,14)
		_pose("turning"+str(a),"turning"+str(b),k-a)
		var selected:=car.requested_gear if car.is_shifting else car.current_gear
		if selected!=last_gear:
			gear_from=lever_position
			gear_to=_gear(selected)
			shift_clock=0.
			last_gear=selected
		shift_clock=minf(1.,shift_clock+dt/.64)
		var reach:=smoothstep(.02,.33,shift_clock)*(1.-smoothstep(.68,.98,shift_clock))
		var step:=reach*3.
		var low:=floori(step)*15
		var high:=mini(3,ceili(step))*15
		# Use opposite samples of the original grasp arc for a relaxed ten-and-two
		# hand position. Both sides converge to the authored poses at full lock.
		var grip_raise := 1.46 * (1.-absf(visual_steer))
		_grip_pose(k+grip_raise,low,high,fmod(step,1.),"Left")
		_grip_pose(k-grip_raise,low,high,fmod(step,1.),"Right")
		var lever:=Vector2(lerpf(gear_from.x,gear_to.x,smoothstep(.44,.59,shift_clock)),
			lerpf(gear_from.y,0.,smoothstep(.33,.51,shift_clock)) if shift_clock<.51 else gear_to.y*smoothstep(.51,.67,shift_clock))
		lever_position=lever
		skeleton.set_bone_pose_rotation(skeleton.find_bone("gear_lever"),Quaternion.from_euler(Vector3(-lever.y,0,lever.x)*deg_to_rad(12.)))
		var hand:=skeleton.find_bone("grip_Right")
		skeleton.set_bone_pose_position(hand,skeleton.get_bone_pose_position(hand)+Vector3(lever.x,0,-lever.y)*.025*reach)
		skeleton.set_bone_pose_position(eye_idx,skeleton.get_bone_rest(eye_idx).origin)
		_rotate("eyes",Vector3.RIGHT,deg_to_rad(-10.))
	var door_targets:=Vector3(driver_door,passenger_door,trunk)
	door_angles=door_targets if seat_phase>=0. else door_angles.lerp(door_targets,1.-exp(-dt*7.))
	_rotate("panel_fl",Vector3.UP,deg_to_rad(-62.)*door_angles.x)
	_rotate("panel_fr",Vector3.UP,deg_to_rad(62.)*door_angles.y)
	_rotate("panel_trunk",Vector3.RIGHT,deg_to_rad(-57.)*door_angles.z)
	gauge_readings=gauge_readings.lerp(Vector2(car.motor_rpm,car.speed_kmh),1.-exp(-dt*10.))
	var face_tilt := Basis(Vector3.RIGHT, -atan(.18))
	tach_pointer.basis = face_tilt * Basis(Vector3.BACK, deg_to_rad(132.-264.*clampf(gauge_readings.x/8000.,0.,1.)))
	speed_pointer.basis = face_tilt * Basis(Vector3.BACK, deg_to_rad(132.-264.*clampf(gauge_readings.y/200.,0.,1.)))
	var power := int(car.headlight_mode > 0) + int(car.occupied)
	if power != cluster_power:
		cluster_power = power
		dial_face.emission_energy_multiplier = [0., .45, .90][power]
		dial_bounce.light_energy=dial_face.emission_energy_multiplier*.016
		dial_bounce.visible=power>0

func eyes() -> Transform3D:
	var v:=skeleton.global_transform*skeleton.get_bone_global_pose(eye_idx)
	v.origin += global_basis * Vector3(.105,.203,-.164)
	v.basis = v.basis * Basis(Vector3.RIGHT, deg_to_rad(11.25))
	return v.orthonormalized()
