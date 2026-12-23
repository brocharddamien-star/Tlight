extends RefCounted
## Couloir sans fin du mode survie : une suite de cases, sans aucun embranchement.
## Unité : la case. x va vers la droite, y vers le bas (vers le haut = devant au départ).
## Le couloir ne redescend jamais : il monte, part à gauche ou à droite, remonte...
## Il ne peut donc jamais se recouper. Un nouveau tracé à chaque partie.
##
## Variante rallye : le couloir peut aussi enchaîner deux virages très proches :
## demi-tours et doubles virages (même côté), gauche-droite et droite-gauche
## rapides (côtés opposés), toujours en montant.
## Comme il ne redescend jamais, il ne peut toujours pas se recouper.

const MIN_STRAIGHT := 2      # cases en ligne droite avant un virage, au minimum
const MAX_STRAIGHT := 6      # ... et au maximum
const FIRST_STRAIGHT := 5    # première ligne droite, pour se lancer

const COMBO_GAP := 2         # au plus 2 cases entre deux virages = un enchaînement annoncé

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var cells: Array[Vector2i] = [Vector2i.ZERO]
var index := {Vector2i.ZERO: 0}   # case -> rang dans le couloir
var rng := RandomNumberGenerator.new()
var _dir := Vector2i.UP
var _left := FIRST_STRAIGHT       # cases restantes avant le prochain virage
var rally := false
var no_u_streak := false   # niveaux rapides : jamais deux demi-tours de suite
var loop: Array[Vector2i] = []   # circuit : les cases d'un tour (vide hors circuit)
var _loop_rank := {}              # circuit : case -> rang dans le tour
var _last_was_u := false   # le dernier morceau a fait faire demi-tour (demi-tour ou double virage)


func _init(rally_mode := false, fast := false) -> void:
	rally = rally_mode
	no_u_streak = fast
	rng.randomize()


## Circuit : une boucle fermée, décrite par des déplacements (« U4 R8 D8 L8 U4 » :
## 4 cases vers le haut, 8 à droite...). Elle part de la case (0, 0) vers le haut
## et y revient par en dessous, donc on enchaîne les tours sans à-coup. Le couloir
## est ce tour répété autant de fois qu'il faut.
func set_circuit(moves: String) -> void:
	rally = true
	var steps := {"U": Vector2i.UP, "D": Vector2i.DOWN, "L": Vector2i.LEFT, "R": Vector2i.RIGHT}
	loop = [Vector2i.ZERO]
	for move in moves.split(" "):
		for k in int(move.substr(1)):
			loop.append(loop[-1] + steps[move[0]])
	loop.pop_back()   # la dernière case est le départ
	_loop_rank.clear()
	for i in loop.size():
		_loop_rank[loop[i]] = i
	cells = [Vector2i.ZERO]
	index = {}


## Rang d'une case dans le couloir. En circuit, la même case revient à chaque
## tour : on prend le rang le plus proche de `near` (là où est la moto).
func rank_of(cell: Vector2i, near: int) -> int:
	if loop.is_empty():
		return index.get(cell, -1)
	if not _loop_rank.has(cell):
		return -1
	var n := loop.size()
	var base: int = _loop_rank[cell]
	var best := -1
	for lap in range(near / n - 1, near / n + 2):
		var r := lap * n + base
		if r >= 0 and (best < 0 or absi(r - near) < absi(best - near)):
			best = r
	return best


## Prolonge le couloir jusqu'à avoir au moins `count` cases.
func extend_to(count: int) -> void:
	if not loop.is_empty():
		while cells.size() < count:
			cells.append(loop[cells.size() % loop.size()])
		return
	if rally:
		while cells.size() < count:
			_add_rally_piece()
		return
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


# --- Rallye -------------------------------------------------------------

## Côté du virage à la case i : -1 gauche, 1 droite, 0 tout droit.
func turn_at(i: int) -> int:
	if i <= 0:
		return 0
	extend_to(i + 2)
	var before := cells[i] - cells[i - 1]
	var after := cells[i + 1] - cells[i]
	var cross := before.x * after.y - before.y * after.x
	return signi(cross)   # y vers le bas : produit vectoriel positif = à droite


