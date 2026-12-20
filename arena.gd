extends Control
## Mode arène : vue de dessus, la moto du joueur contre des bots, dans une arène vide.
## Le dernier en vie gagne. Variante duel : deux joueurs face à face sur le même
## téléphone, sans bot, sur une arène plus petite. Tout se joue sur une grille : à chaque pas, toutes les
## motos avancent d'une case en même temps. Une moto détruite libère son mur.

const COLS := 104
const ROWS := 48
const START_RATE := 14.0   # cases par seconde au départ
const RATE_GAIN := 0.3     # cases par seconde gagnées à chaque seconde de jeu
const MAX_RATE := 34.0
const LOOKAHEAD := 250     # cases qu'un bot explore pour juger une direction
const HARD_LOOKAHEAD := 700  # ... et un bot difficile
const LEVEL_NAMES: Array[String] = ["FACILE", "NORMAL", "DIFFICILE"]
const FADE := 0.6          # durée de disparition d'un mur, en secondes
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

const CYAN := Color("3fe6ff")
const MUTED := Color("9db4c2")
## Le joueur est toujours orange ; les bots prennent les couleurs suivantes.
const COLORS: Array[Color] = [Color("ff9a3c"), Color("3fe6ff"), Color("ff4dd2"), Color("5dff9a"),
		Color("ffe14d"), Color("ff4d5e"), Color("a98bff"), Color("f2f6ff")]
const MAX_BOTS := 7
const DUEL_COLS := 84
const DUEL_ROWS := 30


class Bike:
	var pos: Vector2i
	var dir: Vector2i
	var color: Color
	var alive := true
	var fade := 1.0
	var corners: Array[Vector2i] = []   # départ puis chaque virage
	var level := 1                      # 0 facile, 1 normal, 2 difficile


var bikes: Array[Bike] = []
var cols := COLS
var rows := ROWS
var duel := false
var humans := 1                      # les premières motos sont des joueurs
var margin_y := 0.0                  # duel : place laissée en haut et en bas pour les boutons
var scores: Array[int] = [0, 0]      # duel : manches gagnées
var target := 3                      # duel : manches pour gagner
var grid := PackedInt32Array()       # 0 = libre, sinon numéro de la moto + 1
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var rate := START_RATE
var _progress := 0.0                 # part du pas en cours, pour un affichage fluide
var _turns: Array = [[], []]         # virages demandés par chaque joueur, un par pas
var _seen := PackedInt32Array()      # cases déjà vues par _space (numéro d'appel)
var _stamp := 0


## Place le joueur et les bots en cercle, tous dans le même sens de rotation :
## personne ne part face à quelqu'un.
func setup(bot_count: int, level := 1, duel_mode := false) -> void:
	rng.randomize()
	duel = duel_mode
	humans = 2 if duel else 1
	cols = DUEL_COLS if duel else COLS
	rows = DUEL_ROWS if duel else ROWS
	grid.resize(cols * rows)
	grid.fill(0)
	_seen.resize(cols * rows)
	_seen.fill(0)
	_stamp = 0
	bikes.clear()
	_turns = [[], []]
	elapsed = 0.0
	rate = START_RATE
	_progress = 0.0
	var count := 2 if duel else bot_count + 1
	var center := Vector2(cols, rows) / 2.0
	for i in count:
		var angle := PI / 2.0 + TAU * i / count   # le joueur part en bas
		var spot := center + Vector2(cos(angle) * cols, sin(angle) * rows) * 0.36
		var tangent := Vector2(-sin(angle), cos(angle))
		var bike := Bike.new()
		bike.pos = Vector2i(spot.round())
		if absf(tangent.x) > absf(tangent.y):
			bike.dir = Vector2i(signi(roundi(tangent.x * 10)), 0)
		else:
			bike.dir = Vector2i(0, signi(roundi(tangent.y * 10)))
		bike.color = COLORS[i]
		bike.level = level
		if duel and i == 1:
			# En duel, le joueur 2 est le reflet exact du joueur 1 (demi-tour
			# autour du centre) : même distance aux murs, partie équitable.
			bike.pos = Vector2i(cols - 1, rows - 1) - bikes[0].pos
			bike.dir = -bikes[0].dir
		bike.corners.append(bike.pos)
		grid[_index(bike.pos)] = i + 1
		bikes.append(bike)
	queue_redraw()


## side = 1 pour gauche, -1 pour droite ; player = 0 (bas) ou 1 (haut, en duel).
func queue_turn(side: int, player := 0) -> void:
	if player < humans and _turns[player].size() < 2:
		_turns[player].append(side)


