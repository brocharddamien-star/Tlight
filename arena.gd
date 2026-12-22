extends Control
## Mode arène : vue de dessus, la moto du joueur contre des bots, dans une arène vide.
## Le dernier en vie gagne. Variante duel : deux joueurs sur le même téléphone,
## un de chaque côté, sans bot, sur une arène plus petite. Tout se joue sur une grille : à chaque pas, toutes les
## motos avancent d'une case en même temps. Une moto détruite libère son mur.

const COLS := 104
const ROWS := 48
const START_RATE := 14.0   # cases par seconde au départ
const RATE_GAIN := 0.3     # cases par seconde gagnées à chaque seconde de jeu
const MAX_RATE := 34.0
const LOOKAHEAD := 250     # cases qu'un bot explore pour juger une direction
const HARD_LOOKAHEAD := 700  # ... et un bot difficile
const LEVEL_NAMES: Array[String] = ["EASY", "NORMAL", "HARD", "EXPERT"]
const EXPERT_RANGE := 24     # expert : distance à laquelle il calcule contre l'adversaire
const EXPERT_BUDGET := 6000 # µs de calcul par pas ; au-delà, les experts jouent comme le difficile
const VORONOI_LIMIT := 900   # expert : cases explorées au plus par évaluation
const FADE := 0.6          # durée de disparition d'un mur, en secondes
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

const CYAN := Color("3fe6ff")
const MUTED := Color("9db4c2")
## Le joueur est toujours orange ; les bots prennent les couleurs suivantes.
const COLORS: Array[Color] = [Color("ff9a3c"), Color("3fe6ff"), Color("ff4dd2"), Color("5dff9a"),
		Color("ffe14d"), Color("ff4d5e"), Color("a98bff"), Color("f2f6ff")]
const MAX_BOTS := 7
const DUEL_COLS := 58
const DUEL_ROWS := 36
# Snake : une seule moto, un mur de lumière de longueur limitée, des orbes à manger
const SNAKE_COLS := 44
const SNAKE_ROWS := 20
const SNAKE_START_LENGTH := 5
const SNAKE_GROW := 3          # cases gagnées par orbe
const SNAKE_RATE := 7.0        # cases par seconde au départ...
const SNAKE_RATE_GAIN := 0.35  # ... et en plus à chaque orbe
const SNAKE_MAX_RATE := 20.0
const ORB := Color("ffe14d")


class Bike:
	var pos: Vector2i
	var dir: Vector2i
	var color: Color
	var alive := true
	var fade := 1.0
	var corners: Array[Vector2i] = []   # départ puis chaque virage
	var level := 1                      # 0 facile, 1 normal, 2 difficile, 3 expert


var bikes: Array[Bike] = []
var cols := COLS
var rows := ROWS
var duel := false
var humans := 1                      # les premières motos sont des joueurs
var margin_x := 0.0                  # duel : place laissée à gauche et à droite pour les boutons
var scores: Array[int] = [0, 0]      # duel : manches gagnées
var target := 3                      # duel : manches pour gagner
var snake := false
var body: Array[Vector2i] = []        # snake : cases du mur, de la queue à la tête
var length := SNAKE_START_LENGTH      # snake : longueur voulue du mur
var orb := Vector2i.ZERO              # snake : orbe à manger
var eaten := 0                        # snake : orbes mangées (le score)
var grid := PackedInt32Array()       # 0 = libre, sinon numéro de la moto + 1
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var rate := START_RATE
var _progress := 0.0                 # part du pas en cours, pour un affichage fluide
var _turns: Array = [[], []]         # virages demandés par chaque joueur, un par pas
var _seen := PackedInt32Array()      # cases déjà vues par _space (numéro d'appel)
var _stamp := 0
# Expert : tableaux réutilisés par _voronoi, pour ne rien allouer pendant la partie
var _v_seen := PackedInt32Array()
var _v_dist := PackedInt32Array()
var _v_owner := PackedInt32Array()     # 1 = moi, 2 = l'adversaire, 3 = à égalité
var _v_queue := PackedInt32Array()
var _v_stamp := 0
var _v_touch := false                  # les deux zones se touchent (pas séparées)
var think_usec := 0                    # temps de calcul cumulé des bots, pour les tests
var _tick_usec := 0                    # temps de calcul des bots pendant le pas en cours


