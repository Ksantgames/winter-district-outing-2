extends "res://raid/enemy.gd"

const TYPES := ["classic", "fast", "poison"]
# Ground speeds measured by the source model compiler (HU/s), forty units per metre.
const WALK_SPEED := [33.0 / 40., 66.0 / 40., 35.0 / 40.]
const RUN_SPEED := [59.0 / 40., 177.0 / 40., 69.0 / 40.]
const SKIN_JOINTS := ["Hips", "Head", "RightArm", "RightForeArm", "RightUpLeg",
	"RightLeg", "LeftArm", "LeftForeArm", "LeftUpLeg", "LeftLeg", "RightFoot", "LeftFoot"]
var avatar: Node3D
var rig: Skeleton3D
var animations: AnimationPlayer
var activity := ""
var skin_bones := PackedInt32Array()
var physical_joints: Array[Node3D] = []
var bind_from_driver: Array[Transform3D] = []
var attack_index := 0
var idle_index := 0
var idle_clock := 0.
var reaction_left := 0.
var death_blend := 0.
static var contact_profiles: Dictionary = {}
var head_collision := CollisionShape3D.new()
var distance_asleep := false

func hear_shot(at:Vector3) -> void:
	if not sees_target:
		last_seen=at
		attention=maxf(attention,3.8)

func update_distance_sleep(distance_squared:float,locked:bool) -> void:
	if mode in [Mode.DEAD,Mode.DOWN,Mode.RISE]: return
	# Hysteresis prevents repeated animation and contact wakeups on a sector edge.
	var far:=distance_squared>(67.*67. if distance_asleep else 78.*78.)
	if far and not distance_asleep and (locked or is_on_floor()) and mode==Mode.IDLE and reaction_left<=0.:
		distance_asleep=true
		animations.active=false
		set_process(false)
		set_physics_process(false)
	elif not far and distance_asleep:
		distance_asleep=false
		animations.active=true
		set_process(true)
		set_physics_process(not locked)

func _in_strike_height() -> bool:
	return target.collision_layer!=0 and super._in_strike_height()

func _ready() -> void:
	# Keep the Godot contact rig for knockdowns and vehicles; a single Source skin renders it.
	figure.render_skin=false
	super._ready()
	avatar=(load("res://relay/assets/infected_%s.glb" % TYPES[costume]) as PackedScene).instantiate()
	avatar.name="SourceInfected"
	add_child(avatar)
	rig=avatar.find_children("*","Skeleton3D",true,false)[0]
	animations=avatar.find_children("*","AnimationPlayer",true,false)[0]
	animations.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for clip in ["idle","scan","walk","run"]:
		animations.get_animation(clip).loop_mode=Animation.LOOP_LINEAR
	for mesh: MeshInstance3D in avatar.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end=120.
		mesh.visibility_range_end_margin=8.
		mesh.extra_cull_margin=1.3
	physical_joints=figure.joints()
	physical_joints.append_array(figure.foot)
	for i in physical_joints.size():
		var bone:=rig.find_bone(SKIN_JOINTS[i])
		skin_bones.append(bone)
		var source_rest:=rig.global_transform*rig.get_bone_global_rest(bone)
		bind_from_driver.append(physical_joints[i].global_transform.affine_inverse()*source_rest)
	if contact_profiles.is_empty():
		var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://relay/assets/infected_contacts.json"))
		for variant: String in data:
			var shapes: Array[ConvexPolygonShape3D]=[]
			for hull: Array in data[variant]:
				var vertices:=PackedVector3Array()
				for v: Array in hull:
					vertices.append(Vector3(v[0],v[1],v[2]))
				var shape:=ConvexPolygonShape3D.new()
				shape.points=vertices
				shape.margin=.006
				shapes.append(shape)
			contact_profiles[variant]=shapes
	head_collision.name="SourceHeadContact"
	head_collision.shape=contact_profiles[TYPES[costume]][1]
	add_child(head_collision)
	process_priority=32
	idle_index=int(absf(position.x+position.z))%4
	_idle()
	animations.seek(fposmod(position.x*.13,animations.current_animation_length),true)
	_position_head()

func _position_head() -> void:
	head_collision.global_transform=rig.global_transform*rig.get_bone_global_pose(skin_bones[1])

func _play(clip: String, blend := .16) -> void:
	var repeat_action:=activity==clip and clip in ["attack","swipe_left","leap","flinch","stagger"]
	activity=clip
	animations.speed_scale=1.
	animations.play(clip,blend)
	if repeat_action:
		animations.seek(0.,true)

func _idle() -> void:
	_play("scan" if idle_index%4==3 else "idle")
	idle_index+=1
	idle_clock=animations.get_animation(activity).length

func _prepare_strike(direction: Vector3,_duration: float) -> void:
	var clip: String="attack" if attack_index%2==0 else "swipe_left"
	if costume==1 and global_position.distance_to(target.global_position)>1.30 and attack_index%2==0:
		clip="leap"
	attack_index+=1
	# AE_ZOMBIE_ATTACK_RIGHT at frame 13, LEFT at 15, FASTZOMBIE_LEAP at 8.
	var event_frame: int={"attack":13,"swipe_left":15,"leap":8}[clip]
	tell=event_frame/30.
	reaction_left=0.
	_play(clip)
	super._prepare_strike(direction,tell)

