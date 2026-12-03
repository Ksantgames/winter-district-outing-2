extends "res://relay/interior_fixtures.gd"
## Instances of the editable Blender collection in art/RelayStationKit.blend.
## Rendered fixtures use the same local centres as the separate solid volumes.
const KIT := "res://relay/assets/station_kit/"
const WEATHER := preload("res://fiction/materials/winter_concrete_surface.png")
const FINISH := preload("res://relay/shop_finish.gdshader")
const GLASS := preload("res://relay/shop_cooler_glass.gdshader")
const COLD_CASE := preload("res://relay/shop_cold_case.gdshader")
const PET := preload("res://relay/shop_pet.gdshader")
const PACKAGING := preload("res://relay/assets/station_packaging_print.png")
const SODA := preload("res://relay/assets/station_soda_print.png")
const PRINT_TEXTURES := {"Market packaging":PACKAGING,"Market packaging foil":PACKAGING,
	"Soda packaging":SODA,"Soda packaging foil":SODA}
const PET_OPACITY := {"Bottle PET":.24,"Lemon PET":.34,"Orange PET":.42}
const CASE_SURFACES := {"Package print":0,"Aluminium":1,"Stainless trim":2,
	"Powder coated shelf":3,"Inner shadow":4,"Case fluorescent":5}
const REACTIVE_KIT := "res://city2/assets/market_props/"
const ReactiveItem := preload("res://city2/reactive_prop.gd")
var finishes: Dictionary = {}
var reflective_finishes: Array[ShaderMaterial] = []
var case_rows:=PackedVector4Array()
var case_powers:=PackedVector4Array()
var tile:ShaderMaterial
var front_finish:ShaderMaterial
var reactive_stock:Dictionary={}

func _bind_ceiling_sources(floor_material: ShaderMaterial) -> void:
	# The ceiling lamps are installed by Town just after furnishing the shop.
	floor_material.set_shader_parameter("case_rows",case_rows)
	floor_material.set_shader_parameter("case_powers",case_powers)
	for finish in reflective_finishes:
		finish.set_shader_parameter("tubes",floor_material.get_shader_parameter("tubes"))
		finish.set_shader_parameter("tube_colors",floor_material.get_shader_parameter("tube_colors"))
		finish.set_shader_parameter("case_rows",case_rows)
		finish.set_shader_parameter("case_powers",case_powers)
		if finish.shader==GLASS:
			var rows:PackedVector4Array=floor_material.get_shader_parameter("aisles")
			finish.set_shader_parameter("aisles",rows.slice(0,3))

func _fixture(id: String, p: Vector3, yaw:=0., kit:=true) -> Node3D:
	var base:=KIT if kit else "res://relay/assets/"
	var source:=base+id+".glb"
	var stock:=_reactive_fixture(id)
	if not stock.is_empty():
		source=REACTIVE_KIT+String(stock.replacement)
	var item := (load(source) as PackedScene).instantiate() as Node3D
	item.name=id
	add_child(item,true)
	item.position=p
	item.rotation.y=yaw
	if kit and not id.begins_with("cooler"):
		_finish_display(item,id)
	if not stock.is_empty():
		_place_stock(item,stock,id)
	return item

func _reactive_fixture(id:String) -> Dictionary:
	return reactive_stock.get("fixtures",{}).get(id,{})

func _place_stock(shelf:Node3D,stock:Dictionary,fixture_id:String) -> void:
	for product:Dictionary in stock.products:
		var spec:Dictionary=reactive_stock.products[str(int(product.sku))]
		var dimensions:=Vector3(float(spec.dims[0]),float(spec.dims[1]),float(spec.dims[2]))
		var ground:=Vector3(float(product.position[0]),float(product.position[1]),float(product.position[2]))
		var middle:=Vector3(float(spec.center[0]),float(spec.center[1]),float(spec.center[2]))
		var spin:=Basis(Vector3.UP,float(product.yaw))
		var container:=ReactiveItem.new()
		container.name="MarketStock_"+str(int(product.sku))
		container.fit(dimensions,float(spec.mass),StringName(spec.surface))
		container.transform=Transform3D(spin,ground+spin*middle)
		container.add_to_group("City2MarketStock")
		var art:Node3D=(load(REACTIVE_KIT+String(product.asset)) as PackedScene).instantiate()
		art.position=-middle
		container.add_child(art)
		shelf.add_child(container,true)
		container.sleeping=true
		_finish_display(container,fixture_id)