func step(delta: float) -> void:
	elapsed += delta
	rate = minf(START_RATE + RATE_GAIN * elapsed, MAX_RATE)
	_progress += delta * rate
	while _progress >= 1.0 and not is_over():
		_progress -= 1.0
		_tick()
	for bike in bikes:
		if not bike.alive:
			bike.fade = maxf(bike.fade - delta / FADE, 0.0)
	queue_redraw()


## La partie s'arrête quand le joueur meurt, ou quand il ne reste plus de bot.
func is_over() -> bool:
	if duel:
		return bots_alive() + (1 if player_alive() else 0) <= 1
	return not player_alive() or bots_alive() == 0


## Duel : numéro du joueur encore en vie, ou -1 si les deux ont explosé.
func winner() -> int:
	for i in bikes.size():
		if bikes[i].alive:
			return i
	return -1


func player_alive() -> bool:
	return bikes[0].alive


func bots_alive() -> int:
	var n := 0
	for i in range(1, bikes.size()):
		if bikes[i].alive:
			n += 1
	return n


func speed_kmh() -> int:
	return roundi(rate * 12.0)


# --- Un pas de jeu ------------------------------------------------------

func _tick() -> void:
	for p in humans:
		if bikes[p].alive and not _turns[p].is_empty():
			_turn(bikes[p], _turns[p].pop_front())
	for i in range(humans, bikes.size()):
		if bikes[i].alive:
			_think(bikes[i])

	# Tout le monde avance en même temps
	var targets := {}
	var crashed := {}
	for i in bikes.size():
		if bikes[i].alive:
			targets[i] = bikes[i].pos + bikes[i].dir
			if not _free(targets[i]):
				crashed[i] = true
	# Deux motos sur la même case, ou qui se croisent de face : les deux explosent
	for i: int in targets:
		for j: int in targets:
			if i < j and (targets[i] == targets[j] or (targets[i] == bikes[j].pos and targets[j] == bikes[i].pos)):
				crashed[i] = true
				crashed[j] = true
	for i: int in targets:
		if not crashed.has(i):
			bikes[i].pos = targets[i]
			grid[_index(targets[i])] = i + 1
	for i: int in crashed:
		_kill(i)


func _turn(bike: Bike, side: int) -> void:
	bike.dir = _rotated(bike.dir, side)
	bike.corners.append(bike.pos)


func _rotated(dir: Vector2i, side: int) -> Vector2i:
	# À l'écran, y va vers le bas : tourner à gauche fait passer de droite à haut
	return Vector2i(dir.y, -dir.x) if side > 0 else Vector2i(-dir.y, dir.x)


func _kill(i: int) -> void:
	bikes[i].alive = false
	bikes[i].fade = 1.0
	for k in grid.size():
		if grid[k] == i + 1:
			grid[k] = 0


## Un bot choisit entre tout droit, gauche et droite.
## Normal : il préfère la direction qui lui laisse le plus de place, évite les
## têtes adverses et tourne parfois au hasard. Le bot facile voit moins loin et
## fait plus de bêtises. Le difficile : voir _think_hard.
func _think(bike: Bike) -> void:
	if bike.level >= 2:
		_think_hard(bike)
		return
	var easy := bike.level == 0
	var best_side := 0
	var best_score := -INF
	var whim := 0
	if rng.randf() < (0.12 if easy else 0.04):
		whim = 1 if rng.randf() < 0.5 else -1
	for side: int in [0, 1, -1]:
		var dir := bike.dir if side == 0 else _rotated(bike.dir, side)
		var next := bike.pos + dir
		if not _free(next):
			continue
		var score := float(_space(next, 40 if easy else LOOKAHEAD)) + rng.randf() * 10.0
		if side == 0:
			score += 15.0
		if side == whim:
			score += 25.0
		if not easy and _near_head(bike, next):
			score -= 60.0
		if score > best_score:
			best_score = score
			best_side = side
	if best_side != 0:
		_turn(bike, best_side)


## Bot difficile : il joue comme le bot normal (le plus de place possible), mais
## sans bêtises : presque pas de hasard, aucune prise de risque près d'une autre
## tête, et il longe les murs dès que la place manque, pour remplir sa zone sans
## gaspiller de cases (idée reprise du vainqueur du Google AI Challenge 2010).
## Chasser le joueur au territoire (heuristique de Voronoï) a été essayé : en
## partie à plusieurs, ça rendait les bots plus faibles, pas plus forts.
func _think_hard(bike: Bike) -> void:
	var best_side := 0
	var best_score := -INF
	for side: int in [0, 1, -1]:
		var dir := bike.dir if side == 0 else _rotated(bike.dir, side)
		var next := bike.pos + dir
		if not _free(next):
			continue
		var space := _space(next, HARD_LOOKAHEAD)
		var score := float(space) * LOOKAHEAD / HARD_LOOKAHEAD + rng.randf() * 4.0
		if side == 0:
			score += 15.0
		if space < HARD_LOOKAHEAD:
			score += 3.0 * (4 - _free_neighbours(next))   # longer les murs
		if _near_head(bike, next):
			score -= 300.0
		if score > best_score:
			best_score = score
			best_side = side
	if best_side != 0:
		_turn(bike, best_side)


