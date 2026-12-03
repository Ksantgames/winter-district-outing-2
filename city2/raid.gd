extends "res://relay/relay.gd"

const City := preload("res://city2/town.gd")
const Survey := preload("res://city2/survey.gd")
const LocalMap := preload("res://ui/local_district_map.gd")
const EditorFlight := preload("res://city2/editor_flight.gd")
const JOB_HINTS := ["","С базы по колее. На примыкании поверните к пожарной части.",
	"ТЦ «Маяк». Вход со стороны парковки. Проверьте зал и служебный проход.",
	"Заберите АКБ с верстака в служебном помещении. [F]",
	"Донесите аккумулятор до багажника ВАЗа.",
	"По трассе через промзону и пожарную часть вернитесь в свой бокс.",
	"Север слышит вас. Аккумулятор доставлен на базу."]

var local_map := LocalMap.new()

func _route_setup() -> Dictionary:
	var area:=town as City
	var origin:=area.base_frame
	var spawn:=origin*Vector3(3.70,.52,2.38)
	var home:=Vector2(spawn.x,spawn.z)
	var district:=area.artifact_district
	var parking:=area.survey.parking_outline(area.survey.plan.parking[0])
	var battery_at:=area.survey.world([898.,496.])
	var destination:=Vector3(battery_at.x,area.survey.market_level+.967,battery_at.y)
	if district.market_interior:
		destination=district.market_interior.battery_target
	var ambient:Array=[]
	for sample:Array in [["track",.32,-3.9],["highway",.38,7.3],["highway",.62,8.],
			["main",.18,-10.],["main",.28,12.],["main",.65,13.]]:
		var line:Dictionary=area.survey.road(sample[0])
		var points:PackedVector2Array=line.points
		var index:=int((points.size()-2)*float(sample[1]))
		var side:=(points[index+1]-points[index]).normalized().orthogonal()
		var p:=points[index]+side*float(sample[2])
		for i in 3:
			ambient.append([p.x+i*1.1,p.y+i*.86,i,190.+34.*i])
	var guards_at:Array=[]
	for pixel:Array in [[777.,558.],[871.,557.]]:
		var p:=area.survey.world(pixel)
		guards_at.append([p.x,p.y,guards_at.size()%3,215.])
	for row:Dictionary in district.market_data.get("zombies",[]):
		var p:=area.survey.world(row.position_px)
		guards_at.append([p.x,p.y,guards_at.size()%3,220.])
	var rear_group:Array=[]
	for pixel:Array in [[930.,486.],[930.,497.],[929.,511.]]:
		var p:=area.survey.world(pixel)
		rear_group.append([p.x,p.y,rear_group.size()%3,231.])
	var supplies_at:Array=[]
	for row:Array in [[[781.,555.],"ammo"],[[805.,513.],"shells"],[[873.,521.],"health"],[[890.,497.],"shells"]]:
		var p:=area.survey.world(row[0])
		var floor:=area.survey.market_level if Geometry2D.is_point_in_polygon(p,area.survey.market_outline) else area.height_at(p.x,p.y)
		supplies_at.append([p.x,p.y,row[1],floor])
	var shell:=area.survey.market_bounds
	var floor_level:=area.survey.market_level
	area.data.survey_tasks=[
		"Выезжайте из рабочего бокса кооператива «Север». Следуйте по лесной колее.",
		"На примыкании поверните к пожарной части. За гребнем спуститесь в город и следуйте к ТЦ «Маяк».",
		"Оставьте машину перед «Маяком». Зайдите в торговый зал через тамбур и осмотрите служебный проход.",
		"Заберите аккумулятор с верстака в служебном помещении за торговым залом.",
		"Донесите аккумулятор до багажника.",
		"Вернитесь по трассе и через лесную колею в свой бокс.",
		"Аккумулятор доставлен на базу."]
	return {
		"title":"Вылазка 2.0","save":"user://city2_mayak_checkpoint.cfg","hints":JOB_HINTS,
		"player":origin*Vector3(-1.80,.05,8.05),"player_yaw":origin.basis.get_euler().y-.19,
		"car":Transform3D(origin.basis,spawn),
		"board":[area.dispatch_board],
		"arrival":area.survey._bounds(parking),"arrival_outline":parking,
		"return_slot":Rect2(home-Vector2(2.4,2.6),Vector2(4.8,5.2)),
		"turn":"Поверните к пожарной части. После спуска проезжайте по главной улице до ТЦ «Маяк».",
		"battery":destination,"guards":guards_at,"walkers":ambient,
		"rear":rear_group,"supplies":supplies_at,
		"roofs":[origin*AABB(Vector3(-7.93,-.7,-3.7),Vector3(15.86,5.25,14.)),
			AABB(Vector3(shell.position.x,floor_level,shell.position.y),Vector3(shell.size.x,9.41,shell.size.y))],
	}

