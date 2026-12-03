extends Node3D
## The tyres and the surface mesh use the same rutted cross-sections.
const COLS := 33
const WIDTH_STEP := 0.22
const CHUNK := 21
const REFRESH := 0.24
var route
var axes := PackedVector2Array()
var vertices := PackedVector3Array()
var wear := PackedFloat32Array()
var mud := PackedFloat32Array()
var groove := PackedFloat32Array()
var unpaved := PackedFloat32Array()
var chunks: Array[MeshInstance3D] = []
var dirty := {}
var material := ShaderMaterial.new()
var vehicle
var elapsed := 0.0
var travel := PackedFloat32Array([0,0,0,0])
var last := PackedVector3Array([Vector3.INF,Vector3.INF,Vector3.INF,Vector3.INF])

func build(town) -> void:
	name = "LoggingTrack"
	town.add_child(self)
	material.shader = preload("res://relay/logging_track.gdshader")
	material.set_shader_parameter("crust_field",preload("res://relay/assets/winter_crust_field.png"))
	material.set_shader_parameter("snow", preload("res://visual_lab/vendor/ambientcg_snow004/Snow004_1K-JPG_Color.jpg"))
	material.set_shader_parameter("loam", preload("res://relay/assets/logging_slush_albedo.png"))
	material.set_shader_parameter("relief", preload("res://relay/assets/snow_normal.png"))
	material.set_shader_parameter("paving",preload("res://fiction/materials/winter_asphalt_color.jpg"))
	route = town.drive_route
	var path: PackedVector3Array = route.forest
	for row in path.size():
		var center := path[row]
		var distance: float = route.forest_offsets[row]
		var direction: Vector2 = route.direction(path,row)
		var right := Vector2(direction.y,-direction.x)
		axes.append(right)
		var soft:=maxf(.78*exp(-pow((distance-route.length_forest*.36)/11.,2.)),
			.69*exp(-pow((distance-route.length_forest*.67)/9.,2.)))
		var axis := .10*sin(distance*.26)+.055*cos(distance*.64)
		var pavement:=maxf(1.-smoothstep(5.,11.,distance),smoothstep(route.length_forest-23.,route.length_forest-16.,distance))
		var end_blend:=smoothstep(5.,24.,distance)*(1.-pavement)
		for col in COLS:
			var across := (col-16)*WIDTH_STEP
			var p := center + Vector3(right.x,0.,right.y)*across
			var track := exp(-pow((absf(across-axis)-.78)/.32,2.0))
			var shoulder := 1.0-smoothstep(2.12,3.54,absf(across))
			var blend := shoulder*end_blend
			var crown := .26+.06*soft+.019*sin(distance*.79+across*2.)+.014*cos(distance*.32-across*3.)
			var berm:=smoothstep(1.36,2.1,absf(across))*(1.-smoothstep(2.64,3.5,absf(across)))
			var scallop:=.040*sin(distance*1.72+across*2.8)+.026*sin(distance*.49-across*5.2)
			var ground: float = town.height_at(p.x,p.z)
			var grade:float=town.survey.road_level(Vector2(p.x,p.z))+town.ground_map.PAVEMENT_LIFT
			var change:=(.045+crown*.28+berm*scallop*.47-track*(.114+.061*soft))*end_blend
			# Drop the track skin into the same sampled terrain at its edges
			# and at both transitions to pavement.
			var tie:=shoulder*(1.-pavement)
			p.y=lerpf(ground-.009,grade+change,tie)
			vertices.append(p)
			groove.append(track*blend)
			mud.append(soft*blend)
			wear.append(0.)
			unpaved.append(1.-pavement)
	for row in range(0,path.size()-1,CHUNK):
		var chunk := MeshInstance3D.new()
		chunk.name = "Bed%d" % row
		chunk.material_override = material
		add_child(chunk)
		var ground := StaticBody3D.new()
		ground.add_to_group("PackedSnow")
		ground.add_to_group("LoggingRut")
		ground.set_meta(&"surface_at_contact",town.ground_map.contact_surface)
		chunk.add_child(ground)
		ground.add_child(CollisionShape3D.new())
		chunks.append(chunk)
		_rebuild(chunks.size()-1)
	vehicle = town.get_parent().get_node("Car")

