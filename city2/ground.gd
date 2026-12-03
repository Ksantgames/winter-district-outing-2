extends Node3D

const Survey := preload("res://city2/survey.gd")
const SnowProfile := preload("res://city2/snow_profile.gd")
const SURFACE := preload("res://city2/surface.gdshader")
const GRIT := preload("res://fiction/materials/winter_concrete_surface.png")
const ASPHALT_DETAIL := preload("res://visual_lab/art/materials/asphalt07_normal.jpg")
const CONCRETE_DETAIL := preload("res://visual_lab/art/materials/worn-concrete_normal.png")
const CELL_STEP := 3.0
const CELLS := 18
const CHUNK := CELL_STEP*CELLS
const PAVEMENT_LIFT := .064
const ASPHALT_FILM := .008
const MARKING_FILM := .014

var survey:Survey
var snow_layer:=Node3D.new()
var road_layer:=Node3D.new()
var ground_layer:=Node3D.new()
var ground:ShaderMaterial
var snow:ShaderMaterial
var asphalt:ShaderMaterial
var gravel:ShaderMaterial
var concrete:ShaderMaterial
var local_asphalt:ShaderMaterial
var compacted_walk:ShaderMaterial
var scorched_ground:ShaderMaterial
var paint:ShaderMaterial
var rubber:=StandardMaterial3D.new()
var snow_profile:SnowProfile
var plowed_zones:PackedVector3Array
var ground_heights:Dictionary[Vector2i,float]={}
var walk_finish_count:=0

func construct(source:Survey,profile:SnowProfile) -> void:
	survey=source
	snow_profile=profile
	if survey.artifact_city:
		var centre:=survey.world([825.,563.])
		plowed_zones.append(Vector3(centre.x,centre.y,23.))
	snow_layer.name="SnowLayer"
	road_layer.name="StreetSurfaces"
	ground_layer.name="Terrain"
	add_child(ground_layer)
	add_child(road_layer)
	add_child(snow_layer)
	ground=_material(0,preload("res://relay/assets/logging_slush_albedo.png"))
	snow=_material(1,preload("res://visual_lab/vendor/ambientcg_snow004/Snow004_1K-JPG_Color.jpg"))
	snow.set_shader_parameter(&"snow_depth",profile.surface_depth)
	asphalt=_material(2,preload("res://fiction/materials/winter_asphalt_color.jpg"))
	gravel=_material(3,preload("res://relay/assets/logging_slush_albedo.png"))
	concrete=_material(4,preload("res://fiction/materials/winter_concrete_color.jpg"))
	local_asphalt=_material(5,preload("res://fiction/materials/winter_asphalt_color.jpg"))
	compacted_walk=_material(8,preload("res://relay/assets/logging_slush_albedo.png"))
	scorched_ground=_material(10,preload("res://relay/assets/logging_slush_albedo.png"))
	paint=_material(9,preload("res://fiction/materials/winter_asphalt_color.jpg"))
	rubber.albedo_color=Color("#24262a")
	rubber.roughness=.94
	var mouth:=_logging_mouth()
	survey._register_paved_parcel(mouth)
	_terrain()
	for line in survey.roads:
		_street(line)
	for junction in survey.junctions:
		_intersection(junction)
	apron("LoggingRoutePavedMouth",mouth,ASPHALT_FILM+.001,asphalt,&"asphalt",true)

func _material(kind:int,texture:Texture2D) -> ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=SURFACE
	mat.set_shader_parameter(&"surface",kind)
	mat.set_shader_parameter(&"finish",texture)
	mat.set_shader_parameter(&"grit",GRIT)
	mat.set_shader_parameter(&"sleet",preload("res://relay/assets/relay_slush.jpg"))
	mat.set_shader_parameter(&"surface_normal",ASPHALT_DETAIL if kind in [2,5] else CONCRETE_DETAIL)
	mat.set_shader_parameter(&"station_centre",Vector2(246.,-71.))
	return mat

