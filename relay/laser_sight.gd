extends Node3D

const Optics := preload("res://relay/laser_optics.gd")
const MARK := preload("res://relay/laser_spot.gdshader")
const SHAFT := preload("res://relay/laser_beam.gdshader")
const GRID_SIDE := 7
const APERTURE := .043
const DIVERGENCE := .0011
const REACH := 260.
const SIGHT_ZERO := 12.

class Receiver:
	var hit: Dictionary
	var sum := Vector3.ZERO
	var energy := 0.

	func _init(first:Dictionary) -> void:
		hit=first.duplicate()

	func add(contact:Dictionary,weight:float) -> void:
		sum+=Vector3(contact.position)*weight
		energy+=weight

	func center() -> Vector3:
		return sum/energy

var beam: MeshInstance3D
var edge_beam: MeshInstance3D
var reflected_beam: MeshInstance3D
var transmitted_beam: MeshInstance3D
var spot: MeshInstance3D
var optics := Optics.new()
var footprint: ImmediateMesh
var hit_point := Vector3.INF
var beam_length := 0.
var samples := PackedVector3Array()
var sample_depths := PackedFloat32Array()
var sample_bodies: Array[RID] = []
var sample_incidence := PackedFloat32Array()

func _ready() -> void:
	add_child(optics)
	hide()
	if DisplayServer.get_name()=="headless":
		return
	var tube:=CylinderMesh.new()
	tube.top_radius=.0027
	tube.bottom_radius=.0019
	tube.height=1.
	tube.radial_segments=12
	tube.rings=0
	tube.cap_bottom=false
	tube.cap_top=false
	beam=_piece(tube,SHAFT)
	edge_beam=_piece(tube,SHAFT)
	reflected_beam=_piece(tube,SHAFT)
	transmitted_beam=_piece(tube,SHAFT)
	footprint=ImmediateMesh.new()
	spot=_piece(footprint,MARK)
	samples.resize(GRID_SIDE*GRID_SIDE)
	sample_depths.resize(samples.size())
	sample_bodies.resize(samples.size())
	sample_incidence.resize(samples.size())

func _piece(mesh:Mesh, shader:Shader) -> MeshInstance3D:
	var material:=ShaderMaterial.new()
	material.shader=shader
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.top_level=true
	return node

func follow(player:CharacterBody3D,enabled:bool) -> void:
	visible=enabled
	hit_point=Vector3.INF
	beam_length=0.
	if not enabled:
		return
	var emitter:Node3D=player.source_model.laser_mounts[player.slot]
	var origin:=emitter.global_position
	if not player._ray(player.head.global_position,origin,9).is_empty():
		hide()
		return
	# The animated frame supplies the attachment position. Calibrate its
	# optical axis to the same moving bore the game uses for projectile launch.
	var axis:=beam_axis(origin,player.muzzle)
	var housing:=emitter.get_parent() as Node3D
	housing.global_basis=Basis.looking_at(axis,housing.global_basis.y)
	project_from(origin,axis,REACH,[player.get_rid()])

static func beam_axis(emitter:Vector3,muzzle:Marker3D) -> Vector3:
	var zero:=muzzle.global_position-muzzle.global_basis.z.normalized()*SIGHT_ZERO
	return emitter.direction_to(zero)

func aim_reference(player:CharacterBody3D) -> Vector3:
	if visible and hit_point.is_finite():
		return hit_point
	var emitter:Node3D=player.source_model.laser_mounts[player.slot]
	var origin:=emitter.global_position
	var axis:=beam_axis(origin,player.muzzle)
	var leg:=optics._trace(get_world_3d(),origin,axis,REACH,1.,[player.get_rid()])
	return leg.hit.get("position",origin+axis*REACH)

