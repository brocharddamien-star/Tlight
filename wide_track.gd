extends "res://corridor.gd"
## Rallye, sous-mode COULOIR : 40 niveaux de 30 s à 1000 km/h, sur une piste
## de plus en plus étroite d'un niveau à l'autre (9 cases de large au niveau 1,
## 0,6 au niveau 30) ; du 31 au 40, elle reste à 0,6 mais tourne de plus en plus.
##
## La piste est une suite de tronçons droits, en zigzag : on monte, on part à
## gauche ou à droite, on remonte... Elle ne redescend jamais, et chaque montée
## est plus longue que la piste n'est large, donc deux tronçons ne se touchent
## jamais, même quand elle est très large.
##
## Les cases de `cells` suivent le milieu de la piste, en quarts de case (pour
## que la largeur change en douceur) ; les annonces de virages s'en servent comme
## dans le rallye. La moto, elle, roule où elle veut entre les murs.

const FINE := 4                  # quarts de case par case
const STEP_TIME := 20.0          # la piste rétrécit toutes les 20 secondes...
# ... de moins en moins à chaque fois, en cases (une case = 16 unités, la moto en fait 0,44)
# (au minimum au bout de 5 minutes : 15 paliers de 20 s ; 0,6 case = environ
# 0,1 s pour réussir un virage à 1000 km/h, plus étroit serait injouable)
const WIDTHS: Array[float] = [9.0, 7.92, 6.91, 5.98, 5.12, 4.33, 3.62, 2.99, 2.43, 1.94, 1.53, 1.2, 0.94, 0.75, 0.64, 0.6]
const START_KMH := 800.0
const END_KMH := 1000.0
const RAMP_TIME := 300.0         # de 800 à 1000 km/h en 5 minutes, puis on n'accélère plus
const TWIST_START := 300.0       # après 5 minutes, les lignes droites raccourcissent...
const TWIST_TIME := 120.0        # ... jusqu'à leur plus court 2 minutes plus tard
const TWIST_MIN := 0.3           # (30 % de leur longueur, et jamais moins de 1,5 case)
const LEVEL_KMH := 1000.0        # niveaux : vitesse fixe
const NARROW_LEVELS := 30        # niveaux où la piste rétrécit (de 9 à 0,6 case)
const AHEAD := 55.0              # cases de piste construites devant la moto
const BEHIND := 3.0              # ... et derrière elle

## Un tronçon : de `a` à `b` (en cases), demi-largeur `half` (en cases),
## cases `start` à `start + length` de `cells`.
var runs: Array[Dictionary] = []
var _gen_time := 0.0             # temps estimé où la moto arrive au bout de la piste générée
var _now := 0.0                  # vrai temps de jeu, donné par set_time
var level := 0                   # niveau joué (0 : pas de niveau, la piste rétrécit avec le temps)
var _kmh_per_unit := 12.0
var _cell_size := 16.0


func _init(kmh_per_unit := 12.0, cell_size := 16.0, level_number := 0) -> void:
	super._init(true)
	_kmh_per_unit = kmh_per_unit
	_cell_size = cell_size
	level = level_number
	cells = [Vector2i.ZERO]
	index = {}
	_dir = Vector2i.UP
	_add_run(Vector2i.UP, 10.0)   # première ligne droite, pour se lancer


static func kmh_at(time: float) -> float:
	return lerpf(START_KMH, END_KMH, clampf(time / RAMP_TIME, 0.0, 1.0))


## Largeur de la piste d'un niveau, en cases : de 9 au niveau 1 à 0,6 au
## niveau 30, en rétrécissant de moins en moins ; puis 0,6.
static func level_width(number: int) -> float:
	var t := clampf(float(number - 1) / (NARROW_LEVELS - 1), 0.0, 1.0)
	return 0.6 + 8.4 * (1.0 - t) * (1.0 - t)


## Niveaux 31 à 40 : les lignes droites raccourcissent (100 % au 30, 30 % au 40).
static func level_twist(number: int) -> float:
	return clampf(1.0 - float(number - NARROW_LEVELS) / 10.0 * (1.0 - TWIST_MIN), TWIST_MIN, 1.0)


static func width_at(time: float) -> float:
	return WIDTHS[mini(int(time / STEP_TIME), WIDTHS.size() - 1)]


func extend_to(count: int) -> void:
	while cells.size() < count:
		_add_next_run()


## Centre de la case fine `c`, en cases : la case 0 est le centre de la case (0, 0).
func point(c: Vector2i) -> Vector2:
	return Vector2(0.5, 0.5) + Vector2(c) / FINE


## Le vrai chrono décide de la largeur : quand il passe un palier, tous les
## tronçons pas encore atteints (après celui de la moto) rétrécissent d'un coup.
## La piste ne peut qu'y gagner de la place entre ses tronçons.
func set_time(now: float, bike_rank: int) -> void:
	_now = now
	var half := width_at(now) / 2.0
	for k in range(run_of(bike_rank) + 1, runs.size()):
		runs[k].half = minf(runs[k].half, half)


## Largeur d'un nouveau tronçon : celle du moment où la moto devrait y arriver,
## sans jamais être plus large que maintenant.
func _width_for_new_run() -> float:
	if level > 0:
		return level_width(level)
	return width_at(maxf(_gen_time, _now))


