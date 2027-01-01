class_name MoveableObject
extends CharacterBody3D

@export var movement_penalty := 1.0

func follow_player_velocity(player_velocity: Vector3) -> void:
	pass

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	move_and_slide()
