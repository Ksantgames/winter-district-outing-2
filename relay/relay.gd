@abstract
extends Node3D

const Player:=preload("res://relay/relay_player.gd")
const Vehicle:=preload("res://world/winter_car.gd")
const LaserOptics:=preload("res://relay/laser_optics.gd")
const Cockpit:=preload("res://relay/cockpit.gd")
const Town:=preload("res://relay/town.gd")
const Enemy:=preload("res://relay/relay_infected.gd")
const Pack:=preload("res://relay/relay_pack.gd")
const Hud:=preload("res://relay/relay_hud.gd")
const Audio:=preload("res://relay/soundscape.gd")
const Headlamp:=preload("res://world/headlamp.tscn")
const BatteryModel:=preload("res://relay/assets/battery.glb")
const INTRO:="ГСК «Север». Задание на доске слева. Ваш ВАЗ в правом боксе. [M] Путевой лист."
const GUARD_GROUPS:=[[0,1,4],[2,6,7],[3,5]]
const WALKER_GROUPS:=[[0,1,7,8],[2,3,4,9],[5,6,10],[11,12,13],[14,15,16]]
@onready var town: Town=$Town
@onready var player: Player=$Player
@onready var car: Vehicle=$Car
@onready var camera: Camera3D=$DriverCamera
@onready var wind=$WinterWind
@onready var environment: Environment=$WorldEnvironment.environment
var sheet := preload("res://relay/dispatch_sheet.gd").new()
var cockpit:=Cockpit.new()
var hud:=Hud.new()
var graphics:=preload("res://relay/relay_graphics.gd").new()
var return_to_pause := false
var sounds:=Audio.new()
var headlamp:=Headlamp.instantiate()
var battery: Node3D
var stowed: Node3D
var guards: Array[Enemy]=[]
var walkers: Array[Enemy]=[]
var rear: Array[Enemy]=[]
var packs:Array[Pack]=[]
var supplies: Array[Dictionary]=[]
var combat_drops: Dictionary={}
var mission_stage:=0
var seat_time:=-1.
var exiting:=false
var seat_side:=-1.
var door_start:=0.
var begin_view:=Transform3D.IDENTITY
var exit_feet:=Vector3.ZERO
var cabin_look:=Vector2.ZERO
var turn_hint:=false
var intro_time:=1.6
var tip_time:=0.
var spawn_delay:=-1.
var ballast_clock:=11.
var flash_clock:=0.
var waiting_use:=false
var headlamp_on:=false
var finished:=false
var fog_mix:=0.
var route:Dictionary

@abstract func _route_setup() -> Dictionary
@abstract func _weather_at(observer:Vector3) -> Vector2

