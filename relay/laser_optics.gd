extends Node3D
## Laser transport. Rays locate the interfaces; normal Godot lights
## shade the receivers using their own roughness, normals and albedo.

const Projectile := preload("res://player/flight_projectile.gd")
const Surfaces := preload("res://player/shot_fx.gd")
const Foliage := preload("res://relay/laser_foliage.gd")
const DETAIL_LAYER := 1 << 7
const LOOSE_PROP_LAYER := 1 << 6
const TRACE_MASK := Projectile.CONTACT_MASK | LOOSE_PROP_LAYER | DETAIL_LAYER
const GLASS_IOR := 1.50
const AIR_EXTINCTION := .006
const RED := Color(1.,.049,.030)

class Leg:
	var origin:Vector3
	var axis:Vector3
	var distance:float
	var power:float
	var hit:Dictionary

	func _init(start:Vector3,direction:Vector3,reach:float,energy:float,contact:Dictionary) -> void:
		origin=start
		axis=direction
		power=energy
		hit=contact
		distance=origin.distance_to(hit.position) if not hit.is_empty() else reach

var primary:Leg
var reflection:Leg
var transmission:Leg
var primary_light:SpotLight3D
var edge_light:SpotLight3D
var reflected_light:SpotLight3D
var transmitted_light:SpotLight3D
var scatter_light:OmniLight3D
var reflection_share:=0.
var transmission_share:=0.
var surface_response:=Vector3(.80,0.,0.) # roughness, metalness, glass
var foliage: Foliage

static func cast(world:World3D,origin:Vector3,end:Vector3,ignored:Array[RID]) -> Dictionary:
	var ray:=PhysicsRayQueryParameters3D.create(origin,end,TRACE_MASK,ignored)
	return intersect(world.direct_space_state,ray)

func _trace(world:World3D,start:Vector3,direction:Vector3,reach:float,energy:float,ignored:Array[RID]) -> Leg:
	var end:=start+direction*reach
	var contact:=cast(world,start,end,ignored)
	if foliage:
		var branch:=foliage.hit_segment(start,contact.get("position",end))
		if not branch.is_empty():
			contact=branch
	return Leg.new(start,direction,reach,energy,contact)

static func intersect(space:PhysicsDirectSpaceState3D,ray:PhysicsRayQueryParameters3D) -> Dictionary:
	var hit:=space.intersect_ray(ray)
	if hit.is_empty() or not hit.collider.has_meta(&"optical_proxy"):
		return hit
	var original:=ray.exclude
	var exact:=original.duplicate()
	while not hit.is_empty() and hit.collider.has_meta(&"optical_proxy"):
		exact.append(hit.rid)
		ray.exclude=exact
		hit=space.intersect_ray(ray)
	ray.exclude=original
	return hit

static func register_optical_model(model:Node3D) -> void:
	model.set_meta(&"optical_geometry",true)
	if model is MeshInstance3D:
		register_optical_surface(model)
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		register_optical_surface(part)

static func register_optical_surface(fixture:MeshInstance3D) -> void:
	var mesh:=fixture.mesh
	if not mesh:
		return
	var shapes:Array=mesh.get_meta(&"relay_optical_shapes",[])
	if shapes.is_empty():
		shapes.resize(mesh.get_surface_count())
		for slot in shapes.size():
			var data:=mesh.surface_get_arrays(slot)
			var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var faces:=vertices
			if data[Mesh.ARRAY_INDEX] is PackedInt32Array and not data[Mesh.ARRAY_INDEX].is_empty():
				var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
				faces=PackedVector3Array()
				faces.resize(indices.size())
				for i in indices.size():
					faces[i]=vertices[indices[i]]
			var clean:=PackedVector3Array()
			for i in range(0,faces.size()-2,3):
				var a:=faces[i]
				var b:=faces[i+1]
				var c:=faces[i+2]
				if (b-a).cross(c-a).length_squared()>1.0e-12:
					clean.append(a)
					clean.append(b)
					clean.append(c)
			if clean.is_empty():
				continue
			var shape:=ConcavePolygonShape3D.new()
			shape.backface_collision=true
			shape.set_faces(clean)
			shapes[slot]=shape
		mesh.set_meta(&"relay_optical_shapes",shapes)
	var optic:StaticBody3D
	for slot in shapes.size():
		if not shapes[slot]:
			continue
		if not optic:
			optic=StaticBody3D.new()
			optic.name="LaserSurface"
			optic.collision_layer=DETAIL_LAYER
			optic.collision_mask=0
			fixture.add_child(optic)
		var surface:=CollisionShape3D.new()
		surface.shape=shapes[slot]
		var paint:=fixture.get_active_material(slot)
		if paint is BaseMaterial3D:
			surface.set_meta(&"optical_material",paint)
		optic.add_child(surface)

