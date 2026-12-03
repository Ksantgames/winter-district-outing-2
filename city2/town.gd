extends "res://relay/town.gd"

const Survey := preload("res://city2/survey.gd")
const Ground := preload("res://city2/ground.gd")
const StreetLife := preload("res://city2/street_life.gd")
const WINDOW := preload("res://city2/window.gdshader")
const KIT := "res://city2/assets/"
const GARAGE := preload("res://relay/cooperative_garage.gd")
const LoggingTrack := preload("res://relay/logging_track.gd")
const RoadHardware := preload("res://city2/road_hardware.gd")
const ArtifactDistrict := preload("res://city2/artifact_district.gd")

var survey:Survey
@export var snow_profile:Ground.SnowProfile=preload("res://city2/snow_profile.tres")
var ground_map:Ground
var street_life:StreetLife
var base_frame:Transform3D
var dispatch_board:Vector3
var fuel_point:Vector2
var fuel_bounds:Rect2
var dimensions:Dictionary={}
var prototype:Dictionary={}
var window_finish:ShaderMaterial
var stair_finish:ShaderMaterial
var build_spans:Array[Dictionary]=[]
var block_cells:Dictionary={}
var foundation_checks:Array[Dictionary]=[]
var rng:=RandomNumberGenerator.new()
var road_hardware:RoadHardware
var artifact_district:ArtifactDistrict

func _ready() -> void:
	survey=Survey.new()
	fuel_point=survey.world([825.,550.])
	fuel_bounds=survey.market_bounds.merge(survey._bounds(survey.parking_outline(survey.plan.parking[0])))
	_prepare_materials()
	_materials()
	for file:String in ["landmark_dimensions.json","roadside_details_dimensions.json"]:
		for row:Dictionary in JSON.parse_string(FileAccess.get_file_as_string(KIT+file)):
			dimensions[String(row.file).get_basename()]=Vector3(row.width_m,row.height_m,row.depth_m)
	ground_map=Ground.new()
	ground_map.name="SurveyedGround"
	add_child(ground_map)
	ground_map.construct(survey,snow_profile)
	_bound_route()
	var winter_track:=LoggingTrack.new()
	winter_track.build(self)
	_cooperative()
	_footprints()
	artifact_district=ArtifactDistrict.new()
	artifact_district.name="ArtifactDistrict"
	add_child(artifact_district)
	artifact_district.place(self)
	for yard in survey.approach_yards:
		ground_map.apron(yard.id,yard.outline,Ground.ASPHALT_FILM+.001,ground_map.local_asphalt,&"asphalt",true)
	road_hardware=RoadHardware.new()
	road_hardware.name="TrafficSignalsAndVergeProtection"
	add_child(road_hardware)
	road_hardware.construct(self)
	_landform_dressing()
	street_life=StreetLife.new()
	street_life.name="StreetLife"
	add_child(street_life)
	street_life.construct(self)
	_trees_from_plan()
	print("CITY2 WORLD ",artifact_district.building_count," artifact buildings, ",survey.roads.size()," road axes")

func _materials() -> void:
	window_finish=ShaderMaterial.new()
	window_finish.shader=WINDOW
	window_finish.set_shader_parameter(&"rooms",preload("res://relay/assets/relay_room_radiance.jpg"))
	window_finish.set_shader_parameter(&"grain",preload("res://fiction/materials/winter_concrete_surface.png"))
	stair_finish=window_finish.duplicate() as ShaderMaterial
	stair_finish.set_shader_parameter(&"stairwell",true)
	var stair_texture:="res://city2/assets/stairwell_radiance.jpg"
	if ResourceLoader.exists(stair_texture):
		stair_finish.set_shader_parameter(&"rooms",load(stair_texture))
	materials["frozen_turf"] = finish(Color("#576a57"),"")
	materials["markings"] = finish(Color("#b5b4a9"),"")
	materials["stone_base"] = finish(Color("#8f9289"),"concrete")
	materials["canopy_blue"] = finish(Color("#254e6e"),"")
	materials["civic_paving"] = finish(Color("#8f9296"),"concrete")

func height_at(x:float,z:float) -> float:
	return ground_map.height_at(Vector2(x,z))

func at(p:Vector2,offset:=0.) -> Vector3:
	return Vector3(p.x,height_at(p.x,p.y)+offset,p.y)

func _path(id:String) -> PackedVector3Array:
	var result:=PackedVector3Array()
	var line:=survey.road(id)
	for xy:Vector2 in line.points:
		result.append(at(xy,.052))
	return result

func _length(path:PackedVector3Array) -> float:
	var total:=0.
	for i in range(1,path.size()):
		total+=path[i-1].distance_to(path[i])
	return total

