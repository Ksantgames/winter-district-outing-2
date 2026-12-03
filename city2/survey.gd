extends RefCounted

const PLAN := "res://city2/layout.json"
const CELL := 24.
const DISTRICT_PLAN := preload("res://fiction/quarter_plan.json")
const DISTRICT_RELIEF := preload("res://fiction/art/district_runtime.json")
const DISTRICT_ENTRY := Vector2(0., 587.)
const OVERLOOK := Vector2(1281., 367.)

var plan: Dictionary
var city_scale: float
var approach_scale: float
var city_rotation: float
var approach_rotation: float
var city_anchor: Vector2
var approach_anchor: Vector2
var city_entry: Vector2
const artifact_city := true
var artifact_elevation_offset := 0.
var highway_progress := PackedFloat32Array()
var highway_chainage := PackedFloat32Array()
var ridge_interval := Vector3.ZERO
var market_outline := PackedVector2Array()
var market_bounds := Rect2()
var market_level := 0.
var roads: Array[Dictionary] = []
var junctions:Array[Dictionary]=[]
var road_cells: Dictionary = {}
var highway_grade_cells: Dictionary = {}
var pads: Array[Dictionary] = []
var pad_cells: Dictionary = {}
var building_pads:Dictionary={}
var building_surveys:Array[Dictionary]=[]
var foundation_levels:Dictionary={}
var city_boundary: PackedVector2Array
var route_boundary: PackedVector2Array
var paved_parcels:Dictionary={}
var approach_yards:Array[Dictionary]=[]
var noise := FastNoiseLite.new()
var garage_grade_origin:Vector2
var garage_grade_y:float
var garage_heading:float
var garage_frame:Transform3D

func _init() -> void:
	plan=JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	approach_scale=float(plan.approach_m_per_px)
	city_entry=point(plan.join_at)
	approach_anchor=point(plan.approach_exit)
	approach_rotation=float(plan.approach_rotation)
	_use_artifact_plan(road_row("highway",true).points)
	city_boundary=_boundary(plan.reference_size,false)
	route_boundary=_boundary(plan.approach_size,true)
	noise.seed=174701
	noise.frequency=.014
	noise.fractal_octaves=3
	var garage:=feature("garage",true)
	garage_heading=bearing(garage,true)
	garage_grade_origin=world(garage.at,true)+Vector2(0.,27.5).rotated(garage_heading)
	garage_grade_y=raw_height(world(garage.at,true))
	var box:=world(garage.at,true)+Vector2.RIGHT.rotated(garage_heading)*4.
	garage_frame=Transform3D(Basis(Vector3.UP,PI-garage_heading),Vector3(box.x,garage_grade_y+.12,box.y))
	for row:Dictionary in plan.approach.roads:
		_add_road(row,true)
	for row:Dictionary in plan.roads:
		_add_road(row,false)
	if artifact_city:
		_register_highway_grades()
	for row:Dictionary in plan.get("junctions",[]):
		junctions.append({"at":world(row.at),"roads":row.roads,"id":row.id})
	_register_artifact_sites()
	for source:Array in [["fire_yard",[594,324],[126,50],-6.],["industrial_yard",[1011,317],[198,50],5.]]:
		var centre:=world(source[1],true)
		var side:=point(source[2])*approach_scale*.5
		var yaw:=deg_to_rad(float(source[3]))+approach_rotation
		var y:=road_level(centre)+.11
		var outline:=PackedVector2Array()
		for corner:Vector2 in [-side,Vector2(side.x,-side.y),side,Vector2(-side.x,side.y)]:
			outline.append(centre+corner.rotated(yaw))
		approach_yards.append({"id":source[0],"at":centre,"extent":side,"yaw":yaw,"y":y,"outline":outline})
		_register_paved_parcel(outline)
		var parcel:=centre+Vector2(0.,-13.).rotated(yaw)
		add_pad(parcel,side*2.+Vector2(19.,34.),yaw,y)
	for row:Dictionary in plan.approach.sites:
		var center:=world(row.at,true)
		var dims:=point(row.size)*approach_scale
		var y:=road_level(center)+.15
		if row.kind=="garage_row":
			continue
		if row.kind=="switchyard":
			add_pad(center,dims+Vector2(7.,6.),bearing(row,true),y)
		else:
			_building_pad(row.id,center,dims,bearing(row,true),y,11.)
	for row:Dictionary in plan.parking:
		var outline:=parking_outline(row)
		var bounds:=_bounds(outline)
		add_pad(bounds.get_center(),bounds.size,0.,road_level(bounds.get_center()),outline)
		_register_paved_parcel(outline)
	_register_building_pads()