func _ready() -> void:
	route=_route_setup()
	add_child(graphics)
	graphics.configure_route($WorldEnvironment, $Optics/Lens.material, $Moon, player.camera, camera)
	town.laser_foliage.observer=player.camera
	player.laser.optics.foliage=town.laser_foliage
	player.shot_fired.connect(_on_player_shot)
	player.position=route.player
	player.rotation.y=route.player_yaw
	player.collision_mask=11|16|Town.LOOSE_PROP_LAYER
	car.transform=route.car
	LaserOptics.register_optical_model(car.get_node("Visual"))
	for wheel in [car.front_left_wheel,car.front_right_wheel,car.rear_left_wheel,car.rear_right_wheel]:
		LaserOptics.register_optical_model(wheel.wheel_node)
	car.set_meta(&"optical_proxy",true)
	cockpit.attach(car)
	car.get_node("CabinLight").light_energy=.035
	car.get_node("CabinLight").light_color=Color("#cdc0ad")
	car.driver_eye.position=cockpit.position+Vector3(-13.4,46.3,3.8)/40.
	add_child(sounds)
	sounds.setup(player,route.roofs)
	player.head.add_child(headlamp)
	headlamp.bind_observer(player.camera)
	headlamp.bind_snow(wind.streak_material)
	headlamp.hide()
	wind.observer=player
	var roof_minima:=PackedVector3Array()
	var roof_maxima:=PackedVector3Array()
	for roof:AABB in route.roofs + town.get_node("CooperativeGarage").service_roofs() + town.covered_civic_spaces:
		roof_minima.append(roof.position)
		roof_maxima.append(roof.end)
	wind.set_weather_regions(town.light_positions,roof_minima,roof_maxima)
	for row in route.guards:
		var enemy:=_enemy(row[0],row[1],row[2],row[3])
		enemy.set_physics_process(false)
		_watch_guard(enemy,guards.size())
		guards.append(enemy)
	for row in route.walkers:
		walkers.append(_enemy(row[0],row[1],row[2],row[3]))
	_rebuild_packs()
	battery=BatteryModel.instantiate()
	battery.name="Battery"
	battery.position=route.battery
	add_child(battery)
	stowed=BatteryModel.instantiate()
	car.add_child(stowed)
	stowed.position=Vector3(.04,.04,1.71)
	stowed.hide()
	for row in route.supplies:
		var floor:float=row[3] if row.size()>3 else town.height_at(row[0],row[1])
		var at:=Vector3(row[0],floor+.15,row[1])
		var box:=town.solid_box("Supply",at,Vector3(.38,.22,.28),"trim" if row[2]=="health" else "ochre",false)
		supplies.append({"node":box,"type":row[2]})
	add_child(hud)
	hud.add_child(sheet)
	sheet.z_index=8
	graphics.attach_panel(hud)
	hud.graphics_requested.connect(_toggle_graphics)
	graphics.panel.close_requested.connect(_toggle_graphics)
	hud.resume_requested.connect(_resume)
	hud.menu_requested.connect(_menu)
	hud.load_requested.connect(load_checkpoint)
	hud.restart_requested.connect(_restart)
	player.died.connect(_lost)
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _enemy(x: float,z: float,kind: int,source_yaw:=0.) -> Enemy:
	var e:=Enemy.new()
	e.configure(player,false,kind)
	e.position=Vector3(x,town.height_at(x,z)+.04,z)
	e.rotation.y=deg_to_rad(90.+source_yaw)
	add_child(e)
	return e

func _add_pack(roster:Array[Enemy],slots:Array,locked:=false) -> void:
	var group:=Pack.new()
	group.target=player
	group.car=car
	group.mission_locked=locked
	for index:int in slots:
		if index>=roster.size(): continue
		var foe:=roster[index]
		# Join after _ready: retain the original Source skin and its class-sized
		# contact rig; the legacy pack setup uses a single fast-infected hull.
		foe.pack_member=true
		foe.add_to_group("pack_zombies")
		group.members.append(foe)
	if group.members.is_empty():
		group.free()
		return
	packs.append(group)
	add_child(group)

func _rebuild_packs() -> void:
	for group in packs:
		group.set_physics_process(false)
		group.queue_free()
	packs.clear()
	for slots in GUARD_GROUPS: _add_pack(guards,slots,mission_stage<2)
	for slots in WALKER_GROUPS: _add_pack(walkers,slots)
	if not rear.is_empty(): _add_pack(rear,range(rear.size()))

func _on_player_shot(at:Vector3,_axis:Vector3) -> void:
	graphics.meter.hold_transient(.12)
	var hearing_range:=38. if player.slot==0 else 52.
	for group:Array in [guards,walkers,rear]:
		for enemy:Enemy in group:
			if enemy.is_physics_processing() and enemy.health>0. and enemy.global_position.distance_squared_to(at)<hearing_range*hearing_range:
				enemy.hear_shot(at)

func _input(event: InputEvent) -> void:
	if not is_node_ready() or event.is_echo() or hud.overlay.visible or hud.graphics_open or sheet.visible or get_tree().paused:
		return
	if event.is_action_pressed("district_map") and seat_time<0.:
		get_viewport().set_input_as_handled()
		sheet.display(town.data,car.position if car.occupied else player.position,mission_stage)
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_pause(route.title,true)
	elif event.is_action_pressed("vehicle_enter") or (event.is_action_pressed("interact") and _at_board()):
		waiting_use=true
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_H,KEY_L:
				if car.occupied and seat_time<0.:
					car.cycle_headlights()
					_beams()
			KEY_C,KEY_X:
				if car.occupied and seat_time<0.:
					car.request_gear_change(1 if event.physical_keycode==KEY_C else -1)
			KEY_B:
				car.manual_shift_timeout=0.
			KEY_T:
				if not car.occupied:
					headlamp_on=not headlamp_on
			KEY_F7:
				load_checkpoint()
	elif car.occupied and event is InputEventMouseMotion:
		if seat_time<0.:
			var turn: Vector2 = event.screen_relative * player.look_sensitivity
			cabin_look.x=clampf(cabin_look.x-turn.x,-1.45,1.45)
			cabin_look.y=clampf(cabin_look.y-turn.y,-.69,.55)
		get_viewport().set_input_as_handled()