func _bound_route() -> void:
	drive_route=DriveRoute.new()
	drive_route.forest=_path("track")
	var highway:=_path("highway")
	var nearest:=0
	for i in highway.size():
		if highway[i].distance_squared_to(drive_route.forest[-1])<highway[nearest].distance_squared_to(drive_route.forest[-1]):
			nearest=i
	drive_route.bypass=highway.slice(nearest)
	drive_route.highway=drive_route.bypass.duplicate()
	var main:=_path("main")
	var entrance:=_path("mayak_access_791")
	var approach:=0
	for i in main.size():
		if main[i].distance_squared_to(entrance[0])<main[approach].distance_squared_to(entrance[0]):
			approach=i
	drive_route.highway.append_array(main.slice(1,approach+1))
	drive_route.highway.append_array(entrance.slice(1))
	for pixel:Array in [[805.,571.],[825.,571.]]:
		drive_route.highway.append(at(survey.world(pixel)))
	drive_route.length_forest=_length(drive_route.forest)
	drive_route.length_highway=_length(drive_route.highway)
	drive_route.forest_offsets=drive_route._index(drive_route.forest,drive_route.forest_index)
	drive_route.bypass_offsets=drive_route._index(drive_route.bypass,drive_route.highway_index)
	var fork:=drive_route.forest[-1]
	var map_roads:Array[PackedVector3Array]=[]
	for row in survey.roads:
		if row.type!="path":
			map_roads.append(_path(row.id))
	data={"markers":{"Junction":[fork.x,fork.y,fork.z]},"drive_forest":drive_route.forest,
		"drive_highway":drive_route.highway,"drive_lengths":Vector2(drive_route.length_forest,drive_route.length_highway),
		"survey_roads":map_roads,"survey_bounds":survey.bounds(),"highway":[]}

func asset(id:String) -> PackedScene:
	if not prototype.has(id):
		var path:=KIT+id+".glb"
		prototype[id]=load(path) if ResourceLoader.exists(path) else null
	return prototype[id]

func _model(id:String,label:String,location:Vector3,yaw:float,dimensions_xz:Vector2,
		parent:Node3D=null) -> Node3D:
	var source:=asset(id)
	if not source:
		return null
	var frame:=Node3D.new()
	frame.name=label
	frame.position=location
	frame.rotation.y=-yaw
	(parent if parent else self).add_child(frame,true)
	var art:=source.instantiate() as Node3D
	var size:Vector3=dimensions[id]
	art.scale=Vector3(dimensions_xz.x/size.x,1.,dimensions_xz.y/size.z)
	frame.add_child(art)
	return frame

func _model_elevation(a:Vector2,b:Vector2,depth:float) -> Vector2:
	var side:=(b-a).normalized().orthogonal()*depth*.5
	var high:=-INF
	var low:=INF
	for p:Vector2 in [a+side,a-side,b+side,b-side,(a+b)*.5]:
		var y:=height_at(p.x,p.y)
		high=maxf(high,y)
		low=minf(low,y)
	return Vector2(low,high)

func _foundation(id:String,center:Vector2,yaw:float,footprint:Vector2,base:float,lowest:float,height:float) -> void:
	var frame:=Node3D.new()
	frame.name=id+"_Footing"
	frame.position=Vector3(center.x,base,center.y)
	frame.rotation.y=-yaw
	add_child(frame,true)
	var footing_depth:=maxf(.42,base-lowest+.07)
	var bounds:=Vector3(footprint.x,height+footing_depth,footprint.y)
	_box_collision(frame,bounds,Vector3.UP*(height-footing_depth)*.5,&"concrete")
	var rim:=SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half:=footprint*.5-Vector2.ONE*.014
	var corners:=PackedVector2Array([Vector2(-half.x,-half.y),Vector2(half.x,-half.y),
		Vector2(half.x,half.y),Vector2(-half.x,half.y)])
	var deepest:=0.
	var highest:=0.
	var high_point:=Vector2.ZERO
	for i in 4:
		var a:=corners[i]
		var b:=corners[(i+1)%4]
		var count:=maxi(2,ceili(a.distance_to(b)/2.4))
		for j in count:
			var m:=a.lerp(b,float(j)/count)
			var n:=a.lerp(b,float(j+1)/count)
			var pm:=center+m.rotated(yaw)
			var pn:=center+n.rotated(yaw)
			var low_m:=height_at(pm.x,pm.y)-base
			var low_n:=height_at(pn.x,pn.y)-base
			deepest=maxf(deepest,maxf(-low_m,-low_n))
			if maxf(low_m,low_n)>highest:
				highest=maxf(low_m,low_n)
				high_point=pm if low_m>low_n else pn
			var ma:=Vector3(m.x,.006,m.y)
			var na:=Vector3(n.x,.006,n.y)
			var mb:=Vector3(m.x,minf(-.16,low_m-.045),m.y)
			var nb:=Vector3(n.x,minf(-.16,low_n-.045),n.y)
			for pt:Vector3 in [ma,mb,na,mb,nb,na]:
				rim.set_uv(Vector2(pt.x+pt.z,pt.y))
				rim.add_vertex(pt)
	rim.generate_normals()
	var view:=MeshInstance3D.new()
	view.mesh=rim.commit()
	view.material_override=materials.stone_base
	frame.add_child(view)
	foundation_checks.append({"id":id,"exposed":deepest,"buried":highest,
		"highest_point":str(high_point),"base":base,
		"street":str(survey.road_near(high_point)) if highest>.43 else "",
		"site":str(survey.foundation_near(high_point)) if highest>.43 else ""})
	var cover:={"at":center,"half":footprint*.5,"yaw":yaw}
	build_spans.append(cover)
	var extent:=Vector2.ONE*footprint.length()*.5
	for key in survey._each_cell(Rect2(center-extent,extent*2.)):
		if not block_cells.has(key):
			block_cells[key]=[]
		block_cells[key].append(cover)

