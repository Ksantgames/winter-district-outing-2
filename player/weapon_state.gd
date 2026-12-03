extends RefCounted

const Profile = preload("res://player/weapon_profile.gd")
enum Phase { READY, EJECT, FEED, REMOVE, INSERT, SHELL, RACK, SHELL_START, SHELL_END, SHELL_FIRST }

signal mechanical_event(event: StringName)

var profile: Profile
var loaded: int
var reserve: int
var chambered := true
var magazine_present := true
var phase := Phase.READY
var remaining := 0.0
var duration := 0.0
var shell_start_time := 0.0
var shell_end_time := 0.0
var shell_first_time := 0.0
var shell_contact_at := 0.0
var shell_first_feed_at := 0.0
var shell_sequence := 0
var combined_capacity := 0
var magazine_seat_tail := 0.0
var shell_seat_tail := 0.0
var insert_committed := false

func _init(config: Profile) -> void:
	profile = config
	loaded = clampi(config.starting_loaded, 0, config.capacity)
	reserve = maxi(config.starting_reserve, 0)

func _begin(stage: Phase, seconds: float) -> void:
	phase = stage
	duration = maxf(seconds, 0.001)
	remaining = duration
	insert_committed = false

func container_capacity() -> int:
	if combined_capacity > 0:
		return combined_capacity - int(chambered)
	return profile.capacity

func is_reloading() -> bool:
	return phase in [Phase.REMOVE, Phase.INSERT, Phase.SHELL, Phase.RACK, Phase.SHELL_START, Phase.SHELL_END, Phase.SHELL_FIRST]

func cancel_reload() -> void:
	if is_reloading():
		_begin(Phase.READY, 0.0)

func trigger() -> bool:
	cancel_reload()
	if phase != Phase.READY:
		return false
	if not chambered:
		mechanical_event.emit(&"dry")
		if loaded > 0:
			_begin(Phase.RACK, profile.rack_time)
		return false
	chambered = false
	_begin(Phase.EJECT, profile.eject_time)
	return true

func reload_weapon() -> void:
	if is_reloading():
		cancel_reload()
		return
	if phase != Phase.READY:
		return
	if loaded >= container_capacity() or reserve == 0:
		if not chambered and loaded > 0:
			_begin(Phase.RACK, profile.rack_time)
		return
	if profile.mechanism == 1:
		if shell_start_time > 0.0:
			_begin(Phase.SHELL_START, shell_start_time)
		else:
			_start_shell()
	elif magazine_present:
		_begin(Phase.REMOVE, profile.remove_time)
	else:
		_begin(Phase.INSERT, profile.insert_time)

func _start_shell() -> void:
	shell_sequence+=1
	if shell_first_time>0. and not chambered and loaded==0:
		_begin(Phase.SHELL_FIRST,shell_first_time)
	else:
		_begin(Phase.SHELL,profile.insert_time)

func _chamber_one() -> void:
	if loaded > 0 and not chambered:
		loaded -= 1
		chambered = true
		mechanical_event.emit(&"feed")

func _feed() -> void:
	_chamber_one()
	_begin(Phase.READY, 0.0)

func tick(delta: float) -> void:
	while phase != Phase.READY and delta > 0.0:
		var elapsed:=minf(delta,remaining)
		remaining-=elapsed
		delta-=elapsed
		# Commit ammunition at the contact keyframe. The hand may still be
		# withdrawing when an input interrupts the animation.
		if not insert_committed:
			if phase == Phase.INSERT and remaining <= magazine_seat_tail:
				insert_committed=true
				loaded = mini(container_capacity(), reserve)
				reserve -= loaded
				magazine_present = true
				mechanical_event.emit(&"insert")
			elif phase in [Phase.SHELL,Phase.SHELL_FIRST]:
				var contact:=shell_contact_at if shell_contact_at>0. else duration-shell_seat_tail
				if duration-remaining>=contact:
					insert_committed=true
					loaded += 1
					reserve -= 1
					mechanical_event.emit(&"shell")
		if phase==Phase.SHELL_FIRST and insert_committed and not chambered and duration-remaining>=shell_first_feed_at:
			_chamber_one()
		if remaining>0.:
			return
		match phase:
			Phase.EJECT:
				mechanical_event.emit(&"eject")
				_begin(Phase.FEED, profile.feed_time)
			Phase.FEED, Phase.RACK:
				_feed()
			Phase.REMOVE:
				reserve += loaded
				loaded = 0
				magazine_present = false
				mechanical_event.emit(&"remove")
				_begin(Phase.INSERT, profile.insert_time)
			Phase.INSERT:
				if chambered:
					_begin(Phase.READY, 0.0)
				else:
					_begin(Phase.RACK, profile.rack_time)
			Phase.SHELL_START:
				_start_shell()
			Phase.SHELL, Phase.SHELL_FIRST:
				if loaded < container_capacity() and reserve > 0:
					_start_shell()
				elif shell_end_time > 0.0:
					_begin(Phase.SHELL_END, shell_end_time)
				elif not chambered:
					_begin(Phase.RACK, profile.rack_time)
				else:
					_begin(Phase.READY, 0.0)
			Phase.SHELL_END:
				if not chambered:
					_begin(Phase.RACK, profile.rack_time)
				else:
					_begin(Phase.READY, 0.0)

func action_name() -> String:
	match phase:
		Phase.EJECT, Phase.FEED:
			return "ЦИКЛ ЦЕВЬЯ" if profile.mechanism == 1 else ""
		Phase.REMOVE:
			return "СМЕНА МАГАЗИНА"
		Phase.INSERT:
			return "УСТАНОВКА МАГАЗИНА"
		Phase.SHELL_START, Phase.SHELL, Phase.SHELL_END, Phase.SHELL_FIRST:
			return "ДОЗАРЯДКА"
		Phase.RACK:
			return "ДОСЫЛАНИЕ"
	if not chambered:
		return "ПАТРОННИК ПУСТ"
	return ""
