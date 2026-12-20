extends RefCounted
## Couloir sans fin du mode survie : une suite de cases, sans aucun embranchement.
## Unité : la case. x va vers la droite, y vers le bas (vers le haut = devant au départ).
## Le couloir ne redescend jamais : il monte, part à gauche ou à droite, remonte...
## Il ne peut donc jamais se recouper. Un nouveau tracé à chaque partie.
##
## Variante rallye : le couloir peut aussi faire des demi-tours (deux virages
## du même côté, très proches), toujours en montant, comme des lacets.
## Comme il ne redescend jamais, il ne peut toujours pas se recouper.

const MIN_STRAIGHT := 2      # cases en ligne droite avant un virage, au minimum
const MAX_STRAIGHT := 6      # ... et au maximum
const FIRST_STRAIGHT := 5    # première ligne droite, pour se lancer

const HAIRPIN_GAP := 2       # au plus 2 cases entre deux virages = un demi-tour

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var cells: Array[Vector2i] = [Vector2i.ZERO]
var index := {Vector2i.ZERO: 0}   # case -> rang dans le couloir
var rng := RandomNumberGenerator.new()
var _dir := Vector2i.UP
var _left := FIRST_STRAIGHT       # cases restantes avant le prochain virage
var rally := false


func _init(rally_mode := false) -> void:
	rally = rally_mode
	rng.randomize()


## Prolonge le couloir jusqu'à avoir au moins `count` cases.
func extend_to(count: int) -> void:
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
## {side: -1 / 1, hairpin: bool, cells: cases avant le virage}.
## Un demi-tour reste annoncé jusqu'à ce que son second virage soit passé.
func next_call(from: int) -> Dictionary:
	var i := maxi(from, 1)
	while turn_at(i) == 0:
		i += 1
	var side := turn_at(i)
	var hairpin := false
	# Déjà entre les deux virages d'un demi-tour ?
	for back in range(1, HAIRPIN_GAP + 1):
		var p := i - back
		if p >= 1 and p < from and turn_at(p) == side:
			hairpin = true
	# Ou un second virage du même côté juste après ?
	for ahead in range(1, HAIRPIN_GAP + 1):
		var t := turn_at(i + ahead)
		if t != 0:
			hairpin = hairpin or t == side
			break
	return {side = side, hairpin = hairpin, cells = i - from}


## Ajoute une ligne droite puis un virage simple ou un demi-tour.
## En montant : virage à gauche ou à droite, vers un côté.
## Sur le côté : on ne peut tourner que vers le haut (sinon on redescendrait),
## soit un simple virage qui fait remonter, soit un demi-tour (en lacet)
## qui repart dans l'autre sens, une ou deux cases plus haut.
func _add_rally_piece() -> void:
	# Au moins 3 cases entre deux virages séparés, pour ne pas les confondre
	# avec un demi-tour (2 cases au plus entre ses deux virages)
	var straight := FIRST_STRAIGHT if cells.size() == 1 else rng.randi_range(HAIRPIN_GAP + 1, MAX_STRAIGHT)
	var side: int
	var gap := 0
	if _dir == Vector2i.UP:
		side = -1 if rng.randi() % 2 == 0 else 1
	else:
		side = 1 if _dir == Vector2i.LEFT else -1   # le côté qui fait monter
		var x := rng.randf()
		if x < 0.3:
			gap = 1
		elif x < 0.6:
			gap = 2
	var cell: Vector2i = cells[-1]
	for k in straight:
		cell += _dir
		_append(cell)
	_dir = _rotate(_dir, side)
	if gap > 0:
		for k in gap:
			cell += _dir
			_append(cell)
		_dir = _rotate(_dir, side)


func _append(cell: Vector2i) -> void:
	index[cell] = cells.size()
	cells.append(cell)


## y vers le bas : tourner à droite fait passer de HAUT à DROITE.
func _rotate(dir: Vector2i, side: int) -> Vector2i:
	return Vector2i(-dir.y, dir.x) if side > 0 else Vector2i(dir.y, -dir.x)
