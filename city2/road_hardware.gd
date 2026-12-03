extends Node3D

const SIGNAL := preload("res://city2/assets/city_signal.glb")
const GUARDRAIL := preload("res://city2/assets/city_guardrail.glb")
const SIGNAL_JUNCTIONS := ["artifact_crossing","artifact_north"]
const SIGNAL_COLOURS := ["Red","Amber","Green"]

var town:Node3D
var signal_heads:Array[Dictionary]=[]
var review_views:Array[Dictionary]=[]
var marked_crossings:=0
var guardrail_count:=0
var fire_access:=Vector2.ZERO
var signal_time:=0.
var last_phase:=-1

func construct(world:Node3D) -> void:
	town=world
	for junction:Dictionary in town.survey.junctions:
		if junction.id in SIGNAL_JUNCTIONS:
			_crossing(junction)
	_firehouse_apron()
	for id:String in ["highway","main"]:
		var line:Dictionary=town.survey.road(id)
		if not line.is_empty():
			_protect_verges(line)
	_set_signal_phase(0)

func _process(delta:float) -> void:
	signal_time=fposmod(signal_time+delta,37.)
	var phase:=0 if signal_time<15. else 1 if signal_time<17. else 2 if signal_time<18.5 else (
		3 if signal_time<33.5 else 4 if signal_time<35.5 else 2)
	if phase!=last_phase:
		_set_signal_phase(phase)

func _crossing(junction:Dictionary) -> void:
	var centre:Vector2=junction.at
	var signalized:bool=junction.id in SIGNAL_JUNCTIONS
	var bearings:=PackedVector2Array()
	for id:String in junction.roads:
		var line:Dictionary=town.survey.road(id)
		var path:PackedVector2Array=line.points
		var i:=_closest(path,centre)
		for side:int in [-1,1]:
			if i+side*7<0 or i+side*7>=path.size():
				continue
			var outward:=(path[i+side*6]-centre).normalized()
			var duplicate:=false
			for previous:Vector2 in bearings:
				duplicate=duplicate or previous.dot(outward)>.89
			if duplicate:
				continue
			bearings.append(outward)
			if not signalized and id!="main":
				continue
			var tangent:=(path[i+side*7]-path[i+side*3]).normalized()
			var right:=Vector2(tangent.y,-tangent.x)
			var zebra:=path[i+side*6]
			var half:float=line.half
			var label:=String(junction.id)+"_"+str(bearings.size())
			town.ground_map.crossing("Crosswalk_"+label,zebra,tangent,2.*half-.30)
			marked_crossings+=1
			var bar:=zebra+tangent*2.35
			town.ground_map.road_bar("StopLine_"+label,bar+right*.13,bar+right*(half-.19),.24)
			if signalized:
				var post:=zebra+tangent*.88+right*(half+1.12)
				if not town.occupied(post,.32):
					_signal_post(post,tangent,id=="main")
	if signalized:
		var approach:Vector2=bearings[0]
		review_views.append({"id":junction.id,"at":centre+approach*22.+approach.orthogonal()*2.2,"look":centre})

func _signal_post(feet:Vector2,outward:Vector2,main_road:bool) -> void:
	var fixture:Node3D=SIGNAL.instantiate()
	fixture.position=town.at(feet)
	fixture.rotation.y=atan2(outward.x,outward.y)
	add_child(fixture,true)
	town._box_collision(fixture,Vector3(.118,2.24,.118),Vector3.UP*1.12,&"metal")
	var lenses:Array[StandardMaterial3D]=[]
	for colour:String in SIGNAL_COLOURS:
		var face:=fixture.find_child("Signal_"+colour,true,false) as MeshInstance3D
		var material:=face.get_active_material(0).duplicate() as StandardMaterial3D
		face.material_override=material
		lenses.append(material)
	signal_heads.append({"main":main_road,"lenses":lenses})

