extends Node3D

const IDLE := preload("res://audio/engine_idle.wav")
const LOAD := preload("res://audio/engine_load.wav")
const CRANK := preload("res://audio/engine_start.wav")
const ROLL := preload("res://audio/tire_roll.wav")
const SLIP := preload("res://audio/tire_slip.wav")

var _idle: AudioStreamPlayer3D
var _load: AudioStreamPlayer3D
var _high_rpm: AudioStreamPlayer3D
var _crank: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _slip: AudioStreamPlayer3D
var _knob: AudioStreamPlayer3D

func _ready() -> void:
	_idle = _channel(IDLE, Vector3(0, .18, -1.3), true)
	_load = _channel(LOAD, Vector3(0, .16, -1.25), true)
	_high_rpm = _channel(_engine_harmonics(), Vector3(.40, .17, 1.18), true)
	_crank = _channel(CRANK, Vector3(0, .25, -1.25), false)
	_roll = _channel(ROLL, Vector3(0, -.12, .14), true)
	_slip = _channel(SLIP, Vector3(0, -.18, .98), true)
	_knob = _channel(_detent(),Vector3(-.12,.19,-.30),false)
	_knob.volume_db = -23.0
	_crank.volume_db = -19.0

func _channel(stream: AudioStreamWAV, at: Vector3, loop: bool) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	if loop:
		var clip := stream.duplicate() as AudioStreamWAV
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_end = roundi(clip.get_length()*clip.mix_rate)
		voice.stream = clip
	else:
		voice.stream = stream
	voice.position = at
	voice.max_distance = 48.0
	voice.unit_size = 6.0
	voice.max_db = 0.0
	voice.volume_db = -54.0 if loop else -13.0
	add_child(voice)
	return voice

func start_engine() -> void:
	_crank.play()
	for voice in [_idle, _load, _high_rpm, _roll, _slip]:
		if not voice.playing:
			voice.play()

func gear_change() -> void:
	_knob.play()

func update_mix(delta: float, active: bool, rpm: float, throttle: float, speed: float,
		slip: float, on_snow: bool, limiter: bool, shifting: bool, redline: float,
		cabin: bool, warning: float, pulse: float) -> void:
	var blend := 1.0-exp(-delta*12.0)
	var rev := clampf((rpm-840.0)/maxf(redline-840.0,1.0),0.0,1.0)
	var power := clampf(throttle*.77+rev*.23,0.0,1.0)
	power = lerpf(power,maxf(power,.88),warning*.75)
	var cut := 4.2 if limiter else (8.0 if shifting else warning*pulse*1.9)
	var loaded_db := lerpf(-41.0,-6.7 if cabin else -11.0,power)-cut
	var warning_gain := maxf(.009,sqrt(warning)*(.44+.56*pulse)) if not shifting else .009
	if limiter:
		warning_gain = maxf(warning_gain,.88)
	var harmonic_db := (-16.0 if cabin else -28.0) + linear_to_db(warning_gain)
	_change(_idle, active, lerpf(-18.0,-25.0,rev), .91+1.73*rev, blend)
	_change(_load, active, loaded_db, .83+2.25*rev, .30 if limiter else maxf(blend,warning*.34))
	_change(_high_rpm,active,harmonic_db,clampf(rpm / 2850.0, .5, 2.2),maxf(blend,.42))
	_change(_roll, active, lerpf(-53.0,-26.0,smoothstep(1.0,21.0,speed)),
		(.84 if on_snow else 1.19)+minf(speed*.022,.50), blend)
	_change(_slip, active, lerpf(-54.0,-19.0,smoothstep(.8,5.2,slip)),
		.72 if on_snow else 1.17, blend)

func _change(voice: AudioStreamPlayer3D, active: bool, level: float, pitch: float, blend: float) -> void:
	if not voice.playing:
		return
	voice.volume_db = lerpf(voice.volume_db,level if active else -56.0,blend)
	voice.pitch_scale = lerpf(voice.pitch_scale,pitch,blend)
	if not active and voice.volume_db < -54.5:
		voice.stop()

func _detent() -> AudioStreamWAV:
	const RATE := 22050
	var samples := PackedByteArray()
	samples.resize(1800*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 62503
	var noise := 0.0
	for index in 1800:
		var t := float(index)/RATE
		var click := exp(-t*79.0) + .45*exp(-maxf(0.0,t-.029)*130.0)*smoothstep(.028,.031,t)
		noise = lerpf(noise,rng.randf_range(-1.0,1.0),.67)
		var sample := (sin(t*TAU*190.0)*.32 + sin(t*TAU*1100.0)*.14 + noise*.31) * click
		samples.encode_s16(index*2,clampi(roundi(sample*22000.0),-32768,32767))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = samples
	return clip

func _engine_harmonics() -> AudioStreamWAV:
	# A four-cylinder firing envelope at 2850 RPM, with a seamless wavetable loop.
	const RATE := 32000
	const FRAMES := 6400
	var samples := PackedByteArray()
	samples.resize(FRAMES * 2)
	for index in FRAMES:
		var phase := TAU * 95.0 * float(index) / RATE
		var pressure := .24*sin(phase) + .21*sin(phase*2.0-.35) + .15*sin(phase*3.0)
		pressure += .095*sin(phase*5.0+.2) + .075*sin(phase*7.0-.6)
		samples.encode_s16(index*2,roundi(pressure*32767.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = samples
	return clip
