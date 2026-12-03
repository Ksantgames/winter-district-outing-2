extends "res://world/vehicle_sound.gd"

const ROOT := "res://relay/audio/"
const LOOP_FILES := ["engine_idle", "engine_pull", "engine_high", "engine_coast",
		"roll_road", "roll_snow", "roll_ice", "scrub_road", "scrub_snow", "transmission", "cabin_air"]
const ENGINE_PITCH := [840., 2400., 4200., 2400.]
const MOTOR_POINTS := [Vector3(0.,.24,-1.34), Vector3(.28,.11,-1.35),
		Vector3(.29,.12,1.26), Vector3(-.25,.13,-1.30)]

var loops: Array[AudioStreamPlayer3D] = []
var contact_surfaces := Vector3.ZERO
var contact_slip := Vector2.ZERO
var filtered_load := 0.
var seat_blend := 0.
var rolling := 0.
var slip_energy := 0.
var shift_duck := 1.
var start_ramp := 0.
var cabin_filter: AudioEffectLowPassFilter
var bus_name: StringName
var body_hit: AudioStreamPlayer3D

func _ready() -> void:
	bus_name=StringName("RelayCockpit%d"%get_instance_id())
	AudioServer.add_bus()
	var bus:=AudioServer.bus_count-1
	AudioServer.set_bus_name(bus,bus_name)
	AudioServer.set_bus_send(bus,&"Master")
	cabin_filter=AudioEffectLowPassFilter.new()
	cabin_filter.cutoff_hz=16000.
	cabin_filter.resonance=.35
	AudioServer.add_bus_effect(bus,cabin_filter)
	for i in LOOP_FILES.size():
		var at:=Vector3(0.,-.13,.15)
		if i<4:
			at=MOTOR_POINTS[i]
		elif i>=9:
			at=Vector3(-.25,.06,-.67)
		var voice:=_channel(load(ROOT+LOOP_FILES[i]+".wav"),at,true)
		voice.bus=bus_name
		voice.volume_db=-66.
		voice.unit_size=4.
		voice.max_db=-1.
		loops.append(voice)
	_crank=_channel(load(ROOT+"starter.wav"),MOTOR_POINTS[0],false)
	_crank.volume_db=-18.
	_crank.bus=bus_name
	_knob=_channel(_detent(),Vector3(-.12,.19,-.30),false)
	_knob.volume_db=-21.
	_knob.bus=bus_name
	body_hit=_channel(load(ROOT+"impact_panel.wav"),Vector3.ZERO,false)
	body_hit.bus=bus_name

func _exit_tree() -> void:
	var bus:=AudioServer.get_bus_index(bus_name)
	if bus>=0:
		AudioServer.remove_bus(bus)

func start_engine() -> void:
	start_ramp=.0
	_crank.play()
	for voice in loops:
		if not voice.playing:
			voice.volume_db=-66.
			voice.play()

func sample_contacts(wheels:Array) -> void:
	contact_surfaces=Vector3.ZERO
	contact_slip=Vector2.ZERO
	for wheel in wheels:
		if not wheel.has_tire_contact() or wheel.spring_force<=1.:
			continue
		# Compare the tire tread and ground velocities at contacts carrying weight.
		# A brief hit in one rut is quieter than the whole axle losing grip.
		var weight:=.25*clampf(wheel.spring_force/maxf(wheel.mass_over_wheel*9.8,1.),.20,1.45)
		var ground_speed:float=absf(wheel.local_velocity.z)
		var longitudinal:float=maxf(absf(wheel.spin_velocity_diff)-(.86+.09*ground_speed),0.)
		var sideways:float=maxf(absf(wheel.local_velocity.x)-(.58+.12*ground_speed),0.)
		var slip:=weight * smoothstep(.40,3.8,maxf(longitudinal,sideways))
		match wheel.surface_type:
			"Road":
				contact_surfaces.x+=weight
				contact_slip.x+=slip
			"Ice":
				contact_surfaces.z+=weight
				contact_slip.x+=slip*.66
			_:
				contact_surfaces.y+=weight
				contact_slip.y+=slip

