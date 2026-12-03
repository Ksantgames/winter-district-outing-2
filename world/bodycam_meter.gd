extends Node

const SIZE := Vector2i(48, 30)
const INTERVAL := .10
const METER_SHADER := preload("res://world/bodycam_meter.gdshader")
const MID := .30
const LUMA := Vector3(.2126, .7152, .0722)
var measured_luma := MID
var measured_peak := 0.0
var action_sensor := false
var iso_gain := 1.0
var transition_ev := 0.0
var applied_ev := 0.0
var white_balance := Vector3.ONE
var measurements := 0
var _level_ev := 0.0
var _adapted_ev := 0.0
var _white_target := Vector3.ONE
var _iso_target := 1.0
var _capture_inverse := Vector3.ONE
var _seconds := INTERVAL
var _pending := false
var _readback_pending := false
var _async_read := false
var _ldr_renderer := false
var _includes_grade := false
var _transient_left := 0.0
var _reduction := SubViewport.new()
var _grade: ShaderMaterial

func configure(source: Viewport, grade: ShaderMaterial) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_grade = grade
	if DisplayServer.get_name() == "headless":
		_reduction.free()
		set_process(false)
		return
	_includes_grade = source is Window
	_ldr_renderer = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_async_read = RenderingServer.get_rendering_device() != null
	_reduction.name = "MeteringGrid"
	_reduction.size = SIZE
	_reduction.disable_3d = true
	_reduction.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_reduction.gui_disable_input = true
	add_child(_reduction)
	var patch := ColorRect.new()
	patch.size = Vector2(SIZE)
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var downsample := ShaderMaterial.new()
	downsample.shader = METER_SHADER
	downsample.set_shader_parameter(&"camera_image", source.get_texture())
	patch.material = downsample
	_reduction.add_child(patch)
	RenderingServer.frame_post_draw.connect(_read_measurement)

func _process(delta: float) -> void:
	_transient_left=maxf(0.,_transient_left-delta)
	if _transient_left>0.:
		return
	_seconds += delta
	if not _pending and not _readback_pending and _seconds >= INTERVAL:
		_pending = true
		_seconds = 0.0
		if _includes_grade:
			_capture_inverse = Vector3.ONE / (white_balance * pow(2.0, applied_ev / 2.2))
		_reduction.render_target_update_mode = SubViewport.UPDATE_ONCE
	if measurements == 0:
		return
	# A sensor entering light clips briefly; entering shade leaves a dark first frame.
	var difference := _level_ev - _adapted_ev
	var time_constant := .63 if difference > 0. else .95
	if action_sensor:
		time_constant=.44 if difference>0. else 1.13
	_adapted_ev = lerpf(_adapted_ev, _level_ev, 1.0 - exp(-delta / time_constant))
	transition_ev = clampf(difference * .64, -1.32, 1.18)
	var steady := clampf(-_adapted_ev * .22, -.66, .64)
	if _ldr_renderer:
		# OpenGL does not run the native HDR exposure pass.
		steady = clampf(-_adapted_ev * .55, -1.75, 1.65)
	if action_sensor:
		# A dark interior with one lamp keeps slightly more midtone detail than a
		# wide bright sky. Allow the aperture to settle before the gain catches up.
		steady+=clampf((.34-measured_luma)*1.35,0.,.28)*(1.-.62*smoothstep(.55,.95,measured_peak))
	applied_ev = clampf(steady + transition_ev, -2.35, 2.30) if _ldr_renderer else clampf(steady + transition_ev, -1.58, 1.46)
	var iso_time := .20 if _iso_target > iso_gain else 1.75
	iso_gain = lerpf(iso_gain, _iso_target, 1.-exp(-delta/iso_time))
	var white_time:=1.3
	if action_sensor:
		white_time=1.64 if _white_target.x>white_balance.x else 1.12
	white_balance = white_balance.lerp(_white_target, 1.0-exp(-delta/white_time))
	_grade.set_shader_parameter(&"meter_ev", applied_ev)
	var glare:=maxf(transition_ev,0.)
	if action_sensor:
		glare+=.18*smoothstep(.73,.98,measured_peak)
	_grade.set_shader_parameter(&"meter_glare",glare)
	_grade.set_shader_parameter(&"meter_iso", iso_gain)
	_grade.set_shader_parameter(&"meter_white", white_balance)

