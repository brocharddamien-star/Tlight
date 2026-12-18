extends Control
## Mode arène : vue de dessus, la moto du joueur contre des bots, dans une arène vide.
## Le dernier en vie gagne. Tout se joue sur une grille : à chaque pas, toutes les
## motos avancent d'une case en même temps. Une moto détruite libère son mur.

const COLS := 104
const ROWS := 48
const START_RATE := 14.0   # cases par seconde au départ
const RATE_GAIN := 0.3     # cases par seconde gagnées à chaque seconde de jeu
const MAX_RATE := 34.0
const LOOKAHEAD := 250     # cases qu'un bot explore pour juger une direction
const FADE := 0.6          # durée de disparition d'un mur, en secondes
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

const CYAN := Color("3fe6ff")
const MUTED := Color("9db4c2")
## Le joueur est toujours orange ; les bots prennent les couleurs suivantes.
const COLORS: Array[Color] = [Color("ff9a3c"), Color("3fe6ff"), Color("ff4dd2"), Color("5dff9a"),
		Color("ffe14d"), Color("ff4d5e"), Color("a98bff"), Color("f2f6ff")]
const MAX_BOTS := 7


class Bike:
	var pos: Vector2i
	var dir: Vector2i
	var color: Color
	var alive := true
	var fade := 1.0
	var corners: Array[Vector2i] = []   # départ puis chaque virage


var bikes: Array[Bike] = []
var grid := PackedInt32Array()       # 0 = libre, sinon numéro de la moto + 1
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var rate := START_RATE
var _progress := 0.0                 # part du pas en cours, pour un affichage fluide
var _turns: Array[int] = []          # virages demandés par le joueur, un par pas


## Place le joueur et les bots en cercle, tous dans le même sens de rotation :
## personne ne part face à quelqu'un.
func setup(bot_count: int) -> void:
	rng.randomize()
	grid.resize(COLS * ROWS)
	grid.fill(0)
	bikes.clear()
	_turns.clear()
	elapsed = 0.0
	rate = START_RATE
	_progress = 0.0
	var count := bot_count + 1
	var center := Vector2(COLS, ROWS) / 2.0
	for i in count:
		var angle := PI / 2.0 + TAU * i / count   # le joueur part en bas
		var spot := center + Vector2(cos(angle) * COLS, sin(angle) * ROWS) * 0.36
		var tangent := Vector2(-sin(angle), cos(angle))
		var bike := Bike.new()
		bike.pos = Vector2i(spot.round())
		if absf(tangent.x) > absf(tangent.y):
			bike.dir = Vector2i(signi(roundi(tangent.x * 10)), 0)
		else:
			bike.dir = Vector2i(0, signi(roundi(tangent.y * 10)))
		bike.color = COLORS[i]
		bike.corners.append(bike.pos)
		grid[_index(bike.pos)] = i + 1
		bikes.append(bike)
	queue_redraw()


## side = 1 pour gauche, -1 pour droite.
func queue_turn(side: int) -> void:
	if _turns.size() < 2:
		_turns.append(side)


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
	return not player_alive() or bots_alive() == 0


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
	if player_alive() and not _turns.is_empty():
		_turn(bikes[0], _turns.pop_front())
	for i in range(1, bikes.size()):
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


## Un bot choisit entre tout droit, gauche et droite : il préfère la direction
## qui lui laisse le plus de place, évite les têtes adverses, et tourne parfois
## un peu au hasard pour ne pas être prévisible.
func _think(bike: Bike) -> void:
	var best_side := 0
	var best_score := -INF
	var whim := 0
	if rng.randf() < 0.04:
		whim = 1 if rng.randf() < 0.5 else -1
	for side: int in [0, 1, -1]:
		var dir := bike.dir if side == 0 else _rotated(bike.dir, side)
		var next := bike.pos + dir
		if not _free(next):
			continue
		var score := float(_space(next)) + rng.randf() * 10.0
		if side == 0:
			score += 15.0
		if side == whim:
			score += 25.0
		for other in bikes:
			if other != bike and other.alive and absi(other.pos.x - next.x) + absi(other.pos.y - next.y) <= 1:
				score -= 60.0
		if score > best_score:
			best_score = score
			best_side = side
	if best_side != 0:
		_turn(bike, best_side)


## Nombre de cases libres atteignables depuis `start`, sans dépasser LOOKAHEAD.
func _space(start: Vector2i) -> int:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var k := 0
	while k < queue.size() and queue.size() < LOOKAHEAD:
		var cell := queue[k]
		k += 1
		for d in DIRS:
			var n := cell + d
			if not seen.has(n) and _free(n):
				seen[n] = true
				queue.append(n)
	return queue.size()


func _free(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < COLS and cell.y < ROWS and grid[_index(cell)] == 0


func _index(cell: Vector2i) -> int:
	return cell.y * COLS + cell.x


# --- Dessin -------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("02040a"))
	var s := minf(size.x / COLS, size.y / ROWS)
	var o := (size - Vector2(COLS, ROWS) * s) / 2.0
	var board := Rect2(o, Vector2(COLS, ROWS) * s)
	draw_rect(board, Color("030d14"))
	var line := Color("0e2f3b")
	for x in range(4, COLS, 4):
		draw_line(o + Vector2(x, 0) * s, o + Vector2(x, ROWS) * s, line, 1.0)
	for y in range(4, ROWS, 4):
		draw_line(o + Vector2(0, y) * s, o + Vector2(COLS, y) * s, line, 1.0)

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
			if bike == bikes[0]:   # un anneau blanc pour repérer sa propre moto
				draw_arc(points[-1], s * 1.6, 0.0, TAU, 24, Color.WHITE, 1.5)

	draw_rect(board, CYAN, false, 2.0)
	if bikes.is_empty():
		return
	var font := ThemeDB.fallback_font
	var text := "ARÈNE   •   Bots en vie : %d / %d   •   %d km/h   •   %02d:%02d" % [bots_alive(),
			bikes.size() - 1, speed_kmh(), int(elapsed) / 60, int(elapsed) % 60]
	draw_string(font, o + Vector2(10, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MUTED)