func _set_signal_phase(phase:int) -> void:
	last_phase=phase
	for row:Dictionary in signal_heads:
		var lamp:=0
		if row.main and phase in [0,1]:
			lamp=2 if phase==0 else 1
		elif not row.main and phase in [3,4]:
			lamp=2 if phase==3 else 1
		for i:int in SIGNAL_COLOURS.size():
			var face:StandardMaterial3D=row.lenses[i]
			face.emission_enabled=i==lamp
			face.emission_energy_multiplier=1.38 if i==lamp else 0.

func _firehouse_apron() -> void:
	for yard:Dictionary in town.survey.approach_yards:
		if yard.id!="fire_yard":
			continue
		var road:Dictionary=town.survey.road("fire_apron")
		var spine:PackedVector2Array=road.points
		var centre:Vector2=yard.at
		var angle:float=yard.yaw
		var half:Vector2=yard.extent
		var drive_axis:=Vector2.DOWN.rotated(angle)
		var front:=Vector2.RIGHT.rotated(angle)
		fire_access=spine[spine.size()/2]
		for i:int in range(4):
			var bay_edge:=centre+front*(float(i-2)*7.+3.5)
			town.ground_map.road_bar("FireEngineBayDivider",bay_edge-drive_axis*(half.y*.80),
				bay_edge+drive_axis*(half.y*.30),.13)
		for sign_value:float in [-1.,1.]:
			var verge:=sign_value*(float(road.half)-.21)
			var edge:=PackedVector2Array()
			for j:int in range(2,spine.size()-2):
				var axis:=(spine[j+1]-spine[j-1]).normalized()
				edge.append(spine[j]+Vector2(-axis.y,axis.x)*verge)
			for j:int in range(1,edge.size()):
				town.ground_map.road_bar("FireAccessEdge",edge[j-1],edge[j],.12)
		review_views.append({"id":"fire-apron","at":centre+drive_axis*half.y*.88,"look":centre-drive_axis*3.})

func _closest(path:PackedVector2Array,point:Vector2) -> int:
	var nearest:=0
	for i:int in path.size():
		if point.distance_squared_to(path[i])<point.distance_squared_to(path[nearest]):
			nearest=i
	return nearest

func _protect_verges(line:Dictionary) -> void:
	var path:PackedVector2Array=line.points
	for side:float in [-1.,1.]:
		var offset:=float(line.half)+.51
		var next:=0.
		var distance:=0.
		for i:int in range(3,path.size()-3):
			distance+=path[i-1].distance_to(path[i])
			if distance<next:
				continue
			var tangent:=(path[i+2]-path[i-2]).normalized()
			var outward:=Vector2(-tangent.y,tangent.x)*side
			var verge:=path[i]+outward*offset
			if not _safe_rail_position(verge) or not _safe_rail_position(verge+tangent*1.8) or not _safe_rail_position(verge-tangent*1.8):
				continue
			var outer:=verge+outward*6.2
			var drop:float=town.height_at(verge.x,verge.y)-town.height_at(outer.x,outer.y)
			if drop<.77:
				continue
			var first:Vector3=town.at(verge+tangent*2.)
			var last:Vector3=town.at(verge-tangent*2.)
			var x_axis:=(first-last).normalized()*(-side)
			var z_axis:=x_axis.cross(Vector3.UP).normalized()
			var y_axis:=z_axis.cross(x_axis)
			var rail:Node3D=GUARDRAIL.instantiate()
			rail.transform=Transform3D(Basis(x_axis,y_axis,z_axis),(first+last)*.5)
			add_child(rail,true)
			town._box_collision(rail,Vector3(3.98,.37,.14),Vector3(0.,.61,-.028),&"metal")
			if guardrail_count==0:
				review_views.append({"id":"protected-verge","at":verge-outward*2.5+tangent*7.,"look":outer})
			guardrail_count+=1
			next=distance+3.99

func _safe_rail_position(p:Vector2) -> bool:
	var road:Vector4=town.survey.road_near(p)
	return (road.x-road.y>.32 and not town.survey.is_paved_parcel(p)
		and not town.fuel_bounds.has_point(p) and not town.occupied(p,.56))
