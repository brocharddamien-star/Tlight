extends RefCounted
## Les labyrinthes des 30 niveaux.
## Unité : la case. x va vers la droite, y vers le bas de la carte.
## Le niveau 1 est dessiné à la main ; les autres sont générés à partir d'une
## graine fixe : un niveau est donc toujours identique, et les records comparables.

## Colonnes, lignes, graine, vitesse de départ (unités par seconde), case de sortie.
## La sortie est toujours sur un bord, mais pas au même endroit d'un niveau à l'autre.
const LEVELS := [
	[7, 4, 0, 10.0, Vector2i(6, 3)],
	[8, 5, 217, 10.5, Vector2i(7, 1)],
	[9, 5, 26, 11.0, Vector2i(0, 2)],
	[10, 6, 26, 11.5, Vector2i(7, 5)],
	[11, 6, 92, 12.0, Vector2i(10, 1)],
	[12, 7, 186, 12.5, Vector2i(1, 0)],
	[13, 8, 82, 13.0, Vector2i(10, 7)],
	[14, 8, 388, 13.5, Vector2i(0, 1)],
	[16, 9, 138, 14.0, Vector2i(6, 0)],
	[18, 10, 172, 14.5, Vector2i(17, 5)],
	[18, 10, 24, 14.7, Vector2i(0, 4)],
	[19, 10, 294, 14.9, Vector2i(7, 9)],
	[19, 10, 72, 15.1, Vector2i(18, 5)],
	[19, 11, 302, 15.3, Vector2i(14, 0)],
	[20, 11, 197, 15.5, Vector2i(11, 10)],
	[20, 11, 120, 15.7, Vector2i(0, 4)],
	[21, 11, 180, 15.9, Vector2i(2, 0)],
	[21, 12, 53, 16.1, Vector2i(20, 10)],
	[21, 12, 114, 16.3, Vector2i(0, 4)],
	[22, 12, 214, 16.5, Vector2i(18, 11)],
	[22, 12, 107, 16.7, Vector2i(21, 1)],
	[23, 12, 259, 16.9, Vector2i(18, 0)],
	[23, 13, 389, 17.1, Vector2i(7, 12)],
	[23, 13, 226, 17.3, Vector2i(0, 2)],
	[24, 13, 31, 17.5, Vector2i(10, 0)],
	[24, 13, 205, 17.7, Vector2i(23, 1)],
	[25, 13, 3, 17.9, Vector2i(0, 4)],
	[25, 14, 153, 18.1, Vector2i(11, 13)],
	[26, 14, 9, 18.3, Vector2i(25, 11)],
	[27, 14, 33, 18.5, Vector2i(18, 0)],
]

const LEVEL_1_WALLS: Array[Vector4] = [
	Vector4(0, 0, 7, 0), Vector4(0, 4, 7, 4), Vector4(0, 0, 0, 4), Vector4(7, 0, 7, 4),
	Vector4(1, 0, 1, 2), Vector4(2, 1, 2, 3), Vector4(1, 3, 3, 3),
	Vector4(3, 0, 3, 2), Vector4(3, 2, 5, 2), Vector4(4, 1, 6, 1),
	Vector4(4, 3, 4, 4), Vector4(5, 2, 5, 3), Vector4(6, 1, 6, 3),
	Vector4(0, 2, 0.5, 2),
]

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var cols: int
var rows: int
var base_speed: float
var walls: Array[Vector4] = []     # chaque mur : x1, y1, x2, y2
var start: Vector2                 # centre de la case de départ
var start_dir: Vector2i            # direction de départ, toujours dégagée
var exit_rect: Rect2               # la case de sortie
var solution: Array[Vector2i] = [] # plus court chemin, du départ à la sortie


func _init(level: int) -> void:
	var data: Array = LEVELS[level - 1]
	build(data[0], data[1], data[2], data[3], data[4])


func build(p_cols: int, p_rows: int, maze_seed: int, speed: float, last: Vector2i) -> void:
	cols = p_cols
	rows = p_rows
	base_speed = speed
	walls = LEVEL_1_WALLS.duplicate() if maze_seed == 0 else _generate(maze_seed)
	var first := Vector2i(0, rows - 1)
	start = Vector2(first) + Vector2(0.5, 0.5)
	exit_rect = Rect2(Vector2(last), Vector2.ONE)
	for dir in DIRS:
		if is_open(first, dir):
			start_dir = dir
			break
	solution = _solve(first, last)


## Peut-on passer de cette case à sa voisine ?
func is_open(cell: Vector2i, dir: Vector2i) -> bool:
	var a := Vector2(cell) + Vector2(0.5, 0.5)
	var crossing := Rect2(a, Vector2(dir)).abs().grow(0.01)
	for w in walls:
		if Rect2(w.x, w.y, w.z - w.x, w.w - w.y).grow(0.01).intersects(crossing):
			return false
	return true


func _solve(first: Vector2i, last: Vector2i) -> Array[Vector2i]:
	var previous := {first: first}
	var queue: Array[Vector2i] = [first]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == last:
			break
		for dir in DIRS:
			if not previous.has(cell + dir) and is_open(cell, dir):
				previous[cell + dir] = cell
				queue.append(cell + dir)
	var path: Array[Vector2i] = []
	if previous.has(last):
		var cell := last
		while cell != first:
			path.push_front(cell)
			cell = previous[cell]
		path.push_front(first)
	return path


## Creuse un labyrinthe : on avance au hasard, on recule quand on est bloqué.
func _generate(maze_seed: int) -> Array[Vector4]:
	var rng := RandomNumberGenerator.new()
	rng.seed = maze_seed
	var open := {}   # passages creusés : [case, direction]
	var first := Vector2i(0, rows - 1)
	var visited := {first: true}
	var stack: Array[Vector2i] = [first]
	var bounds := Rect2i(0, 0, cols, rows)
	while not stack.is_empty():
		var cell := stack[-1]
		var choices: Array[Vector2i] = []
		for dir in DIRS:
			if bounds.has_point(cell + dir) and not visited.has(cell + dir):
				choices.append(dir)
		if choices.is_empty():
			stack.pop_back()
			continue
		var dir := choices[rng.randi_range(0, choices.size() - 1)]
		open[[cell, dir]] = true
		open[[cell + dir, -dir]] = true
		visited[cell + dir] = true
		stack.append(cell + dir)

	# Murs restants, en regroupant ceux qui sont alignés
	var result: Array[Vector4] = [
		Vector4(0, 0, cols, 0), Vector4(0, rows, cols, rows),
		Vector4(0, 0, 0, rows), Vector4(cols, 0, cols, rows),
	]
	for y in range(1, rows):
		var from := -1
		for x in range(cols + 1):
			var wall := x < cols and not open.has([Vector2i(x, y), Vector2i.UP])
			if wall and from < 0:
				from = x
			elif not wall and from >= 0:
				result.append(Vector4(from, y, x, y))
				from = -1
	for x in range(1, cols):
		var from := -1
		for y in range(rows + 1):
			var wall := y < rows and not open.has([Vector2i(x, y), Vector2i.LEFT])
			if wall and from < 0:
				from = y
			elif not wall and from >= 0:
				result.append(Vector4(x, from, x, y))
				from = -1
	return result