func _physics_process(dt: float) -> void:
	if waiting_use:
		waiting_use=false
		interact()
	if seat_time>=0.:
		car.hold_position()
		_seat(dt)
	elif car.occupied:
		car.command(Input.get_action_strength("move_forward"),Input.get_action_strength("move_back"),
			Input.get_axis("move_right","move_left"),Input.is_action_pressed("vehicle_brake"),Input.is_action_pressed("sprint"))
		player.global_position=car.global_position
		if mission_stage==1 and not turn_hint and car.position.distance_to(town.drive_route.forest[-1])<24.:
			turn_hint=true
			hint(route.turn)
	else:
		car.hold_position()
	var vehicle_point:=Vector2(car.position.x,car.position.z)
	if car.occupied and mission_stage==1 and _at_destination(vehicle_point):
		_set_stage(2)
		for enemy in guards:
			enemy.set_physics_process(true)
		for group in packs: group.mission_locked=false
		_guard_down()
		save_checkpoint()
	if mission_stage==4 and not car.occupied and _at_trunk():
		_load_battery()
	if mission_stage==5 and car.occupied and seat_time<0. and car.speed_kmh<2.8 and route.return_slot.has_point(vehicle_point):
		_set_stage(6)
		town.finish_lamp.show()
		finished=true
		_pause(route.hints[6],false)
	if spawn_delay>=0.:
		spawn_delay-=dt
		if spawn_delay<0.:
			_spawn_rear()

func _process(dt: float) -> void:
	if not is_node_ready():
		return
	var in_seat:=seat_time>=0.
	if not in_seat:
		cockpit.pose_vehicle(dt,-1.,seat_side,door_start)
		if car.occupied:
			var eye:=cockpit.eyes()
			var base: Transform3D=car.seated_camera(cabin_look)
			var vibration: Vector3=base.origin-car.driver_eye.global_position
			camera.global_transform=Transform3D(eye.basis*Basis.from_euler(Vector3(cabin_look.y,cabin_look.x,0.)),eye.origin+vibration*player.mount_motion)
			camera.fov=player.capture_fov()
	var observer:=car.position if car.occupied else player.position
	sounds.update(dt,observer,car,car.occupied,car.rear_left_wheel.surface_type!="Road")
	var weather:=_weather_at(observer)
	fog_mix=move_toward(fog_mix,weather.x,dt/4.)
	graphics.set_road_weather(fog_mix,weather.y)
	headlamp.set_lit(headlamp_on and not car.occupied)
	headlamp.follow_head(dt)
	intro_time-=dt
	if intro_time<=0. and intro_time>-dt and mission_stage==0:
		hint(INTRO)
	tip_time=maxf(0.,tip_time-dt)
	hud.tip.visible=tip_time>0.
	hud.prompt.text=_prompt()
	var state=player.weapons[player.slot]
	hud.vitals.text="✚  %d"%ceili(player.health)
	if not car.occupied and player.medkits>0:
		hud.vitals.text+="   [4] Аптечка ×%d"%player.medkits
	if car.occupied:
		hud.drive.text="%d км/ч   ·   %s   ·   %d об/мин   ·   %s"%[roundi(car.speed_kmh),"R" if car.current_gear<0 else str(car.current_gear),roundi(car.motor_rpm/50.)*50,
			["Свет выкл.","Ближний","Дальний"][car.headlight_mode]]
	else:
		hud.drive.text="%s   %d  /  %d"%["M9" if player.slot==0 else "Дробовик",state.loaded+int(state.chambered),state.reserve]
		var action:=String(player.get_hud_state().action)
		if not action.is_empty():
			hud.drive.text+="   ·   "+action
	ballast_clock-=dt
	flash_clock=maxf(0.,flash_clock-dt)
	if ballast_clock<=0.:
		ballast_clock=randf_range(9.,19.)
		flash_clock=.16
	if town.ballast:
		town.ballast.visible=flash_clock<=0.

