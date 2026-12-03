extends Node3D

const Body := preload("res://city2/reactive_prop.gd")
const Survey := preload("res://city2/survey.gd")
const OPTICS := preload("res://relay/laser_optics.gd")
const LAMP := preload("res://relay/assets/lamp.glb")
const ARTIFACT_STREET := "res://city2/artifact_street.json"
const POWER_POLE := "res://city2/assets/artifact_power_pole.glb"
const CITY_BUS := preload("res://fiction/art/city-bus.glb")
const BUS_ENAMEL := preload("res://fiction/materials/bus_enamel.gdshader")
const BUS_GLASS := preload("res://fiction/materials/shop_glass.gdshader")
const BUS_SALT := preload("res://world/packed_powder.png")
const BUS_RUST := preload("res://fiction/materials/green_metal_rust.jpg")
const ARTIFACT_LIGHT_LIMIT := 24
const ARTIFACT_ROADSIDE_TARGET := 164
const BENCH := preload("res://relay/assets/relay_yard_bench.glb")
const BIN := preload("res://relay/assets/bin.glb")
const BOX := preload("res://relay/assets/loose_carton.glb")
const TIN := preload("res://relay/assets/loose_tin.glb")
const FAR_FOREST := preload("res://city2/forest_far.gdshader")
const ForestFinish := preload("res://relay/forest_finish.gd")
const FLEET := ["wreck_2105_detail","wreck_2106","wreck_2107","wreck_samara","wreck_niva_detail","wreck_bus"]
const LOCAL_WRECKS := ["wreck_2115_detail","wreck_burnt_detail","wreck_2105_detail","wreck_niva_detail"]
const FOREST_BLEND_DISTANCE := 172.
const FOREST_BLEND_MARGIN := 21.

var town:Node3D
var survey:Survey
var parent_props:=Node3D.new()
var parent_holiday:=Node3D.new()
var parent_forest:=Node3D.new()
var rng:=RandomNumberGenerator.new()
var tree_cells:Dictionary={}
var tree_points:Dictionary={}
var fleet_dimensions:Dictionary={}
var vehicle_hulls:Dictionary={}
var vehicle_wheels:Dictionary={}
var wire_joins:Array[Vector3]=[]
var wire_cells:Dictionary={}
var review_views:Array[Dictionary]=[]
var crash_sites:Array[Dictionary]=[]
var crash_footprints:Array[PackedVector2Array]=[]
var _guardrail_footprints:Array[PackedVector2Array]=[]
var red:StandardMaterial3D
var warm:StandardMaterial3D
var tree_count:=0
var artifact_report:Dictionary={}
var _artifact_lamps:Array[SpotLight3D]=[]
var _active_artifact_lamps:Array[SpotLight3D]=[]
var _artifact_poles:Array[Dictionary]=[]
var _artifact_lamp_poles:Array[Dictionary]=[]
var _artifact_pole_cells:Dictionary={}
var _artifact_parking_outlines:Array[PackedVector2Array]=[]
var _artifact_public_obstacles:Array[Rect2]=[]
var _artifact_road_bounds:Dictionary={}
var _artifact_refresh:=0.

func construct(world:Node3D) -> void:
	town=world
	survey=town.survey
	rng.seed=180317
	parent_props.name="ReactiveStreetObjects"
	parent_holiday.name="HolidayAndPower"
	parent_forest.name="ForestAndYardTrees"
	add_child(parent_props)
	add_child(parent_holiday)
	add_child(parent_forest)
	red=StandardMaterial3D.new()
	red.albedo_color=Color("#9a2525")
	red.emission_enabled=true
	red.emission=Color("#ff2822")
	red.emission_energy_multiplier=2.7
	warm=red.duplicate() as StandardMaterial3D
	warm.albedo_color=Color("#edd3a2")
	warm.emission=Color("#ffd295")
	warm.emission_energy_multiplier=2.3
	var source:String=town.KIT+"vehicle_dimensions.json"
	if FileAccess.file_exists(source):
		var metadata:Variant=JSON.parse_string(FileAccess.get_file_as_string(source))
		if metadata is Array:
			for spec:Dictionary in metadata:
				fleet_dimensions[String(spec.file).get_basename()]=Vector3(spec.width_m,spec.height_m,spec.depth_m)
		elif metadata is Dictionary:
			fleet_dimensions=metadata
	var tender:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(town.KIT+"fire_truck_soviet_dimensions.json"))
	fleet_dimensions["fire_truck_soviet"]=Vector3(tender.width_m,tender.height_m,tender.depth_m)
	for id:String in LOCAL_WRECKS:
		var metadata_file:String=town.KIT+id+"_dimensions.json"
		var detail:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(metadata_file))
		fleet_dimensions[id]=Vector3(detail.width_m,detail.height_m,detail.depth_m)
		vehicle_hulls[id]=detail.collider_parts
		vehicle_wheels[id]=detail.get("wheel_supports",[])
	_artifact_street()
	_accident_scenes()
	_street_installations()
	_batch_wires()
	_transit_and_work_yards()
	_loose_interiors()

func _artifact_street() -> void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ARTIFACT_STREET))
	var scale_factor:float=survey.plan.artifact.world_scale
	var power_model:=load(POWER_POLE) as PackedScene
	for line:Dictionary in survey.roads:
		var points:PackedVector2Array=line.points
		var bounds:=Rect2(points[0],Vector2.ZERO)
		for p:Vector2 in points:
			bounds=bounds.expand(p)
		_artifact_road_bounds[line.id]=bounds.grow(float(line.half)+.11)
	_artifact_wheel_specs()
	_artifact_bus(scale_factor)
	for row:Dictionary in data.power_poles:
		var p:=survey.world(row.at)
		_note_artifact_pole(p)
		var height:=float(row.height)*scale_factor
		var yaw:=-deg_to_rad(float(row.bearing))-survey.city_rotation
		var piece:=_body("DistrictPowerPole",town.at(p),Vector3(.28,height,.28),72.,&"wood",yaw,4.1)
		piece.damage_left=92.
		var art_scale:=Vector3(.57,height/9.07,.58)
		var art_offset:=Vector3.DOWN*(height*.5+.012)
		var pins:=PackedVector3Array()
		for marker:Vector3 in [Vector3(-.84,8.724,.12),Vector3(.01,9.109,-.018),Vector3(.86,8.724,.12)]:
			pins.append(piece.to_global(art_offset+marker*art_scale))
		var record:={"body":piece,"art":Transform3D(Basis.from_scale(art_scale),art_offset),"pins":pins,"links":[]}
		_artifact_poles.append(record)
	_batch_artifact_poles(power_model,_artifact_poles)
	for row:Dictionary in data.street_lamps+data.path_lamps:
		_artifact_lamp(row,scale_factor)
	_batch_artifact_poles(LAMP,_artifact_lamp_poles)
	_artifact_cars(data.cars)
	_artifact_power_lines(data.power_spans)
	artifact_report["lamps"]=_artifact_lamps.size()
	artifact_report["power_poles"]=_artifact_poles.size()
	artifact_report["wire_spans"]=data.power_spans.size()
	artifact_report["lit_at_once"]=ARTIFACT_LIGHT_LIMIT
	print("CITY2 ARTIFACT STREET ",artifact_report)

