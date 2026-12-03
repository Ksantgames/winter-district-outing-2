extends RefCounted

enum Surface { MASONRY, SNOW, METAL, FABRIC, ASPHALT, GLASS, WOOD }

const HAZE := preload("res://player/art/muzzle_haze.svg")
const MUZZLE_VAPOR := preload("res://player/art/muzzle_vapor.gdshader")
const COLORS := [Color("#9c8d7e"),Color("#d7e6ee"),Color("#ffbc64"),Color("#a0a295"),
		Color("#c29568"),Color("#bdd9e4"),Color("#b28f69")]
const DUST := [Color("#a09381"),Color("#d7e6ee"),Color("#94928b"),Color("#a0a295"),
		Color("#787a75"),Color("#b8c2c2"),Color("#b89670")]
const COUNTS := [18,25,24,12,22,24,18]
const DURATIONS := [.49,.62,.39,.31,.36,.51,.55]
const TAGS := {&"asphalt":Surface.ASPHALT,&"metal":Surface.METAL,&"glass":Surface.GLASS,
		&"snow":Surface.SNOW,&"wood":Surface.WOOD,&"masonry":Surface.MASONRY}

static var _chips: Dictionary[int, BoxMesh] = {}
static var _motion: Dictionary[int,ParticleProcessMaterial] = {}
static var _last_point := Vector3.INF
static var _last_tick := -1000
static var _last_world: int
static var _muzzle_motion: ParticleProcessMaterial
static var _vapor_ribbon: QuadMesh
static var _vapor_material: ShaderMaterial

static func surface_for(hit: Dictionary) -> int:
	var body := hit.get("collider") as Node
	if body == null:
		return Surface.MASONRY
	var marked:=StringName(body.get_meta(&"impact_surface",&""))
	var sampled:=preload("res://world/contact_surface.gd").at(body,hit.get("position",Vector3.ZERO))
	if sampled!=&"":
		return Surface.ASPHALT if sampled in [&"Road",&"Ice"] else Surface.SNOW
	if TAGS.has(marked):
		return TAGS[marked]
	if body.has_method("take_projectile_hit") or body.has_method("take_hit"):
		return Surface.FABRIC
	if body.has_method("cycle_headlights"):
		return Surface.METAL
	var container:=body.get_parent()
	var title:=(String(body.name)+" "+String(container.name if container else "")).to_lower()
	if _matches(title,["glass","glazing","windowpane","windscreen"]):
		return Surface.GLASS
	if _matches(title,["wood","trunks","tree trunk","crate","workbench","pallet","door frame","plywood"]):
		return Surface.WOOD
	if _matches(title,["vehicle","car collision","fence","gate","railing","steel","bus","truck","garage door","metal","dispenser"]):
		return Surface.METAL
	if body.is_in_group("Snow") or body.is_in_group("PackedSnow") or body.is_in_group("snow_surface"):
		return Surface.SNOW
	if title.contains("continuousground") and container and hit.has("position"):
		var survey:=container.get_node_or_null("MovingSnow")
		if survey and survey.has_method("loose_at"):
			var at:Vector3=hit.position
			return Surface.SNOW if survey.loose_at(Vector2(at.x,at.z))>.24 else Surface.ASPHALT
	if _matches(title,["loggingtrack","logging track","snow bank","snowbanks","packed snow"]):
		return Surface.SNOW
	if _matches(title,["courtaccessroads","asphalt","bridge deck","road ribbon","road"]):
		return Surface.ASPHALT
	return Surface.MASONRY

static func _matches(label:String,patterns:Array) -> bool:
	for pattern:String in patterns:
		if label.contains(pattern):
			return true
	return false

