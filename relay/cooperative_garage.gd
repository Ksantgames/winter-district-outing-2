extends "res://relay/interior_fixtures.gd"
## The connected home bays. Dimensions are in metres relative to the dispatch garage floor.

const WOOD := preload("res://fiction/materials/worn_planks.jpg")
const WEAVE := preload("res://fiction/materials/concrete_wall_007.jpg")
const METAL := preload("res://fiction/materials/green_metal_rust.jpg")
const CONCRETE := preload("res://fiction/materials/winter_concrete_color.jpg")
const PORES := preload("res://fiction/materials/winter_concrete_surface.png")
const MAP := preload("res://relay/assets/garage_dispatch.jpg")
const BROADCAST := preload("res://relay/assets/garage_broadcast.jpg")
const Optics := preload("res://relay/laser_optics.gd")
const OPTICAL_FIXTURES := ["Workshop bench","Bench repair","Mechanic's swivel vise","Tool board",
		"Spare wheel","Winter casings","Tool chest","Parts rack","Engine trolley","Four-cylinder engine",
		"Dispatcher's table","Beech chair","Hydraulic trolley jack"]

var delivery_light: OmniLight3D
var floor_lights := {"slab":[],"service_slab":[]}
var engine_cart:=Vector3(1.06,0.,.19)
var locker_origin:=Vector3(-6.90,0,-1.62)
var locker_yaw:=0.
var room_layout:Dictionary={}
var dispatch_board:=Vector3(-6.12,1.425,4.30)

func construct(materials: Dictionary) -> void:
	_prepare(materials)
	paints["cloth"] = _paint("#77715f",WEAVE,2.1)
	paints["piping"] = _paint("#a39476",null,1.)
	paints["plywood"] = _paint("#b9a386",WOOD,1.12)
	paints["darkwood"] = _paint("#75614f",WOOD,.89)
	paints["enamel"] = _paint("#72877b",METAL,1.93)
	paints["iron"] = _paint("#444c4c",null,1.,.51,.55)
	paints["chrome"] = _paint("#bbbdaf",null,1.,.29,.70)
	paints["clay"] = _paint("#aa7050",null,1.)
	paints["paper"] = _paint("#dcceb1",null,1.)
	paints["casing"] = _paint("#464e4d",null,1.,.66)
	paints["bluecloth"] = _paint("#647178",WEAVE,2.2)
	paints["joist"] = _paint("#78674f",WOOD,.56)
	paints["redtool"] = _paint("#9f4b39",METAL,1.4,.52)
	paints["pitwood"] = _paint("#7e705a",WOOD,.72,.74)
	var window := _paint("#a5c1bb",null,1.,.53)
	window.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	window.albedo_color=Color(.46,.61,.60,.16)
	window.metallic_specular=.11
	window.cull_mode=BaseMaterial3D.CULL_DISABLED
	paints["old_glass"]=window
	var clerestory:=window.duplicate() as StandardMaterial3D
	clerestory.albedo_color=Color(.49,.54,.56,.05)
	paints["clerestory"]=clerestory
	paints["lamp_globe"] = _paint("#ffcf83",null,1.,.32)
	paints["lamp_globe"].emission_enabled=true
	paints["lamp_globe"].emission=Color("#ffb965")
	paints["lamp_globe"].emission_energy_multiplier=3.0
	var wall := ShaderMaterial.new()
	wall.shader=preload("res://relay/cooperative_wall.gdshader")
	wall.set_shader_parameter("masonry",preload("res://fiction/materials/brick_wall_006.jpg"))
	wall.set_shader_parameter("plaster",preload("res://fiction/materials/painted_concrete_02.jpg"))
	wall.set_shader_parameter("wear",PORES)
	paints["garage_brick"]=wall
	var limewash:=wall.duplicate() as ShaderMaterial
	limewash.set_shader_parameter("service_limewash",true)
	paints["service_brick"]=limewash
	var soffit := wall.duplicate() as ShaderMaterial
	soffit.set_shader_parameter("roof_slabs",true)
	soffit.set_shader_parameter("plaster",CONCRETE)
	paints["roof_slabs"]=soffit
	var globe:=SphereMesh.new()
	globe.radial_segments=16
	globe.rings=8
	shapes["globe"]=globe
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = preload("res://relay/garage_slab.gdshader")
	floor_mat.set_shader_parameter("mineral",CONCRETE)
	floor_mat.set_shader_parameter("pores",PORES)
	floor_mat.set_shader_parameter("wear_map",preload("res://relay/assets/garage_floor_wear.png"))
	floor_mat.set_shader_parameter("origin",global_position)
	paints["slab"] = floor_mat
	var service_floor:=floor_mat.duplicate() as ShaderMaterial
	service_floor.set_shader_parameter("service_hall",true)
	paints["service_slab"]=service_floor
	shapes["soft"] = _upholstery_mesh()

	_shell()
	_working_bay(room_layout.is_empty())
	if room_layout.is_empty():
		_quarters()
		_workshop()
		_dispatch_desk()
		_evening_table()
		_furnish()
	else:
		_fit_separate_rooms()
	_bake()
	for floor_name:String in floor_lights:
		var centres:=PackedVector4Array()
		var colours:=PackedVector4Array()
		var axes:=PackedVector2Array()
		for lamp:Array in floor_lights[floor_name]:
			var source:OmniLight3D=lamp[0]
			var at:=source.global_position
			var colour:=source.light_color.srgb_to_linear()
			centres.append(Vector4(at.x,at.y,at.z,source.light_energy))
			colours.append(Vector4(colour.r,colour.g,colour.b,1.))
			axes.append(lamp[1])
		centres.resize(7)
		colours.resize(7)
		axes.resize(7)
		paints[floor_name].set_shader_parameter("lamp_centres",centres)
		paints[floor_name].set_shader_parameter("lamp_colours",colours)
		paints[floor_name].set_shader_parameter("lamp_axes",axes)

