extends "res://raid/zombie_pack.gd"
## Local senses are shared within one encounter. Reserve a flank before releasing a wave.
const Infected := preload("res://relay/relay_infected.gd")
const Vehicle := preload("res://world/winter_car.gd")
var car: Vehicle
var mission_locked := false
var sectors: Dictionary = {}
var forming := 0.
var last_vehicle := false

func _physics_process(dt:float) -> void:
	_think_time-=dt
	if _think_time>0. or not is_instance_valid(target) or float(target.get("health"))<=0.: return
	_think_time=THINK_INTERVAL
	var active:Array[Enemy]=[]
	var witness:Infected
	var nearest_sound:Infected
	var vehicle:bool=car.occupied
	var anchor:=car.global_position if vehicle else target.global_position
	var motion:=car.linear_velocity.slide(Vector3.UP)
	var engine_radius:=14.+23.*maxf(smoothstep(1500.,4400.,car.motor_rpm),smoothstep(1.4,13.,motion.length()))
	for foe:Infected in members:
		if not is_instance_valid(foe) or foe.is_queued_for_deletion() or foe.health<=0.: continue
		var distance:=foe.global_position.distance_squared_to(anchor)
		foe.update_distance_sleep(distance,mission_locked)
		if mission_locked or not foe.is_physics_processing() or foe.mode in [Enemy.Mode.DOWN,Enemy.Mode.RISE]: continue
		active.append(foe)
		if vehicle:
			foe.hear_vehicle(anchor,motion,engine_radius)
			if foe.vehicle_attention>.05: nearest_sound=foe
		else:
			if foe.sees_target and foe.attention>.01: witness=foe
			elif foe.attention>.01 and (not nearest_sound or foe.attention>nearest_sound.attention):
				nearest_sound=foe
	if active.is_empty(): return
	if last_vehicle!=vehicle:
		_wave.clear()
		sectors.clear()
		_memory=0.
		last_vehicle=vehicle
	if witness or nearest_sound:
		_last_seen=anchor if witness or vehicle else nearest_sound.last_seen
		var contact:Enemy=witness if witness else nearest_sound
		var connected:Array[Enemy]=[contact]
		# A straggler on the far side of the district cannot hear this encounter.
		# Nearby allies relay an alert around a doorway; longer calls need an opening.
		for i in active.size():
			if i>=connected.size(): break
			var source:=connected[i]
			for other:Enemy in active:
				if other in connected: continue
				var d:=source.global_position.distance_squared_to(other.global_position)
				if d>19.*19.: continue
				if d>8.*8.:
					var call_ray:=PhysicsRayQueryParameters3D.create(source.global_position+Vector3.UP,other.global_position+Vector3.UP,1)
					if not source.get_world_3d().direct_space_state.intersect_ray(call_ray).is_empty(): continue
				connected.append(other)
		for foe:Enemy in active:
			if foe not in connected: foe.pack_order=Order.WAIT
		active=connected
		_memory=3.0
	else:
		_memory=maxf(0.,_memory-THINK_INTERVAL)
	if _memory<=0.:
		_wave.clear()
		sectors.clear()
		forming=0.
		for foe:Enemy in active: foe.pack_order=Order.WAIT
		return
	if vehicle:
		_wave.clear()
		for foe:Enemy in active:
			foe.pack_order=Order.CHASE
			# Hear the engine through cover; converge on its last heard position
			# from the outside shoulder, leaving contact to the real car physics.
			var radial:Vector3=(foe.global_position-_last_seen).slide(Vector3.UP).normalized()
			foe.pack_goal=(foe.vehicle_goal if foe.vehicle_attention>.05 else _last_seen)+radial*1.95
		return
	if _wave.is_empty() and (sectors.is_empty() or active.any(func(foe:Enemy)->bool: return not sectors.has(foe))
			or sectors.keys().any(func(foe:Enemy)->bool: return not is_instance_valid(foe) or foe.health<=0.)):
		_assign_sectors(active)
	forming+=THINK_INTERVAL
	_advance_wave(active,witness!=null)
	for foe:Enemy in active:
		if foe in _wave:
			foe.pack_order=Order.RUSH
			foe.pack_goal=_last_seen
			continue
		foe.pack_order=Order.ENCIRCLE
		var radius:=3.35+(.76 if foe.costume==1 else 0.)
		if not witness: radius=1.65
		var slot:Vector3=sectors.get(foe,_formation_forward.rotated(Vector3.UP,foe.flank_side*1.74))
		foe.pack_goal=_open_step(foe,slot,radius)