## Prépare une partie. Les départs changent à chaque fois (voir _place_circle
## et _place_duel).
func setup(bot_count: int, level := 1, duel_mode := false, vs_bot := false) -> void:
	rng.randomize()
	snake = false
	duel = duel_mode
	humans = 1 if (not duel or vs_bot) else 2
	cols = DUEL_COLS if duel else COLS
	rows = DUEL_ROWS if duel else ROWS
	grid.resize(cols * rows)
	grid.fill(0)
	_seen.resize(cols * rows)
	_seen.fill(0)
	_stamp = 0
	for a: PackedInt32Array in [_v_seen, _v_dist, _v_owner, _v_queue]:
		a.resize(cols * rows)
	_v_seen.fill(0)
	_v_stamp = 0
	bikes.clear()
	_turns = [[], []]
	elapsed = 0.0
	rate = START_RATE
	_progress = 0.0
	var count := 2 if duel else bot_count + 1
	if duel:
		_place_duel()
	else:
		_place_circle(count, level)
	queue_redraw()


## Snake : la moto part au milieu vers la droite, avec un mur de 5 cases.
func setup_snake() -> void:
	rng.randomize()
	snake = true
	duel = false
	humans = 1
	cols = SNAKE_COLS
	rows = SNAKE_ROWS
	grid.resize(cols * rows)
	grid.fill(0)
	bikes.clear()
	_turns = [[], []]
	elapsed = 0.0
	_progress = 0.0
	eaten = 0
	length = SNAKE_START_LENGTH
	rate = SNAKE_RATE
	_add_bike(0, Vector2i(cols / 4, rows / 2), Vector2i.RIGHT, 1)
	body = [bikes[0].pos]
	_place_orb()
	queue_redraw()


## Une nouvelle orbe sur une case libre, au hasard.
func _place_orb() -> void:
	for attempt in 300:
		var cell := Vector2i(rng.randi_range(1, cols - 2), rng.randi_range(1, rows - 2))
		if grid[_index(cell)] == 0:
			orb = cell
			return
	for i in grid.size():   # presque plein : la première case libre
		if grid[i] == 0:
			orb = Vector2i(i % cols, i / cols)
			return


## Snake : un pas. Le mur suit la moto et ne garde que « length » cases ;
## la case que la queue quitte ce pas-ci est déjà libre.
func _tick_snake() -> void:
	var bike := bikes[0]
	if not _turns[0].is_empty():
		_turn(bike, _turns[0].pop_front())
	var next := bike.pos + bike.dir
	var tail := body[0]
	var tail_moves := body.size() >= length
	var inside := next.x >= 0 and next.y >= 0 and next.x < cols and next.y < rows
	if not inside or (grid[_index(next)] != 0 and not (tail_moves and next == tail)):
		_kill(0)
		return
	if tail_moves:
		grid[_index(tail)] = 0
		body.pop_front()
	bike.pos = next
	grid[_index(next)] = 1
	body.append(next)
	if next == orb:
		eaten += 1
		length += SNAKE_GROW
		rate = minf(SNAKE_RATE + SNAKE_RATE_GAIN * eaten, SNAKE_MAX_RATE)
		_place_orb()


