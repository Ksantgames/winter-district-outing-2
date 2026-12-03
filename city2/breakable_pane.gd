extends StaticBody3D

var view:MeshInstance3D
var pane_size:Vector3
var intact:=true
var plate:Material

func configure(dimensions:Vector3,finish:Material) -> void:
	pane_size=dimensions
	plate=finish
	set_meta(&"impact_surface",&"glass")
	var box:=BoxMesh.new()
	box.size=dimensions
	view=MeshInstance3D.new()
	view.mesh=box
	view.material_override=finish
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	var rectangle:=BoxShape3D.new()
	rectangle.size=dimensions
	var collider:=CollisionShape3D.new()
	collider.shape=rectangle
	collider.set_meta(&"optical_material",finish)
	collider.set_meta(&"optical_glass",true)
	collider.set_meta(&"optical_thickness",minf(dimensions.x,minf(dimensions.y,dimensions.z)))
	add_child(collider)

func take_projectile_hit(_damage:float,direction:Vector3,at:Vector3) -> bool:
	if intact:
		intact=false
		_break.call_deferred(direction,at)
	return false

func _break(direction:Vector3,at:Vector3) -> void:
	view.hide()
	collision_layer=0
	collision_mask=0
	if DisplayServer.get_name()=="headless":
		return
	var finish:=StandardMaterial3D.new()
	finish.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	finish.albedo_color=Color(.61,.76,.82,.39)
	finish.roughness=.21
	finish.cull_mode=BaseMaterial3D.CULL_DISABLED
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(global_position)
	for i in 12:
		var span:=rng.randf_range(.046,.18)
		var polygon:=SurfaceTool.new()
		polygon.begin(Mesh.PRIMITIVE_TRIANGLES)
		polygon.add_vertex(Vector3(-span*.5,-span*.35,0.))
		polygon.add_vertex(Vector3(span*.55,-span*.23,0.))
		polygon.add_vertex(Vector3(rng.randf_range(-.5,.4)*span,span*.7,0.))
		polygon.generate_normals()
		var shard:=RigidBody3D.new()
		shard.mass=.04
		shard.collision_layer=0
		shard.collision_mask=1
		var mesh:=MeshInstance3D.new()
		mesh.mesh=polygon.commit()
		mesh.material_override=finish
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shard.add_child(mesh)
		var bounds:=CollisionShape3D.new()
		var box:=BoxShape3D.new()
		box.size=Vector3(span,span,.012)
		bounds.shape=box
		shard.add_child(bounds)
		get_parent().add_child(shard)
		shard.global_position=at+Vector3(rng.randf_range(-.31,.31),rng.randf_range(-.43,.43),
			rng.randf_range(-.31,.31))+direction*.075
		shard.rotation=Vector3(rng.randf_range(-.2,.2),rng.randf_range(-3.,3.),rng.randf_range(-.3,.3))
		shard.linear_velocity=direction*rng.randf_range(1.7,5.1)+Vector3(rng.randf_range(-.7,.7),
			rng.randf_range(-.3,1.4),rng.randf_range(-.7,.7))
		shard.angular_velocity=Vector3(rng.randf_range(-12.,12.),rng.randf_range(-10.,10.),rng.randf_range(-12.,12.))
		shard.create_tween().tween_callback(shard.queue_free).set_delay(4.5+rng.randf())
