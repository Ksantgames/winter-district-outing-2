extends "res://player/player.gd"

const SourceModel := preload("res://player/source_weapon_model.gd")
@onready var source_model: SourceModel = $Head/Weapon
var clip_slot := -1
var clip_hold := 0.0
var previous_phase := State.Phase.READY
var shown_shell_sequence := -1
var timed_chamber := false
var was_aiming := false
var shots := 0
var holstering := false
var relay_reload_timing := false

func _ready() -> void:
	# Each player owns the timings matched to its skeleton animations.
	pistol = pistol.duplicate()
	shotgun = shotgun.duplicate()
	super._ready()
	weapons[1].shell_start_time = _duration(1, &"toz_reload_start")
	weapons[1].shell_end_time = _duration(1, &"toz_reload_end")
	shotgun.insert_time = _duration(1, &"toz_reload_insert")
	if relay_reload_timing:
		weapons[1].shell_first_time = _duration(1,&"toz_reload_insert_pull")
		shotgun.rack_time = _duration(1,&"toz_ready")
		# Source's 30 Hz viewmodel events are independent of the clip ending.
		weapons[1].shell_contact_at = 5./30.
		weapons[1].shell_first_feed_at = 40./30.
	_set_pistol_timing()
	shot_fired.connect(_fire_clip)
	model.visibility_changed.connect(_on_weapon_visibility)
	_present_weapon()

func _duration(index: int, label: StringName) -> float:
	return source_model.animators[index].get_animation(label).length

func _set_pistol_timing() -> void:
	var state := weapons[0]
	timed_chamber = state.chambered
	var length := _duration(0, &"m9_reload" if state.chambered else &"m9_reload_empty")
	if relay_reload_timing:
		pistol.eject_time=.035
		pistol.feed_time=.12
		# Contact frames measured in the loaded and empty magazine clips.
		pistol.remove_time=.47 if state.chambered else .60
		pistol.rack_time=.55
		pistol.insert_time=(length if state.chambered else 2.56)-pistol.remove_time
		state.magazine_seat_tail=.50 if state.chambered else .06
		return
	pistol.remove_time = length * .35
	pistol.insert_time = length * .65 - (0.0 if state.chambered else pistol.rack_time)

func _physics_process(dt: float) -> void:
	clip_hold = maxf(0.0,clip_hold-dt)
	if timed_chamber != weapons[0].chambered:
		_set_pistol_timing()
	super._physics_process(dt)
	_present_weapon()

func _on_weapon_visibility() -> void:
	if model.visible:
		clip_slot = -1
		_present_weapon()

func _clip(label: StringName, hold := false, seconds := 0.0) -> void:
	var animator := source_model.animators[slot]
	var duration := animator.get_animation(label).length
	animator.play(label,_clip_blend(animator.current_animation, label),duration/seconds if seconds > .001 else 1.0)
	# Restart repeated inserts and dry-fire clicks even if the previous play is blending out.
	animator.seek(0.0,true)
	clip_hold = (seconds if seconds > .001 else duration) if hold else 0.0

func _clip_blend(_previous: StringName, _next: StringName) -> float:
	return .045

func _weapon_ads() -> float:
	return aiming

func _weapon_prone() -> bool:
	return false

func _fire_clip(_at: Vector3, _direction: Vector3) -> void:
	shots += 1
	var ads := _weapon_ads() > .8
	var last := weapons[slot].loaded == 0
	var label: String
	if slot == 0:
		if last:
			label = "m9_iron_shoot_last" if ads else "m9_shoot_last"
		elif ads:
			label = ["m9_iron_shoot","m9_iron_shoot2","m9_iron_shoot3"][shots%3]
		else:
			label = "m9_shoot%d" % (1+shots%3)
	elif last:
		label = "toz_ironshootlast" if ads else "toz_firelast"
	elif relay_reload_timing:
		label = "toz_ironshoot" if ads else "toz_fire1"
	elif ads:
		label = ["toz_ironshoot","toz_ironshoot2","toz_ironshoot3"][shots%3]
	else:
		label = "toz_fire%d" % (1+shots%3)
	previous_phase = weapons[slot].phase
	_clip(label,true)

func _mechanic(event: StringName) -> void:
	super._mechanic(event)
	if event==&"feed" and slot==1 and weapons[1].phase==State.Phase.SHELL_FIRST:
		sound.play(&"feed",-18.)
	if event == &"dry":
		var ads := _weapon_ads() > .8
		_clip(("m9_iron_shoot_empty" if ads else "m9_shoot_empty") if slot == 0 else
				("toz_irondryfire" if ads else "toz_fire_empty"),true)
		previous_phase = State.Phase.READY

