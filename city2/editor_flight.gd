extends Camera3D

const Player := preload("res://player/player.gd")
const ActionFeed := preload("res://relay/action_camera_feed.gd")
const WeaponModel := preload("res://player/weapon_model.gd")
const FLIGHT_SPEED := 30.0
const BOOST_SPEED := 100.0
const PITCH_LIMIT := deg_to_rad(89.0)

var player: Player
var hud: CanvasLayer
var optics: CanvasLayer
var feed: ActionFeed
var gameplay_camera: Camera3D
var lens_strength: float
var hud_was_visible: bool
var optics_was_visible: bool
var mouse_mode: Input.MouseMode
var active := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = 75.0
	near = 0.06
	far = 2500.0
	cull_mask &= ~WeaponModel.VIEWMODEL_LAYER
	set_process(false)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_9, KEY_KP_9]:
			if active:
				get_viewport().set_input_as_handled()
				_stop_flying()
			elif not get_tree().paused:
				_start_flying()
			return
	if not active:
		return
	if event is InputEventMouseMotion:
		var turn: Vector2 = event.screen_relative * player.look_sensitivity
		rotation.y = wrapf(rotation.y - turn.x, -PI, PI)
		rotation.x = clampf(rotation.x - turn.y, -PITCH_LIMIT, PITCH_LIMIT)
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var rise := Input.get_axis("crouch", "jump")
	var direction := global_basis * Vector3(move.x, 0.0, move.y) + Vector3.UP * rise
	var speed := BOOST_SPEED if Input.is_action_pressed("sprint") else FLIGHT_SPEED
	global_position += direction.limit_length() * speed * delta

func _start_flying() -> void:
	gameplay_camera = get_viewport().get_camera_3d()
	if not is_instance_valid(gameplay_camera) or gameplay_camera == self:
		return
	get_viewport().set_input_as_handled()
	global_transform = gameplay_camera.global_transform
	rotation.z = 0.0
	rotation.x = clampf(rotation.x, -PITCH_LIMIT, PITCH_LIMIT)
	lens_strength = feed.strength
	hud_was_visible = hud.visible
	optics_was_visible = optics.visible
	mouse_mode = Input.mouse_mode
	active = true
	get_tree().paused = true
	feed.set_strength(0.0)
	optics.hide()
	hud.hide()
	make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_process(true)

func _stop_flying() -> void:
	active = false
	set_process(false)
	if is_instance_valid(gameplay_camera) and gameplay_camera.is_inside_tree():
		gameplay_camera.make_current()
	if is_instance_valid(feed):
		feed.set_strength(lens_strength)
	if is_instance_valid(optics):
		optics.visible = optics_was_visible
	if is_instance_valid(hud):
		hud.visible = hud_was_visible
	Input.mouse_mode = mouse_mode
	get_tree().paused = false

func _exit_tree() -> void:
	if active:
		_stop_flying()