func _use_artifact_plan(highway:Array) -> void:
	# Keep the existing approach in the same world frame. Align the western avenue with its last tangent.
	var source:Dictionary=DISTRICT_PLAN.data
	city_rotation=(point(highway[-1])-point(highway[-2])).angle()+approach_rotation
	city_anchor=DISTRICT_ENTRY
	city_scale=float(source.scale)*float(source.world_scale)
	var distance:=0.
	for i:int in highway.size():
		var px:=point(highway[i])
		if i>0:
			distance+=px.distance_to(point(highway[i-1]))*approach_scale
		highway_progress.append(px.x)
		highway_chainage.append(distance)
	ridge_interval=Vector3(_chainage(508.),_chainage(OVERLOOK.x),distance)
	artifact_elevation_offset=_macro_level(city_entry)-_artifact_native_height(DISTRICT_ENTRY)
	plan.artifact=source
	plan.reference_size=source.image_size
	plan.city_entry=[DISTRICT_ENTRY.x,DISTRICT_ENTRY.y]
	plan.roads=[]
	plan.junctions=[]
	plan.parking=[]
	plan.landmarks=[]
	plan.buildings=[]
	plan.groves=[]
	plan.trees=[]
	var road_types:={"arterial":"arterial","street":"collector","lane":"local","path":"path"}
	for row:Dictionary in source.roads:
		var id:String=row.id
		plan.roads.append({"id":"main" if id=="avenue_middle" else id,
			"source_id":id,"type":road_types[row.kind],"points":row.points,"width":row.width,
			"lanes":row.get("lanes",2)})
	# Two short crossings join the new public parking bay to the existing avenue.
	for x:float in [791., 857.]:
		plan.roads.append({"id":"mayak_access_%d"%int(x),"type":"driveway","width":10.2,
			"points":[[x,593.25],[x,580.],[x,571.]]})
	plan.parking.append({"id":"mayak_public_parking","area":[[777,561],[872,561],[872,580],[777,580]],"rows":1})
	for row:Dictionary in source.parking:
		var centre:=point(row.center)
		var half:=point(row.size)*.5
		var yaw:=deg_to_rad(float(row.angle))
		var outline:Array=[]
		for corner:Vector2 in [-half,Vector2(half.x,-half.y),half,Vector2(-half.x,half.y)]:
			var px:=centre+corner.rotated(yaw)
			outline.append([px.x,px.y])
		plan.parking.append({"id":"artifact_parking_%02d"%plan.parking.size(),"area":outline,
			"rows":2 if minf(half.x,half.y)*city_scale>=5.9 else 1})
	for row:Array in [
		["artifact_crossing",[623,592],["main","avenue_central"]],
		["artifact_north",[629,282],["north_cross","avenue_central"]],
		["artifact_fork",[623,811],["avenue_central","avenue_southwest","avenue_southeast"]],
		["artifact_west",[503,594],["main","north_west_park_road"]],
		["artifact_east",[1003,592],["main","east_park_curve"]],
	]:
		plan.junctions.append({"id":row[0],"at":row[1],"roads":row[2]})