func _artifact_wheel_specs() -> void:
	# Centres and rolling profiles measured from the tyre surfaces of the exported fleet.
	var sedan:=_axle_supports(Vector3(.6805,.275,-1.414),Vector3(.6585,.275,1.010),.2773,.108)
	vehicle_wheels["wreck_2106"]=sedan
	vehicle_wheels["wreck_2107"]=sedan
	vehicle_wheels["wreck_samara"]=_axle_supports(Vector3(.705,.30,-1.215),Vector3(.705,.30,1.237),.30,.195)
	vehicle_wheels["wreck_bus"]=_axle_supports(Vector3(1.019,.485,-3.56),Vector3(1.019,.485,2.9),.485,.285)

func _axle_supports(front:Vector3,rear:Vector3,radius:float,width:float) -> Array:
	var result:Array=[]
	for axle:Vector3 in [front,rear]:
		for side:float in [-1.,1.]:
			result.append({"center":[axle.x*side,axle.y,axle.z],"radius":radius,"width":width})
	return result

func _artifact_bus(scale_factor:float) -> void:
	var row:Dictionary=survey.plan.artifact.bus
	var p:=survey.world(row.center)
	var yaw:=-(deg_to_rad(float(row.angle))+survey.city_rotation)+PI*.5
	var model_scale:=Vector3(.97,.98,.765)*scale_factor
	var dims:=Vector3(2.46,2.54,11.72)*model_scale
	var bus:=_body("DistrictBus",town.at(p),dims,8100.,&"metal",yaw)
	var art:=CITY_BUS.instantiate() as Node3D
	art.position.y=-dims.y*.5-.012
	art.scale=model_scale
	bus.add_child(art)
	(bus.get_child(0) as CollisionShape3D).position.y=art.position.y+1.57*model_scale.y
	var wheels:=_axle_supports(Vector3(1.05,.48,3.30)*model_scale,Vector3(.925,.48,-2.70)*model_scale,
		.4788*model_scale.y,.302*model_scale.x)
	_install_wheel_supports(bus,art.position,wheels)
	var glass:=ShaderMaterial.new()
	glass.shader=BUS_GLASS
	glass.set_shader_parameter("patina",BUS_SALT)
	var enamel:=ShaderMaterial.new()
	enamel.shader=BUS_ENAMEL
	enamel.set_shader_parameter("chipped_paint",BUS_RUST)
	enamel.set_shader_parameter("salt",BUS_SALT)
	for mesh:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			match mesh.mesh.surface_get_material(i).resource_name:
				"glass": mesh.set_surface_override_material(i,glass)
				"paint_body": mesh.set_surface_override_material(i,enamel)
	var display:=Label3D.new()
	display.text="05   ДОМ КУЛЬТУРЫ"
	display.font_size=60
	display.pixel_size=.0028
	display.outline_size=0
	display.modulate=Color("#d7b991")
	display.position=Vector3(0.,2.50,5.975)
	display.double_sided=false
	art.add_child(display)
	bus.add_to_group("City2Wreck")
	bus.add_to_group("ArtifactOriginalBus")
	OPTICS.register_optical_model(art)
	_chock_artifact_vehicle(bus,3.8)
	var forward:=Vector2(sin(yaw),cos(yaw))
	crash_footprints.append(_accident_outline(p,forward,Vector2(dims.x, dims.z)*.5))
	review_views.append({"id":"artifact_bus","at":p+forward*11.+forward.orthogonal()*3.4,"look":p})
	artifact_report["bus_ref"]=row.center

func _artifact_car_model(row:Dictionary) -> String:
	match String(row.model):
		"VAZ_2106": return "wreck_2106"
		"VAZ_2107": return "wreck_2107" if row.damaged else "wreck_2105_detail"
		"VAZ_2108","VAZ_2109","VAZ_2115": return "wreck_samara"
		"VAZ_2121","UAZ_452","UAZ_469": return "wreck_niva_detail"
		"LAZ_695": return "wreck_bus"
		"GAZ_24_02": return "wreck_burnt_detail" if row.damaged else "wreck_2106"
		_: return "wreck_2105_detail"

func _artifact_cars(rows:Array) -> void:
	var road_count:=0
	var road_rows:Array=rows.filter(func(row:Dictionary) -> bool: return row.source=="road")
	road_rows.sort_custom(func(a:Dictionary,b:Dictionary) -> bool: return bool(a.damaged) and not bool(b.damaged))
	for row:Dictionary in road_rows:
		if _artifact_road_car(row):
			road_count+=1
	var parked:=0
	var settled:=0
	var held:Array[Dictionary]=[]
	for row:Dictionary in rows:
		if row.source!="parking":
			continue
		var p:=survey.world(row.at)
		if _artifact_car(row,p) or _artifact_car(row,p,false,"wreck_2106"):
			parked+=1
		else:
			held.append(row)
	for row:Dictionary in held:
		var p:=survey.world(row.at)
		var axis:=Vector2.from_angle(deg_to_rad(float(row.bearing))+survey.city_rotation)
		var lot:=PackedVector2Array()
		for item:Dictionary in survey.plan.parking:
			var outline:=survey.parking_outline(item)
			if Geometry2D.is_point_in_polygon(p,outline):
				lot=outline
				break
		if lot.is_empty():
			continue
		for shift:Vector2 in [axis*.55,-axis*.55,axis*.94,-axis*.94,axis.orthogonal()*.44,-axis.orthogonal()*.44]:
			if Geometry2D.is_point_in_polygon(p+shift,lot) and _artifact_car(row,p+shift,false,"wreck_2106"):
				settled+=1
				break
	artifact_report["parked"]=parked+settled
	artifact_report["parking_at_source"]=parked
	artifact_report["parking_cropped"]=held.size()-settled
	for item:Dictionary in survey.plan.parking:
		_artifact_parking_outlines.append(survey.parking_outline(item))
	var added:=_artifact_add_road_groups(ARTIFACT_ROADSIDE_TARGET-road_count)
	artifact_report["roadside"]=road_count+added
	artifact_report["roadside_original"]=road_count
	artifact_report["roadside_added"]=added
	artifact_report["roadside_source_candidates"]=road_rows.size()

func _artifact_car(row:Dictionary,p:Vector2,road_parked:=false,alternate:="",max_wheel_gap:=INF) -> Body:
	var id:=_artifact_car_model(row) if alternate.is_empty() else alternate
	var heading:=deg_to_rad(float(row.bearing))+survey.city_rotation
	var forward:=Vector2.from_angle(heading)
	var dims:Vector3=fleet_dimensions[id]
	var outline:=_accident_outline(p,forward,Vector2(dims.x,dims.z)*.5)
	for corner:Vector2 in outline:
		var edge:=survey.road_near(corner)
		if town.occupied(corner,.14) or (not road_parked and edge.x<edge.y+.04) or _mayak_clear(corner):
			return null
	if _artifact_hits_pole(p,forward,dims) or not _artifact_stable_shoulder(p,forward,vehicle_wheels.get(id,[])):
		return null
	for preceding:PackedVector2Array in crash_footprints:
		if p.distance_squared_to(preceding[0])<15.*15. and not Geometry2D.intersect_polygons(preceding,outline).is_empty():
			return null
	var car:=_vehicle(id,town.at(p),-heading-PI*.5)
	if car:
		_chock_artifact_vehicle(car,2.4)
		if is_finite(max_wheel_gap):
			for local:Vector3 in car.get_meta(&"wheel_feet",PackedVector3Array()):
				var foot:=car.to_global(local)
				if foot.y-town.height_at(foot.x,foot.z)>max_wheel_gap:
					car.free()
					return null
		car.set_meta(&"artifact_ref",row.at)
		crash_footprints.append(outline)
	return car