func _finish_display(item: Node3D, fixture: String, power:=1., dirt_amount:=.5) -> void:
	var is_cooler:=fixture.begins_with("cooler")
	var case_finishes: Dictionary = {}
	for node in item.find_children("*","MeshInstance3D",true,false):
		var mesh:=node as MeshInstance3D
		for i in mesh.mesh.get_surface_count():
			var source:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if not source:
				continue
			if PRINT_TEXTURES.has(source.resource_name):
				# The Blender previews embed their art. The level shares each atlas across fixtures.
				source.albedo_texture=PRINT_TEXTURES[source.resource_name]
				continue
			if PET_OPACITY.has(source.resource_name):
				if not finishes.has(source):
					var bottle:=ShaderMaterial.new()
					bottle.shader=PET
					bottle.set_shader_parameter(&"drink",source.albedo_color)
					bottle.set_shader_parameter(&"opacity",PET_OPACITY[source.resource_name])
					reflective_finishes.append(bottle)
					finishes[source]=bottle
				mesh.set_surface_override_material(i,finishes[source])
				continue
			if is_cooler and CASE_SURFACES.has(source.resource_name):
				var grade: int=CASE_SURFACES[source.resource_name]
				if not case_finishes.has(grade):
					var finish:=ShaderMaterial.new()
					finish.shader=COLD_CASE
					finish.set_shader_parameter(&"finish",grade)
					finish.set_shader_parameter(&"power",power)
					finish.set_shader_parameter(&"broken_door",fixture=="cooler_damaged")
					finish.set_shader_parameter(&"residue",dirt_amount)
					finish.set_shader_parameter(&"brushed",preload("res://relay/assets/shop_brushed_alloy.jpg"))
					if grade==0:
						finish.set_shader_parameter(&"labels",preload("res://relay/assets/chilled_labels.jpg"))
					if grade!=5:
						reflective_finishes.append(finish)
					case_finishes[grade]=finish
				mesh.set_surface_override_material(i,case_finishes[grade])
				continue
			var finish_mode: int
			match source.resource_name:
				"Package print":
					finish_mode=0
				"Powder coated shelf":
					finish_mode=1
				"Aluminium","Stainless trim","Rolled galvanised tray","Chipped steel":
					finish_mode=2
				"Slotted gondola back":
					finish_mode=6
				"Cobalt frame":
					finish_mode=8
				"Window glazing bead":
					finish_mode=9
				"Checkout worktop":
					finish_mode=10
				"Shopfront aggregate":
					finish_mode=11
				"Carton","Warehouse fibreboard","Exposed board edge":
					finish_mode=7
				"Utility masonry","Weathered limewash":
					finish_mode=3
				"Blue enamel":
					if fixture!="checkout" and fixture!="store_trim":
						continue
					finish_mode=4
				"Case fluorescent":
					finish_mode=5
				"Refrigerator glazing":
					if not is_cooler and fixture not in ["market_shell","entrance"]:
						continue
					var panel:=ShaderMaterial.new()
					panel.shader=GLASS
					if is_cooler:
						panel.render_priority=1
					panel.set_shader_parameter(&"film",preload("res://relay/assets/cooler_glass_film.png"))
					panel.set_shader_parameter(&"shelf_views",preload("res://relay/assets/relay_reflected_aisles.png"))
					panel.set_shader_parameter(&"shopfront",not is_cooler)
					panel.set_shader_parameter(&"residue",dirt_amount)
					reflective_finishes.append(panel)
					if breakable_glass and fixture=="market_shell":
						front_finish=panel
						var hidden:=StandardMaterial3D.new()
						hidden.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
						hidden.albedo_color=Color.TRANSPARENT
						mesh.set_surface_override_material(i,hidden)
						continue
					mesh.set_surface_override_material(i,panel)
					continue
				_:
					continue
			if not finishes.has(source):
				var finish:=ShaderMaterial.new()
				finish.shader=FINISH
				finish.set_shader_parameter(&"surface",finish_mode)
				finish.set_shader_parameter(&"dirt",WEATHER)
				if finish_mode in [1,2,4,6,7,8,9,10]:
					finish.set_shader_parameter(&"alloy_wear",preload("res://relay/assets/shop_brushed_alloy.jpg"))
				if finish_mode in [2,3,6,1,4,5,8,9,10]:
					reflective_finishes.append(finish)
				if finish_mode==3:
					finish.set_shader_parameter(&"boards",preload("res://fiction/materials/worn_planks.jpg"))
					finish.set_shader_parameter(&"ceramic",preload("res://fiction/materials/winter_concrete_color.jpg"))
				if source.albedo_texture:
					finish.set_shader_parameter(&"printed",source.albedo_texture)
				if finish_mode==11:
					finish.set_shader_parameter(&"printed",preload("res://fiction/materials/concrete_wall_007.jpg"))
				if finish_mode==0:
					finish.set_shader_parameter(&"printed",preload("res://relay/assets/grocery_print_editions.jpg"))
				if finish_mode==2:
					finish.set_shader_parameter(&"alloy_grade",1. if source.resource_name=="Rolled galvanised tray" or source.resource_name=="Stainless trim" else (.12 if source.resource_name=="Chipped steel" else .70))
				if finish_mode==7:
					finish.set_shader_parameter(&"kraft_has_scan",source.albedo_texture!=null)
				if finish_mode in [1,4] and source.normal_texture and source.roughness_texture:
					finish.set_shader_parameter(&"enamel_relief",source.normal_texture)
					finish.set_shader_parameter(&"enamel_finish",source.roughness_texture)
					finish.set_shader_parameter(&"has_paint_relief",true)
				finishes[source]=finish
			mesh.set_surface_override_material(i,finishes[source])

func _case_light(at:Vector3,direction:Basis,side:float,power:float,damaged:bool) -> void:
	var light:=SpotLight3D.new()
	light.name="ChilledShelfWash"
	light.light_color=Color("#badaf5" if power>.75 else "#d2e8ec")
	light.light_energy=power*(.36 if damaged else .74)
	light.light_specular=.14
	light.light_volumetric_fog_energy=0.
	light.spot_range=1.62
	light.spot_angle=67.
	light.spot_attenuation=.81
	light.spot_angle_attenuation=.69
	add_child(light,true)
	light.position=at+direction*Vector3(side*.69,1.59,.368)
	light.look_at(to_global(at+direction*Vector3(side*.19,1.09,-.08)))
