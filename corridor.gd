extends RefCounted
## Couloir sans fin du mode survie : une suite de cases, sans aucun embranchement.
## Unité : la case. x va vers la droite, y vers le bas (vers le haut = devant au départ).
## Le couloir ne redescend jamais : il monte, part à gauche ou à droite, remonte...
## Il ne peut donc jamais se recouper. Un nouveau tracé à chaque partie.

const MIN_STRAIGHT := 2      # cases en ligne droite avant un virage, au minimum
const MAX_STRAIGHT := 6      # ... et au maximum
const FIRST_STRAIGHT := 5    # première ligne droite, pour se lancer

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var cells: Array[Vector2i] = [Vector2i.ZERO]
var index := {Vector2i.ZERO: 0}   # case -> rang dans le couloir
var rng := RandomNumberGenerator.new()
var _dir := Vector2i.UP
var _left := FIRST_STRAIGHT       # cases restantes avant le prochain virage


func _init() -> void:
	rng.randomize()


## Prolonge le couloir jusqu'à avoir au moins `count` cases.
func extend_to(count: int) -> void:
	while cells.size() < count:
		if _left == 0:
			if _dir == Vector2i.UP:
				_dir = Vector2i.LEFT if rng.randi() % 2 == 0 else Vector2i.RIGHT
			else:
				_dir = Vector2i.UP
			_left = rng.randi_range(MIN_STRAIGHT, MAX_STRAIGHT)
		_left -= 1
		var cell: Vector2i = cells[-1] + _dir
		index[cell] = cells.size()
		cells.append(cell)


## Murs des cases first..last (incluses) : chaque bord qui ne mène ni à la case
## précédente ni à la suivante. Format : x1, y1, x2, y2, en cases.
func walls_between(first: int, last: int) -> Array[Vector4]:
	extend_to(last + 2)
	var result: Array[Vector4] = []
	for i in range(maxi(first, 0), last + 1):
		var cell := cells[i]
		for dir in DIRS:
			var neighbour := cell + dir
			if (i > 0 and cells[i - 1] == neighbour) or cells[i + 1] == neighbour:
				continue
			var middle := Vector2(cell) + Vector2(0.5, 0.5) + Vector2(dir) * 0.5
			var along := Vector2(dir.y, dir.x).abs() * 0.5
			var a := middle - along
			var b := middle + along
			result.append(Vector4(a.x, a.y, b.x, b.y))
	return result