func _prompt() -> String:
	if seat_time>=0.:
		return ""
	if car.occupied:
		return "[F]  Выйти из машины" if car.speed_kmh<2.8 else ""
	if player.healing>0.:
		return "Перевязка   %d%%"%floori((1.-player.healing/Player.HEAL_SECONDS)*100.)
	if _at_board():
		return "[F]  Прочитать путевой лист"
	if mission_stage in [2,3] and _can_reach_battery():
		return "[F]  Взять аккумулятор" if mission_stage==3 else "Сначала проверьте площадку и магазин"
	var supply:=_nearby_supply()
	if not supply.is_empty():
		return "[F]  Взять "+{"ammo":"патроны к M9","shells":"патроны к дробовику","health":"аптечку"}[supply.type]
	if _door_distance()<2.25:
		return "[F]  Сесть за руль"
	return ""

func _door_distance() -> float:
	var p:=car.to_local(player.position)
	return Vector2(absf(p.x)-.88,p.z+.05).length() if absf(p.y)<1.9 else INF

func _at_board() -> bool:
	if car.occupied:
		return false
	for point:Vector3 in route.board:
		if player.position.distance_to(point)<1.65:
			return true
	return false

func _at_trunk() -> bool:
	var p:=car.to_local(player.position)
	return absf(p.x)<1.32 and p.z>=1.9 and p.z<=3.65 and absf(p.y)<1.65

func _at_destination(p:Vector2) -> bool:
	if not route.arrival.has_point(p):
		return false
	return not route.has("arrival_outline") or Geometry2D.is_point_in_polygon(p,route.arrival_outline)

func _can_reach_battery() -> bool:
	var center:=battery.global_position+Vector3.UP*.15
	var eye:=player.camera.global_position
	var ray:=center-eye
	if ray.length()>2.15 or -player.camera.global_basis.z.dot(ray.normalized())<.90:
		return false
	return player._ray(eye,center,1).is_empty()

func _beams() -> void:
	car.beams.visible=car.headlight_mode>0
	if car.headlamp:
		car.headlamp.emission_energy_multiplier=[0.,.98,1.53][car.headlight_mode]
	if car.headlight_mode==0:
		return
	var high: bool=car.headlight_mode==2
	for light: SpotLight3D in car.beam_lights:
		light.spot_angle=26. if high else 32.
		light.spot_range=72. if high else 37.
		light.rotation_degrees.x=-3.9 if high else -5.7
		light.spot_attenuation=.77 if high else .84
		light.spot_angle_attenuation=.94
		light.light_color=Color("#ffda99")
		light.light_energy=9.6 if high else 6.7
		if RenderingServer.get_current_rendering_method()=="forward_plus":
			light.shadow_enabled=true
			light.shadow_bias=.035
			light.light_projector=null if high else preload("res://relay/assets/dipped_beam.png")

func _set_driver(present: bool) -> void:
	graphics.action_feed.seat_walk_fraction=0.
	# The relay's switch is latched. Getting out only disables the input timer.
	var switch_position: int=car.headlight_mode
	car.set_driver(present)
	car.headlight_mode=switch_position
	_beams()