func occupied(p:Vector2,margin:=0.) -> bool:
	var key:=Vector2i((p/Survey.CELL).floor())
	for span:Dictionary in block_cells.get(key,[]):
		if span.has("outline"):
			if span.bounds.grow(margin).has_point(p) and survey._outline_distance(p,span.outline)<margin:
				return true
			continue
		var local:Vector2=(p-span.at).rotated(-float(span.yaw))
		var extent:Vector2=span.half+Vector2.ONE*margin
		if absf(local.x)<extent.x and absf(local.y)<extent.y:
			return true
	return false

func register_city_footprint(outline:PackedVector2Array) -> void:
	var bounds:=survey._bounds(outline)
	var span:={"outline":outline,"bounds":bounds}
	build_spans.append(span)
	for key in survey._each_cell(bounds.grow(5.)):
		if not block_cells.has(key):
			block_cells[key]=[]
		block_cells[key].append(span)

func _footprints() -> void:
	for row:Dictionary in survey.plan.approach.sites:
		if row.kind not in ["fire_station","industrial_hall","utility"]:
			continue
		var center:=survey.world(row.at,true)
		var size:=Survey.point(row.size)*survey.approach_scale
		var heading:=survey.bearing(row,true)
		var axis:=Vector2.RIGHT.rotated(heading)*size.x*.5
		if row.kind!="utility":
			axis=-axis
		_civic_segment(row.id,center-axis,center+axis,size.y,row.kind)

func _civic_segment(id:String,a:Vector2,b:Vector2,depth:float,kind:String) -> void:
	var size:=Vector2(a.distance_to(b),depth)
	if minf(size.x,size.y)<2.:
		return
	var center:=(a+b)*.5
	var yaw:=(b-a).angle()
	var elevation:=_model_elevation(a,b,depth)
	var file:="industrial_hall"
	match kind:
		"fire_station": file="fire_station"
		"utility": file="garage_row_06" if size.x>13. else "school_wing"
	var h:float=dimensions[file].y
	var base:float=survey.foundation_levels.get(id,elevation.y)
	var model:=_model(file,id,Vector3(center.x,base,center.y),yaw,size)
	if model:
		_foundation(id,center,yaw,size,base,elevation.x,h*.84)

func _landform_dressing() -> void:
	var forest_rocks:=Node3D.new()
	forest_rocks.name="ApproachGraniteOutcrops"
	add_child(forest_rocks)
	for row:Dictionary in survey.plan.approach.rocks:
		var centre:=survey.world(row.at,true)
		var spread:=Survey.point(row.size)*survey.approach_scale
		var yaw:=survey.bearing(row,true)
		for i in 6:
			var column:=float(i%3)-1.
			var offset:=Vector2(column*.21*spread.x,(-.17 if i<3 else .18)*spread.y)
			var p:=centre+offset.rotated(yaw)
			var road:=survey.road_near(p)
			if road.x<road.y+8.:
				continue
			var file:="granite_spur" if i%2==0 else "granite_spur_b"
			var model:=_model(file,"GraniteOutcrop",at(p,-.32),yaw+sin(float(i))*1.18,spread*.33,forest_rocks)
			if model:
				model.scale.y=clampf(spread.y*.11,1.10,4.7)