static func material_owner(hit:Dictionary) -> Node:
	var body:=hit.get("collider") as CollisionObject3D
	return body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as Node if body else null

func _ready() -> void:
	if DisplayServer.get_name()=="headless":
		return
	primary_light=_make_spot("DirectLaserLight")
	edge_light=_make_spot("DirectLaserEdgeLight")
	reflected_light=_make_spot("ReflectedLaserLight")
	transmitted_light=_make_spot("TransmittedLaserLight")
	scatter_light=OmniLight3D.new()
	_init_light(scatter_light,"LocalLaserScatter")
	scatter_light.omni_attenuation=2.
	scatter_light.light_specular=.18

func _make_spot(label:String) -> SpotLight3D:
	var point:=SpotLight3D.new()
	_init_light(point,label)
	point.spot_attenuation=2.
	point.spot_angle_attenuation=1.6
	point.shadow_enabled=true
	point.shadow_bias=.013
	point.shadow_normal_bias=.018
	return point

func _init_light(light:Light3D,label:String) -> void:
	light.name=label
	light.light_color=RED
	light.light_indirect_energy=0.
	light.light_volumetric_fog_energy=.035
	light.distance_fade_enabled=true
	light.distance_fade_begin=245.
	light.distance_fade_shadow=245.
	light.distance_fade_length=22.
	add_child(light)
	light.top_level=true
	light.hide()

func update_path(origin:Vector3,axis:Vector3,reach:float,ignored:Array[RID]) -> void:
	var world:=get_world_3d()
	primary=_trace(world,origin,axis,reach,1.,ignored)
	reflection=null
	transmission=null
	reflection_share=0.
	transmission_share=0.
	surface_response=Vector3(.80,0.,0.)
	if primary.hit.get("foliage",false):
		surface_response=Vector3(.92,0.,0.)
	elif not primary.hit.is_empty():
		_split_at_surface(world,reach,ignored)
	if primary_light:
		_update_lighting()

func _split_at_surface(world:World3D,reach:float,ignored:Array[RID]) -> void:
	var hit:=primary.hit
	surface_response=_response(hit)
	var normal:Vector3=hit.normal
	var cosine:=clampf(-primary.axis.dot(normal),.002,1.)
	var at:Vector3=hit.position
	var remaining:=reach-primary.distance
	if remaining<.045:
		return
	var exclusions:=ignored.duplicate()
	exclusions.append(hit.rid)
	var incident:=exp(-AIR_EXTINCTION*primary.distance)
	if surface_response.z>.5:
		# A parallel pane returns a specular ray and refracts the transmitted
		# ray twice. Its outgoing direction is parallel, with a lateral offset.
		var cos_glass:=sqrt(1.-(1.-cosine*cosine)/(GLASS_IOR*GLASS_IOR))
		var inside:Vector3=(primary.axis+normal*cosine)/GLASS_IOR-normal*cos_glass
		var owner:=material_owner(hit)
		var thickness:=float(owner.get_meta(&"optical_thickness",.010)) if owner else .010
		var depth:=clampf(thickness,.002,.12)/cos_glass
		var pass_through:=exp(-.90*depth)
		var facing:=_dielectric_reflectance(cosine,cos_glass)
		var enter:=1.-facing
		# Sum the power from the front interface and repeated internal passes.
		# At this scale their paths are represented by one ray in each direction.
		var round_trip:=facing*facing*pass_through*pass_through
		transmission_share=enter*enter*pass_through/(1.-round_trip)
		reflection_share=facing+transmission_share*facing*pass_through
		var exit:=at+inside*depth+primary.axis*.006
		transmission=_trace(world,exit,primary.axis,remaining,incident*transmission_share,exclusions)
	elif surface_response.y>.45 and surface_response.x<.42:
		var f0:=lerpf(.42,.73,surface_response.y)
		var glossy:=1.-smoothstep(.06,.42,surface_response.x)
		reflection_share=lerpf(f0,1.,pow(1.-cosine,5.))*glossy
	if reflection_share>.014:
		var reflected:=primary.axis.bounce(normal).normalized()
		reflection=_trace(world,at+normal*.006,reflected,remaining,incident*reflection_share,exclusions)

