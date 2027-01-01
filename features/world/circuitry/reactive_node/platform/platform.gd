extends ReactiveNode
class_name Platform

@export var move_height: float = 1.0
@export var powered_speed: float = 2.0
@export var gravity: float = 9.8
@export var fall_speed: float = 3.0

@onready var detection_area: Area3D = $Area3D

var start_pos: Vector3
var _bodies: Array[CharacterBody3D] = []

var vertical_velocity: float = 0.0
var _is_powered: bool = false
var _pulse_pending := false

func _ready() -> void:
	start_pos = position

	detection_area.body_entered.connect(_on_body_entered)
	detection_area.body_exited.connect(_on_body_exited)

	state_changed.connect(_on_state_changed)

	super._ready()

func _physics_process(delta: float) -> void:
	var max_height := start_pos.y + move_height
	var min_height := start_pos.y

	if _is_powered:
		vertical_velocity = powered_speed
	else:
		var highest_body: CharacterBody3D = null

		for body in _bodies:
			if !is_instance_valid(body):
				continue

			if highest_body == null or body.global_position.y > highest_body.global_position.y:
				highest_body = body

		if highest_body:
			var body_velocity := highest_body.get_real_velocity().y
			vertical_velocity = maxf(body_velocity, 0.0)
		else:
			vertical_velocity = maxf(
				vertical_velocity - gravity * delta,
				-fall_speed
			)

	var new_height := position.y + vertical_velocity * delta

	new_height = clampf(new_height, min_height, max_height)

	if new_height >= max_height or new_height <= min_height:
		vertical_velocity = 0.0

	position.y = new_height

func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		_bodies.append(body)

func _on_body_exited(body: Node3D) -> void:
	_bodies.erase(body)

	if _bodies.is_empty() and !_is_powered:
		vertical_velocity = 0.0

func process_inputs() -> void:
	set_state(_inputs_satisfied())

func _on_state_changed(value: bool) -> void:
	_is_powered = value

func _on_activation_received() -> void:
	if is_on:
		activate()
		return

	_is_powered = true
	_pulse_pending = true
