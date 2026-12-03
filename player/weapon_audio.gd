extends Node

signal report_played(weapon:StringName, at:Vector3)

const CLIPS := {
	&"pistol": preload("res://audio/pistol.wav"),
	&"shotgun": preload("res://audio/shotgun.wav"),
	&"dry": preload("res://audio/dry.wav"),
	&"eject": preload("res://audio/eject.wav"),
	&"feed": preload("res://audio/feed.wav"),
	&"pump": preload("res://audio/pump.wav"),
	&"rack": preload("res://audio/rack.wav"),
	&"remove": preload("res://audio/remove.wav"),
	&"insert": preload("res://audio/insert.wav"),
	&"shell": preload("res://audio/shell.wav"),
	&"pickup": preload("res://audio/pickup.wav"),
}
const SNOW := [
	preload("res://audio/step_snow0.wav"), preload("res://audio/step_snow1.wav"),
	preload("res://audio/step_snow2.wav"),
]
const ROAD := [
	preload("res://audio/step_road0.wav"), preload("res://audio/step_road1.wav"),
	preload("res://audio/step_road2.wav"),
]
const IMPACT := preload("res://audio/impact.wav")
const POWDER := preload("res://audio/impact_powder.wav")
const METAL := preload("res://audio/impact_ricochet.wav")
const FABRIC := preload("res://audio/impact_fabric.wav")
const CLATTER := preload("res://audio/case_clatter.wav")
const ShotFX := preload("res://player/shot_fx.gd")
const IMPACT_SURFACES := [IMPACT,POWDER,METAL,FABRIC]

var voices: Array[AudioStreamPlayer] = []
var impacts: Array[AudioStreamPlayer3D] = []
var next_voice := 0
var next_impact := 0
var step_index := 0
var last_impact := -1000

func _ready() -> void:
	for i in 9:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)
	for i in 8:
		var hit := AudioStreamPlayer3D.new()
		hit.stream = IMPACT
		hit.max_distance = 34.0
		hit.unit_size = 5.0
		hit.volume_db = -18.0
		add_child(hit)
		impacts.append(hit)

func play(key: StringName, volume: float = -12.0) -> void:
	if report_streams.has(key):
		var tip:=get_parent().get("muzzle") as Marker3D
		if is_instance_valid(tip):
			# The player's own transient stays at the listener. Reflections and
			# impacts have independent spatial voices.
			_play_clip(report_streams[key],volume,.022)
			report_played.emit(key,tip.global_position)
			return
	if local_clips.has(key):
		_play_clip(local_clips[key],volume,.025)
		return
	_play_clip(CLIPS[key], volume, 0.027 if key in [&"pistol", &"shotgun"] else 0.07)

var report_streams: Dictionary={}
var local_clips: Dictionary={}
var impact_overrides: Dictionary={}

func step(on_road: bool, volume: float) -> void:
	var bank := ROAD if on_road else SNOW
	step_index = (step_index + randi_range(1,2)) % bank.size()
	_play_clip(bank[step_index], volume, 0.09)

func impact(at: Vector3, surface: int = ShotFX.Surface.MASONRY) -> void:
	var now := Time.get_ticks_msec()
	if now - last_impact < 56:
		return
	last_impact = now
	var fallback:AudioStream=IMPACT_SURFACES[surface] if surface>=0 and surface<IMPACT_SURFACES.size() else IMPACT
	var clip:AudioStream=impact_overrides.get(surface,fallback)
	_mixed_hit(at,clip,-16.0 if surface==ShotFX.Surface.METAL else -19.0)

func case_contact(at: Vector3, surface: int) -> void:
	var ring:AudioStream=impact_overrides.get(ShotFX.Surface.METAL,CLATTER) if surface==ShotFX.Surface.METAL else CLATTER
	_mixed_hit(at, POWDER if surface == ShotFX.Surface.SNOW else ring,
		-30.0 if surface == ShotFX.Surface.SNOW else -23.0)

func _mixed_hit(at: Vector3, stream: AudioStream, volume: float) -> void:
	var hit := impacts[next_impact]
	next_impact = (next_impact+1)%impacts.size()
	hit.global_position = at
	hit.stream = stream
	hit.volume_db = volume
	hit.pitch_scale = randf_range(.90,1.12)
	hit.play()

func _play_clip(clip: AudioStream, volume: float, pitch_range: float) -> void:
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = clip
	voice.volume_db = volume
	voice.pitch_scale = randf_range(1.0-pitch_range,1.0+pitch_range)
	voice.play()