func terrain_at(p:Vector2) -> float:
	var cell:=Vector2i((p/CELL_STEP).floor())
	return _cell_height(cell,p)

func _underlay(p:Vector2,road:Vector4) -> float:
	var base:=survey.height(p,road)
	var site:=survey.foundation_near(p)
	var edge:=road.x-road.y
	var parcel:=survey.is_paved_parcel(p)
	var dirt:=road.w>.5
	if dirt:
		var paved:=survey.paved_axis_near(p)
		var paved_edge:=p.distance_to(Vector2(paved.x,paved.y))-paved.z if paved.is_finite() else INF
		dirt=not parcel and paved_edge>2.65
		edge=minf(edge,paved_edge)
	if parcel:
		base=lerpf(base,survey.road_level(p)+PAVEMENT_LIFT,smoothstep(1.0,5.5,site.x))
	if is_finite(road.x):
		var cut:=.187*(1.-smoothstep(1.62,3.26,road.x)) if dirt else 0.
		var support_level:=road.z+PAVEMENT_LIFT-cut
		var shoulder:=smoothstep(1.18,7.4,edge) if dirt else smoothstep(2.85,15.4,edge)
		base=lerpf(support_level,base,shoulder)
	if is_finite(site.x):
		var setback:=smoothstep(1.85,10.2,edge)
		var apron:=1.-smoothstep(.85,5.8,site.x)
		base=lerpf(base,site.y,setback*apron)
	var interior:=survey.indoor_cut(p)
	var flooring:=1.-smoothstep(1.40,3.9,interior.x)
	base=lerpf(base,minf(base,interior.y-.087),flooring)
	return base

func height_at(p:Vector2) -> float:
	return terrain_at(p)

func contact_surface(at:Vector3) -> StringName:
	var p:=Vector2(at.x,at.z)
	var road:=survey.road_near(p)
	if survey.is_paved_parcel(p) or (road.w<.5 and road.x<=road.y+.10):
		return &"Road"
	if road.w>.5 and road.x<road.y+.10:
		var paved:=survey.paved_axis_near(p)
		if paved.is_finite() and p.distance_to(Vector2(paved.x,paved.y))<paved.z+.10:
			return &"Road"
		return &"PackedSnow"
	return &"Snow"

func _height_vertex(index:Vector2i) -> float:
	if not ground_heights.has(index):
		var p:=Vector2(index)*CELL_STEP
		ground_heights[index]=_underlay(p,survey.road_near(p))
	return ground_heights[index]

func _cell_height(cell:Vector2i,p:Vector2) -> float:
	var fraction:=p/CELL_STEP-Vector2(cell)
	var b:=_height_vertex(cell+Vector2i.RIGHT)
	var c:=_height_vertex(cell+Vector2i.DOWN)
	if fraction.x+fraction.y<=1.:
		var a:=_height_vertex(cell)
		return a+(b-a)*fraction.x+(c-a)*fraction.y
	var d:=_height_vertex(cell+Vector2i.ONE)
	return d+(c-d)*(1.-fraction.x)+(b-d)*(1.-fraction.y)