func _upholstery_mesh() -> ArrayMesh:
	# Bevels share smooth normals where the cut panels of the cushions meet.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var divisions := [-.5,-.476,-.435,-.375,.375,.435,.476,.5]
	for normal: Vector3 in [Vector3.UP,Vector3.DOWN,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		var a := Vector3.RIGHT if absf(normal.y)>.9 else Vector3.UP
		var b := normal.cross(a)
		for i in range(divisions.size()-1):
			for j in range(divisions.size()-1):
				for k: Vector2i in [Vector2i.ZERO,Vector2i.DOWN,Vector2i.ONE,Vector2i.ZERO,Vector2i.ONE,Vector2i.RIGHT]:
					var cube: Vector3 = normal*.5+a*divisions[i+k.x]+b*divisions[j+k.y]
					var inside := cube.clamp(Vector3.ONE*-.375,Vector3.ONE*.375)
					var n := (cube-inside).normalized()
					st.set_normal(n)
					st.set_uv(Vector2(cube.dot(a)+.5,cube.dot(b)+.5))
					st.add_vertex(inside+n*.125)
	st.index()
	return st.commit()

func _soft(p: Vector3, size: Vector3, mat: String, tilt := 0.) -> void:
	_part("soft",mat,p,Basis(Vector3.RIGHT,tilt).scaled_local(size))

func _shell() -> void:
	_box(Vector3(0,-.085,3.38),Vector3(15.67,.17,13.85),"slab",true)
	# Sloping threshold lets wheels roll across the ten-centimetre floor upstand.
	var ramp := Basis(Vector3.RIGHT,-.071)
	_part("box","slab",Vector3(0,-.105,-4.19),ramp.scaled_local(Vector3(15.59,.10,1.49)))
	_obstacle(Vector3(0,-.105,-4.19),Vector3(15.59,.10,1.49),ramp)
	_box(Vector3(0,2.02,10.15),Vector3(15.71,4.04,.24),"garage_brick",true)
	for side: float in [-1,1]:
		var x := side*7.73
		if side<0.:
			_box(Vector3(x,1.35,3.35),Vector3(.22,2.70,13.79),"garage_brick",true)
		else:
			# The parts aisle opens through the old party wall into bays 05 and 06.
			for span:Vector2 in [Vector2(-3.545,.66),Vector2(4.23,10.245)]:
				var mid:=(span.x+span.y)*.5
				_box(Vector3(x,1.35,mid),Vector3(.22,2.70,span.y-span.x),"garage_brick",true)
			_box(Vector3(x,2.62,2.445),Vector3(.29,.16,3.57),"iron",true)
		_box(Vector3(x,3.78,3.35),Vector3(.22,.50,13.79),"garage_brick",true)
		_box(Vector3(x,3.12,.62),Vector3(.22,.88,8.35),"garage_brick",true)
		for z: float in [4.78,6.51,8.20,9.98]:
			_box(Vector3(x,3.12,z),Vector3(.23,.89,.16),"garage_brick",true)
		for z: float in [5.64,7.35,9.08]:
			_box(Vector3(x,3.12,z),Vector3(.049,.74,1.61),"glass")
			_box(Vector3(x-side*.03,3.12,z),Vector3(.06,.040,1.61),"iron")
		if side<0.:
			_box(Vector3(x-side*.127,.16,3.35),Vector3(.049,.32,13.77),"footing")
	_box(Vector3(0,4.13,3.32),Vector3(15.94,.26,14.01),"roof_slabs",true)
	_box(Vector3(0,4.30,3.32),Vector3(15.99,.097,14.06),"snow")
	# The west opening is partly infilled behind the living area. The service portal is 5.5 m clear.
	_box(Vector3(-3.48,.65,-3.49),Vector3(8.66,1.30,.22),"garage_brick",true)
	_box(Vector3(-3.48,3.04,-3.49),Vector3(8.66,.24,.22),"garage_brick",true)
	_box(Vector3(-1.11,2.11,-3.49),Vector3(3.92,1.62,.22),"garage_brick",true)
	_box(Vector3(-7.49,2.11,-3.49),Vector3(.63,1.62,.22),"garage_brick",true)
	_box(Vector3(-5.12,2.11,-3.49),Vector3(4.10,1.61,.045),"old_glass",true)
	for x: float in [-7.17,-6.14,-5.12,-4.10,-3.07]:
		_box(Vector3(x,2.11,-3.485),Vector3(.068,1.64,.15),"joist")
	for y: float in [1.32,2.12,2.91]:
		_box(Vector3(-5.12,y,-3.48),Vector3(4.14,.065,.17),"joist")
	_box(Vector3(-5.12,1.30,-3.31),Vector3(4.27,.065,.42),"darkwood")
	_box(Vector3(7.14,1.58,-3.49),Vector3(1.43,3.16,.22),"garage_brick",true)
	_box(Vector3(0,3.58,-3.49),Vector3(15.75,.91,.26),"garage_brick",true)
	for x: float in [.90,6.42]:
		_box(Vector3(x,1.57,-3.49),Vector3(.12,3.14,.32),"iron")
		_box(Vector3(x,1.52,-4.72),Vector3(.12,3.03,2.62),"garage_door",true)
		for y: float in [.23,1.52,2.80]:
			_box(Vector3(x+.034, y,-4.74),Vector3(.163,.07,2.53),"iron")
		for z: float in [-5.90,-5.20,-4.55,-3.83]:
			_box(Vector3(x,1.52,z),Vector3(.148,2.88,.047),"garage_door")
	_box(Vector3(3.65,3.49,-3.686),Vector3(5.18,.44,.07),"enamel")
	_caption(Vector3(3.65,3.51,-3.734),"АВТОБАЗА СЕВЕР   •   БОКС 04",.214,PI,"#e3dac2")
	# A broad uninterrupted span above the car; diagonal ties stop at the eaves.
	for z: float in [-2.95,1.10,5.22,9.53]:
		_box(Vector3(0,3.83,z),Vector3(15.48,.21,.084),"iron")
		_box(Vector3(0,3.71,z),Vector3(15.48,.055,.20),"iron")
		for x: float in [-6.87,6.87]:
			_tube(Vector3(x,3.7,z),Vector3(signf(x)*7.57,3.03,z),.065,"iron")
	for i in 12:
		var x := -7.13+i*1.3
		_box(Vector3(x,3.90,3.33),Vector3(.16,.18,13.55),"joist")
	for z: float in [-2.95,1.10,5.22,9.53]:
		_box(Vector3(0,3.70,z),Vector3(15.48,.16,.23),"joist")
	for x: float in [-1.7,-.83,.04,.91,1.78,2.65,3.52,4.39,5.26,6.13]:
		_box(Vector3(x,.006,-2.75),Vector3(.62,.010,.08),"stripe")
	_pendant(Vector3(3.50,3.78,1.10),.53,2.35)
	_pendant(Vector3(-2.89,3.78,1.10),.76,1.68)
	_pendant(Vector3(-5.84,3.78,-2.95),.71,1.07)
	_fluorescent(Vector3(5.94,3.53,5.48),1.42,"#d0d7d4",1.26)
	var gate := Vector3(3.66,3.18,-3.68)
	_box(gate,Vector3(.45,.19,.24),"iron")
	_box(gate+Vector3(0,-.077,-.097),Vector3(.35,.061,.14),"fixture")
	_light(gate+Vector3(0,-.17,-.26),"#ffe1ae",2.4,6.9,true)
	_service_aisle()

func _service_aisle() -> void:
	# Bays 05–07 communicate through the party-wall opening of the player's garage.
	# The 16.7 m slab stays level all the way to the service car.
	_box(Vector3(16.13,-.095,.49),Vector3(16.69,.19,7.86),"service_slab",true)
	# The back of the last stall is recessed so the full car fits behind its
	# original shutter line while a mechanic can walk around its bumper.
	_box(Vector3(24.39,1.9,-2.87),Vector3(.21,3.80,1.14),"service_brick",true)
	_box(Vector3(24.39,1.9,2.60),Vector3(.21,3.80,3.64),"service_brick",true)
	_box(Vector3(24.39,3.40,-.76),Vector3(.21,.80,3.1),"service_brick",true)
	_box(Vector3(25.90,-.095,-.76),Vector3(3.12,.19,3.50),"service_slab",true)
	for z:float in [-2.46,.94]:
		_box(Vector3(25.90,1.55,z),Vector3(3.16,3.1,.16),"service_brick",true)
	_box(Vector3(25.90,3.18,-.76),Vector3(3.22,.19,3.55),"roof_slabs",true)
	_box(Vector3(25.90,3.31,-.76),Vector3(3.31,.08,3.63),"snow")
	_box(Vector3(27.43,1.55,-.76),Vector3(.19,3.1,3.50),"garage_door",true)
	for i in 12:
		_box(Vector3(27.31,.13+i*.244,-.76),Vector3(.035,.025,3.26),"iron")
	_box(Vector3(16.13,3.85,.49),Vector3(16.71,.19,8.05),"roof_slabs",true)
	_box(Vector3(16.13,3.98,.49),Vector3(16.86,.081,8.15),"snow")
	# Closed steel service doors on the forecourt side.
	for j in 3:
		var x:=10.55+5.53*j
		_box(Vector3(x,.945,-3.43),Vector3(5.47,1.89,.16),"garage_door",true)
		_box(Vector3(x,2.60,-3.43),Vector3(5.47,.36,.16),"garage_door",true)
		for offset:float in [-2.42,2.42]:
			_box(Vector3(x+offset,2.155,-3.43),Vector3(.63,.53,.16),"garage_door",true)
		_box(Vector3(x,2.155,-3.43),Vector3(4.21,.53,.04),"clerestory",true)
		_box(Vector3(x,3.29,-3.43),Vector3(5.55,1.02,.21),"service_brick",true)
		_box(Vector3(x,1.39,-3.33),Vector3(.041,2.75,.026),"iron")
		for offset:float in [-2.49,2.49]:
			_box(Vector3(x+offset,1.41,-3.32),Vector3(.065,2.78,.075),"iron")
	# A real high strip window with brick piers above the parts shelves.
	_box(Vector3(16.13,1.26,4.37),Vector3(16.69,2.52,.21),"service_brick",true)
	_box(Vector3(16.13,3.65,4.37),Vector3(16.69,.30,.21),"service_brick",true)
	_box(Vector3(20.20,3.01,4.37),Vector3(8.42,.98,.21),"service_brick",true)
	for x:float in [7.85,9.89,11.93,13.97,16.01]:
		_box(Vector3(x,3.01,4.37),Vector3(.13,.98,.22),"service_brick",true)
	for x:float in [8.87,10.91,12.95,14.99]:
		_box(Vector3(x,3.01,4.38),Vector3(1.91,.98,.035),"clerestory",true)
		_box(Vector3(x,3.13,4.33),Vector3(1.92,.032,.048),"iron")
	_box(Vector3(11.93,2.505,4.32),Vector3(8.24,.083,.32),"darkwood")
	for x:float in [8.14,11.86,15.74,19.65,23.72]:
		_box(Vector3(x,3.65,.49),Vector3(.18,.22,7.80),"joist")
		for sign_z:float in [-1,1]:
			_tube(Vector3(x,3.54,.49+3.01*sign_z),Vector3(x,3.02,.49+3.78*sign_z),.055,"iron")
	for z:float in [-2.77,-.88,1.06,2.89]:
		_box(Vector3(16.14,3.69,z),Vector3(16.49,.12,.12),"joist")
	for x:float in [9.15,15.20,20.55]:
		var p:=Vector3(x,3.32,-1.47)
		_box(p,Vector3(.19,.084,1.24),"casing")
		_tube(p+Vector3(-.045,-.080,-.56),p+Vector3(-.045,-.080,.56),.052,"fixture")
		_tube(p+Vector3(.045,-.080,-.56),p+Vector3(.045,-.080,.56),.052,"fixture")
		_tube(p,p+Vector3.UP*.38,.026,"iron")
		_slab_light(_light(p-Vector3.UP*.16,"#ffe7c0" if x<18 else "#ffc486",2.80,6.8,true),
				Vector2(0,.55),"service_slab")
	var stock_lamp:=Vector3(11.45,3.48,1.36)
	_box(stock_lamp,Vector3(1.44,.105,.27),"casing")
	for side:float in [-.069,.069]:
		_tube(stock_lamp+Vector3(-.62,-.080,side),stock_lamp+Vector3(.62,-.080,side),.042,"fixture")
	var stock_spill:=_light(stock_lamp-Vector3.UP*.18,"#ffe1bb",5.05,7.0,true)
	stock_spill.light_size=.31
	_slab_light(stock_spill,Vector2(.62,0),"service_slab")
	# Diffuse bounce from the lit aisle floor reaches the faces of the low shelves.
	var bounce:=_light(Vector3(12.09,.75,1.58),"#ffdfb6",1.30,3.7,false)
	bounce.light_specular=0.
	bounce.light_size=.82
	# A short arm under the window beam carries a lamp angled into the rack.
	# Its light strikes the front of the cans even underneath the shelf above.
	var bracket:=Vector3(10.47,2.29,1.98)
	_tube(bracket+Vector3(.0,1.30,0.),bracket,.031,"casing")
	var stock_task:=SpotLight3D.new()
	add_child(stock_task)
	stock_task.position=bracket
	stock_task.look_at(to_global(Vector3(11.62,1.05,3.04)))
	var direction:=-stock_task.basis.z
	_tube(bracket-direction*.17,bracket-direction*.038,.13,"casing")
	_tube(bracket-direction*.038,bracket-direction*.021,.101,"lamp_globe")
	stock_task.light_color=Color("#ffe4bd")
	stock_task.light_energy=4.8
	stock_task.light_specular=.48
	stock_task.light_size=.076
	stock_task.spot_range=4.1
	stock_task.spot_angle=44.
	stock_task.spot_angle_attenuation=1.35
	stock_task.shadow_enabled=true
	# Light entering the high window has a local, shadowed footprint on this bay.
	var skylight:=SpotLight3D.new()
	add_child(skylight)
	skylight.position=Vector3(13.13,3.07,4.22)
	skylight.look_at(to_global(Vector3(12.11,.65,1.98)))
	skylight.light_color=Color("#d2d6d7")
	skylight.light_energy=2.4
	skylight.light_size=.54
	skylight.light_specular=.08
	skylight.spot_range=5.1
	skylight.spot_angle=59.
	skylight.shadow_enabled=true
	var service_car:=preload("res://relay/assets/sedan.glb").instantiate() as Node3D
	add_child(service_car)
	service_car.name="WorkshopServiceCar"
	service_car.position=Vector3(24.22,.01,-.84)
	service_car.rotation.y=-PI*.50
	var ivory:=_paint("#c3c0ac",null,1.,.47,.36)
	for part:MeshInstance3D in service_car.find_children("*","MeshInstance3D",true,false):
		for s in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(s).resource_name.begins_with("paint"):
				part.set_surface_override_material(s,ivory)
	_obstacle(service_car.position+Vector3.UP*.74,Vector3(1.68,1.29,4.08),service_car.basis)
	var end_lamp:=Vector3(21.54,2.37,-3.29)
	_box(end_lamp,Vector3(.55,.17,.14),"iron")
	_box(end_lamp+Vector3.BACK*.080,Vector3(.46,.104,.060),"lamp_globe")
	_slab_light(_light(end_lamp+Vector3.BACK*.23,"#ffaf70",2.84,6.1,true),Vector2(.23,0),"service_slab")
	var inspection_lamp:=Vector3(22.69,2.82,-.51)
	_box(inspection_lamp,Vector3(.91,.10,.19),"casing")
	_box(inspection_lamp-Vector3.UP*.062,Vector3(.77,.039,.135),"lamp_globe")
	_tube(inspection_lamp,inspection_lamp+Vector3.UP*.89,.027,"iron")
	var bonnet_task:=_light(inspection_lamp-Vector3.UP*.16,"#ffd09b",4.45,5.25,true)
	bonnet_task.light_size=.23
	_slab_light(bonnet_task,Vector2(.37,0),"service_slab")
	var kit:=preload("res://relay/assets/relay_service_aisle.glb").instantiate() as Node3D
	add_child(kit)
	kit.position.x=32.29
	kit.rotation.y=PI
	_obstacle(Vector3(20.39,.45,2.16),Vector3(3.10,.88,.67))
	_obstacle(Vector3(21.83,.88,-2.77),Vector3(.90,1.76,.46))
	_obstacle(Vector3(17.78,.40,1.67),Vector3(.73,.80,.48))

func service_roofs() -> Array[AABB]:
	return [global_transform*AABB(Vector3(7.78,-.19,-3.47),Vector3(16.72,4.14,7.92)),
			global_transform*AABB(Vector3(24.32,-.19,-2.53),Vector3(3.21,3.48,3.55))]

func _fluorescent(p: Vector3, width: float, color: String, energy: float) -> void:
	_box(p,Vector3(width+.16,.12,.33),"casing")
	for z: float in [-.09,.09]:
		_tube(p+Vector3(-width*.5,-.081,z),p+Vector3(width*.5,-.081,z),.045,"fixture")
	for x: float in [-.4,.4]:
		_tube(p+Vector3(x*width,.02,0),p+Vector3(x*width,.42,0),.022,"iron")
	_slab_light(_light(p+Vector3.DOWN*.17,color,energy,5.4,true),Vector2(width*.5,0))

func _pendant(hook: Vector3, drop: float, power: float) -> void:
	var socket:=hook-Vector3.UP*drop
	_tube(hook-Vector3.UP*.045,hook,.105,"iron")
	_tube(hook,socket+Vector3.UP*.06,.015,"rubber")
	_tube(socket,socket+Vector3.UP*.08,.07,"iron")
	_part("globe","lamp_globe",socket-Vector3.UP*.06,Basis.IDENTITY.scaled_local(Vector3(.107,.141,.107)))
	_slab_light(_light(socket-Vector3.UP*.17,"#ffbd77",power,5.65,true),Vector2.ZERO)

func _slab_light(light: OmniLight3D, half_axis: Vector2, floor_name:="slab") -> void:
	floor_lights[floor_name].append([light,half_axis])

func _quarters() -> void:
	# Sofa faces the convex television, with clearance along the left wall to read the map.
	_obstacle(Vector3(-5.70,.47,-1.62),Vector3(2.72,.92,.95))
	# Low side table and a cup clear of the main walkway.
	var table := Vector3(-6.31,0,.65)
	_box(table+Vector3.UP*.49,Vector3(.87,.068,.58),"plywood",true)
	for x: float in [-.34,.34]:
		for z: float in [-.20,.20]:
			_box(table+Vector3(x,.236,z),Vector3(.045,.474,.045),"darkwood")
	_box(table+Vector3(-.14,.536,-.05),Vector3(.25,.027,.31),"bluecloth",false,.16)
	_tube(table+Vector3(.20,.527,.14),table+Vector3(.20,.631,.14),.103,"paper")
	_tube(table+Vector3(.20,.631,.14),table+Vector3(.20,.633,.14),.084,"darkwood")
	# The light sits just beneath the pleated shade of the Blender fixture.
	var lamp := Vector3(-7.13,0,-2.14)
	_light(lamp+Vector3.UP*1.22,"#ffb572",1.32,4.18,true)
	_obstacle(Vector3(-3.84,.42,-1.19),Vector3(1.35,.84,.64),Basis(Vector3.UP,.12))
	# Screen spill lights the housing and nearby upholstery. The luminous
	# screen itself should not reflect its own point source as a white spot.
	var screen_spill:=_light(Vector3(-3.87,1.17,-.76),"#90c9b8",.32,1.93,false)
	screen_spill.light_specular=0.
	_dispatch()
	# Convectors, feed pipes, valves and porcelain sockets share the dispatch wall.
	var rad := Vector3(-7.49,.60,8.48)
	for i in 12:
		_soft(rad+Vector3(0,0,(i-5.5)*.084),Vector3(.13,.53,.066),"piping")
	for height: float in [-.19,.18]:
		_tube(rad+Vector3(0,height,-.64),rad+Vector3(0,height,.70),.060,"iron")
	_tube(rad+Vector3(0,-.55,.65),rad+Vector3(0,.22,.65),.039,"iron")
	_box(rad+Vector3(.029,.22,.66),Vector3(.13,.035,.15),"clay")
	var hinge:=Basis(Vector3.UP,locker_yaw)
	_box(locker_origin+Vector3.UP*.91,Vector3(1.09,1.82,.48),"enamel",true,locker_yaw)
	for side: float in [-.27,.27]:
		_box(locker_origin+hinge*Vector3(side,.93,.253),Vector3(.49,1.67,.041),"garage_door",false,locker_yaw)
		for i in 6:
			_box(locker_origin+hinge*Vector3(side,1.54+i*.029,.276),Vector3(.31,.011,.014),"iron",false,locker_yaw)
		_box(locker_origin+hinge*Vector3(side-.14,.99,.283),Vector3(.033,.13,.021),"iron",false,locker_yaw)

func _dispatch() -> void:
	var center := Vector3(-7.58,1.64,4.30)
	_box(center+Vector3(-.055,0,0),Vector3(.096,1.53,2.74),"darkwood")
	for height: float in [-.755,.755]:
		_box(center+Vector3(.015,height,0),Vector3(.09,.046,2.79),"plywood")
	for z: float in [-1.37,1.37]:
		_box(center+Vector3(.015,0,z),Vector3(.09,1.55,.046),"plywood")
	var face := MeshInstance3D.new()
	face.name = "DispatchBoard"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.70,1.50)
	var print_mat := StandardMaterial3D.new()
	print_mat.albedo_texture = MAP
	print_mat.roughness = .92
	print_mat.albedo_color=Color("#b9b19f")
	print_mat.metallic_specular=0.
	print_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	quad.material = print_mat
	face.mesh = quad
	face.position = center
	face.rotation.y = PI*.5
	add_child(face)
	var ledge := center+Vector3(.09,-.789,0)
	_box(ledge,Vector3(.21,.055,2.77),"plywood")
	for z: float in [-.91,.96]:
		_box(center+Vector3(.08,.99,z),Vector3(.22,.08,.105),"iron")
	_tube(center+Vector3(.17,.95,-.80),center+Vector3(.17,.95,.8),.065,"casing")
	_tube(center+Vector3(.19,.922,-.72),center+Vector3(.19,.922,.72),.032,"fixture")
	var map_lamp:=_light(center+Vector3(.63,.76,0),"#ffe6c1",.38,2.53,false)
	map_lamp.light_specular=0.
	_caption(center+Vector3(.01,1.19,0),"ДИСПЕТЧЕРСКАЯ",.137,PI*.5,"#dbd2b9")


