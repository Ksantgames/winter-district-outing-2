extends Resource

@export var display_name := "Пистолет"
@export_enum("Пистолет", "Помповый дробовик") var mechanism: int = 0
@export_group("Модель от первого лица")
## Корень Node3D. Целик лежит у начала координат, мушка на одной линии по -Z.
## Дочерний Muzzle (Marker3D) задаёт положение дула и ось выстрела по -Z.
## Допустимы дочерние MovingPart, Magazine, SupportHand и Muzzle/Flash (Node3D).
## GripHand и SupportHand могут содержать Skeleton3D. Суставы Thumb_1 … Pinky_3.
## SupportSleeve может следовать за запястьем отдельно от поворота кисти.
## Их исходные трансформы сохраняются как положение покоя.
@export var hip_position := Vector3(0.15, -0.12, -0.33)
@export var sight_position := Vector3(0.0, 0.0, -0.36)
@export_group("Боезапас")
@export_range(1, 30, 1) var capacity := 9
@export var starting_reserve := 32
@export var starting_loaded := 8
@export_group("Выстрел")
@export var damage := 31.0
@export_range(1, 16, 1) var pellets := 1
@export var spread_degrees := 0.0
@export var recoil_up_degrees := 4.6
@export var recoil_side_degrees := 0.85
@export var recoil_return := 3.4
@export var ads_speed := 9.0
@export_group("Время действий, с")
@export var eject_time := 0.055
@export var feed_time := 0.115
@export var remove_time := 0.38
@export var insert_time := 0.64
@export var rack_time := 0.34