func _chock_artifact_vehicle(vehicle:Body,strike_speed:float) -> void:
	_seat_accident_wheels(vehicle)
	vehicle.snap_speed=strike_speed
	vehicle.damage_left=90.
	vehicle.freeze=true
	vehicle.sleeping=true

func _mayak_clear(p:Vector2) -> bool:
	var pixel:=survey.artifact_coordinates(p)
	return (Rect2(787.,552.,8.,34.).has_point(pixel) or Rect2(853.,552.,8.,34.).has_point(pixel)
		or Rect2(817.,543.,16.,22.).has_point(pixel))

func _note_artifact_pole(p:Vector2) -> void:
	var key:=Vector2i((p/5.).floor())
	if not _artifact_pole_cells.has(key):
		_artifact_pole_cells[key]=PackedVector2Array()
	var points:PackedVector2Array=_artifact_pole_cells[key]
	points.append(p)
	_artifact_pole_cells[key]=points

func _artifact_hits_pole(center:Vector2,forward:Vector2,dimensions:Vector3) -> bool:
	var key:=Vector2i((center/5.).floor())
	var side:=forward.orthogonal()
	for z in range(-2,3):
		for x in range(-2,3):
			for pole:Vector2 in _artifact_pole_cells.get(key+Vector2i(x,z),PackedVector2Array()):
				var offset:=pole-center
				if absf(offset.dot(forward))<dimensions.z*.5+.15 and absf(offset.dot(side))<dimensions.x*.5+.15:
					return true
	return false

func _artifact_stable_shoulder(center:Vector2,forward:Vector2,wheels:Array) -> bool:
	if wheels.size()!=4:
		return true
	var heights:=PackedFloat32Array()
	var side:=Vector2(-forward.y,forward.x)
	for item:Dictionary in wheels:
		var axle:=_vector(item.center)
		var at:=center+side*axle.x-forward*axle.z
		heights.append(town.height_at(at.x,at.y))
	return absf((heights[1]-heights[0])-(heights[3]-heights[2]))<=.145

func _artifact_road_car(row:Dictionary) -> bool:
	var p:=survey.world(row.at)
	var heading:=deg_to_rad(float(row.bearing))+survey.city_rotation
	var forward:=Vector2.from_angle(heading)
	var dimensions:Vector3=fleet_dimensions[_artifact_car_model(row)]
	var nearest:=INF
	var road:Dictionary={}
	var along:=Vector2.ZERO
	var center:=p
	for line:Dictionary in survey.roads:
		if not bool(line.district) or line.type not in ["arterial","collector"]:
			continue
		var points:PackedVector2Array=line.points
		for i in range(1,points.size()):
			var here:=Geometry2D.get_closest_point_to_segment(p,points[i-1],points[i])
			var gap:=p.distance_squared_to(here)
			if gap<nearest:
				nearest=gap
				road=line
				along=(points[i]-points[i-1]).normalized()
				center=here
	if road.is_empty() or nearest>pow(float(road.half)+2.4,2) or absf(along.dot(forward))<.44:
		return false
	var out:=along.orthogonal()*signf((p-center).dot(along.orthogonal()))
	if out==Vector2.ZERO:
		return false
	var half:float=road.half
	var extent:=absf(out.dot(forward))*dimensions.z*.5+absf(out.dot(forward.orthogonal()))*dimensions.x*.5
	var main_passage:bool=road.id=="main"
	var reserved:=minf(3.40,half) if main_passage else maxf(.20,3.50-half)
	var first_offset:=maxf(sqrt(nearest),extent+reserved)
	for other:Dictionary in crash_sites:
		if other.road!=road.id or not other.has("roadside_side"):
			continue
		var distance:=center.distance_to(other.at)
		if distance<6.2 or (not main_passage and distance<13.2 and out.dot(other.roadside_side)<-.35):
			return false
	var candidate:=Vector2.INF
	var clearance:=0.
	for step:float in [0.,.32,.68,1.06,1.48,1.91,2.42]:
		var offset:=first_offset+step
		if offset>half+3.1:
			break
		var pose:=center+out*offset
		if not _artifact_crossing_clear(road,pose,forward,dimensions):
			continue
		var car:=_artifact_car(row,pose,true)
		if not car:
			continue
		candidate=pose
		clearance=half+minf(half,offset-extent)
		car.add_to_group("City2RouteWreck")
		car.set_meta(&"route",road.id)
		break
	if not candidate.is_finite():
		return false
	var bypass:=center-out*minf(half*.56,half-.9)
	var id:="artifact_roadside_%d"%crash_sites.size()
	crash_sites.append({"id":id,"road":road.id,"at":center,"axis":along,"bypass":bypass,"clear_width_m":snappedf(clearance,.01),
		"vehicles":1,"shift_m":snappedf(p.distance_to(candidate),.01),"roadside_side":out,"damaged":row.damaged})
	if review_views.size()<5:
		review_views.append({"id":id,"at":bypass-along*12.0,"look":candidate})
	return true

func _artifact_add_road_groups(budget:int) -> int:
	_index_artifact_street_furniture()
	var seed:=RandomNumberGenerator.new()
	seed.seed=431803
	var added:=0
	var roads:=survey.roads.filter(func(line:Dictionary) -> bool:
		return line.district and line.id!="main" and line.type in ["arterial","collector","local"])
	var groups:Array[Dictionary]=[]
	for road:Dictionary in roads:
		var path:PackedVector2Array=road.points
		var station:=PackedFloat32Array([0.])
		for i in range(1,path.size()):
			station.append(station[-1]+path[i].distance_to(path[i-1]))
		var next:=seed.randf_range(14.,42.)
		while next<station[-1]-13.:
			groups.append({"road":road,"station":station,"at":next,"order":seed.randf()})
			next+=seed.randf_range(31.,94.)
	# Use both existing incident sites and the quieter neighbourhoods.
	for site:Dictionary in crash_sites.duplicate():
		if not bool(site.get("damaged",false)) or site.road=="main":
			continue
		var road:=survey.road(site.road)
		var path:PackedVector2Array=road.points
		var station:=PackedFloat32Array([0.])
		var nearest:=0
		for i in range(1,path.size()):
			station.append(station[-1]+path[i].distance_to(path[i-1]))
			if path[i].distance_squared_to(site.at)<path[nearest].distance_squared_to(site.at):
				nearest=i
		var shift:=seed.randf_range(7.5,11.4)*(1. if nearest<path.size()*.6 else -1.)
		groups.append({"road":road,"station":station,"at":station[nearest]+shift,"order":-.5+seed.randf()*.18,
			"side":signf(site.roadside_side.dot(site.axis.orthogonal())),"companion":true})
	groups.sort_custom(func(a:Dictionary,b:Dictionary) -> bool: return a.order<b.order)
	for group:Dictionary in groups:
		if added>=budget:
			break
		var side:float=group.get("side",1. if seed.randf()<.5 else -1.)
		var road:Dictionary=group.road
		var car:=_artifact_shoulder_slot(road,group.station,group.at,side,seed)
		if not car and not group.has("side"):
			side*=-1.
			car=_artifact_shoulder_slot(road,group.station,group.at,side,seed)
		if not car:
			continue
		added+=1
		if added<budget and not group.get("companion",false) and seed.randf()<.36:
			var companion:=_artifact_shoulder_slot(road,group.station,float(group.at)+seed.randf_range(6.6,8.4),side,seed)
			added+=int(companion!=null)
	return added