func _workshop() -> void:
	# All fixed machinery stands outside the drivable bay and the driver's door sweep.
	var bench := Vector3(3.58,0,9.42)
	_box(bench+Vector3.UP*.94,Vector3(3.40,.13,.84),"plywood",true)
	_box(bench+Vector3(0,.92,-.42),Vector3(3.43,.101,.038),"iron")
	for x: float in [-1.52,1.52]:
		for z: float in [-.31,.31]:
			_box(bench+Vector3(x,.46,z),Vector3(.075,.91,.075),"iron")
	_box(bench+Vector3(-.77,.56,.01),Vector3(1.09,.69,.65),"enamel",true)
	for i in 4:
		var y := .32+i*.155
		_box(bench+Vector3(-.77,y,-.33),Vector3(1.03,.14,.026),"garage_door")
		_box(bench+Vector3(-.77,y+.026,-.355),Vector3(.32,.021,.043),"chrome")
	var vise := bench+Vector3(1.05,1.105,-.18)
	_tube(vise-Vector3.UP*.105,vise+Vector3.UP*.005,.26,"iron")
	_soft(vise+Vector3.UP*.09,Vector3(.23,.18,.28),"enamel")
	for x: float in [-.089,.091]:
		_box(vise+Vector3(x,.183,-.029),Vector3(.061,.098,.26),"chrome")
	_tube(vise+Vector3(-.17,.094,-.046),vise+Vector3(.22,.094,-.046),.045,"chrome")
	_tube(vise+Vector3(.202,-.025,-.044),vise+Vector3(.202,.208,-.044),.025,"chrome")
	# Unpainted board with individual open-end wrenches, screwdrivers and sockets.
	var rack := bench+Vector3(0,1.92,.454)
	_box(rack,Vector3(2.94,1.27,.070),"plywood")
	for row in 5:
		for i in 19:
			_box(rack+Vector3(-1.32+i*.143,-.49+row*.24,-.042),Vector3(.014,.017,.007),"iron")
	for i in 7:
		var x := -.99+i*.205
		var length := .20+i*.032
		var anchor := rack+Vector3(x,.32,-.087)
		_tube(anchor-Vector3.UP*length,anchor,.029+length*.024,"chrome")
		for sign_x: float in [-1,1]:
			_tube(anchor+Vector3(sign_x*.007,0,0),anchor+Vector3(sign_x*.032,.049,0),.021,"chrome")
		_tube(anchor-Vector3.UP*(length+.034),anchor-Vector3.UP*length,.064,"chrome")
	for i in 4:
		var handle := rack+Vector3(.66+i*.16,.10,-.087)
		_tube(handle,handle+Vector3.UP*.154,.067,"clay" if i%2 else "bluecloth")
		_tube(handle-Vector3.UP*(.20+.035*i),handle,.019,"chrome")
	for i in 8:
		var socket := bench+Vector3(-.29+i*.11,1.012,-.24)
		_tube(socket,socket+Vector3.UP*(.055+i*.005),.052+i*.006,"chrome")
	_box(rack+Vector3(0,.79,-.08),Vector3(2.08,.090,.18),"iron")
	_box(rack+Vector3(0,.744,-.14),Vector3(1.79,.035,.080),"fixture")
	_slab_light(_light(rack+Vector3(0,.42,-.50),"#ffe1ae",1.90,4.5,true),Vector2(.84,0.))
	_caption(bench+Vector3(-.73,.72,-.358),"ИНСТРУМЕНТ",.071,PI,"#d1caba")
	_parts_shelf(Vector3(7.10,0,5.80))
	_obstacle(Vector3(7.01,.33,1.54),Vector3(.78,.66,.80))
	var fire := Vector3(6.98,0,-2.62)
	_tube(fire+Vector3.UP*.18,fire+Vector3.UP*.73,.20,"red")
	_tube(fire+Vector3.UP*.74,fire+Vector3.UP*.83,.066,"chrome")
	_box(fire+Vector3(0,.829,0),Vector3(.13,.027,.071),"rubber")
	_box(fire+Vector3(0,.45,.101),Vector3(.12,.22,.018),"paper")
	_box(Vector3(6.91,1.53,-3.32),Vector3(.84,.80,.15),"garage_door")
	_box(Vector3(6.75,1.57,-3.229),Vector3(.22,.13,.022),"rubber")
	_caption(Vector3(7.05,1.62,-3.23),"ЩР-4",.106,0,"#ddd9be")
	delivery_light = _light(bench+Vector3(.68,1.85,-.50),"#a7dca6",1.0,2.7,false)
	delivery_light.hide()

