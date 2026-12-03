extends Node3D
## Material-batched fixtures for close-range, traversable interiors.

var paints: Dictionary
var shapes: Dictionary[String,Mesh] = {}
var pieces: Dictionary[String,Array] = {}
var blockers := StaticBody3D.new()
var breakable_glass:=false

func _prepare(materials: Dictionary) -> void:
	paints = materials.duplicate()
	shapes["box"] = BoxMesh.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = .5
	cylinder.bottom_radius = .5
	cylinder.height = 1.
	cylinder.radial_segments = 20
	cylinder.rings = 0
	shapes["tube"] = cylinder
	blockers.name = "FloorWallsFurniture"
	blockers.add_to_group("Road")
	add_child(blockers)

func _paint(hex: String, image: Texture2D, scale_m: float, rough := .85, metal := 0.) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = rough
	mat.metallic = metal
	if image:
		mat.albedo_texture = image
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE*scale_m
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

func _part(shape: String, mat: String, p: Vector3, basis: Basis) -> void:
	var key := shape+"|"+mat
	if not pieces.has(key):
		pieces[key] = []
	pieces[key].append(Transform3D(basis,p))

func _box(p: Vector3, size: Vector3, mat: String, solid := false, yaw := 0.) -> void:
	var frame := Basis(Vector3.UP,yaw)
	var pane:=mat in ["old_glass","clerestory"]
	if pane and solid and breakable_glass:
		_breakable_window(p,size,paints[mat],frame)
		return
	_part("box",mat,p,frame.scaled_local(size))
	if solid:
		var glass:StaticBody3D
		if pane:
			glass=StaticBody3D.new()
			glass.name="Glazing"
			glass.add_to_group("Road")
			add_child(glass)
		var body:=_obstacle(p,size,frame,glass)
		var collider:=body.get_child(-1)
		if paints[mat] is BaseMaterial3D:
			collider.set_meta(&"optical_material",paints[mat])
		if pane:
			collider.set_meta(&"optical_glass",true)
			collider.set_meta(&"optical_thickness",minf(size.x,minf(size.y,size.z)))

func _breakable_window(p:Vector3,size:Vector3,finish:Material,frame:=Basis.IDENTITY) -> void:
	var window:=preload("res://city2/breakable_pane.gd").new()
	window.name="BreakableGlazing"
	window.configure(size,finish)
	window.transform=Transform3D(frame,p)
	add_child(window,true)

func _obstacle(p: Vector3, size: Vector3, rotation := Basis.IDENTITY,
		receiver: StaticBody3D = null) -> StaticBody3D:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.transform = Transform3D(rotation,p)
	var solid := receiver if receiver != null else blockers
	solid.add_child(col)
	return solid

func _tube(a: Vector3, b: Vector3, diameter: float, mat: String) -> void:
	var y := (b-a).normalized()
	var x := Vector3.RIGHT if absf(y.x)<.8 else Vector3.BACK
	var z := x.cross(y).normalized()
	var basis := Basis(y.cross(z),y,z)
	_part("tube",mat,(a+b)*.5,basis.scaled_local(Vector3(diameter,a.distance_to(b),diameter)))

func _bake() -> void:
	for key in pieces:
		var pair := key.split("|")
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = shapes[pair[0]]
		batch.instance_count = pieces[key].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,pieces[key][i])
		var view := MultiMeshInstance3D.new()
		view.name = pair[1]+"_"+pair[0]
		view.multimesh = batch
		view.material_override = paints[pair[1]]
		add_child(view)

func _light(p: Vector3, color: String, energy: float, reach: float, shadows: bool) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = p
	light.light_color = Color(color)
	light.light_energy = energy
	light.light_size = .13
	light.omni_range = reach
	light.omni_attenuation = 1.33
	light.shadow_enabled = shadows
	light.distance_fade_enabled = true
	light.distance_fade_begin = 38.
	light.distance_fade_length = 12.
	add_child(light)
	return light

func _caption(p: Vector3, words: String, height: float, yaw: float, tint: String) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 56
	label.pixel_size = height/56.
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.modulate = Color(tint)
	label.position = p
	label.rotation.y = yaw
	label.visibility_range_end = 48
	add_child(label)

