extends RefCounted

const SAMPLER := &"surface_at_contact"

static func at(body:Node, position:Vector3) -> StringName:
	if body and body.has_meta(SAMPLER):
		var sampler:Callable=body.get_meta(SAMPLER)
		if sampler.is_valid():
			return sampler.call(position)
	return &""

static func paved(hit:Dictionary) -> bool:
	if hit.is_empty():
		return false
	var body:Node=hit.collider
	var sampled:=at(body,hit.position)
	return sampled in [&"Road",&"Ice"] if sampled!=&"" else body.is_in_group("Road")
