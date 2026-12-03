extends Control

const SCALE := 1.52
const FRAME := Color("#c3bb9b")
var streets: Array[Dictionary] = []
var navigation: Array[Dictionary] = []
var buildings: Array[PackedVector2Array] = []
var building_bounds: Array[Rect2] = []
var actor := Vector2.ZERO
var facing := Vector2.UP
var target := Vector2.ZERO
var target_visible := false
var roof_path := PackedVector2Array()
var map_scale := SCALE
var navigation_visible := false

func configure(plan: Dictionary, show_roof := false) -> void:
	_setup(Vector2(138, 138))
	var origin := Vector2(plan.image_size[0], plan.image_size[1]) * .5
	var metres := float(plan.scale)
	if show_roof:
		roof_path = _project(plan.rooftop.path, origin, metres)
	else:
		for road: Dictionary in plan.roads:
			var outline := _project(road.points, origin, metres)
			var width := float(road.width)*metres
			if outline.size() > 1:
				streets.append({"outline": outline, "width": width, "bounds": _bounds(outline).grow(width)})
	for building: Dictionary in plan.buildings:
		if show_roof and building.id != plan.rooftop.building:
			continue
		var outline := _project(building.polygon, origin, metres)
		_add_building(outline)

func configure_world(world_roads: Array[Dictionary], footprints: Array[PackedVector2Array],
		travel_route: Array[PackedVector3Array]) -> void:
	_setup(Vector2(156, 156))
	for road: Dictionary in world_roads:
		_add_spans(streets, road.points, float(road.half) * 2.0, road.type)
	for footprint: PackedVector2Array in footprints:
		_add_building(footprint.duplicate())
	for path: PackedVector3Array in travel_route:
		var line := PackedVector2Array()
		for p: Vector3 in path:
			line.append(Vector2(p.x, p.z))
		_add_spans(navigation, line, 0.0, "")
	queue_redraw()

func set_navigation(zoom: float, guide: bool) -> void:
	if not is_equal_approx(zoom, map_scale) or guide != navigation_visible:
		map_scale = zoom
		navigation_visible = guide
		queue_redraw()

func _setup(dimensions: Vector2) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	size = dimensions
	position = Vector2(22, 21)

func _add_spans(destination: Array[Dictionary], outline: PackedVector2Array, width: float, kind: String) -> void:
	for start in range(0, outline.size() - 1, 48):
		var segment := outline.slice(start, mini(start + 49, outline.size()))
		destination.append({"outline": segment, "width": width, "kind": kind, "bounds": _bounds(segment).grow(width)})

func _add_building(outline: PackedVector2Array) -> void:
	if outline.size() >= 3:
		outline.append(outline[0])
		buildings.append(outline)
		building_bounds.append(_bounds(outline))

func follow(at: Vector3, front: Vector3) -> void:
	var next := Vector2(at.x, at.z)
	var horizontal := Vector2(front.x, front.z)
	var heading := horizontal.normalized() if horizontal.length_squared() > .0001 else facing
	if next.distance_squared_to(actor) > .045 or facing.distance_squared_to(heading) > .002:
		actor = next
		facing = heading
		queue_redraw()

func set_target(world: Vector3, active: bool) -> void:
	var next := Vector2(world.x,world.z)
	if active != target_visible or target.distance_squared_to(next) > .25:
		target = next
		target_visible = active
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(.078,.091,.103,.78))
	var origin := size * .5 - actor * map_scale
	var area := Rect2(actor - size/(2.0*map_scale),size/map_scale)
	draw_set_transform(origin, 0.0, Vector2.ONE * map_scale)
	for street in streets:
		if area.intersects(street.bounds):
			var kind: String = street.get("kind", "")
			var asphalt := Color("#3d3830") if kind == "dirt" else Color("#2a3136")
			if kind != "path":
				draw_polyline(street.outline, asphalt, maxf(1.0, street.width*.85), true)
			var centerline := Color("#535b5c") if kind == "path" else Color("#696c67")
			draw_polyline(street.outline, centerline, .65, true)
	if navigation_visible:
		for guide in navigation:
			if area.intersects(guide.bounds, true):
				draw_polyline(guide.outline, Color("#c0a475"), 1.45/map_scale, true)
	for index in buildings.size():
		if area.intersects(building_bounds[index]):
			var outline := buildings[index]
			draw_colored_polygon(outline.slice(0,outline.size()-1), Color("#4c5052"))
			draw_polyline(outline, Color("#7d7b70"), .67, true)
	if roof_path.size() > 1:
		draw_polyline(roof_path, Color("#bd9d70"), 1.6, true)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ONE * .5, size - Vector2.ONE), FRAME, false, 1.0)
	var middle := size * .5
	if target_visible and actor.distance_squared_to(target) >= 8.0:
		var offset := (target-actor)*map_scale
		var available := minf(middle.x,middle.y)-8.0
		offset *= minf(1.0,available/maxf(absf(offset.x),absf(offset.y)))
		var point := middle+offset
		var diamond := PackedVector2Array([point+Vector2.UP*5,point+Vector2.RIGHT*5,
			point+Vector2.DOWN*5,point+Vector2.LEFT*5,point+Vector2.UP*5])
		draw_polyline(diamond,Color("#f6c384"),1.45,true)
	var right := Vector2(-facing.y, facing.x)
	var arrow := PackedVector2Array([middle+facing*8, middle-facing*5+right*5,
		middle-facing*2, middle-facing*5-right*5])
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]),
		Color("#171b20"), 2.7, true)
	draw_colored_polygon(arrow, Color("#fff1d4"))

func _bounds(outline: PackedVector2Array) -> Rect2:
	var bounds := Rect2(outline[0],Vector2.ZERO)
	for point: Vector2 in outline:
		bounds = bounds.expand(point)
	return bounds

func _project(points: Array, origin: Vector2, metres: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point: Array in points:
		result.append((Vector2(point[0],point[1])-origin)*metres)
	return result
