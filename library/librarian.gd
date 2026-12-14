extends Node3D
## The librarian standing by the dungeon door. The character models have no
## animations and load in a T-pose, so this lowers the arms to the sides.

const RelaxArms := preload("res://Scripts/relax_arms.gd")

@export var arm_angle_degrees := 72.0


func _ready() -> void:
	RelaxArms.relax(self, arm_angle_degrees)
