extends Node3D

const ASSETS := "res://relay/assets/"
const LOOSE_PROP_LAYER := 1 << 6
const SPRUCE := preload("res://relay/assets/relay_pine.glb")
const SPRUCE_MID := preload("res://relay/assets/relay_pine_mid.glb")
const SPRUCE_OPEN := preload("res://relay/assets/relay_spruce_open.glb")
const SPRUCE_OPEN_MID := preload("res://relay/assets/relay_spruce_open_mid.glb")
const DriveRoute := preload("res://relay/drive_route.gd")
var data: Dictionary
var drive_route: DriveRoute
var materials: Dictionary = {}
var light_positions := PackedVector3Array()
var covered_civic_spaces: Array[AABB] = []
var ballast: OmniLight3D
var finish_lamp: OmniLight3D
var laser_foliage:=preload("res://relay/laser_foliage.gd").new()

func _prepare_materials() -> void:
	for pair in [["brick","b4a39a","brick"],["cement","93949a","concrete"],["snow","a9b5c3",""],
			["steel","4a5967",""],["rail","a6afb1",""],["red","813e40",""],["blue","3a526a",""],
			["asphalt","999da2","forest_asphalt"],["wood","8e8272","forest_deck"],["trim","e2d9bf",""],
			["glass","607579",""],["shopfloor","ead2ab","market_tile"],["rubber","252b31",""],
			["stripe","ddd7b4",""],["ochre","bb994a",""],["plaster","d4c6a9","market_plaster"],
			["trim_metal","c9c4b8","market_trim"],["garage_door","b7c7d7","relay_blue"],
			["shore_ice","7d8799","forest_ice"]]:
		materials[pair[0]] = finish(Color(pair[1]),pair[2])
	materials.glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	materials.glass.albedo_color = Color(.43,.58,.64,.19)
	materials.glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	materials.glass.roughness = .16
	materials.shopfloor.uv1_scale=Vector3.ONE*.19
	materials.shopfloor.roughness=.47
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://world/worn_enamel.gdshader")
	enamel.set_shader_parameter("chipped_paint",preload("res://fiction/materials/green_metal_rust.jpg"))
	enamel.set_shader_parameter("relief_map",preload("res://fiction/materials/winter_concrete_surface.png"))
	enamel.set_shader_parameter("enamel",Color("#687e89"))
	materials.garage_door = enamel
	var brickwork := ShaderMaterial.new()
	brickwork.shader = preload("res://relay/garage_masonry.gdshader")
	brickwork.set_shader_parameter("bricks",preload("res://fiction/materials/brick_wall_006.jpg"))
	brickwork.set_shader_parameter("limewash",preload("res://fiction/materials/painted_concrete_02.jpg"))
	brickwork.set_shader_parameter("pores",preload("res://fiction/materials/winter_concrete_surface.png"))
	materials.garage_brick = brickwork
	var footing := materials.cement.duplicate() as StandardMaterial3D
	footing.albedo_texture = preload("res://fiction/materials/winter_concrete_color.jpg")
	footing.albedo_color = Color("#8f9289")
	materials.footing = footing
	var lamp_strip:=finish(Color("#ffe8c9"))
	lamp_strip.emission_enabled=true
	lamp_strip.emission=Color("#ffcc8f")
	lamp_strip.emission_energy_multiplier=2.3
	materials.fixture=lamp_strip

func finish(color: Color, image_name := "") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = .88
	if image_name:
		mat.albedo_texture = load(ASSETS+image_name+".jpg")
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE*.38
	return mat

func solid_box(label: String,pos: Vector3,size: Vector3,mat: String,solid := true,angle := 0.) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = mesh
	piece.material_override = materials[mat]
	piece.position = pos
	piece.rotation.y = angle
	add_child(piece,true)
	if solid:
		_box_collision(piece,size)
	return piece

func _box_collision(parent: Node3D,size: Vector3,offset := Vector3.ZERO,impact_surface: StringName = &"") -> void:
	var body := StaticBody3D.new()
	body.add_to_group("Road")
	if parent.has_meta(&"optical_geometry"):
		body.set_meta(&"optical_proxy",true)
	if not impact_surface.is_empty():
		body.set_meta(&"impact_surface",impact_surface)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = offset
	body.add_child(shape)
	parent.add_child(body)

func bulb(pos: Vector3,tint: Color,power: float,radius: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = tint
	light.light_energy = power
	light.omni_range = radius
	light.omni_attenuation = 1.45
	light.distance_fade_enabled = true
	light.distance_fade_begin = 64.
	light.distance_fade_length = 22.
	add_child(light)
	light_positions.append(pos)
	return light

func height_at(_x:float,_z:float) -> float:
	return 0.