func _add_next_run() -> void:
	var width := _width_for_new_run()
	# Après 5 minutes : des lignes droites de plus en plus courtes, donc de plus en plus de virages
	var t := maxf(_gen_time, _now)
	var twist := clampf(1.0 - (t - TWIST_START) / TWIST_TIME * (1.0 - TWIST_MIN), TWIST_MIN, 1.0)
	if level > 0:
		twist = level_twist(level)
	if _dir == Vector2i.UP:
		_dir = Vector2i.LEFT if rng.randi() % 2 == 0 else Vector2i.RIGHT
		var length := rng.randf_range(maxf(width, 4.0), maxf(width, 4.0) + 6.0) * twist
		_add_run(_dir, maxf(length, 1.5))
	else:
		_dir = Vector2i.UP
		# Une montée plus longue que la piste n'est large : les tronçons
		# horizontaux du dessus et du dessous ne se touchent pas
		var length := rng.randf_range(width + 2.0, width + 6.0) * twist
		_add_run(_dir, maxf(length, maxf(width + 1.0, 1.5)))


func _add_run(dir: Vector2i, length_cells: float) -> void:
	var width := _width_for_new_run()
	var steps := maxi(roundi(length_cells * FINE), FINE)
	var start := cells.size() - 1
	var a: Vector2i = cells[-1]
	for k in steps:
		cells.append(cells[-1] + dir)
	runs.append({a = point(a), b = point(cells[-1]), half = width / 2.0, start = start, length = steps, dir = Vector2(dir)})
	var units := steps * _cell_size / FINE
	_gen_time += units / (kmh_at(_gen_time) / _kmh_per_unit)


## Le rectangle couvert par un tronçon (ses deux bouts compris), en cases.
func run_rect(run: Dictionary) -> Rect2:
	var lo: Vector2 = run.a.min(run.b)
	var hi: Vector2 = run.a.max(run.b)
	var half: float = run.half
	return Rect2(lo - Vector2(half, half), hi - lo + Vector2(half, half) * 2.0)


func run_of(i: int) -> int:
	var k := runs.size() - 1
	while k > 0 and runs[k].start > i:
		k -= 1
	return k


## Rang (dans `cells`) du point `p` (en cases) sur la piste, près du rang `near` :
## sa projection sur le milieu du tronçon où il se trouve. -1 s'il est hors piste.
func rank_at(p: Vector2, near: int) -> int:
	var best := -1
	var k0 := run_of(near)
	for k in range(maxi(k0 - 2, 0), mini(k0 + 3, runs.size())):
		var run := runs[k]
		if not run_rect(run).grow(0.05).has_point(p):
			continue
		var along: float = (p - run.a).dot(run.dir) * FINE
		var r: int = run.start + clampi(roundi(along), 0, run.length)
		best = maxi(best, r)
	return best


## Murs autour de la moto (`first` est son rang). Ce sont les bords de la
## réunion des rectangles des tronçons proches : on la découpe en petite grille
## sur les bords de ces rectangles, puis on garde chaque côté de case couverte
## qui touche une case vide. Un tronçon de plus, devant, sert seulement à ne pas
## fermer la piste au loin.
func walls_between(first: int, _last: int) -> Array[Vector4]:
	var lo := maxi(first - roundi(BEHIND * FINE), 0)
	extend_to(first + roundi((AHEAD + 20.0) * FINE))
	var k_lo := run_of(lo)
	var k_hi := run_of(first + roundi(AHEAD * FINE))
	var rects: Array[Rect2] = []
	for k in range(k_lo, k_hi + 2):
		rects.append(run_rect(runs[k]))
	var shown := k_hi - k_lo + 1   # les derniers rectangles ne sont là que pour ouvrir le bout
	var xs: Array[float] = []
	var ys: Array[float] = []
	for r in rects:
		for x in [r.position.x, r.end.x]:
			if not xs.has(x): xs.append(x)
		for y in [r.position.y, r.end.y]:
			if not ys.has(y): ys.append(y)
	xs.sort()
	ys.sort()
	# 0 = vide, 1 = piste montrée, 2 = piste au-delà (ni mur, ni sol)
	var nx := xs.size() - 1
	var ny := ys.size() - 1
	var cover := PackedInt32Array()
	cover.resize(nx * ny)
	for i in nx:
		for j in ny:
			var center := Vector2((xs[i] + xs[i + 1]) / 2.0, (ys[j] + ys[j + 1]) / 2.0)
			var value := 0
			for n in rects.size():
				if rects[n].has_point(center):
					value = 1 if n < shown else 2
					if value == 1:
						break
			cover[i * ny + j] = value
	var walls: Array[Vector4] = []
	for i in nx:
		for j in ny:
			if cover[i * ny + j] != 1:
				continue
			if i == 0 or cover[(i - 1) * ny + j] == 0:
				walls.append(Vector4(xs[i], ys[j], xs[i], ys[j + 1]))
			if i == nx - 1 or cover[(i + 1) * ny + j] == 0:
				walls.append(Vector4(xs[i + 1], ys[j], xs[i + 1], ys[j + 1]))
			if j == 0 or cover[i * ny + j - 1] == 0:
				walls.append(Vector4(xs[i], ys[j], xs[i + 1], ys[j]))
			if j == ny - 1 or cover[i * ny + j + 1] == 0:
				walls.append(Vector4(xs[i], ys[j + 1], xs[i + 1], ys[j + 1]))
	return walls


## Largeur de la piste là où est la moto, en cases.
func width_near(i: int) -> float:
	return runs[run_of(i)].half * 2.0
