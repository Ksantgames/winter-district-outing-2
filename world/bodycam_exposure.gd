extends RefCounted

## A bounded exposure range keeps an unlit street dark when a bright shop leaves the frame.
static func configure(world: WorldEnvironment, viewport: Viewport, night_route := false) -> void:
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	var attributes := CameraAttributesPractical.new()
	attributes.auto_exposure_enabled = forward
	attributes.auto_exposure_min_sensitivity = 22.0 if night_route else 120.0
	attributes.auto_exposure_max_sensitivity = 470.0
	attributes.auto_exposure_scale = .081 if night_route else .29
	attributes.auto_exposure_speed = 1.15 if night_route else 2.25
	attributes.dof_blur_far_enabled = false
	attributes.dof_blur_near_enabled = false
	world.camera_attributes = attributes
	viewport.scaling_3d_scale = 1.0
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	viewport.use_taa = false
	viewport.msaa_3d = Viewport.MSAA_4X if forward else Viewport.MSAA_2X
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.use_debanding = forward
	if forward and world.environment:
		world.environment.volumetric_fog_temporal_reprojection_enabled = false