func _register_artifact_sites() -> void:
	for row:Dictionary in plan.artifact.buildings:
		var outline:=polygon(row.polygon)
		var native:=PackedVector2Array()
		for pair:Array in row.polygon:
			native.append(point(pair))
		var local_bounds:=_bounds(native)
		var centre:=local_bounds.get_center()
		var world_centre:=world([centre.x,centre.y])
		var grade:=raw_height(world_centre)
		if row.id=="mall_mayak":
			# Cut the land under the open shell. The public paths rise to this shared floor.
			market_outline=outline
			market_bounds=_bounds(outline)
			grade=road_level(world([825.,550.]))+.12
			market_level=grade+.13
		_building_pad(row.id,world_centre,local_bounds.size*city_scale,city_rotation,grade,6.5,0.,outline)
		if row.id=="mall_mayak":
			building_surveys[-1].frontage=Vector2.ZERO
			add_pad(world([825.,556.]),Vector2(49.,7.4),city_rotation,market_level-.05)

func artifact_coordinates(p:Vector2) -> Vector2:
	return city_anchor+(p-city_entry).rotated(-city_rotation)/city_scale

func _artifact_native_height(pixel:Vector2) -> float:
	var source:Dictionary=DISTRICT_PLAN.data
	var grid:Dictionary=DISTRICT_RELIEF.data.mist_ground
	var native:=(pixel-point(source.image_size)*.5)*float(source.scale)
	var count:=int(grid.width)
	var sample:=(native/float(grid.spacing)+Vector2.ONE*float(count-1)*.5).clamp(Vector2.ZERO,Vector2.ONE*(count-1.001))
	var cell:=Vector2i(sample.floor())
	var fraction:=sample-Vector2(cell)
	var index:=cell.y*count+cell.x
	var heights:Array=grid.heights
	return float(source.world_scale)*lerpf(lerpf(heights[index],heights[index+1],fraction.x),
		lerpf(heights[index+count],heights[index+count+1],fraction.x),fraction.y)

func _artifact_grade(p:Vector2) -> float:
	var pixel:=artifact_coordinates(p)
	var approach:=approach_anchor+(p-city_entry).rotated(-approach_rotation)/approach_scale
	var ridge:=0.
	if approach.x>508. and approach.x<1649.:
		var station:=_chainage(approach.x)
		ridge=_hill_ramp(inverse_lerp(ridge_interval.x,ridge_interval.y,station)) * (
			1.-_hill_ramp(inverse_lerp(ridge_interval.y,ridge_interval.z,station)))
	var legacy:=_macro_level(p)+48.*ridge
	var mix_weight:=smoothstep(-52.,48.,pixel.x)
	return lerpf(legacy,artifact_elevation_offset+_artifact_native_height(pixel),mix_weight)

func _register_highway_grades() -> void:
	var axis:PackedVector2Array=road("highway").points
	var last_y:=_artifact_grade(axis[0])
	for i:int in range(1,axis.size()):
		var a:=axis[i-1]
		var b:=axis[i]
		var segment:=b-a
		if segment.length_squared()<.001:
			continue
		var next_y:=_artifact_grade(b)
		var profile:=[a,segment,last_y,next_y]
		for cell:Vector2i in _each_cell(Rect2(a,Vector2.ZERO).expand(b).grow(15.)):
			if not highway_grade_cells.has(cell):
				highway_grade_cells[cell]=[]
			highway_grade_cells[cell].append(profile)
		last_y=next_y

func _highway_grade(p:Vector2,terrain_grade:float) -> float:
	var cell:=Vector2i((p/CELL).floor())
	var nearest:=15.*15.
	var axis_height:=terrain_grade
	for profile:Array in highway_grade_cells.get(cell,[]):
		var a:Vector2=profile[0]
		var segment:Vector2=profile[1]
		var t:=clampf((p-a).dot(segment)/segment.length_squared(),0.,1.)
		var offset:=p.distance_squared_to(a+segment*t)
		if offset<nearest:
			nearest=offset
			axis_height=lerpf(profile[2],profile[3],t)
	var distance:=sqrt(nearest)
	var crossfall:=.016*minf(distance,5.)
	return lerpf(axis_height-crossfall,terrain_grade,smoothstep(5.5,15.,distance))

func _chainage(x:float) -> float:
	var upper:=clampi(highway_progress.bsearch(x),1,highway_progress.size()-1)
	var fraction:=inverse_lerp(highway_progress[upper-1],highway_progress[upper],x)
	return lerpf(highway_chainage[upper-1],highway_chainage[upper],fraction)

