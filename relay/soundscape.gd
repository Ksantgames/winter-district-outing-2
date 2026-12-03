extends Node

const ASSETS := "res://relay/assets/"
const REMASTER := "res://relay/audio/"
const ROOM_NAMES := ["interior","street","forest","field"]
const WEAPON_NAMES := [&"pistol",&"shotgun"]
const DOORWAY_FADE := 2.4

var zones:Array[AudioStreamPlayer]=[]
var reflections:Array[AudioStreamPlayer3D]=[]
var tails:Dictionary={}
var next_reflection:=0
var cue:=AudioStreamPlayer.new()
var spots:Array[Dictionary]=[]
var player:CharacterBody3D
var indoor_spaces: Array[AABB] = []
var wind:Node
var obstruction:=0.
var previous_room:=""
var last_reflection_count:=0

func _wave(directory:String,id:String,loop:bool=false) -> AudioStreamWAV:
	var stream:=load(directory+id+".wav") as AudioStreamWAV
	if not loop:
		return stream
	stream=stream.duplicate() as AudioStreamWAV
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
	return stream

func setup(walker:CharacterBody3D,rooms:Array) -> void:
	player=walker
	indoor_spaces.assign(rooms)
	wind=get_parent().get_node("WinterWind")
	for zone in ["forest","river","settlement"]:
		var voice:=AudioStreamPlayer.new()
		voice.stream=_wave(REMASTER,"air_"+zone,true)
		voice.volume_db=-64.
		add_child(voice)
		voice.play()
		zones.append(voice)
	for i in 6:
		var echo:=AudioStreamPlayer3D.new()
		echo.max_distance=68.
		echo.unit_size=8.5
		echo.max_db=-4.
		echo.attenuation_filter_cutoff_hz=5700.
		add_child(echo)
		echo.top_level=true
		reflections.append(echo)
	for weapon in WEAPON_NAMES:
		var wet:Dictionary={}
		for room in ROOM_NAMES:
			wet[room]=_wave(REMASTER,String(weapon)+"_"+room)
		tails[weapon]=wet
	add_child(cue)
	_location(Vector3(-113.,5.1,104.),[_wave(REMASTER,"pine_creak")],8.,19.,-23.,42.)
	_location(Vector3(-86.,3.5,53.),[_wave(REMASTER,"pine_creak")],12.,26.,-23.,47.)
	_location(Vector3(61.,1.4,-23.),[_wave(ASSETS,"seagull_idle1"),_wave(ASSETS,"seagull_idle2"),_wave(ASSETS,"coastbird2")],7.,20.,-22.,68.)
	_location(Vector3(73.,-.8,12.),[_wave(ASSETS,"icegrind1"),_wave(ASSETS,"metal_stress3")],9.,23.,-25.,65.)
	_location(Vector3(-108.,6.,133.),[_wave(ASSETS,"wood_creak2"),_wave(ASSETS,"wood_creak4")],13.,27.,-26.,35.)
	_location(Vector3(184.,4.,23.),[_wave(ASSETS,"metal_groan"),_wave(ASSETS,"metal_stress1")],16.,34.,-26.,58.)
	var weapon_sound=player.get("sound")
	weapon_sound.local_clips={&"dry":_wave(ASSETS,"dry"),&"rack":_wave(ASSETS,"rack"),
		&"shell":_wave(ASSETS,"shell_next"),&"insert":_wave(ASSETS,"magazine")}
	weapon_sound.report_streams={&"pistol":_wave(REMASTER,"pistol_report"),
		&"shotgun":_wave(REMASTER,"shotgun_report")}
	# Preserve the four existing enum indices. The extra surfaces follow them.
	weapon_sound.impact_overrides={2:_wave(REMASTER,"impact_steel"),4:_wave(REMASTER,"impact_sand"),
			5:_wave(REMASTER,"impact_glass"),6:_wave(REMASTER,"impact_wood")}
	weapon_sound.report_played.connect(_on_weapon_report)

func _location(at:Vector3,clips:Array,min_time:float,max_time:float,gain:float,radius:float) -> void:
	var voice:=AudioStreamPlayer3D.new()
	voice.position=at
	voice.max_distance=radius
	voice.unit_size=8.
	voice.max_db=-6.
	voice.volume_db=gain
	add_child(voice)
	if max_time==0.:
		voice.stream=clips[0]
		voice.play()
		return
	spots.append({"voice":voice,"clips":clips,"min":min_time,"max":max_time,
			"clock":randf_range(3.,min_time),"audible":false})

