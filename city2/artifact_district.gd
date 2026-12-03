extends Node3D

const Survey := preload("res://city2/survey.gd")
const MayakMarket := preload("res://city2/mayak_market.gd")
const NATIVE_HORIZON := preload("res://fiction/art/district_horizon.glb")
const TERRAIN_FINISH := preload("res://city2/taiga_horizon.gdshader")
const PUBLIC_SPACE := "res://city2/assets/artifact_public_space.glb"
const BUILDINGS := "res://city2/assets/artifact_city/"
const NATIVE_TREES: JSON = preload("res://fiction/art/spruce_placements.json")
const DISPLAY_DISTANCE := 130.

var survey:Survey
var town:Node3D
var footprint_outlines:Array[PackedVector2Array]=[]
var market:Node3D
var market_interior:MayakMarket
var market_data:Dictionary={}
var building_count:=0

func place(world:Node3D) -> void:
	town=world
	survey=town.survey
	var source:Dictionary=survey.plan.artifact
	var plaza:=survey.polygon(source.plaza)
	town.ground_map.apron("ArtifactCultureSquare",plaza,.044,town.materials.civic_paving)
	for lot:Dictionary in survey.plan.parking:
		_parking(lot)
	for row:Dictionary in source.buildings:
		var outline:=survey.polygon(row.polygon)
		footprint_outlines.append(outline)
		town.register_city_footprint(outline)
	_public_space(source)
	_horizon(source)
	var manifest:=_read_json(BUILDINGS+"manifest.json")
	for row:Dictionary in manifest.get("buildings",[]):
		var building:=_place_building(row)
		if not building:
			continue
		building_count+=1
		if row.id=="mall_mayak":
			market=building
	market_data=_read_json(BUILDINGS+"mall_mayak_layout.json")
	if market and not market_data.is_empty():
		market_interior=MayakMarket.new()
		market_interior.name="MayakInterior"
		market.add_child(market_interior)
		market_interior.place(market,market_data,town.materials)
		for portal:Dictionary in market_data.entrances:
			if portal.name not in ["public_south","service_east"]:
				continue
			var outward:=Vector2(portal.outward[0],portal.outward[2]).rotated(survey.city_rotation)
			town.ground_map.entrance_grade(portal.name,survey.world(portal.position_px),outward,float(portal.width)+.31,survey.market_level)
		town.ballast=market_interior.failing_ballast

func _read_json(path:String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}

func _place_building(row:Dictionary) -> Node3D:
	var asset:=load(BUILDINGS+String(row.file)) as PackedScene
	if not asset:
		return null
	var model:=asset.instantiate() as Node3D
	var p:=survey.world(row.anchor_px)
	var level:float=survey.market_level if row.id=="mall_mayak" else survey.foundation_levels[row.id]-.19
	model.position=Vector3(p.x,level,p.y)
	model.rotation.y=-survey.city_rotation
	model.name=row.id
	add_child(model)
	var close_meshes:=model.find_children("*","MeshInstance3D",true,false)
	for instance:MeshInstance3D in close_meshes:
		for i:int in instance.mesh.get_surface_count():
			var finish:=instance.mesh.surface_get_material(i)
			if finish and finish.resource_name=="City2_WindowGlass":
				instance.set_surface_override_material(i,town.window_finish)
			elif finish and finish.resource_name=="City2_StairGlass":
				instance.set_surface_override_material(i,town.stair_finish)
	var far_file:String=row.get("far_file","")
	if not far_file.is_empty() and ResourceLoader.exists(BUILDINGS+far_file):
		var distant:Node3D=(load(BUILDINGS+far_file) as PackedScene).instantiate()
		distant.name="DistantFacade"
		for mesh:MeshInstance3D in close_meshes:
			mesh.visibility_range_end=DISPLAY_DISTANCE
			mesh.visibility_range_end_margin=7.
			mesh.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		model.add_child(distant)
		for mesh:MeshInstance3D in distant.find_children("*","MeshInstance3D",true,false):
			mesh.visibility_range_begin=DISPLAY_DISTANCE
			mesh.visibility_range_begin_margin=7.
			mesh.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for collider:StaticBody3D in model.find_children("*","StaticBody3D",true,false):
		collider.set_meta(&"impact_surface",&"concrete")
	return model

func _public_space(source:Dictionary) -> void:
	if not ResourceLoader.exists(PUBLIC_SPACE):
		return
	var decor:Node3D=(load(PUBLIC_SPACE) as PackedScene).instantiate()
	var center:=survey.world([float(source.image_size[0])*.5,float(source.image_size[1])*.5])
	decor.name="OriginalCourtsAndShelters"
	decor.position=Vector3(center.x,survey.artifact_elevation_offset,center.y)
	decor.rotation.y=-survey.city_rotation
	decor.scale=Vector3.ONE*float(source.world_scale)
	add_child(decor)

func _horizon(source:Dictionary) -> void:
	var horizon:=NATIVE_HORIZON.instantiate() as Node3D
	var center:=survey.world([float(source.image_size[0])*.5,float(source.image_size[1])*.5])
	horizon.name="TaigaBeyondTheDistrict"
	horizon.position=Vector3(center.x,survey.artifact_elevation_offset-1.6,center.y)
	horizon.rotation.y=-survey.city_rotation
	horizon.scale=Vector3.ONE*float(source.world_scale)
	var finish:=ShaderMaterial.new()
	finish.shader=TERRAIN_FINISH
	finish.set_shader_parameter(&"district_center",center)
	finish.set_shader_parameter(&"district_east",Vector2.from_angle(survey.city_rotation))
	for node:MeshInstance3D in horizon.find_children("*","MeshInstance3D",true,false):
		var title:=String(node.name).replace("_"," ")
		if not (title.begins_with("Taiga hills") or title.begins_with("Distant canopy")):
			node.hide()
			continue
		node.material_override=finish
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(horizon)

func _parking(row:Dictionary) -> void:
	var border:=survey.parking_outline(row)
	town.ground_map.apron(row.id,border,.012,town.ground_map.local_asphalt,&"asphalt",true)
	var a:=border[0]
	var x:=border[1]-a
	var z:=border[-1]-a
	if z.length()>x.length():
		var swap:=x
		x=z
		z=swap
	var spaces:=maxi(1,floori(x.length()/2.72))
	var depth:=minf(z.length()-.55,4.7)
	for slot:int in range(1,spaces):
		var on_lane:=a+x*float(slot)/float(spaces)
		for side:int in range(int(row.rows)):
			var start:=on_lane+z*.10 if side==0 else on_lane+z*.90
			var finish:=start+z.normalized()*depth*(1. if side==0 else -1.)
			if row.id=="mayak_public_parking":
				var px:=survey.artifact_coordinates(start)
				if absf(px.x-791.)<6.2 or absf(px.x-857.)<6.2 or absf(px.x-825.)<5.4:
					continue
			town.ground_map.road_bar(row.id+"_bay",start,finish,.10)

func plant(street:Node3D) -> void:
	var source:Dictionary=survey.plan.artifact
	var scale:float=source.scale
	var center:=Survey.point(source.image_size)*.5
	for row:Array in NATIVE_TREES.data:
		var pixel:=Vector2(row[0],row[2])/scale+center
		if pixel.x < -24. or pixel.x > float(source.image_size[0])+24. or pixel.y < -34. or pixel.y > float(source.image_size[1])+34.:
			continue
		street.queue_tree(survey.world([pixel.x,pixel.y]),float(row[3])*float(source.world_scale)/10.14,
			0 if float(row[0])+float(row[2])>0. else 1,true)