func _parts_shelf(p: Vector3) -> void:
	_obstacle(p+Vector3.UP*1.04,Vector3(.90,2.07,2.50))
	_caption(p+Vector3(-.467,1.806,.69),"ГСК • 04",.048,-PI*.5,"#c0ab82")


func _dispatch_desk() -> void:
	# The old partition between the plots carries the map; the walkway passes
	# around its back and both sides connect to the common garage floor.
	var p:=Vector3(-1.45,0,.67)
	_box(p+Vector3(0,1.93,-.12),Vector3(2.06,3.86,.34),"garage_brick",true)
	_box(p+Vector3(-2.87,3.42,-.10),Vector3(3.69,.30,.32),"joist")
	_box(p+Vector3(-5.37,3.42,-.10),Vector3(1.37,.30,.32),"joist")
	_box(p+Vector3(-6.02,1.69,-.10),Vector3(.15,3.38,.22),"joist")
	var cabinet:=p+Vector3(.04,0,.32)
	_box(cabinet+Vector3.UP*.49,Vector3(1.73,.91,.47),"enamel",true)
	_box(cabinet+Vector3.UP*.974,Vector3(1.82,.094,.55),"darkwood")
	for i in 3:
		var x := -.55+i*.55
		_box(cabinet+Vector3(x,.49,.249),Vector3(.518,.79,.023),"enamel")
		_box(cabinet+Vector3(x+.18,.62,.282),Vector3(.039,.12,.038),"chrome")
	var map:=MeshInstance3D.new()
	map.name="CounterDispatchBoard"
	var quad:=QuadMesh.new()
	quad.size=Vector2(1.83,1.23)
	var paper:=StandardMaterial3D.new()
	paper.albedo_texture=MAP
	paper.albedo_color=Color("#b8ac8b")
	paper.roughness=.91
	paper.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	quad.material=paper
	map.mesh=quad
	map.position=p+Vector3(0,1.94,.075)
	add_child(map)
	for x: float in [-.94,.94]:
		_box(p+Vector3(x,1.94,.085),Vector3(.043,1.29,.041),"darkwood")
	for y: float in [1.31,2.57]:
		_box(p+Vector3(0,y,.085),Vector3(1.93,.042,.041),"darkwood")
	# Dispatch radio, writing pad, pencil cup and a fuel tin next to the desk.
	var radio:=cabinet+Vector3(.28,1.135,.038)
	_soft(radio,Vector3(.49,.24,.17),"casing")
	for i in 8:
		_box(radio+Vector3(-.102+i*.026,0,.089),Vector3(.009,.149,.006),"iron")
	for y: float in [-.055,.052]:
		_tube(radio+Vector3(.172,y,.079),radio+Vector3(.172,y,.105),.064,"chrome")
	_tube(radio+Vector3(-.16,.11,0),radio+Vector3(-.295,.52,0),.009,"chrome")
	_box(cabinet+Vector3(-.42,1.041,.09),Vector3(.29,.036,.20),"paper",false,-.19)
	_soft(cabinet+Vector3(1.12,.255,-.03),Vector3(.26,.49,.36),"enamel")
	_tube(cabinet+Vector3(1.08,.51,-.08),cabinet+Vector3(1.08,.55,.09),.045,"iron")
	# Pantry rack on the back of the living section.
	for x: float in [-3.02,-1.84]:
		_box(Vector3(x,1.03,-3.02),Vector3(.056,2.06,.40),"darkwood")
	for row in 4:
		var h:=.28+row*.43
		_box(Vector3(-2.43,h,-2.99),Vector3(1.23,.044,.48),"plywood")
		for i in 4:
			var jar:=Vector3(-2.88+i*.259,h+.028,-2.91)
			_tube(jar,jar+Vector3.UP*(.20+.035*(i%2)),.135,"paper" if i%3==0 else "clay" if i%2==0 else "enamel")
			_tube(jar+Vector3.UP*.11,jar+Vector3.UP*.158,.137,"piping")
	_light(p+Vector3(-.25,2.65,.42),"#ffc181",.36,2.58,false)