func interact() -> void:
	if seat_time>=0. or finished:
		return
	if _at_board():
		sheet.display(town.data,player.position,mission_stage)
		return
	if not car.occupied and mission_stage in [2,3] and _can_reach_battery():
		if mission_stage==3:
			battery.hide()
			_set_stage(4)
			sounds.event("cargo",-9.)
			spawn_delay=1.
		else:
			hint(route.hints[2])
		return
	if not car.occupied and _at_trunk() and Input.is_action_pressed("crouch"):
		cockpit.trunk=1.-cockpit.trunk
		return
	if not car.occupied:
		var supply:=_nearby_supply()
		if not supply.is_empty():
			_collect_supply(supply)
			return
	if car.speed_kmh>2.8 or (not car.occupied and _door_distance()>2.25):
		return
	if not car.occupied:
		var local:=car.to_local(player.position)
		seat_side=-1. if local.x<=0. else 1.
		var handle:=car.to_global(Vector3(seat_side*.84,.38,-.04))
		if not player._ray(player.camera.global_position,handle,1).is_empty():
			return
		if Input.is_action_pressed("crouch"):
			if seat_side<0.:
				cockpit.driver_door=1.-cockpit.driver_door
			else:
				cockpit.passenger_door=1.-cockpit.passenger_door
			return
		door_start=cockpit.driver_door if seat_side<0. else cockpit.passenger_door
		begin_view=player.camera.global_transform
		exiting=false
		_set_driver(true)
		_hide_player()
		camera.global_transform=begin_view
		camera.fov=player.camera.fov
		graphics.action_feed.seat_walk_fraction=1.
		camera.make_current()
		cabin_look=Vector2.ZERO
		wind.observer=car
		seat_time=0.
		return
	for s: float in [seat_side,-seat_side]:
		var spot:=car.to_global(Vector3(s*1.65,.3,.16))
		var query:=PhysicsRayQueryParameters3D.create(spot+Vector3.UP,spot-Vector3.UP*2.5,1)
		var hit:=get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or hit.normal.y<.67:
			continue
		var shape:=PhysicsShapeQueryParameters3D.new()
		exit_feet=hit.position+Vector3.UP*.045
		shape.shape=player.body.shape
		shape.transform=Transform3D(Basis.IDENTITY,exit_feet+Vector3.UP*player.body.position.y)
		shape.collision_mask=11|_extra_exit_obstacles()
		if not get_world_3d().direct_space_state.intersect_shape(shape,1).is_empty():
			continue
		seat_side=s
		door_start=0.
		begin_view=camera.global_transform
		exiting=true
		seat_time=0.
		return
	hint("У двери недостаточно места.")

func _hide_player() -> void:
	player.controls_enabled=false
	player.weapons[player.slot].cancel_reload()
	player.collision_layer=0
	player.collision_mask=0
	player.model.hide()
	player.set_physics_process(false)

func _seat(dt: float) -> void:
	seat_time+=dt
	var t:=clampf(seat_time/2.,0.,1.)
	var seated_blend:=smoothstep(0.,1.,t)
	graphics.action_feed.seat_walk_fraction=seated_blend if exiting else 1.-seated_blend
	cockpit.pose_vehicle(dt,1.-t if exiting else t,seat_side,door_start)
	var eye:=cockpit.eyes()
	camera.global_transform=begin_view.interpolate_with(eye,smoothstep(0.,.15,t))
	if exiting:
		var end:=Transform3D(Basis(Vector3.UP,car.rotation.y),exit_feet+Vector3.UP*1.60)
		camera.global_transform=camera.global_transform.interpolate_with(end,smoothstep(.83,1.,t))
	if t<1.:
		return
	seat_time=-1.
	if not exiting:
		player.position=car.position
		if mission_stage==0:
			_set_stage(1)
		return
	_set_driver(false)
	exiting=false
	_show_player(exit_feet,car.rotation.y)

func _show_player(pos: Vector3,yaw: float) -> void:
	player.position=pos
	player.velocity=Vector3.ZERO
	player.rotation.y=yaw
	player.look_pitch=0.
	player.reset_shot_feedback()
	player.collision_layer=4
	player.collision_mask=11|16|Town.LOOSE_PROP_LAYER|_extra_exit_obstacles()
	player.controls_enabled=true
	player.model.show()
	player.set_physics_process(true)
	player.camera.make_current()
	wind.observer=player

func _extra_exit_obstacles() -> int:
	return 0

func _guard_down() -> void:
	if mission_stage==2 and guards.size()==route.guards.size() and guards.all(func(e: Enemy)->bool: return e.health<=0.):
		_set_stage(3)

func _load_battery() -> void:
	_set_stage(5)
	stowed.show()
	sounds.event("clasp",-7.)
	save_checkpoint()