## Arène : le joueur et les bots en cercle, tous dans le même sens de rotation,
## donc personne ne part face à quelqu'un. Le cercle tourne d'un angle au hasard,
## sa taille et le sens de rotation changent aussi, et chacun bouge un peu.
func _place_circle(count: int, level: int) -> void:
	var center := Vector2(cols, rows) / 2.0
	var offset := rng.randf() * TAU
	var radius := rng.randf_range(0.28, 0.40)
	var turn := 1.0 if rng.randf() < 0.5 else -1.0
	for i in count:
		var angle := offset + TAU * (i + rng.randf_range(-0.15, 0.15)) / count
		var spot := center + Vector2(cos(angle) * cols, sin(angle) * rows) * radius
		var tangent := Vector2(-sin(angle), cos(angle)) * turn
		var pos := Vector2i(spot.round())
		while grid[_index(pos)] != 0:   # deux départs sur la même case : on décale
			pos.x = (pos.x + 1) % cols
		var dir := Vector2i(signi(roundi(tangent.x * 10)), 0)
		if absf(tangent.x) <= absf(tangent.y):
			dir = Vector2i(0, signi(roundi(tangent.y * 10)))
		_add_bike(i, pos, dir, level)


## Duel : le joueur 1 part d'une case au hasard dans la moitié gauche, dans un
## sens au hasard, avec de la place devant lui. Le joueur 2 est son reflet exact
## (demi-tour autour du centre) : même distance aux murs, partie équitable.
func _place_duel() -> void:
	var dirs: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	var pos := Vector2i(cols / 4, rows / 2)
	var dir := Vector2i.UP
	for attempt in 100:
		pos = Vector2i(rng.randi_range(cols * 15 / 100, cols * 40 / 100),
				rng.randi_range(rows * 20 / 100, rows * 80 / 100))
		dir = dirs[rng.randi() % 4]
		var mirror := Vector2i(cols - 1, rows - 1) - pos
		var ahead := pos + dir * 8   # au moins 8 cases libres devant
		var room := ahead.x >= 2 and ahead.x < cols - 2 and ahead.y >= 2 and ahead.y < rows - 2
		# Pas de face-à-face : sur la même ligne (ou colonne), personne ne fonce vers l'autre
		var facing := (pos.y == mirror.y and dir.y == 0) or (pos.x == mirror.x and dir.x == 0)
		if room and not facing:
			break
	_add_bike(0, pos, dir, 1)
	_add_bike(1, Vector2i(cols - 1, rows - 1) - pos, -dir, 1)


func _add_bike(i: int, pos: Vector2i, dir: Vector2i, level: int) -> void:
	var bike := Bike.new()
	bike.pos = pos
	bike.dir = dir
	bike.color = COLORS[i]
	bike.level = level
	bike.corners.append(bike.pos)
	grid[_index(bike.pos)] = i + 1
	bikes.append(bike)


## side = 1 pour gauche, -1 pour droite ; player = 0 (bas) ou 1 (haut, en duel).
func queue_turn(side: int, player := 0) -> void:
	if player < humans and _turns[player].size() < 2:
		_turns[player].append(side)


func step(delta: float) -> void:
	elapsed += delta
	if not snake:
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
	if snake:
		return not player_alive()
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
	if snake:
		_tick_snake()
		return
	for p in humans:
		if bikes[p].alive and not _turns[p].is_empty():
			_turn(bikes[p], _turns[p].pop_front())
	_tick_usec = 0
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
	var t0 := Time.get_ticks_usec()
	_think_level(bike)
	var spent := Time.get_ticks_usec() - t0
	think_usec += spent
	_tick_usec += spent


func _think_level(bike: Bike) -> void:
	if bike.level >= 3:
		# Garde-fou pour l'iPhone : si les bots ont déjà beaucoup calculé
		# pendant ce pas (arène pleine d'experts), celui-ci joue comme le
		# bot difficile : pas plus lent que le niveau difficile, jamais plus faible.
		if _tick_usec > EXPERT_BUDGET:
			_think_hard(bike)
		else:
			_think_expert(bike)
		return
	if bike.level >= 2:
		_think_hard(bike)
		return
	_think_normal(bike)


## Bot facile ou normal (voir _think).
func _think_normal(bike: Bike) -> void:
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