func _hill_ramp(t:float) -> float:
	# Ease onto the slope, then hold a nearly uniform grade along the hillside.
	const EASE := .18
	const RATE := 1./(1.-EASE)
	var progress:=clampf(t,0.,1.)
	if progress < EASE:
		return progress*progress*RATE/(2.*EASE)
	if progress > 1.-EASE:
		var remaining:=1.-progress
		return 1.-remaining*remaining*RATE/(2.*EASE)
	return (progress-EASE*.5)*RATE

func _building_pad(id:String,centre:Vector2,size:Vector2,yaw:float,elevation:float,feather:=6.5,grade_bias:=0.,
		outline:=PackedVector2Array()) -> void:
	var half:=size*.5+Vector2(.86,1.05)
	var boundary:=PackedVector2Array()
	for corner:Vector2 in [-half,Vector2(half.x,-half.y),half,Vector2(-half.x,half.y)]:
		boundary.append(centre+corner.rotated(yaw))
	if not outline.is_empty():
		boundary=outline
	var frontage:=_street_frontage(boundary,elevation)
	building_surveys.append({"id":id,"at":centre,"half":half,"yaw":yaw,"grade":elevation,"feather":feather,"frontage":frontage,"bias":grade_bias,
		"irregular":not outline.is_empty(),
		"outline":boundary,"bounds":_bounds(boundary)})

func _street_frontage(boundary:PackedVector2Array,elevation:float) -> Vector2:
	var strongest:=0.
	var height:=elevation
	for i:int in boundary.size():
		var a:=boundary[i]
		var b:=boundary[(i+1)%boundary.size()]
		var segments:=maxi(1,ceili(a.distance_to(b)/2.1))
		for j:int in segments+1:
			var p:=a.lerp(b,float(j)/float(segments))
			var lane:=road_near(p)
			var verge:=lane.x-lane.y
			var weight:=1.-smoothstep(3.0,12.0,verge) if lane.w<.5 else 0.
			if is_paved_parcel(p):
				weight=maxf(weight,.78)
			var nearby_grade:=road_level(p)+.064
			if weight>strongest or (weight>.75 and is_equal_approx(weight,strongest) and nearby_grade>height):
				strongest=weight
				height=nearby_grade
	return Vector2(strongest,height)

func _register_building_pads() -> void:
	var groups:=PackedInt32Array()
	for i in building_surveys.size():
		groups.append(i)
	for i in building_surveys.size():
		var a:=building_surveys[i]
		for j in range(i+1,building_surveys.size()):
			var b:=building_surveys[j]
			if groups[i]==groups[j] or not a.bounds.intersects(b.bounds):
				continue
			if Geometry2D.intersect_polygons(a.outline,b.outline).is_empty():
				continue
			var displaced:=groups[j]
			for k in groups.size():
				if groups[k]==displaced:
					groups[k]=groups[i]
	var yard_levels:Dictionary={}
	var frontages:Dictionary={}
	for i in building_surveys.size():
		var group:=groups[i]
		if not yard_levels.has(group):
			yard_levels[group]=PackedFloat32Array()
		var sample:PackedFloat32Array=yard_levels[group]
		sample.append(building_surveys[i].grade)
		yard_levels[group]=sample
		var street:Vector2=building_surveys[i].frontage
		var prior:Vector2=frontages.get(group,Vector2.ZERO)
		if street.x>prior.x+.025 or (street.x>.68 and absf(street.x-prior.x)<=.025 and street.y>prior.y):
			frontages[group]=street
	for group in yard_levels:
		var sample:PackedFloat32Array=yard_levels[group]
		sample.sort()
		var street:Vector2=frontages.get(group,Vector2.ZERO)
		yard_levels[group]=lerpf(sample[sample.size()/2],street.y,street.x)
	for i in building_surveys.size():
		var pad:=building_surveys[i]
		pad.grade=float(yard_levels[groups[i]])+float(pad.bias)
		foundation_levels[pad.id]=float(pad.grade)+.19
		for key in _each_cell(pad.bounds.grow(float(pad.feather)+1.)):
			if not building_pads.has(key):
				building_pads[key]=[]
			building_pads[key].append(pad)

