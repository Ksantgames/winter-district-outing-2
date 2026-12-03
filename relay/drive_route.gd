extends RefCounted
## Baked centre lines shared by the road surfaces, navigation sheet and drive checks.

const INDEX_CELL := 16.

var forest := PackedVector3Array()
var highway := PackedVector3Array()
var bypass := PackedVector3Array()
var forest_offsets := PackedFloat32Array()
var bypass_offsets := PackedFloat32Array()
var forest_index: Dictionary[Vector2i, PackedInt32Array] = {}
var highway_index: Dictionary[Vector2i, PackedInt32Array] = {}
var length_forest := 0.
var length_highway := 0.
static func xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

func _index(path: PackedVector3Array, cells: Dictionary[Vector2i,PackedInt32Array]) -> PackedFloat32Array:
	var offsets := PackedFloat32Array([0.])
	for i in path.size():
		var key := _cell(xz(path[i]))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		var bucket: PackedInt32Array = cells[key]
		bucket.append(i)
		cells[key] = bucket
		if i > 0:
			offsets.append(offsets[-1]+xz(path[i-1]).distance_to(xz(path[i])))
	return offsets

func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/INDEX_CELL), floori(point.y/INDEX_CELL))

func closest_row(point: Vector2, dirt: bool) -> int:
	var cells := forest_index if dirt else highway_index
	var path := forest if dirt else bypass
	var cell := _cell(point)
	var nearest := -1
	var best := INF
	for z in range(-1,2):
		for x in range(-1,2):
			for i in cells.get(cell+Vector2i(x,z),PackedInt32Array()):
				var d := point.distance_squared_to(xz(path[i]))
				if d < best:
					nearest = i
					best = d
	return nearest

func distance_from(point: Vector2, dirt: bool) -> float:
	var row := closest_row(point,dirt)
	if row < 0:
		return INF
	return point.distance_to(xz(forest[row] if dirt else bypass[row]))

func direction(path: PackedVector3Array, row: int) -> Vector2:
	return xz(path[mini(row+1,path.size()-1)]-path[maxi(row-1,0)]).normalized()