func _artifact_shoulder_slot(road:Dictionary,station:PackedFloat32Array,distance:float,side:float,
		seed:RandomNumberGenerator) -> Body:
	if distance<11. or distance>station[-1]-10.:
		return null
	var index:=1
	while station[index]<distance:
		index+=1
	var points:PackedVector2Array=road.points
	var p:=points[index-1].lerp(points[index],inverse_lerp(station[index-1],station[index],distance))
	var along:=(points[mini(index+3,points.size()-1)]-points[maxi(index-4,0)]).normalized()
	var out:=along.orthogonal()*side
	for other:Dictionary in crash_sites:
		if other.road==road.id and p.distance_squared_to(other.at)<5.9*5.9:
			return null
	var heading:=along.angle()+(PI if side>0. else 0.)+seed.randf_range(-.24,.24)
	var forward:=Vector2.from_angle(heading)
	var fleet:=["VAZ_2105","VAZ_2106","VAZ_2107","VAZ_2109","VAZ_2121","GAZ_24_02"]
	var row:={"model":fleet[seed.randi_range(0,fleet.size()-1)],"damaged":seed.randf()<.32,
		"bearing":rad_to_deg(heading-survey.city_rotation)}
	var size:Vector3=fleet_dimensions[_artifact_car_model(row)]
	var extent:=absf(out.dot(forward))*size.z*.5+absf(out.dot(forward.orthogonal()))*size.x*.5
	var half:float=road.half
	for gap:float in [.14,.59,1.05,1.54]:
		var center:=p+out*(half+extent+gap)
		var outline:=_accident_outline(center,forward,Vector2(size.x,size.z)*.5)
		if not _artifact_shoulder_clear(center,outline) or not _artifact_crossing_clear(road,center,forward,size,true):
			continue
		var pixel:=survey.artifact_coordinates(center)
		row["at"]=[pixel.x,pixel.y]
		var car:=_artifact_car(row,center,true,"",.075)
		if not car:
			continue
		car.add_to_group("City2RouteWreck")
		car.set_meta(&"route",road.id)
		car.set_meta(&"artifact_added_roadside",true)
		var id:="artifact_roadside_%d"%crash_sites.size()
		crash_sites.append({"id":id,"road":road.id,"at":p,"axis":along,"bypass":p,
			"clear_width_m":snappedf(half*2.,.01),"vehicles":1,"shift_m":0.,"roadside_side":out,"added":true})
		if review_views.size()<8:
			review_views.append({"id":id,"at":p-along*10.0,"look":center})
		return car
	return null

func _index_artifact_street_furniture() -> void:
	var decor:Node3D=town.artifact_district.get_node_or_null("OriginalCourtsAndShelters")
	if not decor:
		return
	for node:CollisionShape3D in decor.find_children("*","CollisionShape3D",true,false):
		if node.disabled or not node.shape:
			continue
		var bounds:=node.global_transform*node.shape.get_debug_mesh().get_aabb()
		_artifact_public_obstacles.append(Rect2(Vector2(bounds.position.x,bounds.position.z),
			Vector2(bounds.size.x,bounds.size.z)).grow(.20))

func _artifact_shoulder_clear(center:Vector2,outline:PackedVector2Array) -> bool:
	for corner:Vector2 in outline:
		var edge:=survey.road_near(corner)
		if edge.x<edge.y+.015 or not Geometry2D.is_point_in_polygon(corner,survey.city_boundary):
			return false
	for lot:PackedVector2Array in _artifact_parking_outlines:
		if (Geometry2D.is_point_in_polygon(center,lot) or not Geometry2D.intersect_polygons(lot,outline).is_empty()):
			return false
	var bounds:=Rect2(outline[0],Vector2.ZERO)
	for corner:Vector2 in outline:
		bounds=bounds.expand(corner)
	for obstacle:Rect2 in _artifact_public_obstacles:
		if obstacle.intersects(bounds):
			return false
	return true

func _artifact_crossing_clear(road:Dictionary,candidate:Vector2,forward:Vector2,dimensions:Vector3,
		protect_paths:=false) -> bool:
	var contour:=_accident_outline(candidate,forward,Vector2(dimensions.x,dimensions.z)*.5)
	for line:Dictionary in survey.roads:
		if line.id==road.id or (line.type=="path" and not protect_paths):
			continue
		var bounds:Rect2=_artifact_road_bounds[line.id]
		if not bounds.grow(dimensions.z*.5).has_point(candidate):
			continue
		var points:PackedVector2Array=line.points
		var corridor:=minf(float(line.half),3.4 if line.id=="main" else 1.65)
		if protect_paths:
			corridor=float(line.half)+.11
		for i in range(1,points.size()):
			var a:=points[i-1]
			var b:=points[i]
			var reach:=corridor+dimensions.z*.5
			if Geometry2D.get_closest_point_to_segment(candidate,a,b).distance_squared_to(candidate)>reach*reach:
				continue
			var strip:=_accident_outline((a+b)*.5,(b-a).normalized(),Vector2(corridor,a.distance_to(b)*.5))
			if not Geometry2D.intersect_polygons(contour,strip).is_empty():
				return false
	return true

func _artifact_lamp(row:Dictionary,scale_factor:float) -> void:
	var p:=survey.world(row.at)
	_note_artifact_pole(p)
	var height:=float(row.height)*scale_factor
	var yaw:=PI*.5-deg_to_rad(float(row.bearing))-survey.city_rotation
	var fixture_scale:=Vector3(.51,height/9.115,.85*scale_factor/2.86)
	var pole:=_body("DistrictStreetLamp",town.at(p),Vector3(.24,height,.24),43.,&"metal",yaw,3.8)
	pole.damage_left=85.
	var art_offset:=Vector3.DOWN*(height*.5+.012)
	_artifact_lamp_poles.append({"body":pole,"art":Transform3D(Basis.from_scale(fixture_scale),art_offset),"links":[]})
	if not row.get("live",true):
		return
	var lamp:=SpotLight3D.new()
	lamp.position=art_offset+Vector3(0.,8.96,2.86)*fixture_scale
	lamp.rotation_degrees=Vector3(-81.,180.,0.)
	lamp.spot_range=17.5 if height>4.0 else 13.0
	lamp.spot_angle=61. if height>4.0 else 57.
	lamp.spot_attenuation=1.2
	lamp.light_color=Color("#ffd6aa")
	lamp.light_energy=3.45 if height>4.0 else 2.45
	lamp.distance_fade_enabled=true
	lamp.distance_fade_begin=86.
	lamp.distance_fade_length=22.
	lamp.hide()
	pole.add_child(lamp)
	pole.powered=lamp
	_artifact_lamps.append(lamp)
	if height>4.0:
		town.light_positions.append(lamp.global_position)