func event(id:String,volume:float) -> void:
	cue.stream=_wave(ASSETS,id)
	cue.volume_db=volume
	cue.play()

func _on_weapon_report(weapon:StringName,at:Vector3) -> void:
	var scene:=get_parent() as Node3D
	var world:=scene.get_world_3d().direct_space_state
	var local:=_shelter(at)>.50
	var nearest:=INF
	var reflected:=at+Vector3(5.,.8,-7.)
	var opposite:=reflected
	last_reflection_count=0
	for raw_direction:Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD,
			Vector3(.707,0.,.707),Vector3(-.707,0.,-.707)]:
		var start:=at+Vector3.UP*.17
		var distance:=15. if local else 33.
		var query:=PhysicsRayQueryParameters3D.create(start,start+raw_direction*distance,1,[player.get_rid()])
		var hit:=world.intersect_ray(query)
		if hit.is_empty():
			continue
		var metres:float=start.distance_to(hit.position)
		if metres<.36:
			continue
		last_reflection_count+=1
		var point:Vector3=hit.position+hit.normal*.16
		if metres<nearest:
			opposite=reflected
			reflected=point
			nearest=metres
		else:
			opposite=point
	var room:String
	if local:
		room="interior"
	elif at.z>5. and at.x< -80.:
		room="forest"
	elif at.x> -82. and last_reflection_count>=2 and not (at.x>28. and at.x<111.):
		room="street"
	else:
		room="field"
	previous_room=room
	var gain:float={"interior":-12.5,"street":-17.,"forest":-19.,"field":-23.}[room]
	if weapon==&"shotgun":
		gain+=2.1
	_wet_voice(tails[weapon][room],reflected,gain)
	if room in ["interior","street"] and last_reflection_count>2:
		_wet_voice(tails[weapon][room],opposite,gain-11.0)

func _wet_voice(clip:AudioStream,at:Vector3,gain:float) -> void:
	var echo:=reflections[next_reflection]
	next_reflection=(next_reflection+1)%reflections.size()
	echo.global_position=at
	echo.stream=clip
	echo.pitch_scale=randf_range(.96,1.04)
	echo.volume_db=gain
	echo.play()

func _shelter(point:Vector3) -> float:
	var coverage:=0.
	for room:AABB in indoor_spaces:
		if not room.has_point(point):
			continue
		var inner:=minf(minf(point.x-room.position.x,room.end.x-point.x),
				minf(point.z-room.position.z,room.end.z-point.z))
		coverage=maxf(coverage,smoothstep(0.,DOORWAY_FADE,inner))
	return coverage

func update(dt:float,observer:Vector3,_car:RigidBody3D,driving:bool,_snow:bool) -> void:
	obstruction=lerpf(obstruction,maxf(_shelter(observer),.82 if driving else 0.),1.-exp(-dt*3.1))
	wind.set_acoustic_cover(obstruction)
	var forest:=1.-smoothstep(-128.,-56.,observer.x)
	var river:=smoothstep(-17.,35.,observer.x)*(1.-smoothstep(102.,158.,observer.x))
	var town:=smoothstep(-95.,214.,observer.x)
	var levels:=Vector3(-22.,-24.,-25.)
	var weights:=Vector3(forest,river,town)*(1.-.78*obstruction)
	for i in zones.size():
		var target:=levels[i]+linear_to_db(maxf(.01,weights[i]))
		zones[i].volume_db=lerpf(zones[i].volume_db,target,1.-exp(-dt*1.25))
	for spot in spots:
		var voice:AudioStreamPlayer3D=spot.voice
		var audible:=observer.distance_squared_to(voice.global_position)<voice.max_distance*voice.max_distance
		if audible:
			spot.clock-=dt
			if spot.clock<=0.:
				voice.stream=spot.clips.pick_random()
				voice.pitch_scale=randf_range(.91,1.06)
				voice.play()
				spot.clock=randf_range(spot.min,spot.max)
		elif spot.audible:
			spot.clock=randf_range(spot.min,spot.max)
		spot.audible=audible