func _working_bay(legacy_equipment:bool) -> void:
	# Flush removable boards run along the inspection pit between the wheel tracks.
	var pit:=Vector3(3.68,0,3.70)
	_box(pit+Vector3.UP*.009,Vector3(.94,.016,7.56),"iron")
	for row in 27:
		var z:=pit.z-3.57+row*.274
		_box(Vector3(pit.x,.023,z),Vector3(.84,.018,.261),"pitwood" if row%6 else "darkwood")
		if row==1 or row==24:
			_box(Vector3(pit.x+.24,.033,z),Vector3(.113,.007,.029),"iron")
	if not legacy_equipment:
		return
	# The Blender scene supplies the visible equipment. Fixed bounds keep the
	# door swing and wheel path clear, and prevent stepping through the lift.
	_workbench_blocker(Vector3(6.99,.53,-.75),Vector3(.90,1.03,3.54))
	_obstacle(Vector3(6.65,.53,3.43),Vector3(.69,1.02,1.04))
	_obstacle(Vector3(6.32,.37,.42),Vector3(.24,.74,.75))
	_obstacle(engine_cart+Vector3.UP*.57,Vector3(1.04,1.12,.69),Basis(Vector3.UP,-.17))
	var rack:=Vector3(7.40,1.91,-.75)
	_box(rack+Vector3(-.09,.76,0),Vector3(.18,.079,2.48),"iron")
	_box(rack+Vector3(-.13,.716,0),Vector3(.070,.023,2.30),"fixture")
	var task_lamp:=_light(rack+Vector3(-.41,.56,0),"#d6dfd8",1.10,3.52,true)
	_slab_light(task_lamp,Vector2(0.,1.15))
	task_lamp.light_specular=.32