func _near_study(pt:Vector2,outline:PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(pt,outline):
		return true
	for i in outline.size():
		if pt.distance_squared_to(Geometry2D.get_closest_point_to_segment(pt,outline[i],outline[(i+1)%outline.size()]))<105.*105.:
			return true
	return false

func _terrain() -> void:
	var rect:=survey.bounds().grow(104.)
	var low:=Vector2i((rect.position/CHUNK).floor())
	var high:=Vector2i((rect.end/CHUNK).ceil())
	for z in range(low.y,high.y):
		for x in range(low.x,high.x):
			var start:=Vector2(x,z)*CHUNK
			var centre:=start+Vector2.ONE*CHUNK*.5
			if not _near_study(centre,survey.city_boundary) and not _near_study(centre,survey.route_boundary):
				continue
			_tile(start,Vector2i(x,z))

func _tile(start:Vector2,index:Vector2i) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in CELLS+1:
		for x in CELLS+1:
			var p:=start+Vector2(x,z)*CELL_STEP
			var road:=survey.road_near(p)
			var y:=_height_vertex(index*CELLS+Vector2i(x,z))
			var snowfall:=smoothstep(-.85,2.4,road.x-road.y)
			if survey.is_paved_parcel(p) or survey.garage_grade_weight(p,2.)>.92:
				snowfall*=.27
			snowfall*=smoothstep(1.3,3.8,survey.indoor_cut(p).x)
			var layer:=snowfall*(snow_profile.cover+snow_profile.cover_variation*survey.noise.get_noise_2d(p.x*.62+702.,p.y*.62))
			for clear in plowed_zones:
				layer*=smoothstep(clear.z-3.4,clear.z+1.6,p.distance_to(Vector2(clear.x,clear.y)))
			st.set_color(Color(layer,0.,0.))
			st.add_vertex(Vector3(p.x-start.x,y,p.y-start.y))
	for z in CELLS:
		for x in CELLS:
			var a:=z*(CELLS+1)+x
			var b:=a+1
			var c:=a+CELLS+1
			var d:=c+1
			for j:int in [a,b,c,b,d,c]:
				st.add_index(j)
	st.generate_normals()
	var geometry:=st.commit()
	var land:=_view("Ground_%d_%d"%[index.x,index.y],geometry,ground,ground_layer)
	land.position=Vector3(start.x,0.,start.y)
	_collide(land,&"Snow",&"snow")
	land.get_child(0).set_meta(&"surface_at_contact",contact_surface)
	var overlay:=_view("Cover_%d_%d"%[index.x,index.y],geometry,snow,snow_layer)
	overlay.position=land.position
	overlay.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _street(line:Dictionary) -> void:
	var path:PackedVector2Array=line.points
	var half:float=line.half
	var kind:String=line.type
	var dirt:=kind=="dirt"
	var foot:=kind=="path"
	var crown:=PackedFloat32Array([-1.,0.,1.])
	if not dirt:
		var strip:=_ribbon(path,crown,half,0.,PAVEMENT_LIFT,false,not foot)
		var finish:=concrete if foot else local_asphalt if kind in ["local","driveway","collector"] else asphalt
		strip=_drape(strip,snow_profile.surface_depth+.012 if foot else ASPHALT_FILM)
		var view:=_view(line.id,strip,finish,road_layer)
		view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if kind in ["arterial","highway"] or (kind=="collector" and half>=2.95):
		_mark_traffic_lanes(line)
	for side:float in [-1.,1.]:
		if kind in ["arterial","collector"]:
			_sidewalk(path,line.id,side*(half+1.26))
		if foot:
			continue
		var shoulder:=.98 if dirt else 3.65 if kind in ["arterial","collector"] else 2.98
		var offset:=side*(half+shoulder)
		var bank:=_ribbon(path,PackedFloat32Array([-1.,-.42,.14,.56,1.]),.92,offset,.012,true,false)
		var drift:=_view(line.id+"_drift",bank,snow,snow_layer)
		drift.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _mark_traffic_lanes(line:Dictionary) -> void:
	var points:PackedVector2Array=line.points
	var paint_strokes:=SurfaceTool.new()
	paint_strokes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile:=PackedFloat32Array([-1.,1.])
	var double_center:bool=survey.artifact_city and line.type in ["highway","arterial"]
	var period_m:=6.0 if survey.artifact_city else 8.4
	var dash_m:=2.4 if survey.artifact_city else 3.1
	var lane_offsets:Array[float]=[0.]
	if line.lanes==4:
		lane_offsets=[-float(line.half)*.5,float(line.half)*.5]
	elif double_center:
		lane_offsets=[]
	var distance:=0.
	var painted:=false
	for i in range(1,points.size()):
		var a:=points[i-1]
		var b:=points[i]
		var length:=a.distance_to(b)
		if length<.001:
			continue
		var mid:=(a+b)*.5
		var gaps:=false
		for junction:Dictionary in survey.junctions:
			if mid.distance_squared_to(junction.at)<8.7*8.7:
				gaps=true
				break
		if line.id=="highway" and mid.distance_squared_to(survey.road("track").points[-1])<10.*10.:
			gaps=true
		if not gaps:
			var segment:=PackedVector2Array([a,b])
			if double_center:
				for offset:float in [-.102,.102]:
					paint_strokes.append_from(_ribbon(segment,profile,.049,offset,PAVEMENT_LIFT,false,true),0,Transform3D.IDENTITY)
					painted=true
			var period:=floorf(distance/period_m)*period_m
			for dash_start:float in [period,period+period_m]:
				var start:=maxf(dash_start-distance,0.)
				var end:=minf(dash_start+dash_m-distance,length)
				if end-start>.01:
					var dash:=PackedVector2Array([a.lerp(b,start/length),a.lerp(b,end/length)])
					for offset:float in lane_offsets:
						paint_strokes.append_from(_ribbon(dash,profile,.056,offset,PAVEMENT_LIFT,false,true),0,Transform3D.IDENTITY)
						painted=true
			if line.type in ["highway","arterial"]:
				for side:float in [-1.,1.]:
					var border:float=side*(float(line.half)-.69)
					paint_strokes.append_from(_ribbon(segment,profile,.058,border,PAVEMENT_LIFT,false,true),0,Transform3D.IDENTITY)
					painted=true
		distance+=length
	if painted:
		var surface:=_view(String(line.id)+"_lane_marks",_drape(paint_strokes.commit(),MARKING_FILM),paint,road_layer)
		surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _sidewalk(path:PackedVector2Array,id:String,offset:float) -> void:
	var run_start:=0
	for i in path.size():
		var along:=(path[mini(path.size()-1,i+1)]-path[maxi(0,i-1)]).normalized()
		var middle:=path[i]+along.orthogonal()*offset
		var road:=survey.road_near(middle)
		var skip:=road.x-road.y<.82
		if not skip and i<path.size()-1:
			continue
		if i-run_start>=2:
			var segment:=path.slice(run_start,i if skip else i+1)
			var walk:=_ribbon(segment,PackedFloat32Array([-1.,1.]),1.04,offset,0.,false,true)
			_view(id+"_walk",_drape(walk,.055),concrete,road_layer)
			var edge:=offset-signf(offset)*1.046
			var curb:=_ribbon(segment,PackedFloat32Array([-1.,1.]),.065,edge,0.,false,true)
			_view(id+"_curb",_drape(curb,.084),concrete,road_layer)
		run_start=i+1

func _intersection(row:Dictionary) -> void:
	var center:Vector2=row.at
	var edge_points:=PackedVector2Array([center])
	var major:=false
	for id:String in row.roads:
		var road:=survey.road(id)
		if road.is_empty() or road.type=="path":
			continue
		major=major or road.type in ["arterial","highway"]
		var knots:PackedVector2Array=road.points
		var closest:=0
		for i in knots.size():
			if knots[i].distance_squared_to(center)<knots[closest].distance_squared_to(center):
				closest=i
		for sign_value:int in [-1,1]:
			var next:=clampi(closest+3*sign_value,0,knots.size()-1)
			if next==closest:
				continue
			var axis:=(knots[next]-knots[closest]).normalized()
			var width:=minf(float(road.half),5.2)
			var shoulder:=axis.orthogonal()*width
			var extension:=minf(width*.62,2.7)
			edge_points.append(center+axis*extension+shoulder)
			edge_points.append(center+axis*extension-shoulder)
	if edge_points.size()>4:
		var hull:=Geometry2D.convex_hull(edge_points)
		if hull.size()>=4:
			hull.resize(hull.size()-1)
			apron("Junction_"+row.id,hull,ASPHALT_FILM+.001,asphalt if major else local_asphalt,&"asphalt",true)

func _logging_mouth() -> PackedVector2Array:
	var track:Dictionary=survey.road("track")
	var dirt:PackedVector2Array=track.points
	var highway:Dictionary=survey.road("highway")
	var knots:PackedVector2Array=highway.points
	var centre:=dirt[-1]
	var index:=0
	for i in knots.size():
		if knots[i].distance_squared_to(centre)<knots[index].distance_squared_to(centre):
			index=i
	var highway_axis:=(knots[mini(index+3,knots.size()-1)]-knots[maxi(index-3,0)]).normalized()
	var outward:=(dirt[-10]-centre).normalized()
	var shore:=highway_axis.orthogonal()
	if shore.dot(outward)<0.:
		shore=-shore
	var verge:=centre+shore*(float(highway.half)-.13)
	var width:float=track.half
	var side:=outward.orthogonal()
	var entrance:=centre+outward*13.4
	var points:=PackedVector2Array([verge-highway_axis*(width+2.35),
		entrance+side*width,entrance-side*width,verge+highway_axis*(width+2.35)])
	var outline:=Geometry2D.convex_hull(points)
	outline.resize(outline.size()-1)
	return outline

func _ribbon(path:PackedVector2Array,profile:PackedFloat32Array,half:float,offset:float,lift:float,
		bank:bool,paved:bool,profile_uv:=false) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length:=0.
	if profile_uv:
		for i:int in range(1,path.size()):
			length+=path[i-1].distance_to(path[i])
	var distance:=0.
	for i in path.size():
		var middle:=path[i]
		var before:=path[maxi(0,i-1)]
		var after:=path[mini(path.size()-1,i+1)]
		var ahead:=(after-before).normalized()
		var side:=Vector2(-ahead.y,ahead.x)
		if profile_uv:
			distance+=middle.distance_to(before)
		for across in profile:
			var pt:=middle+side*(offset+across*half)
			var y:=(survey.road_level(pt) if paved else height_at(pt))+lift
			if bank:
				var corridor:=survey.road_near(pt)
				var wave:=survey.noise.get_noise_2d(pt.x*3.,pt.y*3.)
				var lateral_mask:=smoothstep(.20,1.8,corridor.x-corridor.y)
				if survey.is_paved_parcel(pt):
					lateral_mask=0.
				lateral_mask*=smoothstep(.45,3.6,survey.indoor_cut(pt).x)
				lateral_mask*=smoothstep(.3,2.1,survey.foundation_near(pt).x)
				var ridge:=maxf(0.,1.-absf(across))*lateral_mask
				y+=ridge*ridge*snow_profile.bank_height*(.18+.82*pow(clampf(wave+.60,0.,1.),1.8))
				st.set_color(Color(lateral_mask*.83,0.,0.))
			else:
				st.set_color(Color.BLACK)
			if profile_uv:
				st.set_uv(Vector2(across,minf(distance,length-distance)))
			st.add_vertex(Vector3(pt.x,y,pt.y))
	for i in range(1,path.size()):
		for j in range(1,profile.size()):
			var a:=(i-1)*profile.size()+j-1
			var b:=a+1
			var c:=i*profile.size()+j-1
			var d:=c+1
			for v:int in [a,c,b,b,c,d]:
				st.add_index(v)
	st.generate_normals()
	return st.commit()

func apron(id:String,vertices:PackedVector2Array,offset:float,finish:Material,
		impact_surface:=&"concrete",graded_pavement:=false) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var indices:=Geometry2D.triangulate_polygon(vertices)
	if indices.is_empty():
		return
	for index:int in indices:
		var p:=vertices[index]
		st.add_vertex(Vector3(p.x,0.,p.y))
	var height:=offset if graded_pavement else maxf(offset,snow_profile.surface_depth+.012)
	var view:=_view(id,_drape(st.commit(),height),finish,road_layer)
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not graded_pavement:
		_collide(view,&"Road",impact_surface)

func entrance_grade(id:String,sill:Vector2,outward:Vector2,width:float,floor_y:float) -> void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lateral:=Vector2(-outward.y,outward.x)
	var depths:=[-.45,0.,.55,1.25,2.1,3.0,4.0]
	for depth:float in depths:
		for side:float in [-1.,1.]:
			var p:=sill+outward*depth+lateral*side*width*.5
			var grade:=lerpf(floor_y+.010,terrain_at(p)-.008,smoothstep(.35,4.,depth))
			st.add_vertex(Vector3(p.x,grade,p.y))
	for row:int in range(1,depths.size()):
		var a:=(row-1)*2
		for index:int in [a,a+2,a+1,a+1,a+2,a+3]:
			st.add_index(index)
	st.generate_normals()
	var ramp:=_view(id,st.commit(),concrete,road_layer)
	_collide(ramp,&"Road",&"concrete")

func crossing(id:String,at:Vector2,direction:Vector2,road_width:float) -> void:
	var side:=direction.orthogonal()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for slot in range(-floori(road_width*.59),floori(road_width*.59)+1):
		var middle:=at+side*float(slot)*.84
		var mesh:=_ribbon(PackedVector2Array([middle-direction*1.35,middle,middle+direction*1.35]),
			PackedFloat32Array([-1.,1.]),.21,0.,.109,false,true)
		st.append_from(mesh,0,Transform3D.IDENTITY)
	var view:=_view(id,_drape(st.commit(),MARKING_FILM),paint,road_layer)
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func edge_marks(id:String,axis:PackedVector2Array,offsets:Vector2) -> void:
	var layout:=PackedFloat32Array([-1.,1.])
	for offset:float in [offsets.x,offsets.y]:
		var line:=_ribbon(axis,layout,.073,offset,.10,false,true)
		var view:=_view(id,_drape(line,MARKING_FILM),paint,road_layer)
		view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func road_bar(id:String,a:Vector2,b:Vector2,thickness:=.14,offset:=MARKING_FILM+.001) -> void:
	var stripe:=_ribbon(PackedVector2Array([a,b]),PackedFloat32Array([-1.,1.]),thickness*.5,0.,PAVEMENT_LIFT,false,true)
	var view:=_view(id,_drape(stripe,offset),paint,road_layer)
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func tyre_trace(id:String,axis:PackedVector2Array,width:float,intensity:=1.) -> void:
	if axis.size()<2:
		return
	var ribbon:=_ribbon(axis,PackedFloat32Array([-1.,1.]),width*.5,0.,0.,false,true)
	var finish:=rubber
	if intensity<.99:
		finish=rubber.duplicate() as StandardMaterial3D
		finish.albedo_color=Color("#54565b").lerp(rubber.albedo_color,clampf(intensity,0.,1.))
	var view:=_view(id,_drape(ribbon,MARKING_FILM-.002),finish,road_layer)
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func pedestrian_link(id:String,axis:PackedVector2Array,half:float) -> void:
	var mesh:=_ribbon(axis,PackedFloat32Array([-1.,0.,1.]),half,0.,.068,false,false,true)
	var lift:=snow_profile.surface_depth+.016+float(walk_finish_count)*.000025
	walk_finish_count+=1
	var walk:=_view(id,_drape(mesh,lift,true),compacted_walk,road_layer)
	walk.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func soot_patch(at:Vector2,along:Vector2) -> void:
	var axis:=PackedVector2Array([at-along*2.7,at,at+along*2.9])
	var mesh:=_ribbon(axis,PackedFloat32Array([-1.,0.,1.]),1.85,0.,0.,false,true,true)
	var patch:=_view("OldEngineFireScorch",_drape(mesh,snow_profile.surface_depth+.018,true),scorched_ground,road_layer)
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _drape(source:Mesh,lift:float,profile_uv:=false) -> ArrayMesh:
	# Split the finish along the terrain's triangle edges. The finish stays on
	# the collision surface even when the verge changes slope between samples.
	var faces:=source.get_faces()
	var uvs:=PackedVector2Array()
	var indices:=PackedInt32Array()
	if profile_uv:
		var data:=source.surface_get_arrays(0)
		uvs=data[Mesh.ARRAY_TEX_UV]
		indices=data[Mesh.ARRAY_INDEX]
	var finish:=SurfaceTool.new()
	finish.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,faces.size(),3):
		var a:=Vector2(faces[i].x,faces[i].z)
		var b:=Vector2(faces[i+1].x,faces[i+1].z)
		var c:=Vector2(faces[i+2].x,faces[i+2].z)
		var subject:=PackedVector2Array([a,b,c])
		var tex:=PackedVector2Array()
		if profile_uv:
			for j:int in range(i,i+3):
				tex.append(uvs[indices[j]])
		var lo:=Vector2i((a.min(b).min(c)/CELL_STEP).floor())
		var hi:=Vector2i((a.max(b).max(c)/CELL_STEP).floor())
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var cell:=Vector2i(x,z)
				var start:=Vector2(cell)*CELL_STEP
				var east:=start+Vector2(CELL_STEP,0.)
				var south:=start+Vector2(0.,CELL_STEP)
				var end:=start+Vector2.ONE*CELL_STEP
				_drape_triangle(finish,subject,PackedVector2Array([start,east,south]),cell,lift,tex)
				_drape_triangle(finish,subject,PackedVector2Array([east,end,south]),cell,lift,tex)
	finish.index()
	finish.generate_normals()
	return finish.commit()