func project_from(origin:Vector3, axis:Vector3, reach:float, ignored:Array[RID]) -> void:
	var world:=get_world_3d()
	optics.update_path(origin,axis,reach,ignored)
	hit_point=optics.primary.hit.get("position",Vector3.INF)
	beam_length=optics.primary.distance
	if not beam:
		return
	_draw_beam(beam,optics.primary)
	edge_beam.hide()
	_draw_beam(reflected_beam,optics.reflection)
	_draw_beam(transmitted_beam,optics.transmission)
	var return_strength:=.031 if optics.surface_response.z>.5 else .27
	spot.set_instance_shader_parameter(&"return_strength",return_strength*exp(-Optics.AIR_EXTINCTION*beam_length))
	var space:=world.direct_space_state
	spot.visible=not optics.primary.hit.get("foliage",false) and (beam_length<42. or _near_edge(space,origin,axis,reach,ignored))
	if spot.visible:
		_draw_footprint(space,origin,axis,reach,ignored)

func _near_edge(space:PhysicsDirectSpaceState3D,origin:Vector3,axis:Vector3,reach:float,ignored:Array[RID]) -> bool:
	var length:=minf(reach,42.)
	var frame:=_beam_frame(axis)
	var ray:=PhysicsRayQueryParameters3D.create(origin,origin,Optics.TRACE_MASK,ignored)
	for direction:Vector3 in [frame.x, -frame.x, frame.y, -frame.y]:
		ray.from=origin+direction*(APERTURE*.84)
		ray.to=origin+axis*length+direction*((APERTURE+length*DIVERGENCE)*.84)
		if not Optics.intersect(space,ray).is_empty():
			return true
	return false

func _beam_frame(axis:Vector3) -> Basis:
	return Basis.looking_at(axis,Vector3.UP if absf(axis.y)<.96 else Vector3.FORWARD)

func _draw_beam(strand:MeshInstance3D,leg:Optics.Leg) -> void:
	strand.visible=leg!=null and leg.distance>.014
	if not strand.visible:
		return
	var length:=leg.distance-.008
	strand.global_transform=Transform3D(Basis(Quaternion(Vector3.UP,leg.axis)).scaled_local(Vector3(1.,length,1.)),
			leg.origin+leg.axis*length*.5)
	strand.set_instance_shader_parameter(&"beam_power",leg.power)
	strand.set_instance_shader_parameter(&"beam_origin",leg.origin)

func _draw_footprint(space:PhysicsDirectSpaceState3D,origin:Vector3,axis:Vector3,reach:float,ignored:Array[RID]) -> void:
	var frame:=_beam_frame(axis)
	var ray:=PhysicsRayQueryParameters3D.create(origin,origin,Optics.TRACE_MASK,ignored)
	spot.global_position=origin
	var inverse:=spot.global_transform.affine_inverse()
	var receivers:Array[Receiver]=[]
	var energy:=0.
	var open_energy:=0.
	var open_offset:=Vector3.ZERO
	for i in samples.size():
		var uv:=_sample_uv(i)*2.-Vector2.ONE
		var cross_section:=frame.x*uv.x+frame.y*uv.y
		var weight:=1.-smoothstep(.20,1.,uv.length())
		energy+=weight
		ray.from=origin+cross_section*APERTURE
		ray.to=origin+axis*reach+cross_section*(APERTURE+reach*DIVERGENCE)
		var contact:=Optics.intersect(space,ray)
		sample_bodies[i]=contact.get("rid",RID())
		if not sample_bodies[i].is_valid():
			open_energy+=weight
			open_offset+=cross_section*weight
			continue
		var at:Vector3=contact.position
		var normal:Vector3=contact.normal
		samples[i]=inverse*(at+normal*.002)
		sample_depths[i]=origin.distance_to(at)
		sample_incidence[i]=lerpf(.52,1.,sqrt(absf(normal.dot(axis))))
		if weight>.0001:
			_record_receiver(receivers,contact,weight)
	footprint.clear_surfaces()
	var drawing:=false
	for row in GRID_SIDE-1:
		for column in GRID_SIDE-1:
			var corner:=row*GRID_SIDE+column
			drawing=_triangle(corner,corner+1,corner+GRID_SIDE,drawing)
			drawing=_triangle(corner+1,corner+GRID_SIDE+1,corner+GRID_SIDE,drawing)
	if drawing:
		footprint.surface_end()
	if optics.surface_response.z<.5:
		_render_edge(origin,axis,reach,receivers,energy,open_energy,open_offset)

