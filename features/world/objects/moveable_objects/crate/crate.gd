extends MoveableObject

func follow_player_velocity(player_velocity: Vector3) -> void:
	if abs(player_velocity.x) > abs(player_velocity.z):
		velocity.x = player_velocity.x
		velocity.z = 0.0
	else:
		velocity.x = 0.0
		velocity.z = player_velocity.z
