extends CanvasLayer
class_name WirePuzzle

## The wire puzzle overlay. Opens two ways:
## - free play: the player toggles it with "toggle_wire_puzzle".
## - combat: a CombatEnemy that spots DK calls request_combat(). The grid is
##   regenerated at the enemy's difficulty and stays open until the puzzle is
##   solved (enemy defeated) or the enemy loses sight of DK.

signal combat_started(enemy: CombatEnemy)
signal combat_ended(enemy: CombatEnemy, won: bool)

const GROUP := &"wire_puzzle"

const CONTROL_HINTS := [
	{"label": "Move Cursor", "actions": ["interface_up", "interface_left", "interface_down", "interface_right"]},
	{"label": "Rotate Tile", "actions": ["interface_accept"]},
	{"label": "Close Puzzle", "actions": ["toggle_wire_puzzle", "interface_cancel"]},
]

## In combat the puzzle can't be closed by hand; walking out of sight ends it.
const COMBAT_CONTROL_HINTS := [
	{"label": "Move Cursor", "actions": ["interface_up", "interface_left", "interface_down", "interface_right"]},
	{"label": "Rotate Tile", "actions": ["interface_accept"]},
]

var controls_hint_priority := 1

@export var marker: WireGridMarker
@export var grid: WireGrid
@export var character_switcher: CharacterSwitcher

## How long the solved puzzle stays on screen before combat ends.
@export var solved_linger_time := 0.5

var is_active := false
var current_enemy: CombatEnemy

var _free_play_size := 0
var _free_play_waypoint_count := 0

func _ready() -> void:
	add_to_group(GROUP)
	add_to_group(ControlsHint.SOURCE_GROUP)
	set_active(is_active)

	if grid == null and marker != null:
		grid = marker.grid

	if grid:
		_free_play_size = grid.size
		_free_play_waypoint_count = grid.waypoint_count
		grid.solved.connect(_on_grid_solved)

	if character_switcher:
		character_switcher.switch_started.connect(_on_switch_started)

func _process(_delta):
	if is_in_combat():
		return

	if Input.is_action_just_pressed("toggle_wire_puzzle"):
		if is_active:
			set_active(false)
		elif can_open():
			set_active(true)

func _input(event: InputEvent) -> void:
	if is_active and not is_in_combat() and event.is_action_pressed("interface_cancel"):
		get_viewport().set_input_as_handled()
		set_active(false)

func can_open() -> bool:
	if character_switcher == null:
		return true

	return (
		character_switcher.active == CharacterSwitcher.Character.DREADNOUGHT_KILLER
		and not character_switcher.is_transitioning()
	)

func set_active(value: bool):
	is_active = value
	visible = value

	if marker:
		marker.set_process(value)

func is_in_combat() -> bool:
	return current_enemy != null

## Called by an enemy that has spotted DK. Returns false if the puzzle is
## already busy with another enemy or DK isn't the active character.
func request_combat(enemy: CombatEnemy) -> bool:
	if enemy == null or is_in_combat() or not can_open():
		return false

	current_enemy = enemy

	var difficulty := enemy.get_puzzle_difficulty()
	_regenerate(difficulty.grid_size, difficulty.waypoint_count)

	set_active(true)
	enemy.enter_combat(self)
	combat_started.emit(enemy)

	return true

## Ends the current fight. `won` is true when the puzzle was solved.
func end_combat(won: bool) -> void:
	if not is_in_combat():
		return

	var enemy := current_enemy
	current_enemy = null

	set_active(false)

	# Leave a fresh free-play puzzle behind rather than the enemy's grid.
	_regenerate(_free_play_size, _free_play_waypoint_count)

	if is_instance_valid(enemy):
		enemy.exit_combat(won)

	combat_ended.emit(enemy, won)

func _regenerate(size: int, waypoint_count: int) -> void:
	if grid == null:
		return

	grid.generate(size, waypoint_count)

	if marker:
		marker.clamp_to_grid()

func _on_grid_solved() -> void:
	if not is_in_combat():
		return

	var enemy := current_enemy

	# Freeze the cursor so the solved board can't be undone while it lingers.
	if marker:
		marker.set_process(false)

	await get_tree().create_timer(solved_linger_time).timeout

	if current_enemy == enemy:
		end_combat(true)

func is_controls_active() -> bool:
	return is_active and can_process()

func get_control_hints() -> Array:
	return COMBAT_CONTROL_HINTS if is_in_combat() else CONTROL_HINTS

func _on_switch_started(_to: CharacterSwitcher.Character) -> void:
	if is_in_combat():
		end_combat(false)
	else:
		set_active(false)