func _near_head(bike: Bike, cell: Vector2i) -> bool:
	for other in bikes:
		if other != bike and other.alive and absi(other.pos.x - cell.x) + absi(other.pos.y - cell.y) <= 1:
			return true
	return false


func _free_neighbours(cell: Vector2i) -> int:
	var n := 0
	for d in DIRS:
		if _free(cell + d):
			n += 1
	return n


## Nombre de cases libres atteignables depuis `start`, sans dépasser LOOKAHEAD.
func _space(start: Vector2i, limit := LOOKAHEAD) -> int:
	_stamp += 1
	_seen[_index(start)] = _stamp
	var queue: Array[Vector2i] = [start]
	var k := 0
	while k < queue.size() and queue.size() < limit:
		var cell := queue[k]
		k += 1
		for d in DIRS:
			var n := cell + d
			if _free(n) and _seen[_index(n)] != _stamp:
				_seen[_index(n)] = _stamp
				queue.append(n)
	return queue.size()


func _free(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < cols and cell.y < rows and grid[_index(cell)] == 0


func _index(cell: Vector2i) -> int:
	return cell.y * cols + cell.x


# --- Dessin -------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("02040a"))
	var room := size - Vector2(0, 2 * margin_y)
	var s := minf(room.x / cols, room.y / rows)
	var o := (size - Vector2(cols, rows) * s) / 2.0
	var board := Rect2(o, Vector2(cols, rows) * s)
	draw_rect(board, Color("030d14"))
	var line := Color("0e2f3b")
	for x in range(4, cols, 4):
		draw_line(o + Vector2(x, 0) * s, o + Vector2(x, rows) * s, line, 1.0)
	for y in range(4, rows, 4):
		draw_line(o + Vector2(0, y) * s, o + Vector2(cols, y) * s, line, 1.0)

	for bike in bikes:
		var alpha := 1.0 if bike.alive else bike.fade
		if alpha <= 0.0:
			continue
		var head := Vector2(bike.pos) + (Vector2(bike.dir) * _progress if bike.alive and not is_over() else Vector2.ZERO)
		var points := PackedVector2Array()
		for c in bike.corners:
			points.append(o + (Vector2(c) + Vector2(0.5, 0.5)) * s)
		points.append(o + (head + Vector2(0.5, 0.5)) * s)
		draw_polyline(points, Color(bike.color, 0.25 * alpha), s * 1.3)   # halo
		draw_polyline(points, Color(bike.color, 0.9 * alpha), s * 0.5)
		if bike.alive:
			draw_circle(points[-1], s * 0.75, bike.color.lightened(0.5))
			if bike == bikes[0] and not duel:   # un anneau blanc pour repérer sa propre moto
				draw_arc(points[-1], s * 1.6, 0.0, TAU, 24, Color.WHITE, 1.5)

	draw_rect(board, CYAN, false, 2.0)
	if bikes.is_empty():
		return
	var font := ThemeDB.fallback_font
	if duel:
		_draw_duel_scores(board, font)
		return
	var text := "ARÈNE   •   Bots en vie : %d / %d   •   %d km/h   •   %02d:%02d" % [bots_alive(),
			bikes.size() - 1, speed_kmh(), int(elapsed) / 60, int(elapsed) % 60]
	draw_string(font, o + Vector2(10, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MUTED)


## Duel : chaque joueur lit son score de son côté, dans la marge à sa droite
## (celui du haut, à l'envers, dans la marge de gauche).
func _draw_duel_scores(board: Rect2, font: Font) -> void:
	var margin := board.position.x
	var anchors := [Vector2(board.end.x + margin / 2.0, board.end.y), Vector2(margin / 2.0, board.position.y)]
	for p in 2:
		var color: Color = COLORS[p] if bikes[p].alive or not is_over() else MUTED
		draw_set_transform(anchors[p], 0.0 if p == 0 else PI)
		var name := "JOUEUR %d" % (p + 1)
		var score := "%d / %d" % [scores[p], target]
		var w1 := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var w2 := font.get_string_size(score, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		draw_string(font, Vector2(-w1 / 2.0, -36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)
		draw_string(font, Vector2(-w2 / 2.0, -6), score, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, color)
	draw_set_transform(Vector2.ZERO)
