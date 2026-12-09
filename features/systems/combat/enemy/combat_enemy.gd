@abstract
class_name CombatEnemy
extends Node3D

## Base for an enemy that DK fights. When DK is the active character, within
## `detection_range` tiles and in line of sight, the enemy starts combat: the
## wire puzzle pops up at set enemy's difficulty. Solving it defeats the enemy;
## walking out of sight ends the fight.
##
## Subclasses decide how the enemy fights (get_combat_mode() and the combat
## hooks below). Movement, puzzle difficulty and the model are inspector
## settings.
##
## Scene layout: the root holds this script, with a "Model" Node3D child for
## visuals. Set `model_scene` to swap the placeholder for a real model.

signal combat_started
signal combat_ended(won: bool)
signal defeated

## PASSIVE: never starts a fight on its own terms - it just stands its ground
##   when DK sees it, and doesn't move or attack during combat.
## AGGRESSIVE: keeps acting during combat (e.g. chasing, attacking on a timer).
enum CombatMode { PASSIVE, AGGRESSIVE }

## How the enemy moves around the grid outside of (and, if aggressive, during)
## combat.
enum MovementMode {
	## Stays on its starting tile.
	STATIONARY,
	## Steps to a random free neighbour, staying within wander_radius of home.
	WANDER,
	## Walks between patrol_points in order, looping.
	PATROL,
	## Walks toward DK whenever it can see them.
	CHASE,
}

const GROUP := &"combat_enemy"
const QUARTER_TURN := PI * 0.5

const DEFAULT_DIFFICULTY_SIZE := 5
const DEFAULT_DIFFICULTY_WAYPOINTS := 1

@export var grid_walkability: GridWalkability
@export var grid_position: Vector2i = Vector2i.ZERO

@export_group("Combat")
## Wire puzzle settings for fighting this enemy. Empty uses a 5x5 grid.
@export var puzzle_difficulty: CombatPuzzleDifficulty
## How many tiles away (Manhattan) the enemy can spot DK from.
@export_range(1, 20) var detection_range := 3
## If on, walls (non-walkable tiles) between the enemy and DK block sight.
@export var requires_line_of_sight := true

@export_group("Movement")
@export var movement_mode := MovementMode.STATIONARY
## Seconds between steps.
@export var move_interval := 1.5
## Seconds a single step takes.
@export var move_time := 0.4
@export var turn_time := 0.15
## WANDER: max tiles (Chebyshev) from the starting tile.
@export_range(0, 20) var wander_radius := 2
## PATROL: grid tiles to visit in order.
@export var patrol_points: Array[Vector2i] = []

@export_group("Visuals")
## Replaces the Model node's children with this scene at startup.
@export var model_scene: PackedScene

var is_engaged := false
var is_defeated := false

var _grid: Grid
var _puzzle: WirePuzzle
var _home_position := Vector2i.ZERO
var _patrol_index := 0
var _move_cooldown := 0.0
var _moving := false
var _rotating := false
var _default_difficulty: CombatPuzzleDifficulty

@onready var model_root: Node3D = get_node_or_null("Model")


func _ready() -> void:
	add_to_group(GROUP)

	_apply_model()

	if grid_walkability == null or grid_walkability.grid == null:
		push_error("%s: grid_walkability (with a grid) is unassigned; enemy disabled." % name)
		set_physics_process(false)
		return

	_grid = grid_walkability.grid
	_grid.ensure_initialized()

	if not _grid.is_valid_position(grid_position):
		push_warning("%s: start position %s is off the grid." % [name, grid_position])

	_home_position = grid_position
	_move_cooldown = move_interval
	global_position = _grid.grid_to_world(grid_position)
	grid_walkability.occupy(grid_position, self)


func _exit_tree() -> void:
	if (
		is_engaged and is_instance_valid(_puzzle)
		and _puzzle.is_inside_tree() and _puzzle.current_enemy == self
	):
		_puzzle.end_combat(false)

	if grid_walkability:
		grid_walkability.vacate(grid_position, self)


func _physics_process(delta: float) -> void:
	if is_defeated:
		return

	_update_engagement()

	if is_engaged:
		_combat_process(delta)

	_update_movement(delta)


