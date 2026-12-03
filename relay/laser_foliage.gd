extends RefCounted
## Surface queries use the same tree instances, triangles and cutout opacity
## as the forest renderer, without putting crowns in the gameplay collision mask.

class Surface:
	var triangles: TriangleMesh
	var faces: PackedVector3Array
	var uvs: PackedVector2Array
	var opacity: Image
	var cutoff: float

class TreeInstance:
	var transform: Transform3D
	var bounds: AABB

class Stand:
	var surfaces: Array[Surface]
	var trees: Array[TreeInstance]
	var bounds: AABB
	var billboard: bool

var observer: Camera3D
var stands: Array[Stand]
var mesh_cache: Dictionary
var opacity_cache: Dictionary

func add_batch(batch: MultiMesh, origin: Vector3, billboard: bool) -> void:
	var stand:=Stand.new()
	stand.billboard=billboard
	stand.surfaces=_surfaces(batch.mesh)
	var local_bounds:=batch.mesh.get_aabb()
	for i in batch.instance_count:
		var tree:=TreeInstance.new()
		tree.transform=batch.get_instance_transform(i)
		tree.transform.origin+=origin
		tree.bounds=(tree.transform*local_bounds).grow(.013)
		if billboard:
			var radius:=tree.bounds.size.length()*.5
			var at:=tree.transform.origin
			tree.bounds=AABB(Vector3(at.x-radius,tree.bounds.position.y,at.z-radius),
				Vector3(2.*radius,tree.bounds.size.y,2.*radius))
		stand.bounds=tree.bounds if i==0 else stand.bounds.merge(tree.bounds)
		stand.trees.append(tree)
	stands.append(stand)

func hit_segment(from: Vector3, to: Vector3) -> Dictionary:
	var nearest: Dictionary={}
	var end:=to
	for stand in stands:
		if stand.bounds.intersects_segment(from,end)==null:
			continue
		for tree in stand.trees:
			if tree.bounds.intersects_segment(from,end)==null:
				continue
			var pose:=tree.transform
			if stand.billboard and is_instance_valid(observer):
				var back:=observer.global_basis.z
				back.y=0.
				if back.length_squared()>.0001:
					pose.basis=Basis.looking_at(-back,Vector3.UP).scaled_local(pose.basis.get_scale())
			var inverse:=pose.affine_inverse()
			var start_local:=inverse*from
			for surface in stand.surfaces:
				var contact:=_surface_hit(surface,start_local,inverse*end)
				if contact.is_empty():
					continue
				var normal:Vector3=(inverse.basis.transposed()*Vector3(contact.normal)).normalized()
				end=pose*Vector3(contact.position)
				if normal.dot(to-from)>0.:
					normal=-normal
				nearest={"position":end,"normal":normal,"foliage":true}
	return nearest

func _surfaces(mesh:Mesh) -> Array[Surface]:
	if mesh_cache.has(mesh):
		return mesh_cache[mesh]
	var surfaces: Array[Surface]=[]
	for slot in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(slot)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		var texcoords:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
		var surface:=Surface.new()
		var material:=mesh.surface_get_material(slot) as BaseMaterial3D
		if material and material.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and material.albedo_texture:
			var texture:=material.albedo_texture
			if not opacity_cache.has(texture):
				var image:=texture.get_image()
				if image and image.is_compressed() and image.decompress()!=OK:
					image=null
				opacity_cache[texture]=image
			surface.opacity=opacity_cache[texture]
			surface.cutoff=material.alpha_scissor_threshold
		for i in range(indices.size() if not indices.is_empty() else vertices.size()):
			var index:=i if indices.is_empty() else indices[i]
			surface.faces.append(vertices[index])
			if surface.opacity and not texcoords.is_empty():
				surface.uvs.append(texcoords[index])
		surface.triangles=TriangleMesh.new()
		if surface.triangles.create_from_faces(surface.faces):
			surfaces.append(surface)
	mesh_cache[mesh]=surfaces
	return surfaces

func _surface_hit(surface:Surface, from:Vector3, to:Vector3) -> Dictionary:
	var start:=from
	var direction:=from.direction_to(to)
	for step in 16:
		var hit:=surface.triangles.intersect_segment(start,to)
		if hit.is_empty() or surface.uvs.is_empty() or _opaque_at(surface,hit.face_index,hit.position):
			return hit
		start=Vector3(hit.position)+direction*.0006
		if direction.dot(to-start)<=0.:
			break
	return {}

func _opaque_at(surface:Surface,face:int,point:Vector3) -> bool:
	var i:=face*3
	var base:=surface.faces[i]
	var u:=surface.faces[i+1]-base
	var v:=surface.faces[i+2]-base
	var offset:=point-base
	var uu:=u.length_squared()
	var vv:=v.length_squared()
	var uv:=u.dot(v)
	var determinant:=uu*vv-uv*uv
	if absf(determinant)<1.e-12:
		return false
	var a:=(vv*u.dot(offset)-uv*v.dot(offset))/determinant
	var b:=(uu*v.dot(offset)-uv*u.dot(offset))/determinant
	var texcoord:=surface.uvs[i]*(1.-a-b)+surface.uvs[i+1]*a+surface.uvs[i+2]*b
	var image:=surface.opacity
	var x:=clampi(floori(texcoord.x*image.get_width()),0,image.get_width()-1)
	var y:=clampi(floori(texcoord.y*image.get_height()),0,image.get_height()-1)
	return image.get_pixel(x,y).a>=surface.cutoff