func _batch_artifact_poles(model:PackedScene,records:Array[Dictionary]) -> void:
	var template:=model.instantiate() as Node3D
	add_child(template)
	template.hide()
	var cells:Dictionary={}
	for row:Dictionary in records:
		var body:Body=row.body
		var point:=body.global_position
		var cell:=Vector2i((Vector2(point.x,point.z)/56.).floor())
		if not cells.has(cell):
			cells[cell]=[]
		cells[cell].append(row)
	for cell:Vector2i in cells:
		var rows:Array=cells[cell]
		var poses:Array=[]
		var batches:Array[MultiMesh]=[]
		for i in rows.size():
			var body:Body=rows[i].body
			poses.append(body.global_transform*rows[i].art)
			rows[i]["visual_index"]=i
			rows[i]["batches"]=batches
			rows[i]["scene"]=model
		var shift:=Vector3(cell.x*56.,0.,cell.y*56.)
		for source:MeshInstance3D in template.find_children("*","MeshInstance3D",true,false):
			var view:=_instanced_mesh(source.mesh,poses,shift,parent_holiday,source.global_transform)
			view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batches.append(view.multimesh)
	template.queue_free()

func _artifact_power_lines(spans:Array) -> void:
	var cells:Dictionary={}
	for pair:Array in spans:
		var left:Dictionary=_artifact_poles[int(pair[0])]
		var right:Dictionary=_artifact_poles[int(pair[1])]
		var midpoint:Vector3=(left.pins[1]+right.pins[1])*.5
		var cell:=Vector2i((Vector2(midpoint.x,midpoint.z)/56.).floor())
		if not cells.has(cell):
			cells[cell]={"poses":[],"links":[]}
		var group:Dictionary=cells[cell]
		var start:int=group.poses.size()
		for i in 3:
			var a:Vector3=left.pins[i]
			var b:Vector3=right.pins[i]
			var previous:=a
			var length:=a.distance_to(b)
			var cuts:=maxi(5,ceili(length/3.2))
			for segment in range(1,cuts+1):
				var t:=float(segment)/cuts
				var here:=a.lerp(b,t)-Vector3.UP*(4.*t*(1.-t)*minf(.78,length*.031))
				var delta:=here-previous
				var basis:=Basis(Quaternion(Vector3.UP,delta.normalized()))
				group.poses.append(Transform3D(basis.scaled_local(Vector3(.013,delta.length(),.013)),(here+previous)*.5))
				previous=here
		var link:={"first":start,"end":group.poses.size(),"cut":false}
		group.links.append(link)
		left.links.append(link)
		right.links.append(link)
	var wire:=CylinderMesh.new()
	wire.height=1.
	wire.top_radius=1.
	wire.bottom_radius=1.
	wire.radial_segments=5
	wire.rings=0
	var cable:=StandardMaterial3D.new()
	cable.albedo_color=Color("#262a33")
	cable.roughness=.91
	for cell:Vector2i in cells:
		var group:Dictionary=cells[cell]
		var view:=_instanced_mesh(wire,group.poses,Vector3(cell.x*56.,0.,cell.y*56.),parent_holiday)
		view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.material_override=cable
		for link:Dictionary in group.links:
			link["batch"]=view.multimesh

func _process(delta:float) -> void:
	if _artifact_lamps.is_empty():
		return
	_artifact_refresh-=delta
	if _artifact_refresh>0.:
		return
	_artifact_refresh=.20
	var camera:=get_viewport().get_camera_3d()
	if camera:
		var point:=camera.global_position
		var closest:Array[SpotLight3D]=_artifact_lamps.filter(func(lamp:SpotLight3D) -> bool:
			return lamp.global_position.distance_squared_to(point)<108.*108.)
		closest.sort_custom(func(a:SpotLight3D,b:SpotLight3D) -> bool:
			return a.global_position.distance_squared_to(point)<b.global_position.distance_squared_to(point))
		closest.resize(mini(ARTIFACT_LIGHT_LIMIT,closest.size()))
		for lamp:SpotLight3D in _active_artifact_lamps:
			if not closest.has(lamp):
				lamp.hide()
		for lamp:SpotLight3D in closest:
			lamp.show()
		_active_artifact_lamps=closest
	_release_artifact_batches(_artifact_poles)
	_release_artifact_batches(_artifact_lamp_poles)

func _release_artifact_batches(records:Array[Dictionary]) -> void:
	for row:Dictionary in records:
		var body:Body=row.body
		if body.freeze or row.get("released",false):
			continue
		row["released"]=true
		var art:Node3D=row.scene.instantiate()
		art.transform=row.art
		body.add_child(art)
		var buried:=Transform3D(Basis.from_scale(Vector3.ONE*.002),Vector3.DOWN*300.)
		for batch:MultiMesh in row.batches:
			batch.set_instance_transform(row.visual_index,buried)
		for link:Dictionary in row.links:
			if link.cut:
				continue
			link.cut=true
			for index in range(link.first,link.end):
				link.batch.set_instance_transform(index,buried)

func _vehicle(id:String,position:Vector3,yaw:float) -> Body:
	var model:PackedScene=town.asset(id)
	if not model:
		return null
	var size:Vector3=fleet_dimensions.get(id,Vector3(1.70,1.42,4.14))
	var heavy:=id in ["wreck_bus","fire_truck_soviet"]
	var hulls:Array=vehicle_hulls.get(id,[])
	var wheels:Array=vehicle_wheels.get(id,[])
	var hull_height:=size.y*(.86 if wheels.is_empty() else .76)
	var box:=Vector3(size.x*.95,hull_height,size.z*.96) if hulls.is_empty() else _vector(hulls[0].size)
	var car:=_body(id,position,box,
		6600. if heavy else 1040. if not id.begins_with("wreck_niva") else 1210.,&"metal",yaw)
	var art:=model.instantiate() as Node3D
	art.position.y=-box.y*.5-.012
	car.add_child(art)
	if hulls.is_empty() and not wheels.is_empty():
		(car.get_child(0) as CollisionShape3D).position.y=.35 if heavy else .21
	for i in hulls.size():
		var part:Dictionary=hulls[i]
		var proxy:=car.get_child(0) as CollisionShape3D if i==0 else CollisionShape3D.new()
		if i>0:
			var bounds:=BoxShape3D.new()
			bounds.size=_vector(part.size)
			proxy.shape=bounds
			car.add_child(proxy)
		proxy.position=art.position+_vector(part.center)
	_install_wheel_supports(car,art.position,wheels)
	car.add_to_group("City2Wreck")
	OPTICS.register_optical_model(art)
	car.sleeping=wheels.is_empty()
	return car

func _install_wheel_supports(car:Body,origin:Vector3,wheels:Array) -> void:
	var wheel_feet:=PackedVector3Array()
	for wheel:Dictionary in wheels:
		var contact:=_vector(wheel.center)
		var tyre:=CylinderShape3D.new()
		tyre.radius=float(wheel.radius)
		tyre.height=float(wheel.width)
		var support:=CollisionShape3D.new()
		support.shape=tyre
		support.rotation.z=PI*.5
		support.position=origin+contact
		car.add_child(support)
		wheel_feet.append(support.position-Vector3.UP*tyre.radius)
	if not wheel_feet.is_empty():
		car.set_meta(&"wheel_feet",wheel_feet)

func _vector(parts:Array) -> Vector3:
	return Vector3(float(parts[0]),float(parts[1]),float(parts[2]))

func _body(id:String,at:Vector3,dims:Vector3,weight:float,surface:StringName,yaw:=0.,anchor:=0.) -> Body:
	var body:=Body.new()
	body.name=id
	body.fit(dims,weight,surface,anchor)
	body.position=at+Vector3.UP*(dims.y*.5+.012)
	body.rotation.y=yaw
	parent_props.add_child(body,true)
	return body