static func point(array:Array) -> Vector2:
	return Vector2(float(array[0]),float(array[1]))

func world(pair:Array,approach:=false) -> Vector2:
	var pixel:=point(pair)
	if approach:
		return city_entry+(pixel-approach_anchor).rotated(approach_rotation)*approach_scale
	return city_entry+(pixel-city_anchor).rotated(city_rotation)*city_scale

func polygon(points:Array,approach:=false) -> PackedVector2Array:
	var result:=PackedVector2Array()
	for pair:Array in points:
		result.append(world(pair,approach))
	return result

func parking_outline(row:Dictionary) -> PackedVector2Array:
	var outline:=polygon(row.area)
	if outline.size()==2:
		var a:=outline[0]
		var b:=outline[1]
		var extent:=(b-a).normalized().orthogonal()*(3.25 if int(row.get("rows",1))<2 else 5.85)
		return PackedVector2Array([a+extent,a-extent,b-extent,b+extent])
	return outline

func bearing(row:Dictionary,approach:=false) -> float:
	return deg_to_rad(float(row.get("yaw",0.)))+(approach_rotation if approach else city_rotation)

func feature(id:String,approach:=false) -> Dictionary:
	for row:Dictionary in (plan.approach.sites if approach else plan.landmarks):
		if row.id==id:
			return row
	return {}

func road_row(id:String,approach:=false) -> Dictionary:
	for row:Dictionary in (plan.approach.roads if approach else plan.roads):
		if row.id==id:
			return row
	return {}

func road(id:String) -> Dictionary:
	for line in roads:
		if line.id==id:
			return line
	return {}

func _boundary(size:Array,approach:bool) -> PackedVector2Array:
	return polygon([[0,0],[size[0],0],size,[0,size[1]]],approach)

func bounds() -> Rect2:
	return _bounds(city_boundary).merge(_bounds(route_boundary))

func _bounds(outline:PackedVector2Array) -> Rect2:
	var rect:=Rect2(outline[0],Vector2.ZERO)
	for p in outline:
		rect=rect.expand(p)
	return rect

func _each_cell(rect:Rect2) -> Array[Vector2i]:
	var result:Array[Vector2i]=[]
	var low:=Vector2i((rect.position/CELL).floor())
	var high:=Vector2i((rect.end/CELL).floor())
	for z in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			result.append(Vector2i(x,z))
	return result

func _add_road(row:Dictionary,approach:bool) -> void:
	var width:=float(row.width)*(approach_scale if approach else city_scale)
	match String(row.type):
		"arterial": width=width if artifact_city and not approach else minf(width,8.35)
		"highway": width=minf(width,8.2)
		"collector": width=minf(width,7.2)
	var curve:=Curve2D.new()
	curve.bake_interval=1.5
	var control:=polygon(row.points,approach)
	for i in control.size():
		var here:=control[i]
		var before:=control[maxi(0,i-1)]
		var after:=control[mini(i+1,control.size()-1)]
		var tangent:=(after-before).normalized()
		curve.add_point(here,-tangent*here.distance_to(before)*.27,tangent*here.distance_to(after)*.27)
	var knots:=curve.get_baked_points()
	var line:={"id":row.id,"type":row.type,"half":width*.5,"points":knots,
		"lanes":row.get("lanes",2),"district":artifact_city and not approach}
	roads.append(line)
	if row.type=="path":
		return
	for i in range(1,knots.size()):
		var a:=knots[i-1]
		var delta:=knots[i]-a
		if delta.length_squared()<.001:
			continue
		var segment:=Vector4(a.x,a.y,delta.x,delta.y)
		var inset:=width*.5+12.
		for key in _each_cell(Rect2(a,Vector2.ZERO).expand(knots[i]).grow(inset)):
			if not road_cells.has(key):
				road_cells[key]=[]
			road_cells[key].append([segment,width*.5,row.type=="dirt"])