static func _dielectric_reflectance(air_cosine:float,glass_cosine:float) -> float:
	var parallel:=(GLASS_IOR*air_cosine-glass_cosine)/(GLASS_IOR*air_cosine+glass_cosine)
	var perpendicular:=(air_cosine-GLASS_IOR*glass_cosine)/(air_cosine+GLASS_IOR*glass_cosine)
	return .5*(parallel*parallel+perpendicular*perpendicular)

static func _response(hit:Dictionary) -> Vector3:
	var owner:=material_owner(hit)
	if owner and owner.has_meta(&"optical_material"):
		var material:=owner.get_meta(&"optical_material") as BaseMaterial3D
		if material:
			return Vector3(material.roughness,material.metallic,float(owner.has_meta(&"optical_glass")))
	match Surfaces.surface_for(hit):
		Surfaces.Surface.GLASS: return Vector3(.10,0.,1.)
		Surfaces.Surface.METAL: return Vector3(.52,.56,0.)
		Surfaces.Surface.WOOD: return Vector3(.71,0.,0.)
		Surfaces.Surface.SNOW: return Vector3(.88,0.,0.)
	return Vector3(.80,0.,0.)

func _update_lighting() -> void:
	var glass:=surface_response.z>.5
	edge_light.hide()
	_paint_contact(primary_light,primary,1.-reflection_share,glass)
	_paint_contact(reflected_light,reflection,1.,false)
	_paint_contact(transmitted_light,transmission,1.,false)
	_scatter_contact(primary,1.-reflection_share,glass)

func _scatter_contact(leg:Leg,fraction:float,glass:bool) -> void:
	scatter_light.visible=not leg.hit.is_empty() and not glass
	if scatter_light.visible:
		var normal:Vector3=leg.hit.normal
		var branch:bool=leg.hit.get("foliage",false)
		var long_shot:=smoothstep(25.,155.,leg.distance) if branch else 0.
		var floor_glare:=0. if branch else near_matte_floor(leg,_response(leg.hit).x)
		scatter_light.global_position=leg.hit.position+normal*(.095 if branch else .042)
		scatter_light.omni_range=lerpf(.24,.94,long_shot)
		scatter_light.light_energy=lerpf(.010,.18,long_shot)*leg.power*fraction \
			*lerpf(1.,.24,floor_glare)*exp(-AIR_EXTINCTION*leg.distance)

func shade_edge(front:Leg,back:Leg) -> void:
	_paint_contact(primary_light,front,1.,false)
	_paint_contact(edge_light,back,1.,false)
	_scatter_contact(front,1.,false)

static func near_matte_floor(leg:Leg,roughness:float) -> float:
	var normal:Vector3=leg.hit.normal
	var down:=leg.origin.y-float(leg.hit.position.y)
	return smoothstep(.73,.97,normal.y)*smoothstep(.66,.83,roughness) \
		*smoothstep(.72,1.05,down)*(1.-smoothstep(1.35,2.25,leg.distance))

func _paint_contact(point:SpotLight3D,leg:Leg,fraction:float,glass:bool) -> void:
	point.visible=leg!=null and not leg.hit.is_empty() and leg.power*fraction>.012
	if not point.visible:
		return
	var at:Vector3=leg.hit.position
	var branch:bool=leg.hit.get("foliage",false)
	var floor_glare:=0. if branch else near_matte_floor(leg,_response(leg.hit).x)
	var long_shot:=smoothstep(25.,155.,leg.distance) if branch else 0.
	var setback:=minf(lerpf(.16,.76,long_shot),leg.distance*.70)
	var up:=Vector3.FORWARD if absf(leg.axis.y)>.96 else Vector3.UP
	point.global_transform=Transform3D(Basis.looking_at(leg.axis,up),at-leg.axis*setback)
	var radius:=clampf(.029+leg.distance*.00105,.030,.076)+.46*long_shot
	point.spot_range=setback+lerpf(.085,.48,long_shot)
	point.spot_angle=rad_to_deg(atan2(radius,setback))
	point.light_energy=(.027 if glass else lerpf(.115,1.65,long_shot))*leg.power*fraction \
		*lerpf(1.,.64,floor_glare)*exp(-AIR_EXTINCTION*leg.distance)
	point.light_specular=1.30 if glass else lerpf(1.05,.20,floor_glare)