func _accident_scenes() -> void:
	# In each group the lead car and the tyre marks make the subsequent impacts readable.
	var incidents:Array[Dictionary]=[
		{"id":"industrial_curve","road":"highway","near":[1236,371],"approach":true,"side":1.,
			"cars":[["wreck_2105_detail",4.1,5.25,24.],["wreck_2115_detail",-.8,4.1,16.]],
			"traces":[[Vector2(-24.,2.05),Vector2(-15.,2.14),Vector2(-8.1,2.75),Vector2(-2.8,3.8)],
				[Vector2(-10.2,3.1),Vector2(-4.5,3.9),Vector2(2.6,4.68)]]},
	]
	for rail:Node3D in town.road_hardware.get_children():
		if not rail.scene_file_path.ends_with("city_guardrail.glb"):
			continue
		var center:=Vector2(rail.position.x,rail.position.z)
		var axis:=Vector2(rail.basis.x.x,rail.basis.x.z).normalized()
		_guardrail_footprints.append(_accident_outline(center,axis,Vector2(.16,2.05)))
	for incident:Dictionary in incidents:
		_place_accident(incident)
	print("CITY2 ACCIDENTS ",crash_sites.filter(func(site:Dictionary) -> bool: return not String(site.id).begins_with("artifact_roadside_")))

func _place_accident(row:Dictionary) -> void:
	var line:=survey.road(row.road)
	var axis:PackedVector2Array=line.points
	var projected:=survey.world(row.near,row.approach)
	var nearest:=0
	for i in axis.size():
		if axis[i].distance_squared_to(projected)<axis[nearest].distance_squared_to(projected):
			nearest=i
	for shift:int in [0,-5,5,-12,12,-20,20,-28,28]:
		var i:=nearest+shift
		if i<8 or i>=axis.size()-8:
			continue
		var center:=axis[i]
		var along:=(axis[i+5]-axis[i-5]).normalized()
		var across:=along.orthogonal()*float(row.side)
		var candidate:=_accident_positions(row,center,along,across)
		if candidate.is_empty():
			continue
		var inside:=INF
		for member:Dictionary in candidate:
			var wreck:=_vehicle(member.id,town.at(member.at,.013),member.yaw)
			if not wreck:
				continue
			_seat_accident_wheels(wreck)
			if member.id=="wreck_burnt_detail":
				var bonnet:=wreck.to_global(Vector3(0.,0.,-1.42))
				var forward:=Vector2(-wreck.global_basis.z.x,-wreck.global_basis.z.z).normalized()
				town.ground_map.soot_patch(Vector2(bonnet.x,bonnet.z),forward)
			wreck.add_to_group("City2RouteWreck")
			wreck.set_meta(&"route",row.road)
			wreck.set_meta(&"accident",row.id)
			crash_footprints.append(member.outline)
			for corner:Vector2 in member.outline:
				inside=minf(inside,(corner-center).dot(across))
		if not is_finite(inside):
			return
		for tyre_path:Array in row.traces:
			_brake_tracks(row.id,tyre_path,center,along,across)
		var half:float=line.half
		var take:=half+minf(half,inside)
		var bypass:=center-across*half*.53
		crash_sites.append({"id":row.id,"road":row.road,"at":center,"bypass":bypass,
			"axis":along,"clear_width_m":snappedf(take,.01),"vehicles":candidate.size()})
		review_views.append({"id":row.id,"at":center-along*16.0-across*half*.53,
			"look":center+across*4.05})
		return

func _accident_positions(row:Dictionary,center:Vector2,along:Vector2,across:Vector2) -> Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for car:Array in row.cars:
		var id:String=car[0]
		var p:=center+along*float(car[1])+across*float(car[2])
		var travel:Vector2=-along if row.get("outbound",false) else along
		var forward:=travel.rotated(deg_to_rad(float(car[3])*float(row.side)))
		var yaw:=atan2(-forward.x,-forward.y)
		var dimensions:Vector3=fleet_dimensions[id]
		var mesh_contour:=_accident_outline(p,forward,Vector2(dimensions.x,dimensions.z)*.5)
		for corner:Vector2 in mesh_contour:
			if town.occupied(corner,.42) or (corner-center).dot(across)<1.53:
				return []
		if town.fuel_bounds.grow(4.0).has_point(p):
			return []
		for junction:Dictionary in survey.junctions:
			if p.distance_squared_to(junction.at)<14.6*14.6:
				return []
		for parked:Node3D in parent_props.get_children():
			if parked.is_in_group("City2Wreck"):
				var elsewhere:=Vector2(parked.position.x,parked.position.z)
				if p.distance_squared_to(elsewhere)<4.0*4.0:
					return []
		for rail:PackedVector2Array in _guardrail_footprints:
			if not Geometry2D.intersect_polygons(rail,mesh_contour).is_empty():
				return []
		var lower:Dictionary=vehicle_hulls[id][0]
		var bounds:=_vector(lower.size)
		var body_outline:=_accident_outline(p,forward,Vector2(bounds.x,bounds.z)*.5)
		for preceding:Dictionary in result:
			if not Geometry2D.intersect_polygons(body_outline,preceding.body_outline).is_empty():
				return []
		result.append({"id":id,"at":p,"yaw":yaw,"outline":mesh_contour,"body_outline":body_outline})
	return result

func _accident_outline(center:Vector2,forward:Vector2,half:Vector2) -> PackedVector2Array:
	var side:=forward.orthogonal()*half.x
	var width:=forward*half.y
	return PackedVector2Array([center-side-width,center+side-width,center+side+width,center-side+width])

func _accident_reserved(p:Vector2,margin:float) -> bool:
	var reach_squared:=pow(14.+margin,2)
	for footprint:PackedVector2Array in crash_footprints:
		if p.distance_squared_to(footprint[0])>reach_squared:
			continue
		if Geometry2D.is_point_in_polygon(p,footprint):
			return true
		for i in footprint.size():
			var edge:=Geometry2D.get_closest_point_to_segment(p,footprint[i],footprint[(i+1)%footprint.size()])
			if p.distance_squared_to(edge)<margin*margin:
				return true
	return false

func _seat_accident_wheels(wreck:Body) -> void:
	var feet:PackedVector3Array=wreck.get_meta(&"wheel_feet",PackedVector3Array())
	if feet.size()!=4:
		return
	var heights:=PackedFloat32Array()
	for local:Vector3 in feet:
		var foot:=wreck.to_global(local)
		heights.append(town.height_at(foot.x,foot.z)-local.y)
	var crossfall:=((heights[1]-heights[0])/(feet[1].x-feet[0].x)+(heights[3]-heights[2])/(feet[3].x-feet[2].x))*.5
	var pitch:float=(heights[2]+heights[3]-heights[0]-heights[1])/(feet[2].z+feet[3].z-feet[0].z-feet[1].z)
	var axle:Vector3=(wreck.global_basis.x+Vector3.UP*crossfall).normalized()
	var back:Vector3=(wreck.global_basis.z+Vector3.UP*pitch).normalized()
	var up:=back.cross(axle).normalized()
	wreck.global_basis=Basis(axle,up,axle.cross(up).normalized())
	var level:float=-INF
	for local:Vector3 in feet:
		var foot:=wreck.to_global(local)
		var floor:float=town.height_at(foot.x,foot.z)
		level=maxf(level,floor-(wreck.global_basis*local).y)
	wreck.global_position.y=level+.008
	wreck.seated_at=wreck.global_position