func _cooperative() -> void:
	var y:=survey.garage_frame.origin.y
	var garage:=GARAGE.new()
	garage.name="CooperativeGarage"
	garage.breakable_glass=true
	garage.room_layout=JSON.parse_string(FileAccess.get_file_as_string(KIT+"garage_layout_city2.json"))
	base_frame=survey.garage_frame
	garage.transform=base_frame
	add_child(garage)
	garage.construct(materials)
	dispatch_board=garage.to_global(garage.dispatch_board)
	finish_lamp=garage.delivery_light
	for spec:Dictionary in survey.plan.approach.sites:
		if spec.kind!="garage_row":
			continue
		var middle:=survey.world(spec.at,true)
		var width:=float(spec.size[0])*survey.approach_scale
		var depth:=float(spec.size[1])*survey.approach_scale
		var heading:=survey.bearing(spec,true)
		var section_axis:=Vector2.RIGHT.rotated(heading)
		var gates:String=spec.get("gates","south")
		var gate_sides:Array[float]=[1.]
		if gates=="both":
			gate_sides=[-1.,1.]
		elif gates=="north":
			gate_sides=[-1.]
		var bay_depth:=(depth-.14)*.5 if gates=="both" else depth
		for side:float in gate_sides:
			# Leave clearance for the two roof overhangs where the backs meet.
			var bay_center:=middle+section_axis.orthogonal()*side*(depth-bay_depth)*.5
			var facing:=heading+PI if side>0. else heading
			for wing:int in [-1,1]:
				var segment:=width*.5
				var offset:=wing*width*.25
				if spec.id=="garage":
					# The reused service hall already occupies the west end of this row.
					if wing<0:
						continue
					var threshold:=12.36
					segment=width*.5-threshold
					offset=threshold+segment*.5
				var p:=bay_center+section_axis*offset
				var file:="garage_row_06" if (spec.id.hash()+int(side>0.))%2==0 else "garage_row_06_alt"
				var label:="%s_%s_%d"%[spec.id,"South" if side>0. else "North",wing]
				var model:=_model(file,label,Vector3(p.x,y,p.y),facing,Vector2(segment,bay_depth))
				if model:
					_box_collision(model,Vector3(segment,3.15,bay_depth),Vector3.UP*1.575,&"metal")
	data.survey_markers=[[Vector2(base_frame.origin.x,base_frame.origin.z),"ГСК «Север»"],
		[Vector2(drive_route.forest[-1].x,drive_route.forest[-1].z),"Выезд на трассу"],
		[survey.world(survey.feature("fire",true).at,true),"Пожарная часть"],
		[survey.world(survey.feature("industry",true).at,true),"Промзона"],
		[survey.world([Survey.OVERLOOK.x,Survey.OVERLOOK.y],true),"Вид на район"],[fuel_point,"ТЦ «Маяк»"]]

func _trees_from_plan() -> void:
	rng.seed=341714
	var art:Array[PackedScene]=[SPRUCE_MID,SPRUCE_OPEN_MID,preload("res://relay/assets/relay_birch_mid.glb")]
	_track_verge_trees()
	var crest:=survey.world([Survey.OVERLOOK.x,Survey.OVERLOOK.y],true)
	var toward:=(survey.world([575.,580.])-crest).normalized()
	for row:Dictionary in survey.plan.approach.groves:
		var outline:=survey.polygon(row.area,true)
		var area:=survey._bounds(outline)
		var space:=maxf(3.5,float(row.spacing)*survey.approach_scale)
		for z in range(floori(area.position.y/space),ceili(area.end.y/space)):
			for x in range(floori(area.position.x/space),ceili(area.end.x/space)):
				var p:=Vector2(x+rng.randf_range(.15,.83),z+rng.randf_range(.15,.83))*space
				var depth:=(p-crest).dot(toward)
				var across:=absf((p-crest).cross(toward))
				if depth>-8. and depth<170. and across<12.+maxf(depth,0.)*.33:
					continue
				if Geometry2D.is_point_in_polygon(p,outline):
					street_life.queue_tree(p,rng.randf_range(.57,1.22),rng.randi_range(0,2))
	artifact_district.plant(street_life)
	var close:Array[PackedScene]=[SPRUCE,SPRUCE_OPEN,preload("res://relay/assets/relay_birch.glb")]
	street_life.bake_trees(art,close)

func _track_verge_trees() -> void:
	var line:=survey.road("track")
	var track:PackedVector2Array=line.points
	var distance:=0.
	var next:=19.
	for i:int in range(2,track.size()-10):
		distance+=track[i].distance_to(track[i-1])
		if distance<next:
			continue
		var tangent:=(track[i+2]-track[i-2]).normalized()
		for side:float in [-1.,1.]:
			var edge:=float(line.half)+rng.randf_range(1.81,3.10)
			var stem:=track[i]+tangent.orthogonal()*side*edge+tangent*rng.randf_range(-.75,.75)
			street_life.queue_tree(stem,rng.randf_range(.72,1.09),rng.randi_range(0,1))
		next=distance+rng.randf_range(3.85,6.1)