func _physics_process(dt: float) -> void:
	_position_head()
	speed=RUN_SPEED[costume] if sees_target or chasing_vehicle() else WALK_SPEED[costume]
	var previous:=mode
	super._physics_process(dt)
	if previous==Mode.WARN and mode==Mode.LUNGE and costume!=1:
		velocity.y=minf(velocity.y,0.)
	if mode in [Mode.DEAD,Mode.DOWN,Mode.RISE]:
		return
	if previous==Mode.RISE:
		# The ragdoll drove translations on bones which the authored walk only rotates.
		rig.reset_bone_poses()
		_idle()
	reaction_left=maxf(0.,reaction_left-dt)
	if reaction_left>0.:
		return
	if mode in [Mode.WARN,Mode.LUNGE] or (mode==Mode.RECOVER and animations.is_playing()
			and activity in ["attack","swipe_left","leap"]):
		return
	var movement:=get_real_velocity().slide(Vector3.UP).length()
	if mode==Mode.WALK and previous==Mode.IDLE and movement<.10:
		_play("alert")
		return
	if mode==Mode.WALK and movement>.14:
		var run: bool=movement>(WALK_SPEED[costume]+RUN_SPEED[costume])*.5
		var clip: String="run" if run else "walk"
		if activity!=clip:
			_play(clip)
		var authored_speed: float=RUN_SPEED[costume] if run else WALK_SPEED[costume]
		animations.speed_scale=clampf(movement/authored_speed,.42,1.9)
	elif activity not in ["idle","scan"]:
		if activity!="alert" or not animations.is_playing():
			_idle()
	else:
		idle_clock-=dt
		if idle_clock<=0.:
			_idle()

func take_hit(amount: float, impact := Vector3.ZERO, at := Vector3.INF) -> void:
	if mode==Mode.DEAD or amount<=0.:
		return
	if distance_asleep: update_distance_sleep(0.,false)
	var was_fallen:=mode in [Mode.DOWN,Mode.RISE]
	super.take_hit(amount,impact,at)
	if health<=0.:
		death_blend=1. if was_fallen else 0.
		_play("die",.08)
	elif not was_fallen and mode!=Mode.WARN:
		var clip: String="stagger" if amount>=max_health*.35 else "flinch"
		_play(clip,.065)
		reaction_left=animations.get_animation(clip).length

func _projectile_response(amount:float,direction:Vector3,at:Vector3,zone:Figure.HitZone) -> bool:
	var hit:=super._projectile_response(amount,direction,at,zone)
	if hit and mode not in [Mode.DEAD,Mode.DOWN,Mode.RISE] and stumble_cooldown<=0.:
		# The base already accumulates and decays balance across pellets. Heavy
		# torso hits can also unseat a standing body before its health runs out.
		if balance>=.78 or amount>=maxf(34.,max_health*.57):
			var impulse:=(direction+Vector3.UP*.13)*clampf((amount+balance*15.)*1.25,8.,65.)
			_begin_fall(impulse,at)
	return hit

func _begin_fall(impact: Vector3, at: Vector3) -> void:
	if distance_asleep: update_distance_sleep(0.,false)
	# Start the physical limbs in the currently rendered pose, before Jolt applies the impulse.
	if mode not in [Mode.DOWN,Mode.RISE]:
		for i in physical_joints.size():
			physical_joints[i].global_transform=rig.global_transform*rig.get_bone_global_pose(skin_bones[i])*bind_from_driver[i].affine_inverse()
	super._begin_fall(impact,at)
	for i in ragdoll._parts.size():
		# Each contact surface is fitted to vertices weighted to this actual Source limb.
		var col:=ragdoll._parts[i].get_child(0) as CollisionShape3D
		col.shape=contact_profiles[TYPES[costume]][i]
		col.global_transform=rig.global_transform*rig.get_bone_global_pose(skin_bones[i])

func _process(dt: float) -> void:
	if not is_physics_processing() and mode not in [Mode.DEAD,Mode.DOWN,Mode.RISE]:
		_position_head()
		if activity in ["flinch","stagger"] and not animations.is_playing():
			reaction_left=0.
			_idle()
		return
	if mode not in [Mode.DEAD,Mode.DOWN,Mode.RISE]:
		return
	if mode==Mode.DEAD:
		death_blend=minf(1.,death_blend+dt/.52)
	var weight:=smoothstep(.10,.92,death_blend) if mode==Mode.DEAD else 1.
	var to_rig:=rig.global_transform.affine_inverse()
	for i in physical_joints.size():
		var pose:=to_rig*physical_joints[i].global_transform*bind_from_driver[i]
		if weight<1.:
			pose=rig.get_bone_global_pose(skin_bones[i]).interpolate_with(pose,weight)
		rig.set_bone_global_pose(skin_bones[i],pose)