func _brake_tracks(id:String,points:Array,center:Vector2,along:Vector2,across:Vector2) -> void:
	var smooth:=Curve2D.new()
	smooth.bake_interval=.36
	for i in points.size():
		var previous:Vector2=points[maxi(i-1,0)]
		var following:Vector2=points[mini(i+1,points.size()-1)]
		var direction:Vector2=(following-previous).normalized()
		var at:Vector2=points[i]
		smooth.add_point(at,-direction*at.distance_to(previous)*.28,direction*at.distance_to(following)*.28)
	for slot:float in [-.675,.675]:
		var path:=PackedVector2Array()
		for key:Vector2 in smooth.get_baked_points():
			path.append(center+along*key.x+across*(key.y+slot))
		town.ground_map.tyre_trace("CrashBraking_"+id,path,.18,.81)

func _street_installations() -> void:
	for line in survey.roads:
		if bool(line.district):
			continue
		if line.type not in ["arterial","collector","highway","local"]:
			continue
		var path:PackedVector2Array=line.points
		var metro:bool=line.type in ["arterial","collector"]
		var step:=27. if metro else 46. if line.type=="highway" else 38.
		var walked:=step*.40
		var before:=Vector3.INF
		var count:=0
		for i in range(1,path.size()-1):
			walked+=path[i].distance_to(path[i-1])
			if walked<step:
				continue
			walked=0.
			var tangent:=(path[i+1]-path[i-1]).normalized()
			var side:=tangent.orthogonal()
			var point:=path[i]+side*(float(line.half)+1.55)
			var edge:=survey.road_near(point)
			if (edge.x-edge.y<1.1 or town.occupied(point,1.4) or town.fuel_bounds.has_point(point) or _accident_reserved(point,1.04)):
				before=Vector3.INF
				continue
			var has_power:=metro or count%2==0
			var pole:=_lamp(town.at(point),-tangent.angle(),has_power,metro and count%2==0)
			if before.is_finite() and before.distance_to(pole)<step*1.52:
				_wire(before,pole)
			if metro and count%6==0:
				for other:Vector3 in wire_joins:
					var gap:=other.distance_to(pole)
					if gap>8. and gap<43.:
						_wire(other,pole)
						break
				wire_joins.append(pole)
			before=pole
			if count%3==0:
				var sign_point:=path[i]-side*(float(line.half)+1.45)
				var sign_edge:=survey.road_near(sign_point)
				if (sign_edge.x-sign_edge.y>1.10 and not town.occupied(sign_point,.74) and not _accident_reserved(sign_point,.85)):
					_sign(town.at(sign_point),tangent,metro)
			if metro and count%4==1:
				var rest_area:=point+side*1.17+tangent*1.9
				if (not town.occupied(rest_area,1.24)
					and not _accident_reserved(rest_area,1.77)):
					_bench(town.at(rest_area),-tangent.angle())
					_public_bin(rest_area+tangent*1.53)
			count+=1

func _transit_and_work_yards() -> void:
	for yard:Dictionary in survey.approach_yards:
		for offset:float in [-.66,.61]:
			var p:Vector2=yard.at+Vector2(float(yard.extent.x)*offset,.4).rotated(yard.yaw)
			_lamp(town.at(p),-float(yard.yaw),true,false)
		for i in (3 if yard.id=="fire_yard" else 4):
			var fire:bool=yard.id=="fire_yard"
			var p:Vector2=yard.at+Vector2((i-1.)*(7. if fire else 9.),-float(yard.extent.y)*.27).rotated(yard.yaw)
			if not town.occupied(p,2.4):
				_vehicle("fire_truck_soviet" if fire else FLEET[(i+2)%FLEET.size()],town.at(p,.087),
					-float(yard.yaw)+(PI if fire else PI*.5))

func _public_bin(p:Vector2) -> void:
	var road:=survey.road_near(p)
	if town.occupied(p,.55) or road.x-road.y<1.38:
		return
	var frame:=_body("StreetLitterBin",town.at(p,.019),Vector3(.51,.68,.51),13.,&"metal")
	var art:=BIN.instantiate() as Node3D
	art.position.y=-.35
	frame.add_child(art)
	frame.sleeping=true

func _lamp(feet:Vector3,yaw:float,live:bool,holiday:bool) -> Vector3:
	var dims:=Vector3(.34,8.2,.34)
	var pole:=_body("StreetPole",feet,dims,54.,&"metal",yaw,3.8)
	pole.damage_left=85.
	var fixture:=LAMP.instantiate() as Node3D
	fixture.position.y=-4.1
	fixture.scale=Vector3.ONE*.86
	pole.add_child(fixture)
	if live:
		var lamp:=SpotLight3D.new()
		lamp.position=Vector3(0.,3.55,-2.16)
		lamp.rotation_degrees.x=-69.
		lamp.spot_range=20.0
		lamp.spot_angle=57.
		lamp.light_color=Color("#ffd6aa")
		lamp.light_energy=3.0
		lamp.distance_fade_enabled=true
		lamp.distance_fade_begin=125.
		lamp.distance_fade_length=35.
		pole.add_child(lamp)
		pole.powered=lamp
		town.light_positions.append(lamp.global_position)
	if holiday:
		for i in 12:
			var a:=TAU*i/12.
			var radius:=.50+.07*cos(a*3.)
			_bulb(pole,Vector3(cos(a)*radius,1.25+sin(a)*radius,-.25),.061)
	return feet+Vector3.UP*7.28

func _wire(a:Vector3,b:Vector3) -> void:
	var centre:=(a+b)*.5
	var cell:=Vector2i((Vector2(centre.x,centre.z)/56.).floor())
	if not wire_cells.has(cell):
		wire_cells[cell]=[]
	var previous:=a
	for i in range(1,7):
		var t:=i/6.
		var next:=a.lerp(b,t)-Vector3.UP*sin(t*PI)*minf(1.45,a.distance_to(b)*.045)
		var span:=next-previous
		var turn:=Basis(Quaternion(Vector3.UP,span.normalized()))
		var size:=Vector3(.016,span.length(),.016)
		wire_cells[cell].append(Transform3D(turn.scaled_local(size),(previous+next)*.5))
		previous=next

func _batch_wires() -> void:
	var wire:=CylinderMesh.new()
	wire.height=1.
	wire.top_radius=1.
	wire.bottom_radius=1.
	wire.radial_segments=5
	wire.rings=0
	for cell:Vector2i in wire_cells:
		var poses:Array=wire_cells[cell]
		var shift:=Vector3(cell.x*56.,0.,cell.y*56.)
		var view:=_instanced_mesh(wire,poses,shift,parent_holiday)
		view.material_override=town.materials.steel
		view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire_cells.clear()

func _rod(parent:Node3D,a:Vector3,b:Vector3,radius:float,material:Material) -> void:
	var mesh:=CylinderMesh.new()
	mesh.radial_segments=5
	mesh.rings=0
	mesh.height=a.distance_to(b)
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	var view:=MeshInstance3D.new()
	view.mesh=mesh
	view.material_override=material
	view.position=(a+b)*.5
	view.quaternion=Quaternion(Vector3.UP,(b-a).normalized())
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)

