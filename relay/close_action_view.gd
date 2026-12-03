extends Node3D

const Hand := preload("res://player/viewmodel_hand.gd")
const Gloves := preload("res://relay/pump_view.tscn")
var grip: Hand

func fit() -> void:
	var pump:=Gloves.instantiate() as Node3D
	# Reuse the authored right glove and matching sleeve as one forearm.
	var hand:=pump.get_node("GripHand").duplicate() as Node3D
	add_child(hand)
	var wrist:=hand.position
	hand.position=Vector3.ZERO
	for node:Node in pump.get_children():
		var label:=String(node.name)
		if node is MeshInstance3D and (label.begins_with("Parka sleeve")
				or label.begins_with("Rib-knit storm cuff") or label.begins_with("Sleeve seam tape")):
			var cloth:=node.duplicate() as MeshInstance3D
			add_child(cloth)
			cloth.position-=wrist
	grip=Hand.new(hand,false)
	grip.pose(PackedFloat32Array([.78,1.31,1.25,1.18,1.12]),1.)
	pump.free()
	for mesh:MeshInstance3D in find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func display(phase:float) -> void:
	visible=phase>=0.
	if not visible:
		return
	var prepare:=smoothstep(0.,.26,phase)
	var punch:=smoothstep(.26,.46,phase)*(1.-smoothstep(.46,.79,phase))
	var lower:=smoothstep(.76,1.,phase)
	position=Vector3(.20,-.44,-.13).lerp(Vector3(.19,-.20,-.30),prepare)
	position+=Vector3(-.14,.051,-.32)*punch+Vector3(.06,-.22,.11)*lower
	rotation=Vector3(-.48+.38*punch,-.08-.23*punch,-.46-.18*punch)
