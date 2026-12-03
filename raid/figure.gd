extends Node3D
## Shared drivers for locomotion, hit reactions, the skinned model and ragdoll.

const WALKER: PackedScene = preload("res://raid/art/walker.glb")
const WARDEN: PackedScene = preload("res://raid/art/warden.glb")
const ZombieSkin := preload("res://raid/zombie_skin.gd")
const BODY_LEAN := Vector4(.17,.29,.12,.49)
const STEP_BOB := Vector4(.024,.045,.018,.035)
const STEP_STRIDE := Vector4(.40,.62,.31,.46)
enum HitZone { HEAD, TORSO, ARM, LEG }

var torso: Node3D
var head: Node3D
var arm: Array[Node3D] = []
var forearm: Array[Node3D] = []
var thigh: Array[Node3D] = []
var calf: Array[Node3D] = []
var foot: Array[Node3D] = []
var head_tilt := 0.0
var kind := 0
var boss_style := false
var pack_style := false
var render_skin := true

func build(variant: int, boss: bool, pack := false, appearance := 0) -> void:
	kind = variant
	boss_style = boss
	pack_style = pack
	var model := (WARDEN if boss else WALKER).instantiate() as Node3D
	add_child(model)
	var prefix := "Warden_" if boss else "Walker_"
	torso = model.find_child(prefix + "Spine", true, false)
	head = model.find_child(prefix + "Head", true, false)
	for side: String in ["L", "R"]:
		arm.append(model.find_child(prefix + "Upper" + side, true, false))
		forearm.append(model.find_child(prefix + "Fore" + side, true, false))
		thigh.append(model.find_child(prefix + "Thigh" + side, true, false))
		calf.append(model.find_child(prefix + "Calf" + side, true, false))
		foot.append(model.find_child(prefix + "Foot" + side, true, false))
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		mesh.free()
	if render_skin:
		var skin := ZombieSkin.new()
		skin.name = "CharacterSkin"
		add_child(skin)
		var drivers := joints()
		drivers.append_array(foot)
		skin.bind(drivers, appearance if pack else variant, boss, pack)
	head_tilt = -0.12 if boss else [-0.11, 0.16, -0.04][variant % 3]
	pose(0.0, 0.13, 0.0, 0.0)

func joints() -> Array[Node3D]:
	return [torso, head, arm[0], forearm[0], thigh[0], calf[0],
		arm[1], forearm[1], thigh[1], calf[1]]

func kneel_for_rise() -> void:
	pose(0.0,.1,0.0,0.0)
	torso.position.y -= .33
	torso.rotation.x = .64
	arm[0].rotation.x = -.82
	arm[1].rotation.x = -.49
	forearm[0].rotation.x = -.36
	forearm[1].rotation.x = -.52
	for side in 2:
		thigh[side].position.y -= .32
		thigh[side].rotation.x = -1.10 if side == 0 else -.61
		calf[side].rotation.x = 1.40 if side == 0 else 1.02

func pose(phase: float, effort: float, windup: float, thrust: float, stagger := 0.0,
		zone := HitZone.TORSO, impact := 0.0, hit_side := 1.0, limp := 0.0) -> void:
	var step := sin(phase)
	var base_lean := .38 if pack_style else BODY_LEAN[kind%4]
	var lift := STEP_BOB[kind%4]
	var stride := STEP_STRIDE[kind%4]
	var loaded := smoothstep(0.0,.88,windup)
	var guard := loaded if boss_style and kind == 2 else 0.0
	var charging := loaded if boss_style and kind == 0 else 0.0
	var pounce := loaded if pack_style or kind == 3 or (boss_style and kind == 1) else 0.0
	var hips := 0.86 + lift*absf(cos(phase))*effort - 0.04*loaded
	torso.rotation = Vector3(base_lean + .09*effort - .26*loaded + .35*thrust + .37*pounce - .21*stagger,
			(.054+.19*charging)*step*effort + charging*.28, -0.045 + 0.045*cos(phase)*effort + stagger*.15)
	torso.position.y = hips-.061*pounce+.036*guard
	head.rotation = Vector3(0.09 + .035*sin(phase*.58) - .25*loaded + stagger*.35,
			-.05*step*effort - charging*.18, head_tilt-stagger*.10)
	if zone == HitZone.HEAD:
		head.rotate_x(-.41*impact)
		head.rotate_z(hit_side*.24*impact)
		torso.rotate_x(-.14*impact)
	elif zone == HitZone.TORSO:
		torso.rotate_x(-.27*impact)
		torso.rotate_y(hit_side*.17*impact)
	elif zone == HitZone.LEG:
		torso.position.y -= .081*impact
		torso.rotate_x(.30*impact+.07*limp)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var swing := side * step * effort
		thigh[i].rotation.x = stride*swing - .07 - pounce*.22
		calf[i].rotation.x = .08 + .35*maxf(0.0,-swing) + pounce*.32
		foot[i].rotation.x = -0.06 - 0.16 * maxf(0.0, swing)
		arm[i].rotation = Vector3(-.25 + side*.17 - .30*swing - .68*loaded - .83*thrust
				-.54*guard - charging*(.37+.25*side) + pounce*.38 + stagger*.34,
				side*(.045-.36*guard), side*(.085+.23*charging+.09*stagger))
		forearm[i].rotation.x = -.27 + side*.12 + .09*swing - .19*loaded + .16*thrust -.33*guard
		if side == hit_side and zone == HitZone.ARM:
			arm[i].rotate_z(side*.39*impact)
			forearm[i].rotate_x(-.42*impact)
		elif side == hit_side and (zone == HitZone.LEG or limp > .0):
			thigh[i].rotate_x(-.36*impact-.21*limp)
			calf[i].rotate_x(.54*impact+.21*limp)