func _present_weapon() -> void:
	if not model.is_visible_in_tree():
		return
	var state := weapons[slot]
	var empty := not state.chambered and (state.loaded == 0 or relay_reload_timing)
	var suffix := "_empty" if slot == 0 and empty else ""
	var ads := _weapon_ads() > .48
	if clip_slot != slot or (holstering and next_slot == -1):
		clip_slot = slot
		_clip(("m9_draw"+suffix) if slot == 0 else "toz_draw",true)
	elif next_slot != -1 and not holstering:
		_clip(("m9_holster"+suffix) if slot == 0 else "toz_holster",true,HOLSTER_TIME)
	elif next_slot == -1:
		if slot == 0 and (state.phase == State.Phase.REMOVE and previous_phase != state.phase
				or state.phase == State.Phase.INSERT and previous_phase not in [State.Phase.REMOVE,State.Phase.INSERT]):
			_clip("m9_reload"+suffix,true)
			if state.phase == State.Phase.INSERT:
				source_model.animators[0].seek(pistol.remove_time,true)
				clip_hold -= pistol.remove_time
		elif slot==0 and relay_reload_timing and state.phase==State.Phase.RACK \
				and previous_phase not in [State.Phase.INSERT,State.Phase.RACK]:
			_clip(&"m9_reload_empty",true)
			source_model.animators[0].seek(2.56,true)
			clip_hold=pistol.rack_time
		elif state.phase == State.Phase.SHELL_START and previous_phase != state.phase:
			_clip("toz_reload_start",true)
		elif state.phase in [State.Phase.SHELL,State.Phase.SHELL_FIRST] and state.shell_sequence!=shown_shell_sequence:
			shown_shell_sequence=state.shell_sequence
			_clip("toz_reload_insert_pull" if state.phase==State.Phase.SHELL_FIRST else "toz_reload_insert",true)
		elif state.phase == State.Phase.SHELL_END and previous_phase != state.phase:
			_clip("toz_reload_end",true)
		elif slot==1 and relay_reload_timing and state.phase==State.Phase.RACK and previous_phase!=state.phase:
			_clip(&"toz_ready",true,shotgun.rack_time)
		elif previous_phase in [State.Phase.SHELL_START,State.Phase.SHELL,State.Phase.SHELL_FIRST] and state.phase == State.Phase.READY:
			_clip("toz_reload_end",true)
		elif not state.is_reloading():
			if previous_phase in [State.Phase.REMOVE,State.Phase.INSERT] and state.phase == State.Phase.READY:
				clip_hold = 0.0
			if ads != was_aiming and state.phase == State.Phase.READY:
				var transition := ("m9_iron_in" if ads else "m9_iron_out")+suffix if slot == 0 else ("toz_ironin" if ads else "toz_ironout")
				_clip(transition,true,.30 if ads else .27)
			elif clip_hold <= 0.0:
				var label: String
				if slot == 0:
					label = ("m9_crawl" if _weapon_prone() else "m9_down" if running else "m9_iron_idle" if ads else "m9_idle")+suffix
				else:
					label = "toz_crawl" if _weapon_prone() else "toz_down" if running else "toz_ironidle" if ads else "toz_idle"
				if source_model.animators[slot].current_animation != label:
					_clip(label)
	holstering = next_slot != -1
	was_aiming = ads
	previous_phase = state.phase

func _update_clearance() -> void:
	var beyond := muzzle.global_position - muzzle.global_basis.z*.08
	wall_blocked = not _ray(head.global_position,beyond,1).is_empty()

func _update_pose() -> void:
	super._update_pose()
	_place_viewmodel()

func _place_viewmodel() -> void:
	var stride := minf(sway_move.y/walk_speed,1.4) * (1.-.68*aiming)
	var sway := Vector3(sin(step_phase)*.005, sin(step_phase*2.)*.003, 0.)*stride
	var rot := Vector3(hand_offset.y+recoil.y+lag.y+wall_lift*.78,
		hand_offset.x+recoil.x+lag.x, -0.052 * (1.0-aiming))
	# Hands hang from the shoulders. Only the raised sights meet the moving optical axis.
	var hand_anchor := Vector3(0.025, -0.205, 0.015).lerp(camera.position, aiming)
	source_model.place(hand_anchor,rot,aiming,sway+Vector3.BACK*pushback)
