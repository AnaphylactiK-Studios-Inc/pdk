extends Node
class_name GridWalkability

@export var grid: Grid

## Tiles claimed by something standing on them (DK, enemies), so grid movers
## don't walk through each other. Vector2i -> Node
var _occupants: Dictionary = {}

func has_grid() -> bool:
	return grid != null

func is_walkable(grid_position: Vector2i) -> bool:
	if grid == null:
		return false

	var cell := grid.get_cell(grid_position)
	if cell == null:
		return false

	return cell.has_property(
		CellProperty.Type.WALKABLE
	)

func can_enter(grid_position: Vector2i) -> bool:
	return is_walkable(grid_position) and not is_occupied(grid_position)

func occupy(grid_position: Vector2i, occupant: Node) -> void:
	_occupants[grid_position] = occupant

## Only frees the tile if `occupant` is the one holding it.
func vacate(grid_position: Vector2i, occupant: Node) -> void:
	if _occupants.get(grid_position) == occupant:
		_occupants.erase(grid_position)

func is_occupied(grid_position: Vector2i) -> bool:
	# Untyped: the stored node may already be freed.
	var occupant = _occupants.get(grid_position)
	return is_instance_valid(occupant)

func get_occupant(grid_position: Vector2i) -> Node:
	var occupant = _occupants.get(grid_position)
	return occupant if is_instance_valid(occupant) else null

func get_adjacent_cells(
	grid_position: Vector2i
) -> Array[Vector2i]:
	var valid_cells: Array[Vector2i] = []

	if grid == null:
		return valid_cells

	var adjacent_cells: Array[Vector2i] = [
		grid_position + Vector2i.UP,
		grid_position + Vector2i.DOWN,
		grid_position + Vector2i.LEFT,
		grid_position + Vector2i.RIGHT
	]

	for position in adjacent_cells:
		if grid.is_valid_position(position):
			valid_cells.append(position)

	return valid_cells

func get_adjacent_walkable_cells(
	grid_position: Vector2i
) -> Array[Vector2i]:
	var adjacent_cells := get_adjacent_cells(
		grid_position
	)

	var walkable_cells: Array[Vector2i] = []

	for position in adjacent_cells:
		if is_walkable(position):
			walkable_cells.append(position)

	return walkable_cells
