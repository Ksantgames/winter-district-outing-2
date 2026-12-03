extends RigidBody3D

var seated_at:Vector3
var snap_speed:=0.
var powered:Light3D
var lamp_energy:=0.
var damage_left:=INF
var broken_at:=-1.

func fit(dims:Vector3,weight:float,surface:StringName,threshold:=0.) -> void:
	mass=weight
	collision_layer=32
	collision_mask=1|4|8|32
	var friction:=PhysicsMaterial.new()
	friction.friction=.82
	friction.bounce=.045
	physics_material_override=friction
	linear_damp=.52 if weight>100. else .22
	angular_damp=1.15
	snap_speed=threshold
	freeze=threshold>0.
	set_meta(&"impact_surface",surface)
	set_meta(&"optical_proxy",true)
	add_to_group("City2Reactive")
	if weight<18.:
		add_to_group("Pushable")
	var box:=BoxShape3D.new()
	box.size=dims
	var shape:=CollisionShape3D.new()
	shape.shape=box
	add_child(shape)

func vehicle_strike(speed:float,heading:Vector3,hit:Vector3) -> void:
	if not freeze or speed<snap_speed:
		return
	_release()
	var offset:=(hit-global_position).limit_length(2.)
	apply_impulse(heading*mass*clampf(speed*.28,1.3,4.),offset+Vector3.UP*.24)

func take_projectile_hit(damage:float,direction:Vector3,where:Vector3) -> bool:
	damage_left-=damage
	if freeze:
		if damage_left>0.:
			return false
		_release()
	sleeping=false
	var leverage:=(where-global_position).limit_length(2.)
	apply_impulse(direction*minf(8.,damage*.045),leverage)
	return false

func _release() -> void:
	freeze=false
	sleeping=false
	broken_at=0.
	if powered:
		lamp_energy=powered.light_energy
		set_process(true)

func _ready() -> void:
	seated_at=global_position
	set_process(false)

func _process(dt:float) -> void:
	broken_at+=dt
	var contact:=linear_velocity.length()+angular_velocity.length()
	var phase:=sin(broken_at*42.)*sin(broken_at*23.+.9)
	var flicker:=.67+.33*phase if broken_at<2.1 or contact>1.5 else .68
	powered.light_energy=lamp_energy*flicker
	if broken_at>3.5 and sleeping:
		set_process(false)