## Bot expert, inspiré des meilleurs bots Tron (Google AI Challenge 2010, Tron
## Battle de CodinGame) : il ne regarde pas seulement la place libre, il se bat
## pour le territoire. Contre l'adversaire le plus proche, il essaie ses 3 coups,
## et pour chacun les 3 réponses de l'adversaire (minimax sur 2 coups) ; chaque
## position est notée par le diagramme de Voronoi : les cases qu'il atteint avant
## l'adversaire, moins celles que l'adversaire atteint avant lui.
## Loin de tout le monde, ou une fois séparé (chacun dans sa zone), il joue comme
## le bot difficile, qui remplit très bien sa zone en longeant les murs.
func _think_expert(bike: Bike) -> void:
	var opp: Bike = null
	var best_dist := EXPERT_RANGE + 1
	for other in bikes:
		if other != bike and other.alive:
			var d := absi(other.pos.x - bike.pos.x) + absi(other.pos.y - bike.pos.y)
			if d < best_dist:
				best_dist = d
				opp = other
	if opp == null:
		_think_hard(bike)
		return
	_voronoi(bike.pos, opp.pos)
	if not _v_touch:
		_think_hard(bike)   # séparés : il ne reste qu'à bien remplir sa zone
		return
	var best_side := 0
	var best_score := -INF
	for side: int in [0, 1, -1]:
		var dir := bike.dir if side == 0 else _rotated(bike.dir, side)
		var mine := bike.pos + dir
		if not _free(mine):
			continue
		var worst := INF
		for oside: int in [0, 1, -1]:
			var odir := opp.dir if oside == 0 else _rotated(opp.dir, oside)
			var theirs := opp.pos + odir
			var value: float
			if theirs == mine:
				value = -400.0                  # face à face : les deux explosent
			elif not _free(theirs):
				continue                        # l'adversaire ne jouera pas ça
			else:
				value = float(_voronoi(mine, theirs))
			worst = minf(worst, value)
		if worst == INF:
			worst = 2000.0                      # l'adversaire n'a plus aucune issue
		var score := worst + rng.randf() * 0.5
		if side == 0:
			score += 1.0
		if _near_head_except(bike, opp, mine):
			score -= 300.0
		if score > best_score:
			best_score = score
			best_side = side
	if best_side != 0:
		_turn(bike, best_side)


## Voronoi : on part des deux têtes à la fois ; chaque case libre revient à celui
## qui l'atteint en premier (à égalité : à personne). Renvoie mes cases moins les
## siennes. Les deux cases de départ sont considérées comme occupées par chacun.
## Met aussi _v_touch à vrai si les deux zones se touchent.
func _voronoi(a: Vector2i, b: Vector2i) -> int:
	_v_stamp += 1
	var s := _v_stamp
	_v_touch = false
	var head := 0
	var tail := 0
	var mine := 0
	var theirs := 0
	var starts := [a, b]
	for k in 2:
		var cell: Vector2i = starts[k]
		var i := _index(cell)
		_v_seen[i] = s
		_v_dist[i] = 0
		_v_owner[i] = k + 1
		_v_queue[tail] = i
		tail += 1
	var size := grid.size()
	while head < tail and tail < VORONOI_LIMIT:
		var i := _v_queue[head]
		head += 1
		var owner := _v_owner[i]
		if owner == 3:
			continue
		var d := _v_dist[i] + 1
		var x := i % cols
		# Les 4 voisins, écrits à la main : c'est la boucle la plus chaude du jeu
		for k in 4:
			var n: int
			if k == 0:
				n = i - cols
				if n < 0:
					continue
			elif k == 1:
				n = i + cols
				if n >= size:
					continue
			elif k == 2:
				if x == 0:
					continue
				n = i - 1
			else:
				if x == cols - 1:
					continue
				n = i + 1
			if _v_seen[n] == s:
				var other := _v_owner[n]
				if other != owner:
					_v_touch = true
					if _v_dist[n] == d and other != 3:
						# atteinte en même temps par les deux : à personne
						if other == 1:
							mine -= 1
						else:
							theirs -= 1
						_v_owner[n] = 3
				continue
			if grid[n] != 0:
				continue
			_v_seen[n] = s
			_v_dist[n] = d
			_v_owner[n] = owner
			_v_queue[tail] = n
			tail += 1
			if owner == 1:
				mine += 1
			else:
				theirs += 1
	return mine - theirs