func _watch_guard(enemy:Enemy,index:int) -> void:
	enemy.defeated.connect(func()->void:
		if mission_stage==2 and index in [1,5] and not combat_drops.has(index):
			var drop:=enemy.global_position
			drop.y=town.height_at(drop.x,drop.z)+.15
			_add_combat_drop(index,drop,true)
		_guard_down()
	)

func _add_combat_drop(index:int,at:Vector3,available:bool) -> void:
	var kind:="ammo" if index==1 else "shells"
	var template:Dictionary=supplies[0] if index==1 else supplies[1]
	var prop:Node3D=template.node.duplicate()
	add_child(prop)
	prop.global_position=at
	prop.visible=available
	combat_drops[index]={"node":prop,"type":kind,"from_guard":true}

func _spawn_rear() -> void:
	if rear.is_empty():
		for row in route.rear: rear.append(_enemy(row[0],row[1],row[2],row[3]))
		_add_pack(rear,range(rear.size()))

func _nearby_supply() -> Dictionary:
	var nearest:Dictionary={}
	var best:=1.38*1.38
	for entry: Dictionary in supplies + combat_drops.values():
		var node: Node3D=entry.node
		var distance:=player.global_position.distance_squared_to(node.global_position)
		if node.visible and distance<best:
			best=distance
			nearest=entry
	return nearest

func _collect_supply(entry:Dictionary) -> void:
	match entry.type:
		"ammo": player.give_ammo(0,8 if entry.get("from_guard",false) else 18)
		"shells": player.give_ammo(1,3 if entry.get("from_guard",false) else 6)
		"health": player.medkits+=1
	entry.node.hide()
	player.sound.play(&"pickup",-18.)

func _set_stage(value: int) -> void:
	mission_stage=value
	hint(route.hints[value])

func hint(string: String) -> void:
	hud.tip.text=string
	tip_time=6.5

func save_checkpoint() -> void:
	var file:=ConfigFile.new()
	file.set_value("mission","stage",mission_stage)
	file.set_value("mission","seated",car.occupied)
	file.set_value("mission","car",car.global_transform)
	file.set_value("mission","linear_velocity",car.linear_velocity)
	file.set_value("mission","angular_velocity",car.angular_velocity)
	file.set_value("mission","rpm",car.motor_rpm)
	file.set_value("mission","cabin_look",cabin_look)
	file.set_value("mission","seat_side",seat_side)
	file.set_value("mission","rear_delay",spawn_delay)
	file.set_value("mission","player",player.global_transform)
	file.set_value("mission","health",player.health)
	file.set_value("mission","medkits",player.medkits)
	file.set_value("mission","slot",player.slot)
	file.set_value("mission","lights",car.headlight_mode)
	file.set_value("mission","gear",car.current_gear)
	for key in ["guards","walkers","rear"]:
		var foes: Array=[]
		for e: Enemy in get(key):
			foes.append([e.position,e.health,e.rotation.y,e.costume])
		file.set_value("mission",key,foes)
	file.set_value("mission","supplies",supplies.map(func(s: Dictionary)->bool: return s.node.visible))
	var drops:Dictionary={}
	for index:int in combat_drops:
		var item:Node3D=combat_drops[index].node
		drops[index]=[item.global_position,item.visible]
	file.set_value("mission","combat_drops",drops)
	for i in player.weapons.size():
		var w=player.weapons[i]
		file.set_value("ammo",str(i),[w.loaded,w.chambered,w.reserve,w.magazine_present])
	var path:String=route.save
	var err:=file.save(path+".tmp")
	if err==OK:
		err=DirAccess.rename_absolute(path+".tmp",path)
	if err!=OK:
		push_warning("Не удалось записать контрольную точку рейса: "+error_string(err))