func _ready() -> void:
	graphics.forest_shading=.86
	graphics.route_profile="user://city2_graphics.cfg"
	super._ready()
	(environment.sky.sky_material as ShaderMaterial).set_shader_parameter(&"motion_rate",3.25)
	wind.streak_material.set_shader_parameter(&"near_flake_scale",.58)
	wind.streak_material.set_shader_parameter(&"snowfall_detail",.72)
	wind.streak_material.set_shader_parameter(&"powder_fraction",.049)
	(wind.flakes.process_material as ShaderMaterial).set_shader_parameter(&"powder_fraction",.049)
	car.add_to_group("City2Vehicle")
	player.collision_mask|=_extra_exit_obstacles()
	_setup_minimap()
	if OS.has_feature("editor"):
		var flight := EditorFlight.new()
		flight.name = "EditorFlight"
		flight.player = player
		flight.hud = hud
		flight.optics = $Optics
		flight.feed = graphics.action_feed
		add_child(flight)

func _setup_minimap() -> void:
	var area := town as City
	var footprints: Array[PackedVector2Array] = []
	for span: Dictionary in area.build_spans:
		if span.has("outline"):
			footprints.append(span.outline)
		else:
			footprints.append(_map_footprint(span.at, span.half, span.yaw))
	for row: Dictionary in area.survey.plan.approach.sites:
		if row.kind == "garage_row":
			var half := City.Survey.point(row.size) * area.survey.approach_scale * .5
			footprints.append(_map_footprint(area.survey.world(row.at, true), half, area.survey.bearing(row, true)))
	local_map.name = "LocalDistrictMap"
	hud.add_child(local_map)
	hud.move_child(local_map, 0)
	local_map.configure_world(area.survey.roads, footprints, [area.drive_route.forest, area.drive_route.highway])
	hud.overlay.visibility_changed.connect(_minimap_visibility)
	graphics.panel.visibility_changed.connect(_minimap_visibility)
	sheet.visibility_changed.connect(_minimap_visibility)
	_minimap_visibility()
	_update_minimap()

func _map_footprint(center: Vector2, half: Vector2, yaw: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for corner: Vector2 in [-half, Vector2(half.x,-half.y), half, Vector2(-half.x,half.y)]:
		outline.append(center + corner.rotated(yaw))
	return outline

func _minimap_visibility() -> void:
	local_map.visible = not (hud.overlay.visible or graphics.panel.visible or sheet.visible)

func _process(dt: float) -> void:
	super._process(dt)
	if is_node_ready() and local_map.visible:
		_update_minimap()

func _update_minimap() -> void:
	var tracked: Node3D = car if car.occupied else player.camera
	local_map.follow(tracked.global_position, -tracked.global_basis.z)
	var driving_stage := mission_stage in [1,5]
	local_map.set_navigation(.78 if car.occupied else LocalMap.SCALE, driving_stage)
	local_map.set_target(_minimap_destination(), mission_stage < 6)

func _minimap_destination() -> Vector3:
	match mission_stage:
		1, 2:
			var station := (town as City).fuel_point
			return Vector3(station.x, 0.0, station.y)
		3:
			return route.battery
		4:
			return car.to_global(Vector3(0.0, 0.0, 2.4))
		5:
			var bay: Vector2 = route.return_slot.get_center()
			return Vector3(bay.x, 0.0, bay.y)
		_:
			return car.global_position

func _extra_exit_obstacles() -> int:
	return 32

func _enemy(x:float,z:float,kind:int,source_yaw:=0.) -> Enemy:
	var walker:=super._enemy(x,z,kind,source_yaw)
	var survey:Survey=(town as City).survey
	if Geometry2D.is_point_in_polygon(Vector2(x,z),survey.market_outline):
		walker.position.y=survey.market_level+.04
	return walker

func _weather_at(observer:Vector3) -> Vector2:
	var area:=town as City
	var p:=Vector2(observer.x,observer.z)
	var inside:=Geometry2D.is_point_in_polygon(p,area.survey.city_boundary)
	var dirt:=area.drive_route.distance_from(p,true)
	return Vector2(float(inside),0. if inside else (1.-smoothstep(8.,46.,dirt))*.91)