func _near_head_except(bike: Bike, ignored: Bike, cell: Vector2i) -> bool:
	for other in bikes:
		if other != bike and other != ignored and other.alive and absi(other.pos.x - cell.x) + absi(other.pos.y - cell.y) <= 1:
			return true
	return false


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
	var room := size - Vector2(2 * margin_x, 0)
	var s := minf(room.x / cols, room.y / rows)
	var o := (size - Vector2(cols, rows) * s) / 2.0
	var board := Rect2(o, Vector2(cols, rows) * s)
	draw_rect(board, Color("030d14"))
	var line := Color("0e2f3b")
	for x in range(4, cols, 4):
		draw_line(o + Vector2(x, 0) * s, o + Vector2(x, rows) * s, line, 1.0)
	for y in range(4, rows, 4):
		draw_line(o + Vector2(0, y) * s, o + Vector2(cols, y) * s, line, 1.0)

	if snake:
		_draw_snake(o, s, board)
		return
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
	var text := "ARENA   •   Bots alive: %d / %d   •   %d km/h   •   %02d:%02d" % [bots_alive(),
			bikes.size() - 1, speed_kmh(), int(elapsed) / 60, int(elapsed) % 60]
	draw_string(font, o + Vector2(10, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MUTED)


## Duel : le score de chaque joueur, au milieu de sa bande de boutons, en
## points : un point plein par manche gagnée, un rond vide par manche à gagner.
func _draw_duel_scores(board: Rect2, font: Font) -> void:
	var xs := [margin_x / 2.0, size.x - margin_x / 2.0]
	var gap := 18.0
	for p in 2:
		var color: Color = COLORS[p]
		var first: float = xs[p] - gap * (target - 1) / 2.0
		for n in target:
			var center := Vector2(first + gap * n, size.y / 2.0)
			if n < scores[p]:
				draw_circle(center, 6.5, color)
			else:
				draw_arc(center, 6.0, 0.0, TAU, 24, Color(color, 0.6), 1.5, true)


## Snake : l'orbe qui pulse, le mur de lumière et la moto, puis le score.
func _draw_snake(o: Vector2, s: float, board: Rect2) -> void:
	var pulse := 0.5 + 0.5 * sin(elapsed * 6.0)
	var orb_center := o + (Vector2(orb) + Vector2(0.5, 0.5)) * s
	draw_circle(orb_center, s * (0.9 + 0.3 * pulse), Color(ORB, 0.18))
	draw_circle(orb_center, s * 0.42, ORB)
	var bike := bikes[0]
	var alpha := 1.0 if bike.alive else bike.fade
	if alpha > 0.0 and not body.is_empty():
		var points := PackedVector2Array()
		for c in body:
			points.append(o + (Vector2(c) + Vector2(0.5, 0.5)) * s)
		var moving := bike.alive and not is_over()
		points.append(o + (Vector2(bike.pos) + Vector2(bike.dir) * (_progress if moving else 0.0) + Vector2(0.5, 0.5)) * s)
		if points.size() >= 2:
			draw_polyline(points, Color(bike.color, 0.25 * alpha), s * 1.3)   # halo
			draw_polyline(points, Color(bike.color, 0.9 * alpha), s * 0.55)
		if bike.alive:
			draw_circle(points[-1], s * 0.75, bike.color.lightened(0.5))
	draw_rect(board, CYAN, false, 2.0)
	var text := "SNAKE   •   Score: %d   •   Length: %d   •   %d km/h" % [eaten, length, speed_kmh()]
	draw_string(ThemeDB.fallback_font, o + Vector2(10, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, MUTED)