func add_pad(center:Vector2,size:Vector2,yaw:float,elevation:float,outline:=PackedVector2Array()) -> void:
	var pad:={"at":center,"half":size*.5,"yaw":yaw,"y":elevation,"outline":outline}
	pads.append(pad)
	var rect:=Rect2(center-Vector2.ONE*size.length()*.5,Vector2.ONE*size.length())
	for key in _each_cell(rect.grow(10.)):
		if not pad_cells.has(key):
			pad_cells[key]=[]
		pad_cells[key].append(pad)

func road_near(p:Vector2) -> Vector4:
	var result:=Vector4(INF,0.,0.,0.)
	var key:=Vector2i((p/CELL).floor())
	for entry:Array in road_cells.get(key,[]):
		var edge:Vector4=entry[0]
		var a:=Vector2(edge.x,edge.y)
		var path:=Vector2(edge.z,edge.w)
		var closest:=a+path*clampf((p-a).dot(path)/path.length_squared(),0.,1.)
		var distance:=p.distance_to(closest)
		if distance-float(entry[1])<result.x-result.y:
			result=Vector4(distance,float(entry[1]),0.,float(entry[2]))
	if is_finite(result.x):
		result.z=road_level(p)
	return result

func paved_axis_near(p:Vector2) -> Vector3:
	var best:=INF
	var result:=Vector3.INF
	var key:=Vector2i((p/CELL).floor())
	for entry:Array in road_cells.get(key,[]):
		if entry[2]:
			continue
		var edge:Vector4=entry[0]
		var a:=Vector2(edge.x,edge.y)
		var trail:=Vector2(edge.z,edge.w)
		var q:=a+trail*clampf((p-a).dot(trail)/trail.length_squared(),0.,1.)
		var half:float=entry[1]
		var distance:=p.distance_to(q)-half
		if distance<best:
			best=distance
			result=Vector3(q.x,q.y,half)
	return result

func garage_grade_weight(p:Vector2,runout:float) -> float:
	var local:Vector2=(p-garage_grade_origin).rotated(-garage_heading)
	var outside:Vector2=local.abs()-Vector2(41.,52.)
	return 1.-smoothstep(0.,runout,maxf(outside.x,outside.y))

func indoor_cut(p:Vector2) -> Vector2:
	var local:=Vector2(p.x-garage_frame.origin.x,p.y-garage_frame.origin.z).rotated(PI-garage_heading)
	var box:=(local-Vector2(0.,3.35)).abs()-Vector2(7.84,6.83)
	var service:=(local-Vector2(13.45,3.35)).abs()-Vector2(5.72,6.83)
	var garage_distance:=minf(maxf(box.x,box.y),maxf(service.x,service.y))
	if market_bounds.grow(5.).has_point(p):
		return Vector2(_outline_distance(p,market_outline),market_level)
	return Vector2(garage_distance,garage_frame.origin.y)

func _register_paved_parcel(outline:PackedVector2Array) -> void:
	var parcel:={"bounds":_bounds(outline),"outline":outline}
	for cell:Vector2i in _each_cell(parcel.bounds):
		if not paved_parcels.has(cell):
			paved_parcels[cell]=[]
		paved_parcels[cell].append(parcel)

func is_paved_parcel(p:Vector2) -> bool:
	var key:=Vector2i((p/CELL).floor())
	for parcel:Dictionary in paved_parcels.get(key,[]):
		if parcel.bounds.has_point(p) and Geometry2D.is_point_in_polygon(p,parcel.outline):
			return true
	return false

func foundation_near(p:Vector2) -> Vector2:
	var sample:=Vector2(INF,0.)
	var key:=Vector2i((p/CELL).floor())
	for site:Dictionary in building_pads.get(key,[]):
		var distance:=_site_distance(p,site)
		if distance<sample.x:
			sample=Vector2(distance,float(site.grade))
	return sample

func _rolling_field(p:Vector2) -> float:
	return 5.5*sin(p.y*.0042+p.x*.0010)+3.1*cos(p.x*.0035-p.y*.0006)+1.2*sin(p.x*.005+p.y*.004)

