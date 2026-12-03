extends Resource

## Surface dressing for the traced plan. Zones are (pixel X, pixel Y, radius)
## in the city reference, independent of the building and street coordinates.
@export var plowed_city_zones:PackedVector3Array
@export_range(0.,.09,.001) var surface_depth:=.028
@export_range(0.,1.,.01) var cover:=.66
@export_range(0.,1.,.01) var cover_variation:=.26
@export_range(0.,1.4,.01) var bank_height:=.57