func load_checkpoint() -> void:
	var file:=ConfigFile.new()
	if file.load(route.save)!=OK:
		return
	var stage:=int(file.get_value("mission","stage",-1))
	if stage not in [2,3,5]:
		return
	_resume()
	finished=false
	seat_time=-1.
	spawn_delay=file.get_value("mission","rear_delay",-1.)
	intro_time=-2.
	car.headlight_mode=int(file.get_value("mission","lights",0))
	_set_driver(false)
	car.global_transform=file.get_value("mission","car")
	car.linear_velocity=file.get_value("mission","linear_velocity",Vector3.ZERO)
	car.angular_velocity=file.get_value("mission","angular_velocity",Vector3.ZERO)
	car.motor_rpm=file.get_value("mission","rpm",car.idle_rpm)
	seat_side=file.get_value("mission","seat_side",-1.)
	car.current_gear=int(file.get_value("mission","gear",1))
	car.requested_gear=car.current_gear
	var pt: Transform3D=file.get_value("mission","player")
	_show_player(pt.origin,pt.basis.get_euler().y)
	player.health=float(file.get_value("mission","health",100.))
	player.medkits=maxi(0,int(file.get_value("mission","medkits",0)))
	player.equip(int(file.get_value("mission","slot",0)))
	for i in player.weapons.size():
		var a: Array=file.get_value("ammo",str(i))
		var w=player.weapons[i]
		w.loaded=a[0]; w.chambered=a[1]; w.reserve=a[2]; w.magazine_present=a[3]
		w.phase=0; w.remaining=0.
	for key in ["guards","walkers","rear"]:
		var list: Array=get(key)
		var states: Array=file.get_value("mission",key,[])
		var defaults:Array=route[key]
		for e: Enemy in list:
			e.queue_free()
		list.clear()
		if key=="rear" and states.is_empty(): continue
		for i in defaults.size():
			var row:Array=defaults[i]
			var state:Array=states[i] if i<states.size() else []
			var variant:=int(row[2])
			if not state.is_empty():
				# Older route files stored seven common walkers with no class id.
				variant=int(state[3]) if state.size()>3 else (0 if key=="walkers" and i<7 else variant)
			var e:=_enemy(row[0],row[1],clampi(variant,0,Enemy.TYPES.size()-1),row[3])
			if not state.is_empty():
				e.position=state[0]
				if state.size()>2: e.rotation.y=state[2]
			if (not state.is_empty() and state[1]<=0.) or (state.is_empty() and key=="guards" and stage>=3):
				e.take_hit(9999.)
			elif not state.is_empty():
				e.health=minf(float(state[1]),e.max_health)
			if key=="guards":
				_watch_guard(e,i)
			list.append(e)
	var visibility: Array=file.get_value("mission","supplies",[])
	for i in mini(visibility.size(),supplies.size()):
		supplies[i].node.visible=visibility[i]
	for entry:Dictionary in combat_drops.values():
		entry.node.queue_free()
	combat_drops.clear()
	var drops:Dictionary=file.get_value("mission","combat_drops",{})
	for index:int in drops:
		_add_combat_drop(index,drops[index][0],drops[index][1])
	mission_stage=stage
	_rebuild_packs()
	battery.visible=stage in [2,3]
	stowed.visible=stage==5
	town.finish_lamp.hide()
	if file.get_value("mission","seated",false):
		_set_driver(true)
		_hide_player()
		camera.make_current()
		cabin_look=file.get_value("mission","cabin_look",Vector2.ZERO)
		wind.observer=car
	_guard_down()
	hint(route.hints[mission_stage])

func _pause(title: String,resumable: bool) -> void:
	hud.show_menu(title,resumable,FileAccess.file_exists(route.save))
	get_tree().paused=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _toggle_graphics() -> void:
	if sheet.visible:
		return
	if graphics.panel.visible:
		graphics.flush()
		graphics.panel.hide()
		hud.graphics_open = false
		if return_to_pause:
			hud.overlay.show()
			hud.graphics_button.grab_focus()
		else:
			_resume()
		return
	return_to_pause = hud.overlay.visible
	hud.overlay.hide()
	hud.graphics_open = true
	waiting_use = false
	player.pending.clear()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	graphics.panel.show()
	graphics.panel.find_next_valid_focus().grab_focus()

func _resume() -> void:
	get_tree().paused=false
	hud.overlay.hide()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _lost() -> void:
	_pause("Связь потеряна",false)

func _restart() -> void:
	_resume()
	get_tree().reload_current_scene()

func _menu() -> void:
	_resume()
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