func _point(i: int) -> Vector3:
	return vertices[i] - Vector3.UP*wear[i]*(.03+mud[i]*.024)

func _rebuild(chunk_id: int) -> void:
	var start := chunk_id*CHUNK
	var end := mini(start+CHUNK,axes.size()-1)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(start,end+1):
		for col in COLS:
			var i := row*COLS+col
			var across := _point(row*COLS+mini(col+1,COLS-1))-_point(row*COLS+maxi(col-1,0))
			var along := _point(mini(axes.size()-1,row+1)*COLS+col)-_point(maxi(0,row-1)*COLS+col)
			surface.set_normal(along.cross(across).normalized())
			surface.set_color(Color(groove[i],wear[i],mud[i],unpaved[i]))
			surface.set_uv(Vector2((col-16)*WIDTH_STEP,route.forest_offsets[row]))
			surface.add_vertex(_point(i))
	for row in end-start:
		for col in COLS-1:
			var i := row*COLS+col
			for index: int in [i,i+1,i+COLS+1,i,i+COLS+1,i+COLS]:
				surface.add_index(index)
	var mesh := surface.commit()
	chunks[chunk_id].mesh = mesh
	var shape := chunks[chunk_id].get_child(0).get_child(0) as CollisionShape3D
	shape.shape = mesh.create_trimesh_shape()

func lateral_at(contact: Vector3,row: int) -> float:
	return Vector2(contact.x-route.forest[row].x,contact.z-route.forest[row].z).dot(axes[row])

func _column(contact: Vector3,row: int) -> int:
	return clampi(roundi(lateral_at(contact,row)/WIDTH_STEP)+16,0,COLS-1)

func _stamp(contact: Vector3, middle: int, amount: float) -> void:
	for row in range(maxi(0,middle-1),mini(axes.size(),middle+2)):
		var c := _column(contact,row)
		for col in range(maxi(0,c-2),mini(COLS,c+3)):
			var i := row*COLS+col
			if unpaved[i]<.3:
				continue
			var delta := Vector2(vertices[i].x-contact.x,vertices[i].z-contact.z)
			var across := axes[row]
			var d2 := Vector2(delta.dot(across)/.32,delta.cross(across)/.57).length_squared()
			if d2 >= 1.0 or wear[i] >= 1.0:
				continue
			wear[i] = minf(1.0,wear[i]+amount*(1.0-d2))
			dirty[mini(chunks.size()-1,floori(row/float(CHUNK)))] = true
			if row>0 and row%CHUNK==0:
				dirty[floori(row/float(CHUNK))-1] = true

func _physics_process(dt: float) -> void:
	if not is_instance_valid(vehicle) or not vehicle.occupied:
		last.fill(Vector3.INF)
		return
	var resistance := 0.0
	var wheels: Array = [vehicle.front_left_wheel,vehicle.front_right_wheel,vehicle.rear_left_wheel,vehicle.rear_right_wheel]
	for i in wheels.size():
		var wheel = wheels[i]
		if not wheel.has_tire_contact() or not wheel.last_collider.is_in_group("LoggingRut"):
			last[i] = Vector3.INF
			travel[i] = 0.0
			continue
		var contact: Vector3 = wheel.last_collision_point
		var row: int = route.closest_row(Vector2(contact.x,contact.z),true)
		if row < 0:
			continue
		var delta := 0. if last[i]==Vector3.INF else minf(.9,contact.distance_to(last[i]))
		last[i] = contact
		var slip := minf(6.,absf(wheel.spin_velocity_diff))
		travel[i] += delta + slip*dt*.16
		if travel[i] >= .11:
			_stamp(contact,row,minf(.40,travel[i]*.78))
			travel[i] = 0.
		var col := _column(contact,row)
		var idx := row*COLS+col
		resistance += mud[idx]*(.40+.60*groove[idx])*(1.-wear[idx]*.43)
	var velocity: Vector3 = vehicle.linear_velocity.slide(Vector3.UP)
	if resistance>.01 and velocity.length_squared()>.0004:
		vehicle.apply_central_force(-velocity.normalized()*vehicle.mass*resistance*.48*smoothstep(.02,.48,velocity.length()))
	elapsed += dt
	if elapsed >= REFRESH:
		elapsed = 0.
		for id: int in dirty:
			_rebuild(id)
		dirty.clear()