func _evening_table() -> void:
	_obstacle(Vector3(-4.64,.742,4.31),Vector3(1.50,.09,.80))
	_obstacle(Vector3(-4.48,.46,5.08),Vector3(.47,.08,.46),Basis(Vector3.UP,.24))
	var reading_lamp:=_light(Vector3(-4.96,1.04,4.23),"#ffce94",.49,2.13,false)
	_slab_light(reading_lamp,Vector2.ZERO)
	reading_lamp.light_specular=.10

func _furnish() -> void:
	var furniture:=preload("res://relay/assets/garage_furnishings.glb").instantiate()
	furniture.name="GarageInteriors"
	add_child(furniture)
	_bind_crt(furniture,"BroadcastGlass")
	for fixture:MeshInstance3D in furniture.find_children("*","MeshInstance3D",true,false):
		var id:=String(fixture.name)
		if id.begins_with("Engine trolley") or id.begins_with("Four-cylinder engine"):
			fixture.position=engine_cart
		_register_fixture_optics(fixture)
	_service_tools(furniture)

func _fit_separate_rooms() -> void:
	for file:String in room_layout.assets:
		var assembly:Node3D=(load("res://city2/assets/"+file) as PackedScene).instantiate()
		add_child(assembly,true)
		_bind_crt(assembly,room_layout.tv_screen_node)
		for fixture:MeshInstance3D in assembly.find_children("*","MeshInstance3D",true,false):
			_register_fixture_optics(fixture)
		if breakable_glass:
			for row:Dictionary in room_layout.glazing:
				var pane:=assembly.find_child(String(row.mesh),true,false) as GeometryInstance3D
				if pane:
					pane.hide()
	for group:Array in [room_layout.solid_parts,room_layout.fixture_collision]:
		for row:Dictionary in group:
			var body:=StaticBody3D.new()
			body.name=String(row.get("id","RoomFixture"))
			body.add_to_group(StringName(row.surface))
			var centre:=_layout_point(row.center)
			if centre.x>6.8 and centre.z<0.:
				body.set_meta(&"optical_proxy",true)
			add_child(body,true)
			_obstacle(centre,_layout_point(row.size),
				Basis(Vector3.UP,float(row.get("yaw",0.))),body)
	for row:Dictionary in room_layout.glazing:
		var size:=_layout_point(row.size)
		var turned:=size.x<size.z
		if breakable_glass:
			_breakable_window(_layout_point(row.center),Vector3(size.z,size.y,size.x) if turned else size,
				paints.old_glass,Basis(Vector3.UP,PI*.5) if turned else Basis.IDENTITY)
		else:
			_obstacle(_layout_point(row.center),size)
	for row:Dictionary in room_layout.lights:
		var at:=_layout_point(row.center)
		var muted:bool=row.zone in ["tv_spill","home_floor_lamp"]
		var fixture:=_light(at,row.color,.48 if muted else 1.15,3.8 if muted else 5.2,not muted)
		fixture.light_specular=.22
		_slab_light(fixture,Vector2(0.,.86) if row.zone=="bench" else Vector2.ZERO)
	var old_fitout:=preload("res://relay/assets/garage_furnishings.glb").instantiate()
	_service_tools(old_fitout)
	old_fitout.free()
	dispatch_board=_layout_point(room_layout.board_interact)
	delivery_light=_light(Vector3(6.78,1.88,-1.47),"#a7dca6",1.,2.7,false)
	delivery_light.hide()

