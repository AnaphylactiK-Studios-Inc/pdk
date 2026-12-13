extends CombatEnemy
class_name PassiveEnemy

## An enemy that never fights back. Spotting DK opens the wire puzzle, but it
## holds still and doesn't attack. DK can solve the puzzle to defeat it, or walk
## out of sight to avoid it.


func get_combat_mode() -> CombatMode:
	return CombatMode.PASSIVE