static func impact(world: Node, hit: Dictionary, heading: Vector3, kind: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var normal: Vector3 = hit.normal
	if normal.length_squared() < .65:
		return
	var at: Vector3 = hit.position
	var camera := world.get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(at) > 72.0*72.0:
		return
	var time := Engine.get_physics_frames()
	var identity := world.get_instance_id()
	if _last_world == identity and time-_last_tick < 7 and _last_point.distance_squared_to(at) < .66*.66:
		return
	_last_point = at
	_last_tick = time
	_last_world = identity
	var direction := heading.bounce(normal).lerp(normal,.52).normalized()
	var chips := _material_for(kind)
	_emit(world, at+normal*.026, direction, chips, _motion[kind], COUNTS[kind], DURATIONS[kind])
	var powder := kind in [Surface.SNOW,Surface.MASONRY,Surface.ASPHALT,Surface.WOOD]
	var tint := Color(DUST[kind],.64 if powder else .36)
	_smoke(world,at+normal*.057,direction*.27+Vector3.UP*.15,tint,.31 if powder else .20,.68 if powder else .45)
	if powder:
		var side := _cross_axis(direction)
		_smoke(world,at+normal*.07+side*.055,direction*.20-side*.15+Vector3.UP*.17,
				Color(DUST[kind],.36),.24,.85)

static func _emit(world: Node, at: Vector3, direction: Vector3, shape: Mesh,
		motion: ParticleProcessMaterial, count: int, duration: float) -> void:
	var particles := GPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = .99
	particles.amount = count
	particles.lifetime = duration
	particles.fixed_fps = 60
	particles.randomness = .25
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.visibility_aabb = AABB(Vector3(-3,-3,-3),Vector3(6,6,6))
	particles.draw_pass_1 = shape
	particles.process_material = motion
	world.add_child(particles)
	particles.global_transform = Transform3D(Basis(Quaternion(Vector3.UP,direction)),at)
	particles.restart()
	particles.create_tween().tween_callback(particles.queue_free).set_delay(particles.lifetime*1.4)

static func muzzle_burst(world: Node, at: Vector3, heading: Vector3, shotgun: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var ember := _material_for(Surface.METAL)
	if not _muzzle_motion:
		_muzzle_motion = _motion[Surface.METAL].duplicate()
		_muzzle_motion.spread = 32.
		_muzzle_motion.initial_velocity_min = 2.9
		_muzzle_motion.initial_velocity_max = 8.5
		_muzzle_motion.scale_min = .32
		_muzzle_motion.scale_max = .83
	_emit(world,at+heading*.055,heading,ember,_muzzle_motion,17 if shotgun else 11,.27 if shotgun else .19)
	_muzzle_vapor(world,at,heading,shotgun)

static func _muzzle_vapor(world: Node, at: Vector3, heading: Vector3, shotgun: bool) -> void:
	if not _vapor_ribbon:
		_vapor_ribbon = QuadMesh.new()
		_vapor_ribbon.size = Vector2.ONE
		_vapor_material = ShaderMaterial.new()
		_vapor_material.shader = MUZZLE_VAPOR
	var side := _cross_axis(heading)
	var lift := side.cross(heading)
	var size := 1.31 if shotgun else 1.
	# Distance forward, sideways drift and rise are different for each piece.
	var streams: Array[Vector3] = [Vector3(.66,-.021,.06),Vector3(.44,.108,.13)]
	if shotgun:
		streams.append(Vector3(.56,-.113,.092))
	for index in streams.size():
		var vapor := MeshInstance3D.new()
		vapor.name = "MuzzleVapor"
		vapor.mesh = _vapor_ribbon
		vapor.material_override = _vapor_material
		vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vapor.extra_cull_margin = .5
		world.add_child(vapor)
		vapor.add_to_group(&"muzzle_vapor")
		vapor.global_basis = Basis.looking_at(heading,lift)
		vapor.set_instance_shader_parameter(&"variant",fposmod(float(Engine.get_physics_frames())*.617+float(index)*7.9,19.))
		vapor.set_instance_shader_parameter(&"concentration",(.34 if index==0 else .22)*(1.08 if shotgun else 1.))
		var flow := streams[index]*size
		var scale := size*(1.0 if index==0 else .76)
		var age_at := _advect_vapor.bind(vapor,at,heading,side,lift,flow,scale)
		age_at.call(0.0)
		var life := (.44 if shotgun else .34)+float(index)*.026
		var motion := vapor.create_tween()
		motion.tween_method(age_at,0.0,1.0,life)
		motion.tween_callback(vapor.queue_free)

static func _advect_vapor(age: float, vapor: MeshInstance3D, at: Vector3, heading: Vector3,
		side: Vector3, lift: Vector3, flow: Vector3, size: float) -> void:
	var jet := 1.-pow(1.-age,4.2)
	var diffusion := smoothstep(.12,1.,age)
	vapor.global_position = at+heading*(.095+flow.x*jet)+side*(flow.y*jet)+lift*(flow.z*age)
	vapor.scale = Vector3(size*lerpf(.043,.165,jet),1.,size*(.15+.16*jet+.075*diffusion))
	vapor.set_instance_shader_parameter(&"age",age)

static func _cross_axis(direction: Vector3) -> Vector3:
	return direction.cross(Vector3.FORWARD if absf(direction.y)>.96 else Vector3.UP).normalized()

static func drop_case(world: Node, model: PackedScene, pose: Transform3D, toss: Vector3,
		angular: Vector3, shotgun: bool, landed: Callable) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shell := RigidBody3D.new()
	shell.name = "SpentCase"
	shell.mass = .018 if shotgun else .007
	shell.collision_layer = 0
	shell.collision_mask = 1
	shell.contact_monitor = true
	shell.max_contacts_reported = 2
	shell.angular_damp = 1.3
	shell.linear_damp = .23
	var contact := PhysicsMaterial.new()
	contact.friction = .47
	contact.bounce = .35 if shotgun else .48
	shell.physics_material_override = contact
	var shape := CollisionShape3D.new()
	var hull := CylinderShape3D.new()
	hull.radius = .010 if shotgun else .006
	hull.height = .055 if shotgun else .020
	shape.shape = hull
	shell.add_child(shape)
	shell.add_child(model.instantiate())
	world.add_child(shell)
	shell.global_transform = pose
	shell.linear_velocity = toss
	shell.angular_velocity = angular
	shell.body_entered.connect(func(body: Node) -> void:
		if landed.is_valid():
			landed.call(shell.global_position,surface_for({"collider":body})),CONNECT_ONE_SHOT)
	shell.create_tween().tween_callback(shell.queue_free).set_delay(2.25)

static func _material_for(kind: int) -> BoxMesh:
	if _chips.has(kind):
		return _chips[kind]
	var spark := kind in [Surface.METAL,Surface.ASPHALT]
	var snow := kind == Surface.SNOW
	var profiles: Array[Vector3] = [Vector3(.027,.041,.028),Vector3(.027,.029,.035),
			Vector3(.013,.146,.010),Vector3(.011,.029,.012),Vector3(.011,.102,.008),
			Vector3(.016,.047,.006),Vector3(.011,.061,.006)]
	var chip := BoxMesh.new()
	chip.size = profiles[kind]
	var material := StandardMaterial3D.new()
	material.albedo_color = COLORS[kind]
	material.roughness = .86
	if spark:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.emission_enabled = true
		material.emission = Color("#ffd084") if kind==Surface.METAL else Color("#ff8e47")
		material.emission_energy_multiplier = 2.1 if kind==Surface.METAL else 1.55
	elif kind==Surface.GLASS:
		material.roughness=.19
		material.metallic_specular=.68
	chip.material = material
	_chips[kind] = chip
	var motion := ParticleProcessMaterial.new()
	motion.direction = Vector3.UP
	motion.spread = 39.0 if spark else (65.0 if kind == Surface.GLASS else 78.0)
	motion.gravity = Vector3.DOWN*(2.6 if snow else 7.4)
	motion.initial_velocity_min = 2.7 if spark else .55
	motion.initial_velocity_max = 8.2 if spark else (4.4 if kind==Surface.GLASS else 2.85)
	motion.damping_min = 1.5
	motion.damping_max = 3.4
	motion.scale_min = .32
	motion.scale_max = 1.32
	motion.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	var sizes := Curve.new()
	sizes.add_point(Vector2(0.0,1.0))
	sizes.add_point(Vector2(.55,.71))
	sizes.add_point(Vector2(1.0,.02))
	var curve := CurveTexture.new()
	curve.curve = sizes
	motion.scale_curve = curve
	_motion[kind] = motion
	return chip

static func _smoke(world: Node, at: Vector3, drift: Vector3, tint: Color, width: float, duration: float) -> void:
	var puff := Sprite3D.new()
	puff.texture = HAZE
	puff.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	puff.pixel_size = width / HAZE.get_width()
	puff.modulate = tint
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(puff)
	puff.global_position = at
	puff.scale *= .55
	var dissolve := puff.create_tween().set_parallel()
	dissolve.tween_property(puff,"global_position",at+drift,duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	dissolve.tween_property(puff,"scale",Vector3.ONE*2.15,duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	dissolve.tween_property(puff,"modulate:a",0.0,duration*.93).set_delay(duration*.07).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	dissolve.chain().tween_callback(puff.queue_free)