func _record_receiver(receivers:Array[Receiver],contact:Dictionary,weight:float) -> void:
	var n:Vector3=contact.normal
	for receiver in receivers:
		if receiver.hit.rid==contact.rid and n.dot(receiver.hit.normal)>.86 \
				and absf(n.dot(Vector3(contact.position)-Vector3(receiver.hit.position)))<.075:
			receiver.add(contact,weight)
			return
	var receiver:=Receiver.new(contact)
	receiver.add(contact,weight)
	receivers.append(receiver)

func _render_edge(origin:Vector3,axis:Vector3,reach:float,receivers:Array[Receiver],energy:float,
		open_energy:float,open_offset:Vector3) -> void:
	if receivers.is_empty() or (receivers.size()==1 and open_energy<.0001):
		return
	receivers.sort_custom(func(a:Receiver,b:Receiver)->bool:
		return origin.distance_squared_to(a.center())<origin.distance_squared_to(b.center()))
	var first:=receivers[0]
	var front_distance:=origin.distance_to(first.center())
	var last:Receiver
	var blocked:=first.energy
	for i in range(1,receivers.size()):
		var next:=receivers[i]
		if origin.distance_to(next.center())<front_distance+.16:
			blocked+=next.energy
		elif last==null or next.energy>last.energy:
			last=next
	var continuing:=1.-blocked/energy
	if continuing<.008:
		return
	var front:=_covered_leg(origin,axis,first,blocked/energy)
	var back:=_covered_leg(origin,axis,last,last.energy/energy) if last else null
	optics.shade_edge(front,back)
	_draw_beam(beam,Optics.Leg.new(origin,axis,front_distance,1.,{}))
	var out_distance:=back.distance if back else reach
	var offset:Vector3=(back.hit.position-origin).slide(axis) if back else open_offset*APERTURE/maxf(open_energy,.001)
	var continuation:=Optics.Leg.new(origin+axis*front_distance+offset,axis,out_distance-front_distance,continuing,{})
	_draw_beam(edge_beam,continuation)

func _covered_leg(origin:Vector3,axis:Vector3,receiver:Receiver,power:float) -> Optics.Leg:
	var hit:=receiver.hit
	hit.position=receiver.center()
	var first_ray:=origin+(Vector3(hit.position)-origin).slide(axis)
	return Optics.Leg.new(first_ray,axis,origin.distance_to(hit.position),power,hit)

func _sample_uv(index:int) -> Vector2:
	@warning_ignore("integer_division")
	var row:=index/GRID_SIDE
	return Vector2(index%GRID_SIDE,row)/float(GRID_SIDE-1)

func _triangle(a:int,b:int,c:int,drawing:bool) -> bool:
	var body:=sample_bodies[a]
	if not body.is_valid() or body!=sample_bodies[b] or body!=sample_bodies[c]:
		return drawing
	# Do not fill the space between a near edge and a separate surface behind it.
	var depth:=minf(sample_depths[a],minf(sample_depths[b],sample_depths[c]))
	var span:=maxf(sample_depths[a],maxf(sample_depths[b],sample_depths[c]))-depth
	if span>minf(.58,.14+depth*.018):
		return drawing
	if not drawing:
		footprint.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner:int in [a,b,c]:
		footprint.surface_set_uv(_sample_uv(corner))
		footprint.surface_set_color(Color(1.,1.,1.,sample_incidence[corner]))
		footprint.surface_add_vertex(samples[corner])
	return true