func _assign_sectors(active:Array[Enemy]) -> void:
	sectors.clear()
	var center:=Vector3.ZERO
	for foe:Enemy in active: center+=foe.global_position
	_formation_forward=(center/active.size()-_last_seen).slide(Vector3.UP).normalized()
	if _formation_forward.length_squared()<.2: _formation_forward=Vector3.FORWARD
	var ordered:=active.duplicate()
	ordered.sort_custom(func(a:Enemy,b:Enemy)->bool:
		return _formation_forward.signed_angle_to(_radial(a.global_position),Vector3.UP)<_formation_forward.signed_angle_to(_radial(b.global_position),Vector3.UP))
	for i in ordered.size():
		var arc:float=((i+.5)/ordered.size()-.5)*TAU if ordered.size()>1 else ordered[i].flank_side*.66
		sectors[ordered[i]]=_formation_forward.rotated(Vector3.UP,arc)
	forming=0.
	_next_wave=.72

func _open_step(foe:Enemy,slot:Vector3,radius:float) -> Vector3:
	var space:=foe.get_world_3d().direct_space_state
	var query:=PhysicsRayQueryParameters3D.create(Vector3.ZERO,Vector3.ZERO,1|8)
	for offset:float in [0.,.44,-.44,.90,-.90]:
		var chosen:=slot.rotated(Vector3.UP,offset*foe.flank_side)
		var next:=_ring_step(foe,chosen,radius)
		query.from=_last_seen+Vector3.UP*.82
		query.to=next+Vector3.UP*.82
		if not space.intersect_ray(query).is_empty(): continue
		query.from=next+Vector3.UP*1.1
		query.to=next-Vector3.UP*1.65
		var floor:=space.intersect_ray(query)
		if not floor.is_empty() and floor.normal.y>.65:
			return floor.position
	# Tight corridors have no lateral clearance. Walk along the opening to the
	# last contact; the character still handles corners and contact on each step.
	return _last_seen

func _advance_wave(active:Array[Enemy],spotted:bool) -> void:
	if not _wave.is_empty():
		_wave_time-=THINK_INTERVAL
		_wave=_wave.filter(func(foe:Enemy)->bool: return foe in active and not foe.pack_strike_done)
		if _wave_time<=0.: _wave.clear()
		if _wave.is_empty(): _next_wave=.78
		return
	_next_wave=maxf(0.,_next_wave-THINK_INTERVAL)
	if not spotted or _next_wave>0.: return
	var ready:Array[Enemy]=[]
	for foe:Enemy in active:
		if foe.mode==Enemy.Mode.WALK and foe.sees_target and foe.recovery<=0. and _radial(foe.global_position).length_squared()<33.:
			ready.append(foe)
	var required:=mini(2,active.size())
	if ready.size()<required:
		# A player can walk directly into a cornered guard before its partner
		# finds a way in. It may defend itself from contact after waiting for support.
		if ready.size()!=1 or forming<5.4: return
		if _radial(ready[0].global_position).length_squared()>pow(ready[0].reach+.18,2.): return
	# In confined spaces the missing rear sector can be blocked by a real wall.
	# Retain a synchronized approach there, and allow the last survivor to fight.
	if required>1 and not _has_flank(ready) and forming<4.4: return
	ready.sort_custom(func(a:Enemy,b:Enemy)->bool: return _rear_score(a)>_rear_score(b))
	var count:=mini(ready.size(),mini(3,maxi(2,active.size()-1)))
	for i in count:
		var foe:=ready[i]
		foe.pack_strike_done=false
		foe.recovery=.075*i
		_wave.append(foe)
	_wave_time=4.2
	forming=0.