func _macro_level(p:Vector2) -> float:
	var forecourt_centre:=Vector2(246.,-71.)
	var slope_weight:=smoothstep(52.,247.,p.distance_to(forecourt_centre))
	return 3.30+(_rolling_field(p)-_rolling_field(forecourt_centre))*slope_weight

func road_level(p:Vector2) -> float:
	# All asphalt lanes and junctions sample one continuous design surface.
	# Keep the underlying terrain noise out of the running surface.
	var y:=_highway_grade(p,_artifact_grade(p))
	return lerpf(y,garage_grade_y,garage_grade_weight(p,69.))

func raw_height(p:Vector2) -> float:
	var broad:=sin(p.x*.0057+p.y*.0038)*6.45+cos(p.y*.0076-p.x*.0031)*3.35
	var ridge:=sin(p.x*.012-p.y*.0083)*1.48
	var smaller:=noise.get_noise_2d(p.x,p.y)*2.1
	var relief_weight:=smoothstep(28.,144.,p.distance_to(Vector2(257.,-72.)))
	var relief:=broad+ridge+smaller-_rolling_field(p)
	return _artifact_grade(p)+relief*.57*relief_weight*(1.-smoothstep(-22.,46.,artifact_coordinates(p).x))

func _outline_distance(p:Vector2,outline:PackedVector2Array) -> float:
	var distance:=INF
	for i:int in outline.size():
		distance=minf(distance,p.distance_to(Geometry2D.get_closest_point_to_segment(p,outline[i],outline[(i+1)%outline.size()])))
	return -distance if Geometry2D.is_point_in_polygon(p,outline) else distance

func _site_distance(p:Vector2,site:Dictionary) -> float:
	if site.irregular:
		return _outline_distance(p,site.outline)
	var local:Vector2=(p-site.at).rotated(-float(site.yaw))
	var delta:Vector2=local.abs()-Vector2(site.half)
	return maxf(delta.x,delta.y)

func height(p:Vector2,road_hit:Vector4) -> float:
	var grade_weight:=garage_grade_weight(p,19.)
	var y:=lerpf(raw_height(p),garage_grade_y,grade_weight)
	var key:=Vector2i((p/CELL).floor())
	for pad:Dictionary in pad_cells.get(key,[]):
		var offset:Vector2=(p-pad.at).rotated(-float(pad.yaw))
		var edge:=offset.abs()-Vector2(pad.half)
		var weight:=1.-smoothstep(-.4,6.1,maxf(edge.x,edge.y))
		if not pad.outline.is_empty() and not Geometry2D.is_point_in_polygon(p,pad.outline):
			weight=0.
		if weight>grade_weight:
			y=lerpf(y,float(pad.y),weight)
			grade_weight=weight
	var road_edge:=road_hit.x-road_hit.y
	if is_finite(road_hit.x):
		var shoulder:=7.4 if road_hit.w>.5 else 16.5
		y=lerpf(y,road_hit.z,1.-smoothstep(.20,shoulder,road_edge))
	var site_weight:=0.
	var site_grade:=y
	var lowest_edge:=INF
	var skirt_grade:=0.
	var skirt_weight:=0.
	for grade:Dictionary in building_pads.get(key,[]):
		var outside:=_site_distance(p,grade)
		var weight:=1.-smoothstep(-.85,float(grade.feather),outside)
		skirt_grade+=float(grade.grade)*weight*weight
		skirt_weight+=weight*weight
		if outside<lowest_edge:
			lowest_edge=outside
			site_weight=weight
			site_grade=grade.grade
	if site_weight>0.:
		if lowest_edge>-.73 and skirt_weight>.00001:
			site_grade=lerpf(site_grade,skirt_grade/skirt_weight,smoothstep(-.73,2.4,lowest_edge))
		if lowest_edge>-.32 and is_finite(road_hit.x):
			site_weight*=smoothstep(-1.8,.85,road_edge)
		y=lerpf(y,site_grade,site_weight)
	if lowest_edge>0. and is_paved_parcel(p):
		y=lerpf(y,road_level(p),smoothstep(0.,2.2,lowest_edge))
	return y
