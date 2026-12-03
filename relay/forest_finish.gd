extends RefCounted

const BARK := preload("res://fiction/art/winter_district_snowy_spruce_bark_color.png")
const BARK_NORMAL := preload("res://fiction/art/winter_district_snowy_spruce_bark_normal_128.png")
const SNOW := preload("res://visual_lab/vendor/ambientcg_snow004/Snow004_1K-JPG_Color.jpg")
const SNOW_NORMAL := preload("res://visual_lab/vendor/ambientcg_snow004/Snow004_1K-JPG_NormalGL.jpg")
const SNOW_ROUGHNESS := preload("res://visual_lab/vendor/ambientcg_snow004/Snow004_1K-JPG_Roughness.jpg")

static func crown_finish() -> ShaderMaterial:
	var finish:=ShaderMaterial.new()
	finish.shader=preload("res://relay/spruce_snow.gdshader")
	finish.set_shader_parameter("crust",preload("res://relay/assets/winter_crust_field.png"))
	return finish

static func apply(art:Node3D,crown:ShaderMaterial) -> void:
	for part:MeshInstance3D in art.find_children("*","MeshInstance3D",true,false):
		var mesh:=part.mesh.duplicate() as ArrayMesh
		part.mesh=mesh
		for i:int in mesh.get_surface_count():
			var source:=mesh.surface_get_material(i) as StandardMaterial3D
			if not source:
				continue
			var name:=source.resource_name
			if name.begins_with("Snow clumps caught"):
				mesh.surface_set_material(i,crown)
				continue
			var finish:=source.duplicate() as StandardMaterial3D
			if name.begins_with("Cut pine bark"):
				finish.albedo_texture=BARK
				finish.albedo_color=Color("#77756b")
				finish.normal_enabled=true
				finish.normal_texture=BARK_NORMAL
				finish.normal_scale=.58
			elif name.begins_with("Ploughed snow"):
				finish.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
				finish.cull_mode=BaseMaterial3D.CULL_DISABLED
				finish.albedo_texture=SNOW
				finish.normal_enabled=true
				finish.normal_texture=SNOW_NORMAL
				finish.normal_scale=.55
				finish.roughness_texture=SNOW_ROUGHNESS
			elif name.begins_with("Winter needle sprays"):
				finish.albedo_color=Color("#a3aea6")
				finish.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				finish.alpha_scissor_threshold=.30
				finish.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				finish.alpha_antialiasing_edge=.23
				finish.cull_mode=BaseMaterial3D.CULL_DISABLED
				finish.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			else:
				continue
			mesh.surface_set_material(i,finish)