# --- Subclass API -----------------------------------------------------------

## Whether this enemy type is passive or aggressive.
@abstract func get_combat_mode() -> CombatMode

## Called once when the puzzle opens for this enemy.
func _on_combat_started() -> void:
	pass

## Called every physics frame while in combat.
func _combat_process(_delta: float) -> void:
	pass

## Called when combat ends; `won` is true if DK solved the puzzle.
func _on_combat_ended(_won: bool) -> void:
	pass

## Called when DK beats this enemy. Default shrinks the model away and frees it.
func _on_defeated() -> void:
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_property(self, "scale", Vector3.ONE * 0.01, 0.35)
	tween.tween_callback(queue_free)

## Whether the enemy takes steps right now. Passive enemies hold still in combat.
func _can_move() -> bool:
	if movement_mode == MovementMode.STATIONARY:
		return false

	if is_engaged:
		return get_combat_mode() == CombatMode.AGGRESSIVE

	return true


# --- Combat -----------------------------------------------------------------

func get_puzzle_difficulty() -> CombatPuzzleDifficulty:
	if puzzle_difficulty != null:
		return puzzle_difficulty

	if _default_difficulty == null:
		_default_difficulty = CombatPuzzleDifficulty.create(
			DEFAULT_DIFFICULTY_SIZE, DEFAULT_DIFFICULTY_WAYPOINTS
		)

	return _default_difficulty

## Called by WirePuzzle once it has accepted this enemy's combat request.
func enter_combat(puzzle: WirePuzzle) -> void:
	_puzzle = puzzle
	is_engaged = true
	_face_toward(get_dreadnought_killer_position())
	_on_combat_started()
	combat_started.emit()

## Called by WirePuzzle when the fight is over.
func exit_combat(won: bool) -> void:
	is_engaged = false
	_puzzle = null
	_on_combat_ended(won)
	combat_ended.emit(won)

	if won:
		defeat()

func defeat() -> void:
	if is_defeated:
		return

	is_defeated = true
	set_physics_process(false)
	grid_walkability.vacate(grid_position, self)
	defeated.emit()
	_on_defeated()

func _update_engagement() -> void:
	var sees_dk := can_see_dreadnought_killer()

	if sees_dk and not is_engaged:
		var puzzle := get_tree().get_first_node_in_group(WirePuzzle.GROUP) as WirePuzzle

		if puzzle:
			puzzle.request_combat(self)
	elif not sees_dk and is_engaged and is_instance_valid(_puzzle):
		_puzzle.end_combat(false)


# --- Detection --------------------------------------------------------------

func get_dreadnought_killer() -> DreadnoughtKiller:
	return get_tree().get_first_node_in_group(
		DreadnoughtKiller.GRID_PLAYER_GROUP
	) as DreadnoughtKiller

## DK's tile, or (-1, -1) if there is no DK.
func get_dreadnought_killer_position() -> Vector2i:
	var dk := get_dreadnought_killer()
	return dk.grid_position if dk else Vector2i(-1, -1)

## True when DK is the active character, close enough and (optionally) in
## line of sight.
func can_see_dreadnought_killer() -> bool:
	var dk := get_dreadnought_killer()

	# DK is process-disabled while Peanut is in control or mid character switch.
	if dk == null or not dk.can_process():
		return false

	var target := dk.grid_position

	if _manhattan(grid_position, target) > detection_range:
		return false

	return not requires_line_of_sight or has_line_of_sight(grid_position, target)

## Samples the straight line between two tiles; any non-walkable tile in
## between blocks sight.
func has_line_of_sight(from: Vector2i, to: Vector2i) -> bool:
	var delta := to - from
	var samples := maxi(absi(delta.x), absi(delta.y)) * 2

	for i in range(1, samples):
		var t := float(i) / samples
		var cell := Vector2i(
			roundi(lerpf(from.x, to.x, t)),
			roundi(lerpf(from.y, to.y, t))
		)

		if cell == from or cell == to:
			continue

		if not grid_walkability.is_walkable(cell):
			return false

	return true


# --- Movement ---------------------------------------------------------------