## Annonce du prochain virage vu depuis la case `from` :
## {kind, side, side2, cells}
##   kind : "turn" (virage simple), "hairpin" (demi-tour : deux virages du même
##          côté collés, sans case entre eux), "double" (deux virages du même côté
##          avec une case droite entre eux), "quick" (gauche-droite ou droite-gauche
##          rapide : deux virages opposés à 2 cases au plus)
##   side : côté du premier virage (-1 gauche, 1 droite), side2 : du second
##   cells : cases avant le premier virage (0 une fois dedans)
## Un enchaînement reste annoncé jusqu'à ce que son second virage soit passé.
func next_call(from: int) -> Dictionary:
	var i := maxi(from, 1)
	while turn_at(i) == 0:
		i += 1
	# Déjà entre les deux virages d'un enchaînement ?
	for back in range(1, COMBO_GAP + 1):
		var p := i - back
		if p >= 1 and p < from and turn_at(p) != 0:
			return _combo(p, i, 0)
	# Ou un second virage juste après ?
	for ahead in range(1, COMBO_GAP + 1):
		if turn_at(i + ahead) != 0:
			return _combo(i, i + ahead, i - from)
	var side := turn_at(i)
	return {kind = "turn", side = side, side2 = side, cells = i - from}


func _combo(first: int, second: int, before: int) -> Dictionary:
	var a := turn_at(first)
	var b := turn_at(second)
	var kind := "quick"
	if a == b:
		kind = "hairpin" if second - first == 1 else "double"
	return {kind = kind, side = a, side2 = b, cells = before}


## Ajoute une ligne droite puis un morceau, toujours en montant ou de côté :
## - en montant : virage simple vers un côté, ou gauche-droite / droite-gauche
##   rapide qui ramène vers le haut ;
## - sur le côté : virage simple vers le haut, demi-tour (deux virages collés),
##   double virage (une case entre les deux), ou droite-gauche / gauche-droite
##   rapide qui remonte d'une ou deux cases et repart du même côté.
func _add_rally_piece() -> void:
	# Au moins 3 cases entre deux morceaux, pour ne pas confondre deux virages
	# séparés avec un enchaînement (2 cases au plus entre ses deux virages)
	var straight := FIRST_STRAIGHT if cells.size() == 1 else rng.randi_range(COMBO_GAP + 1, MAX_STRAIGHT)
	var side: int
	var gap := 0       # cases entre les deux virages (0 = virage simple)
	var second := 0    # côté du second virage
	var x := rng.randf()
	if _dir == Vector2i.UP:
		side = -1 if rng.randi() % 2 == 0 else 1
		if x < 0.35:
			gap = 1 if rng.randi() % 2 == 0 else 2
			second = -side
	else:
		side = 1 if _dir == Vector2i.LEFT else -1   # le côté qui fait monter
		if no_u_streak and _last_was_u and x < 0.45:
			x = 0.45 + x / 0.45 * 0.55   # pas un 2e demi-tour d'affilée : un autre morceau
		if x < 0.25:
			gap = 1              # demi-tour
			second = side
		elif x < 0.45:
			gap = 2              # double virage
			second = side
		elif x < 0.65:
			gap = 1 if rng.randi() % 2 == 0 else 2
			second = -side       # rapide : remonte puis repart du même côté
	_last_was_u = gap > 0 and second == side
	var cell: Vector2i = cells[-1]
	for k in straight:
		cell += _dir
		_append(cell)
	_dir = _rotate(_dir, side)
	if gap > 0:
		for k in gap:
			cell += _dir
			_append(cell)
		_dir = _rotate(_dir, second)


func _append(cell: Vector2i) -> void:
	index[cell] = cells.size()
	cells.append(cell)


## y vers le bas : tourner à droite fait passer de HAUT à DROITE.
func _rotate(dir: Vector2i, side: int) -> Vector2i:
	return Vector2i(-dir.y, dir.x) if side > 0 else Vector2i(dir.y, -dir.x)