func _drape_triangle(finish:SurfaceTool,subject:PackedVector2Array,clip:PackedVector2Array,
		cell:Vector2i,lift:float,tex:PackedVector2Array) -> void:
	var remaining:=subject
	for i in 3:
		if remaining.size()<3:
			return
		var a:=clip[i]
		var edge:=clip[(i+1)%3]-a
		var output:=PackedVector2Array()
		var previous:=remaining[-1]
		var previous_distance:=edge.cross(previous-a)
		for p:Vector2 in remaining:
			var distance:=edge.cross(p-a)
			if (previous_distance>=0.) != (distance>=0.):
				output.append(previous.lerp(p,previous_distance/(previous_distance-distance)))
			if distance>=0.:
				output.append(p)
			previous=p
			previous_distance=distance
		remaining=output
	var longitudinal:=subject[1]-subject[0]
	var transverse:=subject[2]-subject[0]
	var area:=longitudinal.cross(transverse)
	for i in range(2,remaining.size()):
		var a:=remaining[0]
		var b:=remaining[i-1]
		var c:=remaining[i]
		if absf((b-a).cross(c-a))<.00001:
			continue
		for p:Vector2 in [a,b,c]:
			if not tex.is_empty():
				var d:=p-subject[0]
				var u:=d.cross(transverse)/area
				var v:=longitudinal.cross(d)/area
				finish.set_uv(tex[0]+(tex[1]-tex[0])*u+(tex[2]-tex[0])*v)
			finish.add_vertex(Vector3(p.x,_cell_height(cell,p)+lift,p.y))

func _view(label:String,mesh:Mesh,finish:Material,parent:Node3D) -> MeshInstance3D:
	var view:=MeshInstance3D.new()
	view.name=label
	view.mesh=mesh
	view.material_override=finish
	parent.add_child(view,true)
	return view

func _collide(view:MeshInstance3D,group:StringName,surface:StringName) -> void:
	view.create_trimesh_collision()
	var body:=view.get_child(0) as StaticBody3D
	body.add_to_group(group)
	body.set_meta(&"impact_surface",surface)