func _update_movement(delta: float) -> void:
	if _moving or _rotating or not _can_move():
		return

	_move_cooldown -= delta

	if _move_cooldown > 0.0:
		return

	_move_cooldown = move_interval

	var next := _choose_next_step()

	if next != grid_position:
		_step_to(next)

## The tile to step onto next for the current movement mode, or grid_position
## to stay put.
func _choose_next_step() -> Vector2i:
	match movement_mode:
		MovementMode.WANDER:
			return _choose_wander_step()
		MovementMode.PATROL:
			return _choose_patrol_step()
		MovementMode.CHASE:
			return _choose_chase_step()

	return grid_position

func _choose_wander_step() -> Vector2i:
	var options: Array[Vector2i] = []

	for cell in grid_walkability.get_adjacent_cells(grid_position):
		var offset := cell - _home_position

		if maxi(absi(offset.x), absi(offset.y)) > wander_radius:
			continue

		if grid_walkability.can_enter(cell):
			options.append(cell)

	return options.pick_random() if not options.is_empty() else grid_position

func _choose_patrol_step() -> Vector2i:
	if patrol_points.is_empty():
		return grid_position

	if grid_position == patrol_points[_patrol_index]:
		_patrol_index = (_patrol_index + 1) % patrol_points.size()

	return _next_step_toward(patrol_points[_patrol_index])

func _choose_chase_step() -> Vector2i:
	if not can_see_dreadnought_killer():
		return grid_position

	return _next_step_toward(get_dreadnought_killer_position())

## First tile of the shortest walkable path to `target` (BFS). Tiles held by
## others are avoided, except the target itself, so chasers stop next to DK.
func _next_step_toward(target: Vector2i) -> Vector2i:
	if target == grid_position:
		return grid_position

	var came_from := {grid_position: grid_position}
	var queue: Array[Vector2i] = [grid_position]
	var index := 0

	while index < queue.size():
		var cell := queue[index]
		index += 1

		if cell == target:
			break

		for neighbor in grid_walkability.get_adjacent_walkable_cells(cell):
			if came_from.has(neighbor):
				continue

			if neighbor != target and grid_walkability.is_occupied(neighbor):
				continue

			came_from[neighbor] = cell
			queue.append(neighbor)

	if not came_from.has(target):
		return grid_position

	var step := target

	while came_from[step] != grid_position:
		step = came_from[step]

	return step if grid_walkability.can_enter(step) else grid_position

func _step_to(target: Vector2i) -> void:
	if not grid_walkability.can_enter(target):
		return

	await _face_toward(target)

	if not is_inside_tree() or is_defeated:
		return

	# The tile may have been taken while turning.
	if not grid_walkability.can_enter(target):
		return

	grid_walkability.vacate(grid_position, self)
	grid_position = target
	grid_walkability.occupy(grid_position, self)

	_moving = true

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "global_position", _grid.grid_to_world(grid_position), move_time)

	await tween.finished

	if not is_inside_tree():
		return

	global_position = _grid.grid_to_world(grid_position)
	_moving = false

## Turns to face a neighbouring (or any) tile, snapped to a quarter turn.
func _face_toward(target: Vector2i) -> void:
	var direction := target - grid_position

	if direction == Vector2i.ZERO or target.x < 0:
		return

	# Forward is -Z, matching DK.
	var yaw := snappedf(atan2(-float(direction.x), -float(direction.y)), QUARTER_TURN)
	var turn := wrapf(yaw - rotation.y, -PI, PI)

	if absf(turn) < 0.01:
		return

	_rotating = true

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "rotation:y", rotation.y + turn, turn_time)

	await tween.finished

	if not is_inside_tree():
		return

	rotation.y = snappedf(rotation.y, QUARTER_TURN)
	_rotating = false


# --- Visuals ----------------------------------------------------------------

func _apply_model() -> void:
	if model_scene == null:
		return

	if model_root == null:
		model_root = Node3D.new()
		model_root.name = "Model"
		add_child(model_root)

	set_model(model_scene)

## Swaps the enemy's visuals at runtime.
func set_model(scene: PackedScene) -> void:
	if model_root == null or scene == null:
		return

	for child in model_root.get_children():
		child.queue_free()

	model_root.add_child(scene.instantiate())


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