func body_impact(at:Vector3,speed_loss:float) -> void:
	body_hit.global_position=at
	body_hit.volume_db=lerpf(-24.,-13.,smoothstep(1.65,7.5,speed_loss))
	body_hit.pitch_scale=randf_range(.86,1.05)
	body_hit.play()

func update_mix(delta: float, active: bool, rpm: float, throttle: float, speed: float,
		_slip: float, _on_snow: bool, limiter: bool, shifting: bool, _redline: float,
		cabin: bool, _warning: float, _pulse: float) -> void:
	if loops.size()!=LOOP_FILES.size():
		return
	seat_blend=_smooth(seat_blend,float(cabin),delta,6.)
	cabin_filter.cutoff_hz=lerpf(16000.,2450.,seat_blend)
	start_ramp=minf(start_ramp+delta,.52)
	var engine_fade=smoothstep(.15,.50,start_ramp)
	var rpm_safe:=maxf(770.,rpm)
	filtered_load=_smooth(filtered_load,smoothstep(.10,.90,throttle),delta,8.5)
	shift_duck=_smooth(shift_duck,.26 if shifting else (.56 if limiter else 1.),delta,18. if shifting or limiter else 10.)
	rolling=_smooth(rolling,smoothstep(.42,17.,speed),delta,7.)
	var total_slip:=clampf(contact_slip.x+contact_slip.y,0.,1.)
	slip_energy=_smooth(slip_energy,total_slip,delta,6.6 if total_slip>slip_energy else 10.5)
	var high:=smoothstep(3150.,4950.,rpm_safe)
	var idle:=1.-smoothstep(900.,1640.,rpm_safe)
	var pull:float=(1.-idle)*filtered_load*(1.-high*.83)
	var rev:float=(1.-idle)*high*lerpf(.18,1.,filtered_load)
	var coast:float=(1.-idle)*(1.-filtered_load)*(1.-high*.40)
	var engine:=PackedFloat32Array([idle*.84,pull,rev,coast*.55])
	for i in 4:
		var output:float=engine[i]*engine_fade*shift_duck
		_mix(loops[i],active,output,clampf(rpm_safe/ENGINE_PITCH[i],.42,2.4),
				lerpf(-14.,-17.,seat_blend),delta)
	var texture:Vector3=contact_surfaces.limit_length(1.)*rolling
	for i in 3:
		var pitch:=lerpf(.79+i*.08,1.26+i*.10,smoothstep(1.,24.,speed))
		_mix(loops[4+i],active,texture[i],pitch,-27.+2.*float(i==1),delta)
	var road_split:=contact_slip.x/maxf(total_slip,.01)
	_mix(loops[7],active,slip_energy*road_split,.87+minf(speed*.016,.30),-21.,delta)
	_mix(loops[8],active,slip_energy*(1.-road_split),.80+minf(speed*.018,.30),-20.,delta)
	var gear:int=get_parent().get("current_gear")
	var low_gear:=1. if gear in [-1,1,2] else .46
	var gear_gain:=smoothstep(.85,5.2,speed)*low_gear*shift_duck*lerpf(.16,1.,seat_blend)
	_mix(loops[9],active,gear_gain,clampf((speed+2.6)/8.2,.65,2.2),-31.,delta)
	_mix(loops[10],active,seat_blend*smoothstep(4.,24.,speed),.88+rolling*.34,-33.,delta)

func _smooth(current:float,target:float,dt:float,response:float) -> float:
	return lerpf(current,target,1.-exp(-dt*response))

func _mix(voice:AudioStreamPlayer3D,active:bool,weight:float,pitch:float,max_level:float,dt:float) -> void:
	if not voice.playing:
		return
	var level:=maxf(-66.,max_level+linear_to_db(maxf(.0001,weight)))
	_change(voice,active,level,pitch,1.-exp(-dt*16.))