func hold_transient(seconds:float) -> void:
	_transient_left=maxf(_transient_left,seconds)
	_seconds=0.

func _read_measurement() -> void:
	if not _pending or not is_inside_tree():
		return
	_pending = false
	if get_tree().paused or _transient_left>0.:
		return
	if _async_read:
		_readback_pending = true
		RenderingServer.call_on_render_thread(_queue_gpu_read.bind(_reduction.get_texture().get_rid(), get_instance_id()))
	else:
		_measure(_reduction.get_texture().get_image(), false)

static func _queue_gpu_read(source: RID, owner_id: int) -> void:
	var rd := RenderingServer.get_rendering_device()
	var texture := RenderingServer.texture_get_rd_texture(source)
	if texture.is_valid() and rd.texture_is_valid(texture):
		var format := rd.texture_get_format(texture)
		var supported := format.format in [RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, RenderingDevice.DATA_FORMAT_R8G8B8A8_SRGB,
				RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM, RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB]
		if supported and format.usage_bits & RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT:
			var bgra := format.format in [RenderingDevice.DATA_FORMAT_B8G8R8A8_UNORM, RenderingDevice.DATA_FORMAT_B8G8R8A8_SRGB]
			if rd.texture_get_data_async(texture, 0, _gpu_data_ready.bind(owner_id, bgra)) == OK:
				return
	_gpu_data_ready(PackedByteArray(), owner_id, false)

static func _gpu_data_ready(data: PackedByteArray, owner_id: int, bgra: bool) -> void:
	_deliver.call_deferred(data, owner_id, bgra)

static func _deliver(data: PackedByteArray, owner_id: int, bgra: bool) -> void:
	var meter = instance_from_id(owner_id)
	if not is_instance_valid(meter) or not meter.is_inside_tree():
		return
	meter._readback_pending = false
	if meter.get_tree().paused or meter._transient_left>0.:
		return
	if data.size() != SIZE.x * SIZE.y * 4:
		# Compatibility drivers with an inaccessible swapchain still read only the reduction.
		meter._async_read = false
		return
	meter._measure(Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, data), bgra)

func _measure(image: Image, bgra: bool) -> void:
	if not image or image.is_empty() or image.get_size() != SIZE:
		return
	var log_sum := 0.0
	var peak := 0.0
	var peak_sum := 0.0
	var gray := Vector3.ZERO
	var gray_weight := 0.0
	for y in SIZE.y:
		for x in SIZE.x:
			var pixel := image.get_pixel(x, y)
			var rgb := (Vector3(pixel.b, pixel.g, pixel.r) if bgra else Vector3(pixel.r, pixel.g, pixel.b)) * _capture_inverse
			var value := clampf(rgb.dot(LUMA), .012, 1.0)
			log_sum += log(value)
			if x >= 18 and x < 30 and y >= 11 and y < 19:
				peak = maxf(peak, value)
				peak_sum += pow(value, 6)
			var weight := smoothstep(.10,.30,value) * (1.-smoothstep(.72,.93,value))
			weight *= 1.-smoothstep(.12,.48,maxf(rgb.x,maxf(rgb.y,rgb.z))-minf(rgb.x,minf(rgb.y,rgb.z)))
			gray += rgb * weight
			gray_weight += weight
	measured_luma = exp(log_sum / (SIZE.x*SIZE.y))
	measured_peak = peak
	_iso_target = clampf(pow(MID / maxf(.012,measured_luma), 1.15), .80, 3.65)
	var spot := pow(peak_sum / 96.0, 1./6.)
	var reading := lerpf(measured_luma, spot, .24)
	_level_ev = clampf(2.2 * log(maxf(.012, reading)/MID) / log(2.0), -4.8, 3.65)
	if measurements == 0:
		_adapted_ev = _level_ev
	if gray_weight > 1.:
		gray /= gray_weight
		var neutral := gray.dot(LUMA)
		_white_target = Vector3.ONE.lerp(Vector3.ONE*neutral / gray.max(Vector3.ONE*.025), .21 if action_sensor else .33)
		if action_sensor:
			_white_target*=Vector3(1.018,1.,.988)
		_white_target = _white_target.clamp(Vector3.ONE*.90, Vector3.ONE*1.10)
	measurements += 1
