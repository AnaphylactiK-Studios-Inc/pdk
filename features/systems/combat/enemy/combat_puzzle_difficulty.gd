extends Resource
class_name CombatPuzzleDifficulty

## How hard the wire puzzle is when fighting an enemy. Save presets as .tres
## (see difficulty/).

## Width and height of the wire grid in tiles.
@export_range(3, 12) var grid_size := 5

## Detours the generated wire path takes before reaching the target.
## More detours means a longer solution.
@export_range(0, 8) var waypoint_count := 1


static func create(size: int, waypoints: int) -> CombatPuzzleDifficulty:
	var difficulty := CombatPuzzleDifficulty.new()
	difficulty.grid_size = size
	difficulty.waypoint_count = waypoints
	return difficulty
