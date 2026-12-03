extends "res://relay/station_shop.gd"

var battery_target:Vector3
var entrance:Vector3
var failing_ballast:OmniLight3D

func place(mall:Node3D,spec:Dictionary,materials:Dictionary) -> void:
	_prepare(materials)
	breakable_glass=true
	reactive_stock=JSON.parse_string(FileAccess.get_file_as_string(REACTIVE_KIT+"placements.json"))
	battery_target=to_global(_point(spec.battery.center))
	entrance=to_global(_point(spec.entrances[0].center))
	tile=ShaderMaterial.new()
	tile.shader=preload("res://relay/shop_tile.gdshader")
	tile.set_shader_parameter(&"patina",preload("res://fiction/materials/concrete_wall_007.jpg"))
	tile.set_shader_parameter(&"pores",WEATHER)
	tile.set_shader_parameter(&"tracks",preload("res://relay/assets/store_tracks.png"))
	tile.set_shader_parameter(&"shop_front",true)
	_finish_display(mall,"market_shell")
	for mesh:MeshInstance3D in mall.find_children("*","MeshInstance3D",true,false):
		for i:int in mesh.mesh.get_surface_count():
			var source:=mesh.mesh.surface_get_material(i)
			if source and source.resource_name=="Shop ceramic":
				mesh.set_surface_override_material(i,tile)
	for door:Dictionary in spec.doors:
		_obstacle(_point(door.center),_point(door.size),Basis(Vector3.UP,float(door.yaw)))
	for pane:Dictionary in spec.glass_parts:
		var instance:=mall.find_child(String(pane.mesh),true,false) as MeshInstance3D
		if not instance:
			continue
		var finish:=instance.get_active_material(0)
		_breakable_window(_point(pane.center),_point(pane.size),finish,Basis(Vector3.UP,float(pane.yaw)))
		instance.hide()
	var aisles:=PackedVector4Array()
	var case_index:=0
	for row:Dictionary in spec.fixtures:
		var id:String=row.asset
		var at:=_point(row.center)
		var yaw:float=row.yaw
		var basis:=Basis(Vector3.UP,yaw)
		var fixture:=_fixture(id,at,yaw)
		if id.begins_with("shelf_"):
			_shelf_obstacles(at,basis,_reactive_fixture(id).is_empty())
			if aisles.size()<6:
				var world_at:=to_global(at)
				aisles.append(Vector4(world_at.x,world_at.z,.565,2.24))
		elif id.begins_with("cooler"):
			var power:=.66+.085*float(case_index%4)
			_finish_display(fixture,id,power,.35+.12*float(case_index%3))
			_obstacle(at+Vector3.UP*1.17,Vector3(2.34,2.34,.83),basis)
			for side:float in [-1.,1.]:
				_case_light(at,basis,side,power,id=="cooler_damaged")
			case_index+=1
		elif id=="checkout":
			_obstacle(at+Vector3.UP*.45,Vector3(3.62,.90,.90),basis)
			for side:float in [-1.,1.]:
				_obstacle(at+basis*Vector3(1.48*side,.43,-1.23),Vector3(.65,.86,1.94),basis)
		elif id=="battery_bench":
			_obstacle(at+Vector3.UP*.913,Vector3(2.8,.11,1.2),basis)
		elif id=="shopping_basket" or id.begins_with("delivery_carton_"):
			_loose_fixture(fixture,id)
	aisles.resize(6)
	tile.set_shader_parameter(&"aisles",aisles)
	_ceiling(spec.lights)

func _loose_fixture(item:Node3D,id:String) -> void:
	var bounds:=AABB()
	for mesh:MeshInstance3D in item.find_children("*","MeshInstance3D",true,false):
		var relative:=item.global_transform.affine_inverse()*mesh.global_transform
		var box:=relative*mesh.get_aabb()
		bounds=box if not bounds.has_volume() else bounds.merge(box)
	if not bounds.has_volume():
		return
	var carton:=id.begins_with("delivery_carton_")
	var body:=ReactiveItem.new()
	body.name="MayakLooseStock"
	body.fit(bounds.size,2.25 if carton else .87,&"cardboard" if carton else &"plastic")
	body.transform=item.transform.translated_local(bounds.get_center())
	body.add_to_group("City2MarketStock")
	add_child(body,true)
	item.reparent(body)
	body.sleeping=true

func _ceiling(rows:Array) -> void:
	var tubes:=PackedVector4Array()
	var colors:=PackedVector4Array()
	for row:Dictionary in rows:
		var at:=_point(row.center)
		var exterior:bool=row.zone in ["canopy","service_exit"]
		var tint:=Color(String(row.color))
		var energy:=1.52 if exterior else 1.27
		var light:=_light(at,row.color,energy,7.8 if exterior else 8.6,exterior)
		if row.zone=="operator" and failing_ballast==null:
			failing_ballast=light
		light.light_specular=.36
		light.light_size=.19
		if not exterior and tubes.size()<6:
			var world_at:=to_global(at)
			tubes.append(Vector4(world_at.x,world_at.y,world_at.z,energy))
			var linear:=tint.srgb_to_linear()
			colors.append(Vector4(linear.r,linear.g,linear.b,1.))
	tubes.resize(6)
	colors.resize(6)
	tile.set_shader_parameter(&"tubes",tubes)
	tile.set_shader_parameter(&"tube_colors",colors)
	_bind_ceiling_sources.call_deferred(tile)

func _point(values:Array) -> Vector3:
	return Vector3(float(values[0]),float(values[1]),float(values[2]))

func _shelf_obstacles(at:Vector3,direction:Basis,whole:bool) -> void:
	if whole:
		_obstacle(at+Vector3.UP*.72,Vector3(1.13,1.44,4.48),direction)
		return
	_obstacle(at+Vector3.UP*.79,Vector3(.068,1.58,4.20),direction)
	for shelf in 4:
		_obstacle(at+Vector3.UP*(.192+.409*shelf),Vector3(1.133,.032,4.20),direction)

