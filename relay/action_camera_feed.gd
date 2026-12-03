extends Node
## Overscan must be sampled by the lens before downsampling to the HUD resolution.
## This viewport replaces the window's 3D draw. Its camera follows the current
## physical gameplay camera, which remains in place for input, physics and aiming.

const RelayPlayer := preload("res://relay/relay_player.gd")

var raw := SubViewport.new()
var optical_center := Camera3D.new()
var window_view:Viewport
var lens:ShaderMaterial
var walker:RelayPlayer
var strength:=1.
var saved_disable_3d:=false
var compatibility:=false
var seat_walk_fraction := 0.0
var last_squared := Vector2.ZERO
var last_raw_scale := -1.0
var last_action_smear := Vector2.ZERO

func configure(view:Viewport, material:ShaderMaterial, player:RelayPlayer) -> void:
	lens=material
	walker=player
	if DisplayServer.get_name()=="headless":
		raw.free()
		optical_center.free()
		return
	window_view=view
	compatibility=RenderingServer.get_current_rendering_method()!="forward_plus"
	saved_disable_3d=view.disable_3d
	raw.name="RawSensor"
	raw.world_3d=view.world_3d
	raw.gui_disable_input=true
	raw.audio_listener_enable_3d=false
	raw.render_target_update_mode=SubViewport.UPDATE_DISABLED
	for key:StringName in [&"use_taa",&"screen_space_aa",&"msaa_3d",&"use_debanding",
			&"positional_shadow_atlas_size",&"anisotropic_filtering_level",&"use_hdr_2d"]:
		raw.set(key,view.get(key))
	optical_center.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	raw.add_child(optical_center)
	add_child(raw)
	optical_center.make_current()
	lens.set_shader_parameter(&"raw_scene",raw.get_texture())
	view.size_changed.connect(_resize)
	RenderingServer.frame_pre_draw.connect(_track_camera)
	set_strength(strength)

func set_strength(value:float) -> void:
	strength=clampf(value,0.,1.)
	if not is_instance_valid(window_view):
		return
	var active:=strength>.001 && not saved_disable_3d
	lens.set_shader_parameter(&"use_raw_scene",active)
	if not active:
		lens.set_shader_parameter(&"raw_xy_scale",1.)
		last_raw_scale=-1.
	window_view.disable_3d=saved_disable_3d or active
	raw.render_target_update_mode=SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	_resize()

func _resize() -> void:
	if not is_instance_valid(window_view):
		return
	var screen:=Vector2i(window_view.get_visible_rect().size)
	if screen.x<2 or screen.y<2:
		return
	var cap:=1920. if compatibility else 2880.
	var oversample:=maxf(1.,minf(1.35 if compatibility else 1.65,cap/maxi(screen.x,screen.y)))
	var size:=Vector2i(Vector2(screen)*lerpf(1.,oversample,strength))
	if raw.size!=size:
		raw.size=size
	raw.scaling_3d_mode=window_view.scaling_3d_mode
	raw.scaling_3d_scale=window_view.scaling_3d_scale

func _track_camera() -> void:
	if not is_instance_valid(window_view):
		return
	var physical:=window_view.get_camera_3d()
	_track_action(physical)
	if strength<=.001:
		return
	if not is_instance_valid(physical):
		return
	var size:=window_view.get_visible_rect().size
	if size.x<2. or size.y<2.:
		return
	var aspect:=size.aspect()
	var camera_tangent:=tan(deg_to_rad(physical.fov)*.5)
	var horizontal_tangent:=camera_tangent*aspect if physical.keep_aspect==Camera3D.KEEP_HEIGHT else camera_tangent
	var quarter_angle:=tan(.5*atan(horizontal_tangent))
	var squared:=Vector2(1.,1./(aspect*aspect))*quarter_angle*quarter_angle
	# Keep every ray in front of the sensor, including portrait and ultrawide corners.
	squared*=minf(1.,.80/(squared.x+squared.y))
	# The diagonal is the largest magnification anywhere on the rectangle.
	# Extra guard pixels also cover the chromatic shift and interpolation kernel.
	var guard:=1.+12./minf(size.x,size.y)
	var overscan:=lerpf(1.,(1.-squared.x)/(1.-squared.x-squared.y),strength)*guard
	var raw_scale:=1./overscan
	if not squared.is_equal_approx(last_squared):
		lens.set_shader_parameter(&"stereo_squared",squared)
		last_squared=squared
	if not is_equal_approx(last_raw_scale,raw_scale):
		lens.set_shader_parameter(&"raw_xy_scale",raw_scale)
		last_raw_scale=raw_scale
	optical_center.global_transform=physical.get_global_transform_interpolated()
	optical_center.keep_aspect=physical.keep_aspect
	optical_center.fov=rad_to_deg(2.*atan(camera_tangent*overscan))
	optical_center.near=physical.near
	optical_center.far=physical.far
	optical_center.cull_mask=physical.cull_mask
	optical_center.h_offset=physical.h_offset
	optical_center.v_offset=physical.v_offset
	optical_center.attributes=physical.attributes
	optical_center.environment=physical.environment

func _track_action(physical:Camera3D) -> void:
	var smear:=Vector2.ZERO
	if is_instance_valid(walker) and physical==walker.camera and not get_tree().paused:
		var recoil:=1.-smoothstep(.017,.168,walker.shot_motion_time)
		var pulse:=clampf(walker.shot_motion_strength*10.,.0,1.)*recoil
		smear=Vector2(walker.carry,pulse)*strength
	if not smear.is_equal_approx(last_action_smear):
		lens.set_shader_parameter(&"action_smear",smear)
		last_action_smear=smear

func _exit_tree() -> void:
	if is_instance_valid(window_view):
		window_view.disable_3d=saved_disable_3d
		lens.set_shader_parameter(&"use_raw_scene",false)
		lens.set_shader_parameter(&"raw_scene",null)
		lens.set_shader_parameter(&"action_smear",Vector2.ZERO)