func _layout_point(values:Array) -> Vector3:
	return Vector3(float(values[0]),float(values[1]),float(values[2]))

func _register_fixture_optics(fixture:MeshInstance3D) -> void:
	for prefix:String in OPTICAL_FIXTURES:
		if String(fixture.name).begins_with(prefix):
			Optics.register_optical_surface(fixture)
			return

func _bind_crt(assembly:Node3D,screen_node:String) -> void:
	var screen:=assembly.find_child(screen_node,true,false) as MeshInstance3D
	if not screen:
		return
	var crt:=ShaderMaterial.new()
	crt.shader=preload("res://relay/garage_crt.gdshader")
	crt.set_shader_parameter("pattern",BROADCAST)
	screen.material_override=crt

func _workbench_blocker(at:Vector3,size:Vector3) -> void:
	var block:=StaticBody3D.new()
	block.name="WorkshopFurnitureBounds"
	block.set_meta(&"optical_proxy",true)
	block.add_to_group("Road")
	add_child(block)
	_obstacle(at,size,Basis.IDENTITY,block)

func _service_tools(source:Node3D) -> void:
	# Individual Blender meshes keep their authored origin at the floor below each
	# fixture. Reuse the uprights, cans, castings, drawers and wall-mounted tools.
	var fitted:={
		"Parts rack":Vector3(11.53,0,3.22),
		"Tool chest":Vector3(14.55,0,2.51),
		"December wall calendar":Vector3(13.35,0,4.22),
		"Winter casings":Vector3(15.23,0,2.82),
		"Spare wheel":Vector3(16.04,0,1.96),
		"Workshop bench":Vector3(17.29,0,2.55),
		"Bench repair":Vector3(17.29,0,2.55),
		"Mechanic's swivel vise":Vector3(18.34,0,2.45),
		"Tool board":Vector3(17.29,0,2.92)}
	var frame:=Basis(Vector3.UP,-PI*.5)
	for original:MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
		for prefix:String in fitted:
			if not String(original.name).begins_with(prefix):
				continue
			var prop:=MeshInstance3D.new()
			prop.mesh=original.mesh
			prop.name="Service_"+prefix.replace(" ","_")
			var facing:=frame.rotated(Vector3.UP,.40) if prefix=="Parts rack" else frame
			prop.transform=Transform3D(facing*original.basis,fitted[prefix])
			add_child(prop)
			if prefix in OPTICAL_FIXTURES:
				Optics.register_optical_surface(prop)
			break
	var rack_angle:=Basis(Vector3.UP,.40)
	var rack:Vector3=fitted["Parts rack"]
	_obstacle(rack+Vector3.UP*1.04,Vector3(2.50,2.08,.90),rack_angle)
	_obstacle(Vector3(14.55,.50,2.51),Vector3(1.04,1.00,.69))
	_workbench_blocker(Vector3(17.29,.52,2.55),Vector3(3.54,1.04,.90))
	_obstacle(Vector3(15.23,.33,2.82),Vector3(.78,.66,.80))
	_obstacle(Vector3(16.04,.37,1.96),Vector3(.75,.74,.24))
	_caption(rack+rack_angle*Vector3(-.69,1.806,-.467),"ГСК • 05",.048,PI+.40,"#c0ab82")
	# The original brick tool store projects from the window wall: its bench
	# faces the clear aisle, while cans and jacks occupy its sheltered return.
	_box(Vector3(17.36,1.63,3.12),Vector3(3.88,3.26,.19),"service_brick",true)
	_box(Vector3(15.45,1.63,3.76),Vector3(.15,3.26,1.42),"service_brick",true)
	_box(Vector3(17.36,3.34,3.72),Vector3(3.98,.15,1.49),"roof_slabs",true)
	_box(Vector3(17.27,2.68,2.72),Vector3(2.49,.12,.25),"iron")
	_tube(Vector3(16.15,2.602,2.66),Vector3(18.39,2.602,2.66),.065,"lamp_globe")
	_slab_light(_light(Vector3(17.27,2.44,2.20),"#ffd29a",5.3,6.20,true),Vector2(1.10,0),"service_slab")
	# Folded welding screens separate the service car from the hand-tool bench.
	# Their edge leaves the central walking lane open.
	for j in 4:
		var shield:=Vector3(18.86,.99,1.85+j*.41)
		_box(shield,Vector3(.055,1.90,.43),"garage_door",true,.15 if j%2==0 else -.15)
		_box(shield+Vector3(0,0,-.20),Vector3(.083,1.98,.038),"iron")