func _sign(feet:Vector3,direction:Vector2,large:bool) -> void:
	var h:=2.1 if large else .89
	var body:=_body("TrafficSign" if large else "RoadBollard",feet,Vector3(.18,h,.18),
		8.6 if large else 4.1,&"metal",-direction.angle()+PI*.5,2.05)
	body.damage_left=27.
	_rod(body,Vector3.DOWN*h*.5,Vector3.UP*h*.48,.029,town.materials.rail)
	_block_art(body,Vector3(0.,h*.39,0.),Vector3(.45,.44,.04) if large else Vector3(.105,.20,.10),
		town.materials.blue if large else town.materials.markings)
	if large:
		var notice:=Label3D.new()
		notice.text="П"
		notice.font_size=42
		notice.pixel_size=.0073
		notice.position=Vector3(0.,h*.39,.024)
		notice.outline_size=0
		body.add_child(notice)

func _block_art(parent:Node3D,pos:Vector3,dims:Vector3,material:Material) -> void:
	var view:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=dims
	view.mesh=box
	view.material_override=material
	view.position=pos
	parent.add_child(view)

func _bench(feet:Vector3,yaw:float) -> void:
	var chair:=BENCH.instantiate() as Node3D
	chair.position=feet
	chair.rotation.y=yaw
	add_child(chair)
	town._box_collision(chair,Vector3(1.68,.64,.53),Vector3.UP*.32,&"wood")

func _loose_interiors() -> void:
	for point:Vector3 in [Vector3(-3.48,.06,6.38),Vector3(-6.37,.06,-1.47),
		Vector3(2.42,.06,-1.82),Vector3(5.11,.06,1.72),Vector3(9.42,.06,4.14)]:
		_loose(town.base_frame*point,false)
		_loose(town.base_frame*(point+Vector3(.25,0.,.21)),true)
func _loose(feet:Vector3,small:bool) -> void:
	var dims:=Vector3(.10,.095,.10) if small else Vector3(.39,.264,.28)
	var piece:=_body("Tin" if small else "Carton",feet,dims,.132 if small else .58,
		&"metal" if small else &"wood",rng.randf_range(-PI,PI))
	var art:Node3D=(TIN if small else BOX).instantiate()
	art.position.y=-dims.y*.5
	piece.add_child(art)

func _bulb(parent:Node3D,at:Vector3,radius:float,amber:=false) -> void:
	var piece:=MeshInstance3D.new()
	var globe:=SphereMesh.new()
	globe.radial_segments=6
	globe.rings=3
	globe.radius=radius
	globe.height=radius*2.
	piece.mesh=globe
	piece.material_override=warm if amber else red
	piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.position=at
	parent.add_child(piece)

func queue_tree(p:Vector2,scale:float,kind:int,inside_city:=false) -> void:
	var road:=survey.road_near(p)
	var key:=Vector2i((p/3.).floor())
	if (road.x<road.y+1.6 or survey.garage_grade_weight(p,5.)>.85 or town.occupied(p,1.8)
		or town.fuel_bounds.has_point(p)
		or _accident_reserved(p,1.56) or tree_points.has(key)):
		return
	tree_points[key]=true
	var close:=inside_city or _near_driving_route(p)
	var species:=kind if close else 3+int(kind!=0)
	if close and road.x<road.y+(7.2 if inside_city else 9.5):
		species=5+kind
	var section:=Vector3i(floori(p.x/56.),floori(p.y/56.),species)
	if not tree_cells.has(section):
		tree_cells[section]=[]
	var position:Vector3=town.at(p,-.04)
	var crown:=Vector3(1.67,1.31,1.67) if species in [3,4] else Vector3(1.13,1.,1.13)
	var transform:=Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(crown*scale),position)
	tree_cells[section].append(transform)
	tree_count+=1
	if road.x-road.y<4.2:
		var trunk:=StaticBody3D.new()
		trunk.name="TreeTrunk"
		trunk.set_meta(&"impact_surface",&"wood")
		trunk.position=position+Vector3.UP*1.65
		var column:=CylinderShape3D.new()
		column.height=3.3
		column.radius=.22*scale
		var collision:=CollisionShape3D.new()
		collision.shape=column
		trunk.add_child(collision)
		parent_forest.add_child(trunk,true)

func _near_driving_route(p:Vector2) -> bool:
	var road:=survey.road_near(p)
	if road.x-road.y<13. or p.distance_squared_to(town.fuel_point)<66.*66.:
		return true
	for name:String in ["track","highway","main"]:
		var route:PackedVector2Array=survey.road(name).points
		for i in range(0,route.size(),12):
			if route[i].distance_squared_to(p)<43.*43.:
				return true
	return false

func bake_trees(variants:Array[PackedScene],detailed:Array[PackedScene]) -> void:
	var templates:Array[Node3D]=[]
	var foliage_finish:=ShaderMaterial.new()
	foliage_finish.shader=FAR_FOREST
	var far_a:PackedScene=town.asset("forest_far_a")
	var far_b:PackedScene=town.asset("forest_far_b")
	var crown:=ForestFinish.crown_finish()
	for source:PackedScene in variants+[far_a if far_a else variants[0],far_b if far_b else variants[1]]+detailed:
		var art:=source.instantiate() as Node3D
		parent_forest.add_child(art)
		art.hide()
		if templates.size() not in [3,4]:
			ForestFinish.apply(art,crown)
		templates.append(art)
	for key:Vector3i in tree_cells:
		var poses:Array=tree_cells[key]
		var shift:=Vector3(key.x*56.,0.,key.y*56.)
		if key.z in [3,4]:
			_render_tree_cell(templates[key.z],poses,shift,foliage_finish,false)
		else:
			_render_tree_cell(templates[key.z],poses,shift,null,true)
			var distant_species:=3+int(key.z not in [0,5])
			_render_tree_cell(templates[distant_species],poses,shift,foliage_finish,true)
	for unused in templates:
		unused.queue_free()
	print("CITY2 TREES ",tree_count," traced yard and forest trees")

func _render_tree_cell(template:Node3D,poses:Array,shift:Vector3,material:Material,with_lod:bool) -> void:
	for source:MeshInstance3D in template.find_children("*","MeshInstance3D",true,false):
		if not source.mesh or not source.visible:
			continue
		var local:=template.global_transform.affine_inverse()*source.global_transform
		var view:=_instanced_mesh(source.mesh,poses,shift,parent_forest,local)
		if with_lod:
			view.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if material:
			view.material_override=material
			view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if with_lod:
				view.visibility_range_begin=FOREST_BLEND_DISTANCE
				view.visibility_range_begin_margin=FOREST_BLEND_MARGIN
		else:
			view.lod_bias=.72
			view.visibility_range_end=FOREST_BLEND_DISTANCE
			view.visibility_range_end_margin=FOREST_BLEND_MARGIN
			town.laser_foliage.add_batch(view.multimesh,shift,false)

func _instanced_mesh(mesh:Mesh,poses:Array,shift:Vector3,parent:Node3D,
		local:=Transform3D.IDENTITY) -> MultiMeshInstance3D:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=mesh
	batch.instance_count=poses.size()
	for i in poses.size():
		var place:Transform3D=poses[i]*local
		place.origin-=shift
		batch.set_instance_transform(i,place)
	var view:=MultiMeshInstance3D.new()
	view.position=shift
	view.multimesh=batch
	parent.add_child(view)
	return view
