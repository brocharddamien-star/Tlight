extends Node3D
## Tlight, trois modes :
## - labyrinthe : 30 niveaux. Sortir du labyrinthe sans toucher ni les murs,
##   ni son propre mur de lumière, avant que la moto n'aille trop vite ;
## - survie : un couloir sans fin et sans embranchement, de plus en plus vite.
##   Tenir le plus longtemps possible. Pas de carte ;
## - arène : vue de dessus, contre 1 à 7 bots. Le dernier en vie gagne.
## Flèches gauche / droite (ou boutons à l'écran) = quart de tour.

const Maze := preload("res://maze.gd")
const MapView := preload("res://map_view.gd")
const CircuitMap := preload("res://circuit_map.gd")
const Corridor := preload("res://corridor.gd")
const CallIcon := preload("res://call_icon.gd")
const Arena := preload("res://arena.gd")
const Leaderboards := preload("res://leaderboards.gd")
const Store := preload("res://store.gd")

enum State { MENU, COUNTDOWN, PLAYING, LOST, WON }
enum Mode { LABYRINTH, SURVIVAL, ARENA, DUEL, SNAKE }

# Mode survie : vitesse de départ, et durée qui joue le rôle du « chemin idéal »
# dans speed_at (x2,3 après 30 s, x4,6 après 60 s).
const SURVIVAL_SPEED := 10.0
const SURVIVAL_RAMP := 30.0
# Sous-mode NIVEAU : 40 niveaux façon rallye, à vitesse fixe (voir track_kmh),
# il faut tenir TRACK_TIME secondes pour réussir.
const TRACK_LEVELS := 40
const TRACK_KMH_STEP := 100.0    # niveaux 1 à 11 : 100 km/h de plus à chaque niveau
const TRACK_FAST_LEVEL := 11     # après lui : +10 km/h par niveau (1390 km/h au 40), et plus de demi-tours d'affilée
const TRACK_TIME := 30.0
# Circuits du rallye : une boucle fermée, 10 tours, un peu plus vite à chaque tour.
# Chaque circuit : des déplacements en cases depuis le départ (U haut, D bas,
# L gauche, R droite) ; il part vers le haut et revient au départ par en dessous.
const CIRCUITS: Array[String] = [
	"U4 R8 D8 L8 U4",
	"U5 R4 D2 R4 U2 R4 D10 L12 U5",
	"U6 R2 D4 R2 U4 R2 D4 R2 U4 R3 D10 L11 U4",
	"U3 R3 U3 R3 U3 R3 D12 L9 U3",
	"U3 L3 U3 R3 U3 R3 D3 R3 D3 L3 D4 L3 U1",  # en croix
	"U4 R2 U3 R3 D2 R3 U4 R3 D4 R2 D3 L3 D3 L2 U2 L4 D3 L4 U2",  # en dents de scie
	"U2 R1 U2 L1 U2 R2 D1 R1 U1 R2 D1 R1 U1 R2 D2 L1 D2 R1 D2 L1 D2 L2 U1 L1 D1 L2 U1 L1 D1 L1 U2",  # chicanes partout, 2 cases droites au plus
	"U3 R2 U3 L2 U3 R2 U3 R3 D3 L2 D3 R2 D3 L2 D4 L3 U1",  # serpent, haut et étroit
	"U2 R2 U2 R2 U2 R2 U2 R3 D3 L2 D2 L2 D2 L2 D2 L3 U1",  # escalier en diagonale, aller et retour
	"U3 L2 U3 L2 U3 L4 D2 L2 D2 L2 D3 R3 D2 R3 D2 R3 U1 R3 U1",  # dans l'autre sens, tout en escaliers
]
const CIRCUIT_LAPS := 10
const CIRCUIT_LAP_GAIN := 1.07    # chaque tour : 7 % plus vite que le précédent (x1,84 au 10e)
const FREE_CIRCUITS := 3
const CORRIDOR_BEHIND := 3   # cases de couloir gardées derrière la moto
const CORRIDOR_AHEAD := 25   # cases de couloir construites devant elle
const FLOOR_SIZE := 800.0    # sol du mode survie, qui suit la moto

# Accélération : r = temps écoulé / temps du chemin idéal à la vitesse de départ.
# vitesse = départ * (1 + ACCEL_A * r + ACCEL_B * r²) : x2,3 pour r = 1,
# x4,6 pour r = 2. Augmenter ces deux valeurs pour durcir le jeu.
const ACCEL_A := 0.8
const ACCEL_B := 0.5
const MAX_SPEED := 100.0
const MAX_MOVE := 0.25       # déplacement maximal entre deux tests de collision
const COUNTDOWN := 3.0       # le temps de lire la carte avant le départ
const KMH_PER_UNIT := 12.0   # pour l'affichage : 10 unités/s = 120 km/h
const CELL := 16.0           # taille d'une case du labyrinthe
const GRID_STEP := 2.0       # espacement des lignes au sol

const WALL_HEIGHT := 4.0
const WALL_HALF := 0.15      # demi-épaisseur des murs du labyrinthe
const TRAIL_HEIGHT := 1.1
const TRAIL_LIFETIME := 20.0 # durée de vie du mur de lumière, en secondes
const TRAIL_HALF := 0.06     # demi-épaisseur du mur de lumière

const BIKE_NOSE := 0.9       # distance du centre à l'avant de la moto
const BIKE_HALF_WIDTH := 0.25

const CAM_DISTANCE := 7.0
const CAM_HEIGHT := 3.0
const CAM_FOV := 70.0
const LEVELS_PER_PAGE := 10
# Version gratuite (iPhone) : le reste s'achète une fois, voir store.gd
const FREE_MAZE_LEVELS := 5
const FREE_TRACK_LEVELS := 5
const FREE_SURVIVAL_TIME := 60.0
const FREE_MAX_BOTS := 3
const FREE_BOT_LEVEL := 1         # jusqu'à NORMAL
const MAZE_SECTION := "labyrinthe_v2"   # à changer si on modifie les labyrinthes
const VIEW_SHARE := 2.0 / 3.0   # part de l'écran occupée par la vue 3D

const CYAN := Color("3fe6ff")
const ORANGE := Color("ff9a3c")
const YELLOW := Color("ffe14d")
const PINK := Color("ff5ce1")
const GREEN := Color("5dff9a")
const RED := Color("ff4d5e")
const TEXT := Color("e6f6ff")
const MUTED := Color("9db4c2")
const PANEL := Color("050b10")
const BORDER := Color("12303d")

var state := State.MENU
var mode := Mode.LABYRINTH
var level := 1
var maze: Maze
var corridor: Corridor
var corridor_index := 0            # rang de la case du couloir où est la moto
var corridor_root: Node3D          # murs du morceau de couloir affiché
var endless_floor: Node3D
var base_speed := 10.0
var distance := 0.0
var elapsed := 0.0
var countdown := 0.0
var speed := 0.0
var ideal_time := 1.0              # chemin idéal parcouru à la vitesse de départ

var records_path := "user://records.cfg"
var unlocked := 1                  # niveau ouvert même sans record (voir _load_records)
var records := {}                  # niveau -> meilleur temps en secondes
var survival_record := 0.0         # plus longue survie en solo, en secondes
var rally := true                  # le couloir annonce ses virages (toujours vrai désormais)
var circuit := false                # rallye : sous-mode CIRCUIT (prioritaire sur track_levels)
var circuit_level := 1
var circuit_lap := 0                # tours déjà bouclés
var circuit_done := {}              # circuit réussi -> meilleur temps des 10 tours
var circuit_map: CircuitMap
var track_levels := false          # survie : SURVIE (sans fin) ou NIVEAU (40 niveaux de 30 s)
var track_level := 1               # niveau choisi en sous-mode NIVEAU
var track_done := {}               # niveaux réussis en sous-mode NIVEAU
var rally_record := 0.0            # plus longue survie (sous-mode SURVIE, virages annoncés)
var call_box: Control             # rallye : annonce du prochain virage...
var call_icon: CallIcon            # ... avec son icône
var music: AudioStreamPlayer       # survie : escalier sans fin (tools/make_music.py)
var arena_wins := {}               # clé (bots et niveau) -> victoires
var snake_record := 0              # snake : le plus d'orbes mangées en une partie
var bot_count := 3
var bot_level := 1                 # 0 facile, 1 normal, 2 difficile, 3 expert
var arena: Arena
var leaderboards: Leaderboards     # classements Game Center (iPhone)
var store: Store                   # achat de la version complète (iPhone)
var offer_open := false            # l'écran d'achat est affiché
var unlock_button: Button          # menu : UNLOCK ALL, avec le prix
var offer_status: Label            # message de l'écran d'achat
var free_limit_hit := false        # la partie s'arrête à une limite de la version gratuite
var turn_buttons: Array[Button] = []
var duel_target := 3               # duel : manches à gagner (1, 3 ou 5)
var duel_pads: Array[Control] = [] # duel : gauche J1, droite J1, gauche J2, droite J2
var duel_arrows: Array[Line2D] = []
var duel_vs_bot := false           # duel contre le bot expert (joueur 2 = bot)
const DUEL_BAND := 110.0           # duel : largeur des bandes de boutons, à gauche et à droite

var bike: Node3D
var camera: Camera3D
var cam_yaw := 0.0
var direction := Vector3.FORWARD   # vers le haut de la carte au départ

var level_root: Node3D             # sol, murs et sortie du niveau affiché
var wall_rects: Array[Rect2] = []
var trail_points: Array[Vector2] = []          # bout du mur puis chaque virage (x, z)
var trail_meshes: Array[MeshInstance3D] = []   # un pan de mur par ligne droite
var trail_root: Node3D
var trail_material: StandardMaterial3D

var map_view: MapView
var map_panel: Control
var info_panel: Control
var level_label: Label
var countdown_label: Label
var record_label: Label            # record personnel, suivi du rang Game Center (iPhone)
var world_best_label: Label        # n°1 mondial dans Game Center, avec son pseudo (iPhone)
var world_best_title: Label
var chrono_label: Label
var speed_label: Label
var overlay: ColorRect
var overlay_box: VBoxContainer
var level_buttons: Array[Button] = []
var level_page := 0                # page affichée dans la grille des niveaux
var page_buttons: Array[Button] = []   # flèches page précédente / suivante
var start_button: Button
var mode_buttons: Array[Button] = []


func _ready() -> void:
	trail_material = _neon_material(Color(ORANGE, 0.6), 1.5)
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_make_environment()
	_make_bike()
	_make_camera()
	_make_ui()
	get_viewport().size_changed.connect(_update_projection)
	_update_projection()
	store = Store.new()
	_load_records()
	add_child(store)
	store.owned_changed.connect(_on_full_version_changed)
	store.price_changed.connect(_on_price_changed)
	store.purchase_done.connect(_on_purchase_done)
	store.restore_done.connect(_on_restore_done)
	_make_music()
	leaderboards = Leaderboards.new()
	add_child(leaderboards)
	leaderboards.connected.connect(_on_game_center)
	leaderboards.scores_changed.connect(_update_infos)
	level = _first_unbeaten_level()
	show_menu()


## Musique du mode survie : une boucle lente de 18 s qui semble monter sans fin.
func _make_music() -> void:
	music = AudioStreamPlayer.new()
	music.stream = load("res://music.wav")   # en boucle : voir music.wav.import
	music.volume_db = -6.0
	add_child(music)


## Plus la moto va vite, plus la musique va vite (et monte).
func _update_music() -> void:
	var ratio := speed / base_speed
	music.pitch_scale = clampf(1.0 + 0.04 * (ratio - 1.0), 1.0, 1.25)


## Duel : les deux joueurs touchent l'écran en même temps, donc on lit chaque
## doigt directement (les boutons normaux n'en suivent qu'un à la fois).
func _input(event: InputEvent) -> void:
	if mode != Mode.DUEL or state != State.PLAYING:
		return
	if event is InputEventScreenTouch and event.pressed:
		for k in duel_pads.size():
			if duel_pads[k].get_global_rect().has_point(event.position):
				_duel_turn(k)
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventKey and event.pressed and not event.echo:
		# Au clavier : Q / D (AZERTY) pour le joueur 1, flèches pour le joueur 2
		# (contre le bot : les flèches comme Q / D, pour le joueur 1)
		var keys := {KEY_A: 0, KEY_D: 1, KEY_LEFT: 3, KEY_RIGHT: 2}
		if duel_vs_bot:
			keys = {KEY_A: 0, KEY_D: 2, KEY_LEFT: 0, KEY_RIGHT: 2}
		var key: Key = event.physical_keycode if event.physical_keycode in [KEY_A, KEY_D] else event.keycode
		if keys.has(key):
			_duel_turn(keys[key])
			get_viewport().set_input_as_handled()


## Zone k : 0 / 1 = gauche / droite du joueur 1 (bande de gauche),
## 2 / 3 = gauche / droite du joueur 2 (bande de droite).
## Contre le bot : toute la bande de gauche = gauche, toute celle de droite = droite.
func _duel_turn(k: int) -> void:
	if duel_vs_bot:
		arena.queue_turn(1 if k < 2 else -1, 0)
	else:
		var side := 1 if k % 2 == 0 else -1
		if k / 2 == 1:
			side = -side   # joueur 2 (bleu) : commandes inversées, haut = droite
		arena.queue_turn(side, k / 2)
	var pad := duel_pads[k]
	pad.modulate = Color(1.8, 1.8, 1.8)
	create_tween().tween_property(pad, "modulate", Color.WHITE, 0.2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		turn_left()
	elif event.is_action_pressed("ui_right"):
		turn_right()
	elif event.is_action_pressed("ui_cancel") and state != State.MENU:
		show_menu()


func _physics_process(delta: float) -> void:
	if state == State.COUNTDOWN:
		countdown -= delta
		countdown_label.text = str(ceili(countdown))
		if countdown <= 0.0:
			countdown_label.hide()
			state = State.PLAYING
	elif state == State.PLAYING:
		if mode == Mode.ARENA or mode == Mode.DUEL or mode == Mode.SNAKE:
			_step_arena(delta)
		else:
			step(delta)
	_update_camera(delta)


# --- Déroulement de la partie -------------------------------------------

func show_menu() -> void:
	music.stop()
	if not full_version():
		bot_count = mini(bot_count, FREE_MAX_BOTS)
		bot_level = mini(bot_level, FREE_BOT_LEVEL)
		if not is_unlocked(level):
			level = _first_unbeaten_level()
		if not is_track_unlocked(track_level):
			track_level = 1
	leaderboards.show_access_point(true)
	if mode == Mode.SURVIVAL:
		load_survival()
	elif mode == Mode.ARENA:
		_set_arena_layout(true)
		arena.setup(bot_count, bot_level)
	elif mode == Mode.DUEL:
		_set_arena_layout(true)
		_setup_duel_round()
	elif mode == Mode.SNAKE:
		_set_arena_layout(true)
		arena.setup_snake()
	else:
		load_level(level)
	state = State.MENU
	var subtitle := "Find the exit fast: your bike never stops speeding up!"
	if mode == Mode.SURVIVAL:
		subtitle = "An endless corridor, faster and faster, with turns called ahead. Survive as long as you can!"
		if not full_version():
			subtitle += "\nFree version: the run stops after one minute."
		if track_levels:
			subtitle = "Last %d seconds at a fixed speed: 100 km/h on level 1, 200 on level 2..." % TRACK_TIME
		if circuit:
			subtitle = "%d laps of a closed circuit, a little faster every lap. Finish them all to clear it!" % CIRCUIT_LAPS
	elif mode == Mode.ARENA:
		subtitle = "An empty arena, bots, light walls. Last one alive wins!"
	elif mode == Mode.SNAKE:
		subtitle = "Eat the orbs to grow your light trail. Don't hit the walls or your own tail!"
	elif mode == Mode.DUEL:
		subtitle = "Two players, one phone: player 1 on the left, player 2 on the right."
		if duel_vs_bot:
			subtitle = "Against the expert bot. Left strip: turn left, right strip: turn right."
	_show_overlay("TLIGHT", CYAN, subtitle, 0.85)
	if mode == Mode.SURVIVAL and track_levels:
		# Les 40 niveaux prennent de la place : titre et espaces réduits
		overlay_box.add_theme_constant_override("separation", 6)
		(overlay_box.get_child(0) as Label).add_theme_font_size_override("font_size", 26)
	_add_mode_tabs()
	if mode == Mode.LABYRINTH:
		_add_level_grid()
	elif mode == Mode.ARENA:
		_add_bot_picker()
		_add_level_picker()
		_add_message(_wins_text(), 15, GREEN)
	elif mode == Mode.DUEL:
		_add_duel_picker()
	elif mode == Mode.SNAKE:
		_add_message("Best score: %d" % snake_record, 18, GREEN)
	else:
		_add_survival_picker()
		if circuit:
			_add_circuit_grid()
		elif track_levels:
			_add_track_grid()
		else:
			var best := _format_time(_survival_best()) if _survival_best() > 0.0 else "--"
			_add_message("Personal best: %s" % best, 18, GREEN)
	start_button = _add_button("", start_game)
	start_button.custom_minimum_size.x = 260
	if mode == Mode.LABYRINTH:
		_select_level(level)
	else:
		start_button.text = "START GAME: ARENA"
		if mode == Mode.DUEL:
			start_button.text = "START GAME: DUEL"
		if mode == Mode.SNAKE:
			start_button.text = "START GAME: SNAKE"
		if mode == Mode.SURVIVAL:
			start_button.text = "START GAME: LEVEL %d" % track_level if track_levels else "START GAME: SURVIVAL"
			if circuit:
				start_button.text = "START GAME: CIRCUIT %d" % circuit_level
		start_button.grab_focus()


func _select_bots(count: int) -> void:
	if _paid_only(count, FREE_MAX_BOTS):
		_show_offer()
		return
	bot_count = count
	show_menu()


func _select_mode(new_mode: Mode) -> void:
	if new_mode != mode:
		mode = new_mode
		show_menu()


func start_game() -> void:
	if mode == Mode.SURVIVAL:
		load_survival()   # un nouveau couloir à chaque partie
	elif mode == Mode.ARENA:
		arena.setup(bot_count, bot_level)
	elif mode == Mode.DUEL:
		arena.scores.fill(0)   # nouveau duel
		_setup_duel_round()
	elif mode == Mode.SNAKE:
		arena.setup_snake()
	else:
		_reset()
	free_limit_hit = false
	overlay.hide()
	leaderboards.show_access_point(false)
	call_box.visible = mode == Mode.SURVIVAL
	if mode == Mode.SURVIVAL:
		music.pitch_scale = 1.0
		music.play()
	countdown = COUNTDOWN
	countdown_label.text = str(ceili(countdown))
	countdown_label.show()
	state = State.COUNTDOWN


func next_level() -> void:
	load_level(level + 1)
	start_game()


func load_level(number: int) -> void:
	level = number
	maze = Maze.new(level)
	base_speed = maze.base_speed
	ideal_time = (maze.solution.size() - 1) * CELL / base_speed
	_set_arena_layout(false)
	map_view.visible = true
	circuit_map.visible = false
	_new_level_root()
	_make_floor()
	wall_rects.clear()
	_make_walls(maze.walls, level_root)
	_make_exit()
	map_view.maze = maze
	level_label.text = "MAZE %d / %d" % [level, Maze.LEVELS.size()]
	_show_map(true)
	_reset()


## Mode survie : un couloir tout neuf, construit au fur et à mesure.
func load_survival() -> void:
	corridor = Corridor.new(rally, track_levels and track_level > TRACK_FAST_LEVEL)
	base_speed = SURVIVAL_SPEED
	if track_levels:
		base_speed = track_kmh(track_level) / KMH_PER_UNIT
	circuit_lap = 0
	if circuit:
		corridor.set_circuit(CIRCUITS[circuit_level - 1])
		base_speed = circuit_kmh(circuit_level) / KMH_PER_UNIT
	ideal_time = SURVIVAL_RAMP
	_set_arena_layout(false)
	_new_level_root()
	_make_endless_floor()
	corridor_root = null
	level_label.text = "LEVEL %d / %d · %d km/h" % [track_level, TRACK_LEVELS, roundi(track_kmh(track_level))] if track_levels else "SURVIVAL"
	_show_map(circuit)
	map_view.visible = not circuit
	circuit_map.visible = circuit
	# Avec la carte, le panneau d'infos est deux fois plus court : icône plus petite
	call_icon.custom_minimum_size = Vector2(60, 60) if circuit else Vector2(104, 104)
	if circuit:
		circuit_map.show_loop(corridor.loop)
		_update_lap_label()
	_reset()
	call_box.hide()   # montré au départ, pas sous le menu
	_update_call()


func _new_level_root() -> void:
	if level_root:
		level_root.queue_free()
	level_root = Node3D.new()
	add_child(level_root)


## En arène, plus de vue 3D ni de panneaux : la vue de dessus prend tout l'écran.
func _set_arena_layout(on: bool) -> void:
	arena.visible = on
	var duel := on and mode == Mode.DUEL
	arena.margin_x = DUEL_BAND if duel else 0.0
	for pad in duel_pads:
		pad.visible = duel
	if duel:
		_style_duel_pads()
	for button in turn_buttons:
		button.visible = not duel
	call_box.hide()
	get_viewport().disable_3d = on
	level_label.visible = not on
	map_panel.visible = not on
	info_panel.visible = not on
	var right := 1.0 if on else VIEW_SHARE
	countdown_label.anchor_right = right
	_place_turn_zones(right)


## Pas de carte en survie : le panneau d'infos prend toute la colonne de droite.
func _show_map(visible_map: bool) -> void:
	map_panel.visible = visible_map
	info_panel.anchor_top = 0.5 if visible_map else 0.0


## Vitesse après un certain temps de jeu : elle monte de plus en plus vite.
func speed_at(time: float) -> float:
	if mode == Mode.SURVIVAL and circuit:
		return base_speed * pow(CIRCUIT_LAP_GAIN, circuit_lap)   # fixe pendant un tour
	if mode == Mode.SURVIVAL and track_levels:
		return base_speed   # vitesse fixe, sans accélération
	var ratio := time / ideal_time
	return minf(base_speed * (1.0 + ACCEL_A * ratio + ACCEL_B * ratio * ratio), MAX_SPEED)


func step(delta: float) -> void:
	elapsed += delta
	if mode == Mode.SURVIVAL and circuit:
		var lap := corridor_index / corridor.loop.size()
		if lap >= CIRCUIT_LAPS:
			_win_circuit()
			return
		if lap != circuit_lap:
			circuit_lap = lap
			_update_lap_label()
		circuit_map.move_bike(_flat(bike.position) / CELL)
	elif mode == Mode.SURVIVAL and track_levels and elapsed >= TRACK_TIME:
		_win_track()
		return
	if mode == Mode.SURVIVAL and not track_levels and not circuit and not full_version() and elapsed >= FREE_SURVIVAL_TIME:
		elapsed = FREE_SURVIVAL_TIME
		free_limit_hit = true
		_update_infos()
		_lose("Free version: survival stops after one minute.")
		return
	speed = speed_at(elapsed)
	if mode == Mode.SURVIVAL:
		_update_music()
	distance += speed * delta

	# À grande vitesse, on avance en plusieurs fois pour ne traverser aucun mur
	var moves := ceili(speed * delta / MAX_MOVE)
	for i in moves:
		bike.position += direction * speed * delta / moves
		var cause := _collision()
		if cause != "":
			_lose(cause)
			break
		if mode == Mode.LABYRINTH and maze.exit_rect.has_point(_flat(bike.position) / CELL):
			_win()
			break
		if mode == Mode.SURVIVAL and not _follow_corridor():
			_lose("No U-turns: the corridor only goes forward.")
			break
	_erase_old_trail(delta)
	_update_trail()
	if mode == Mode.LABYRINTH:
		_discover()
	else:
		_follow_floor()
	_update_infos()


func _step_arena(delta: float) -> void:
	arena.step(delta)
	if arena.is_over():
		if mode == Mode.DUEL:
			_end_duel_round()
		elif mode == Mode.SNAKE:
			_end_snake()
		else:
			_end_arena()


## Snake : la partie est finie, le score est le nombre d'orbes mangées.
func _end_snake() -> void:
	state = State.LOST
	var score := arena.eaten
	_show_overlay("GAME OVER", RED, "You ate %d orb%s, for a light trail of %d, in %s." % [score,
			"" if score == 1 else "s", arena.length, _format_time(arena.elapsed)], 0.75)
	if score > snake_record:
		var old := "" if snake_record == 0 else "   (previous: %d)" % snake_record
		snake_record = score
		_save_records()
		_add_message("NEW PERSONAL BEST!" + old, 18, ORANGE)
	else:
		_add_message("Best score: %d" % snake_record, 15, MUTED)
	_add_end_buttons()


# --- Duel ---------------------------------------------------------------

func _setup_duel_round() -> void:
	arena.setup(0, 1, true, duel_vs_bot)
	arena.target = duel_target


func _next_duel_round() -> void:
	_setup_duel_round()
	overlay.hide()
	countdown = COUNTDOWN
	countdown_label.text = str(ceili(countdown))
	countdown_label.show()
	state = State.COUNTDOWN


func _end_duel_round() -> void:
	var w := arena.winner()
	if w >= 0:
		arena.scores[w] += 1
	var names := ["You", "The bot"] if duel_vs_bot else ["Player 1", "Player 2"]
	var score := "%s: %d   •   %s: %d   (first to %d)" % [names[0], arena.scores[0], names[1], arena.scores[1], duel_target]
	if w >= 0 and arena.scores[w] >= duel_target:
		state = State.WON
		var title := "PLAYER %d WINS THE DUEL!" % (w + 1)
		if duel_vs_bot:
			title = "YOU WIN THE DUEL!" if w == 0 else "THE BOT WINS THE DUEL"
		_show_overlay(title, Arena.COLORS[w], score, 0.8)
		_add_end_buttons()
		return
	state = State.LOST
	if w < 0:
		_show_overlay("DRAW", MUTED, "Both bikes crashed: no winner this round.\n" + score, 0.75)
	else:
		var title := "ROUND TO PLAYER %d" % (w + 1)
		if duel_vs_bot:
			title = "ROUND WON!" if w == 0 else "ROUND TO THE BOT"
		_show_overlay(title, Arena.COLORS[w], score, 0.75)
	var next := _add_button("NEXT ROUND", _next_duel_round)
	next.grab_focus()
	_add_button("MENU", show_menu)


## Duel, toujours à deux joueurs : manches gagnantes, 1, 3 ou 5.
func _add_duel_picker() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	overlay_box.add_child(row)
	row.add_child(_label("Wins needed:", 15, TEXT))
	for n in [1, 3, 5]:
		var button := Button.new()
		button.text = str(n)
		button.custom_minimum_size = Vector2(56, 44)
		button.add_theme_font_size_override("font_size", 16)
		var color := ORANGE if n == duel_target else MUTED
		_style_button(button, Color(color, 0.2 if n == duel_target else 0.04), color, 8)
		button.pressed.connect(_select_duel_target.bind(n))
		row.add_child(button)


func _select_duel_vs_bot(on: bool) -> void:
	duel_vs_bot = on
	show_menu()


func _select_duel_target(n: int) -> void:
	duel_target = n
	show_menu()


## Une zone de virage du duel. Chaque joueur tient un côté du téléphone :
## joueur 1 la bande de gauche, joueur 2 celle de droite. Dans chaque bande,
## joueur 1 : en haut = tourner à gauche, en bas = à droite ;
## joueur 2 : l'inverse, en haut = à droite, en bas = à gauche.
func _add_duel_pad(ui: Control, k: int) -> void:
	var player := k / 2
	var left := k % 2 == 0
	var color: Color = Arena.COLORS[player]
	var pad := Panel.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_stylebox_override("panel", _style(Color(color, 0.08), Color(color, 0.6), 1, 12))
	pad.anchor_left = 0.0 if player == 0 else 1.0
	pad.anchor_right = pad.anchor_left
	pad.anchor_top = 0.0 if left else 0.5
	pad.anchor_bottom = 0.5 if left else 1.0
	pad.offset_left = 4 if player == 0 else -DUEL_BAND + 4
	pad.offset_right = DUEL_BAND - 4 if player == 0 else -4
	pad.offset_top = 4 if left else 26
	pad.offset_bottom = -26 if left else -4
	pad.hide()
	# Flèche vers le haut sur le bouton du haut, vers le bas sur celui du bas
	var up := -1.0 if left else 1.0
	var arrow := Line2D.new()
	arrow.points = PackedVector2Array([Vector2(-16, -8 * up), Vector2(0, 8 * up), Vector2(16, -8 * up)])
	arrow.width = 5.0
	arrow.default_color = color
	pad.add_child(arrow)
	pad.resized.connect(func() -> void: arrow.position = pad.size / 2.0)
	ui.add_child(pad)
	duel_pads.append(pad)
	duel_arrows.append(arrow)


## Couleurs et flèches des zones du duel : à deux, chaque joueur a sa bande
## (flèches haut / bas) ; contre le bot, tout est au joueur 1 (orange), bande
## de gauche = gauche, bande de droite = droite.
func _style_duel_pads() -> void:
	for k in duel_pads.size():
		var player := k / 2
		var color: Color = Arena.COLORS[0 if duel_vs_bot else player]
		duel_pads[k].add_theme_stylebox_override("panel", _style(Color(color, 0.08), Color(color, 0.6), 1, 12))
		var arrow := duel_arrows[k]
		arrow.default_color = color
		if duel_vs_bot:
			var side := 1.0 if k < 2 else -1.0
			arrow.points = PackedVector2Array([Vector2(8 * side, -16), Vector2(-8 * side, 0), Vector2(8 * side, 16)])
		else:
			var up := -1.0 if k % 2 == 0 else 1.0
			arrow.points = PackedVector2Array([Vector2(-16, -8 * up), Vector2(0, 8 * up), Vector2(16, -8 * up)])


## Les victoires sont comptées par nombre de bots et par niveau.
func _wins_key() -> String:
	var suffix: String = ["_facile", "", "_difficile", "_expert"][bot_level]
	return "victoires_%d_bots%s" % [bot_count, suffix]


func _wins_text() -> String:
	var many := bot_count > 1
	var level_name: String = ["easy", "normal", "hard", "expert"][bot_level]
	return "Wins against %d %s bot%s: %d" % [bot_count, level_name, "s" if many else "",
			arena_wins.get(_wins_key(), 0)]


func _end_arena() -> void:
	var total := arena.bikes.size()
	var plural := "s" if bot_count > 1 else ""
	if arena.player_alive():
		state = State.WON
		arena_wins[_wins_key()] = arena_wins.get(_wins_key(), 0) + 1
		_save_records()
		_post_scores()
		_show_overlay("VICTORY!", GREEN, "Last one alive against %d bot%s, in %s." % [bot_count, plural,
				_format_time(arena.elapsed)], 0.75)
	elif arena.bots_alive() == 0:
		state = State.LOST
		_show_overlay("DRAW", ORANGE, "You and the last bot crashed at the same time.", 0.75)
	else:
		state = State.LOST
		_show_overlay("GAME OVER", RED, "You finished %s of %d, after %s." % [_ordinal(arena.bots_alive() + 1), total,
				_format_time(arena.elapsed)], 0.75)
	_add_message(_wins_text(), 15, MUTED)
	_add_end_buttons()


func _lose(cause: String) -> void:
	state = State.LOST
	music.stop()
	if mode == Mode.LABYRINTH:
		_show_overlay("GAME OVER", RED, cause, 0.75)
		_add_end_buttons()
		return
	var message := "%s\nYou lasted %s, over %s, up to %d km/h." % [cause, _format_time(elapsed),
			_format_distance(distance), roundi(speed * KMH_PER_UNIT)]
	if circuit:
		_show_overlay("GAME OVER", RED, "%s\nYou crashed on lap %d of %d, circuit %d." % [cause,
				circuit_lap + 1, CIRCUIT_LAPS, circuit_level], 0.75)
		_add_end_buttons()
		return
	if track_levels:
		_show_overlay("GAME OVER", RED, "%s\nYou lasted %s of %d s on level %d." % [cause,
				_format_time(elapsed), TRACK_TIME, track_level], 0.75)
		_add_end_buttons()
		return
	if free_limit_hit:
		_show_overlay("1 MINUTE!", GREEN, message, 0.75)
	else:
		_show_overlay("GAME OVER", RED, message, 0.75)
	var best := _survival_best()
	if elapsed > best:
		var old := "" if best == 0.0 else "   (previous: %s)" % _format_time(best)
		rally_record = elapsed
		_save_records()
		_post_scores()
		_add_message("NEW PERSONAL BEST!" + old, 18, ORANGE)
	else:
		_add_message("Personal best: %s   (%.2f s)" % [_format_time(best), elapsed - best], 15, MUTED)
	_add_end_buttons()


## Sous-mode CIRCUIT : les 10 tours sont bouclés.
func _win_circuit() -> void:
	state = State.WON
	music.stop()
	var best: float = circuit_done.get(circuit_level, 0.0)
	var message := "Circuit %d cleared: %d laps in %s, up to %d km/h." % [circuit_level, CIRCUIT_LAPS,
			_format_time(elapsed), roundi(speed * KMH_PER_UNIT)]
	if best == 0.0 or elapsed < best:
		circuit_done[circuit_level] = elapsed
		if best > 0.0:
			message += "\nNew best time! (previous: %s)" % _format_time(best)
		_save_records()
	if circuit_level == CIRCUITS.size():
		message += "\nWell done, that was the last circuit!"
	elif _paid_only(circuit_level + 1, FREE_CIRCUITS):
		free_limit_hit = true
		message += "\nThat was the last circuit of the free version."
	_show_overlay("CIRCUIT CLEARED!", GREEN, message, 0.75)
	_add_end_buttons()


func next_circuit() -> void:
	circuit_level += 1
	start_game()


func circuit_kmh(number: int) -> float:
	return 400.0 + 40.0 * (number - 1)   # 1er tour : 400 km/h au circuit 1, 760 au circuit 10


func is_circuit_unlocked(number: int) -> bool:
	if _paid_only(number, FREE_CIRCUITS):
		return false
	return number == 1 or circuit_done.has(number - 1) or circuit_done.has(number)


func _update_lap_label() -> void:
	level_label.text = "CIRCUIT %d / %d · LAP %d / %d · %d km/h" % [circuit_level, CIRCUITS.size(),
			mini(circuit_lap + 1, CIRCUIT_LAPS), CIRCUIT_LAPS, roundi(speed_at(0.0) * KMH_PER_UNIT)]


## Sous-mode CIRCUIT : les 10 circuits, sur une page de deux lignes.
func _add_circuit_grid() -> void:
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	overlay_box.add_child(grid)
	page_buttons.clear()
	level_buttons.clear()
	for i in range(1, CIRCUITS.size() + 1):
		var button := Button.new()
		var info := _format_time(circuit_done[i]) if circuit_done.has(i) else "%d km/h" % roundi(circuit_kmh(i))
		if _paid_only(i, FREE_CIRCUITS):
			info = "full version"
		elif not is_circuit_unlocked(i):
			info = "locked"
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
		button.text = "%d\n%s" % [i, info]
		button.custom_minimum_size = Vector2(96, 48)
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_select_circuit.bind(i))
		grid.add_child(button)
		level_buttons.append(button)
	if not is_circuit_unlocked(circuit_level):
		circuit_level = 1
	_color_circuit_buttons()


func _select_circuit(number: int) -> void:
	if _paid_only(number, FREE_CIRCUITS):
		_show_offer()
		return
	if not is_circuit_unlocked(number):
		return
	circuit_level = number
	load_survival()
	_color_circuit_buttons()
	start_button.text = "START GAME: CIRCUIT %d" % circuit_level
	start_button.grab_focus()


func _color_circuit_buttons() -> void:
	for i in level_buttons.size():
		var n := i + 1
		var color := ORANGE if n == circuit_level else (GREEN if circuit_done.has(n) else MUTED)
		if _paid_only(n, FREE_CIRCUITS):
			color = YELLOW
		_style_button(level_buttons[i], Color(color, 0.2 if n == circuit_level else 0.05), color, 8)


## Sous-mode NIVEAU : la moto a tenu les 30 secondes.
func _win_track() -> void:
	state = State.WON
	music.stop()
	var message := "Level %d cleared: %d seconds at %d km/h." % [track_level, TRACK_TIME,
			roundi(track_kmh(track_level))]
	if track_level == TRACK_LEVELS:
		message += "\nWell done, that was the last level!"
	elif _paid_only(track_level + 1, FREE_TRACK_LEVELS):
		# Même test que le labyrinthe : le niveau suivant est-il réservé à la
		# version complète ? (Avant, on demandait s'il était ouvert, alors que
		# ce niveau-ci n'était pas encore noté comme réussi : faux même payé.)
		free_limit_hit = true
		message += "\nThat was the last level of the free version."
	_show_overlay("VICTORY!", GREEN, message, 0.9)
	if not track_done.has(track_level):
		track_done[track_level] = true
		_save_records()
		_post_scores()
	_add_end_buttons()


func next_track_level() -> void:
	track_level += 1
	start_game()


func _win() -> void:
	state = State.WON
	var previous: float = records.get(level, INF)
	var message := "Level %d finished in %s" % [level, _format_time(elapsed)]
	if level == Maze.LEVELS.size():
		message += "\nWell done, that was the last level!"
	elif _paid_only(level + 1, FREE_MAZE_LEVELS):
		free_limit_hit = true
		message += "\nThat was the last level of the free version."
	_show_overlay("VICTORY!", GREEN, message, 0.9)
	if elapsed < previous:
		records[level] = elapsed
		_save_records()
		_post_scores()
		var old := "" if previous == INF else "   (previous: %s)" % _format_time(previous)
		_add_message("NEW PERSONAL BEST!" + old, 18, ORANGE)
	else:
		_add_message("Personal best: %s   (+%.2f s)" % [_format_time(previous), elapsed - previous], 15, MUTED)
	_add_end_buttons()


# --- Records ------------------------------------------------------------

## Connexion à Game Center : on envoie tous les records et on montre le bouton
## Game Center si on est au menu.
func _on_game_center() -> void:
	_post_scores()
	leaderboards.show_access_point(state == State.MENU)


## Envoie les quatre scores. Game Center ne garde que le meilleur : renvoyer
## un score déjà connu ne change rien.
func _post_scores() -> void:
	leaderboards.post(Leaderboards.MAZE_LEVELS, records.size())
	leaderboards.post(Leaderboards.RALLY_TIME, roundi(rally_record * 100.0))
	leaderboards.post(Leaderboards.RALLY_LEVELS, track_done.size())
	var expert_wins := 0
	for key: String in arena_wins:
		if key.ends_with("_expert"):
			expert_wins += arena_wins[key]
	leaderboards.post(Leaderboards.ARENA_EXPERT, expert_wins)


## Le classement qui correspond au mode joué.
func _current_leaderboard() -> String:
	if mode == Mode.LABYRINTH:
		return Leaderboards.MAZE_LEVELS
	if mode == Mode.SURVIVAL:
		return Leaderboards.RALLY_LEVELS if track_levels else Leaderboards.RALLY_TIME
	return Leaderboards.ARENA_EXPERT


func _load_records() -> void:
	var file := ConfigFile.new()
	if file.load(records_path) != OK:
		return
	for i in range(1, Maze.LEVELS.size() + 1):
		if file.has_section_key(MAZE_SECTION, "niveau_%d" % i):
			records[i] = file.get_value(MAZE_SECTION, "niveau_%d" % i)
	unlocked = file.get_value(MAZE_SECTION, "ouvert", 1)
	# Anciens labyrinthes : leurs temps ne valent plus, sauf au niveau 1 qui n'a
	# pas changé, mais les niveaux déjà ouverts le restent.
	if not file.has_section(MAZE_SECTION) and file.has_section("labyrinthe"):
		for i in range(1, Maze.LEVELS.size() + 1):
			if file.has_section_key("labyrinthe", "niveau_%d" % i):
				unlocked = mini(i + 1, Maze.LEVELS.size())
		if file.has_section_key("labyrinthe", "niveau_1"):
			records[1] = file.get_value("labyrinthe", "niveau_1")
	store.owned = file.get_value("achat", "complet", false)
	survival_record = file.get_value("survie", "record", 0.0)
	rally_record = file.get_value("survie", "rallye", 0.0)
	for i in range(1, TRACK_LEVELS + 1):
		if file.get_value("survie_niveaux", "niveau_%d" % i, false):
			track_done[i] = true
	if file.has_section("arene"):
		for key in file.get_section_keys("arene"):
			arena_wins[key] = file.get_value("arene", key)
	snake_record = file.get_value("snake", "record", 0)
	for i in range(1, CIRCUITS.size() + 1):
		if file.has_section_key("circuit", "circuit_%d" % i):
			circuit_done[i] = file.get_value("circuit", "circuit_%d" % i)


func _save_records() -> void:
	var file := ConfigFile.new()
	file.set_value(MAZE_SECTION, "ouvert", unlocked)
	for i: int in records:
		file.set_value(MAZE_SECTION, "niveau_%d" % i, records[i])
	if store.owned:
		file.set_value("achat", "complet", true)
	if survival_record > 0.0:
		file.set_value("survie", "record", survival_record)
	if rally_record > 0.0:
		file.set_value("survie", "rallye", rally_record)
	for i: int in track_done:
		file.set_value("survie_niveaux", "niveau_%d" % i, true)
	for key: String in arena_wins:
		file.set_value("arene", key, arena_wins[key])
	if snake_record > 0:
		file.set_value("snake", "record", snake_record)
	for i: int in circuit_done:
		file.set_value("circuit", "circuit_%d" % i, circuit_done[i])
	if file.save(records_path) != OK:
		push_warning("Impossible d'enregistrer les records")


## Un niveau s'ouvre quand le précédent est terminé (donc quand il a un record).
func is_unlocked(number: int) -> bool:
	if _paid_only(number, FREE_MAZE_LEVELS):
		return false
	return number <= unlocked or records.has(number) or records.has(number - 1)


func _first_unbeaten_level() -> int:
	var last := 1
	for i in range(1, Maze.LEVELS.size() + 1):
		if not is_unlocked(i):
			break
		last = i
		if i >= unlocked and not records.has(i):
			return i
	return last


# --- Version complète (achat sur iPhone) --------------------------------

## Vrai si tout est ouvert : achat fait, ou appareil sans achat (Android, Linux).
func full_version() -> bool:
	return not store.is_supported() or store.owned


## Vrai si l'élément numéro n n'est pas dans la version gratuite (free premiers).
func _paid_only(n: int, free: int) -> bool:
	return n > free and not full_version()


## Écran d'achat : ce que débloque la version complète, ACHETER et RESTAURER.
func _show_offer() -> void:
	if full_version():
		return
	_show_overlay("FULL VERSION", YELLOW, "All of Tlight, forever, with one purchase:", 0.92)
	offer_open = true
	_add_message("Maze: all %d levels\nRally: unlimited survival time and all %d levels\n"
			% [Maze.LEVELS.size(), TRACK_LEVELS]
			+ "Arena: up to %d bots, HARD and EXPERT levels" % Arena.MAX_BOTS, 15, TEXT)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	overlay_box.add_child(row)
	var buy := _add_button("BUY %s" % store.price, _buy)
	_style_button(buy, Color(YELLOW, 0.12), YELLOW, 10)
	var buttons: Array[Button] = [buy, _add_button("RESTORE PURCHASE", _restore), _add_button("BACK", show_menu)]
	for button in buttons:
		button.reparent(row)
	buy.grab_focus()
	offer_status = _label("", 14, MUTED)
	offer_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(offer_status)


func _buy() -> void:
	if store.busy:
		return
	offer_status.text = "Connecting to the App Store..."
	store.buy()


func _restore() -> void:
	if store.busy:
		return
	offer_status.text = "Looking for your purchase..."
	store.restore()


func _on_full_version_changed() -> void:
	_save_records()
	if offer_open or state == State.MENU:
		show_menu()
		if full_version():
			var thanks := _label("Thank you! Everything is unlocked.", 18, GREEN)
			thanks.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			overlay_box.add_child(thanks)
			overlay_box.move_child(thanks, 2)


func _on_price_changed() -> void:
	if offer_open:
		_show_offer()
	elif is_instance_valid(unlock_button):
		unlock_button.text = "UNLOCK ALL %s" % store.price


func _on_purchase_done(status: int) -> void:
	if not offer_open:
		return
	if status == Store.OK:
		offer_status.text = "Purchase complete!"
	elif status == Store.PENDING:
		offer_status.text = "Purchase waiting for approval (Family Sharing?)."
	elif status == Store.CANCELLED:
		offer_status.text = "Purchase cancelled."
	else:
		offer_status.text = "The purchase failed. Please try again later."


func _on_restore_done(ok: bool) -> void:
	if not offer_open or full_version():
		return
	if ok:
		offer_status.text = "Checked. If you already bought the game, everything will unlock."
	else:
		offer_status.text = "Can't reach the App Store. Please try again later."


# --- Virages et remise à zéro -------------------------------------------


func turn_left() -> void:
	_turn(PI / 2)


func turn_right() -> void:
	_turn(-PI / 2)


func _turn(angle: float) -> void:
	if state != State.PLAYING:
		return
	if mode == Mode.ARENA or mode == Mode.SNAKE:
		arena.queue_turn(1 if angle > 0.0 else -1)
		return
	direction = direction.rotated(Vector3.UP, angle).round()
	bike.rotation.y = wrapf(bike.rotation.y + angle, -PI, PI)
	_start_trail_segment()


func _reset() -> void:
	elapsed = 0.0
	distance = 0.0
	speed = base_speed
	countdown_label.hide()
	if mode == Mode.SURVIVAL:
		bike.position = Vector3(0.5 * CELL, 0, 0.5 * CELL)
		direction = Vector3.FORWARD
		corridor_index = 0
		_build_corridor()
		_follow_floor()
	else:
		bike.position = Vector3(maze.start.x * CELL, 0, maze.start.y * CELL)
		direction = Vector3(maze.start_dir.x, 0, maze.start_dir.y)
	cam_yaw = Vector3.FORWARD.signed_angle_to(direction, Vector3.UP)
	bike.rotation = Vector3(0, cam_yaw, 0)
	for mesh in trail_meshes:
		mesh.queue_free()
	trail_meshes.clear()
	trail_points.clear()
	map_view.clear()
	_start_trail_segment()
	_update_infos()


# --- Mur de lumière et collisions ---------------------------------------

func _start_trail_segment() -> void:
	trail_points.append(_flat(bike.position))
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.material_override = trail_material
	trail_root.add_child(mesh)
	trail_meshes.append(mesh)
	_update_trail()


## Efface ce qui a plus de TRAIL_LIFETIME secondes : le bout du mur refait le
## trajet de la moto, à la vitesse qu'elle avait à ce moment-là.
func _erase_old_trail(delta: float) -> void:
	if mode == Mode.SURVIVAL and circuit:
		_trim_trail(0.6 * corridor.loop.size() * CELL)
		return
	if elapsed <= TRAIL_LIFETIME:
		return
	var distance := speed_at(elapsed - TRAIL_LIFETIME) * delta
	while trail_points.size() > 1 and distance >= trail_points[0].distance_to(trail_points[1]):
		distance -= trail_points[0].distance_to(trail_points[1])
		trail_points.pop_front()
		trail_meshes.pop_front().queue_free()
	var next := trail_points[1] if trail_points.size() > 1 else _flat(bike.position)
	trail_points[0] = trail_points[0].move_toward(next, distance)


## Circuit : on repasse au même endroit à chaque tour, donc le mur de lumière
## ne doit pas durer un tour entier. Il garde au plus `max_length` (en unités),
## en effaçant son bout le plus ancien.
func _trim_trail(max_length: float) -> void:
	var total := 0.0
	for k in range(1, trail_points.size()):
		total += trail_points[k - 1].distance_to(trail_points[k])
	total += trail_points[-1].distance_to(_flat(bike.position))
	var extra := total - max_length
	while extra > 0.0 and trail_points.size() > 1 and extra >= trail_points[0].distance_to(trail_points[1]):
		extra -= trail_points[0].distance_to(trail_points[1])
		trail_points.pop_front()
		trail_meshes.pop_front().queue_free()
	if extra > 0.0:
		var next := trail_points[1] if trail_points.size() > 1 else _flat(bike.position)
		trail_points[0] = trail_points[0].move_toward(next, extra)


## Ajuste le pan de mur le plus ancien, qui s'efface, et le dernier, qui suit la moto.
func _update_trail() -> void:
	if trail_points.size() > 1:
		_stretch_trail(0, trail_points[1])
	_stretch_trail(trail_points.size() - 1, _flat(bike.position))
	if mode == Mode.SURVIVAL:
		return

	var path := PackedVector2Array()
	for p in trail_points:
		path.append(p / CELL)
	path.append(_flat(bike.position) / CELL)
	map_view.path = path
	map_view.queue_redraw()


func _stretch_trail(index: int, end: Vector2) -> void:
	var rect := _segment_rect(trail_points[index], end, TRAIL_HALF)
	var center := rect.get_center()
	trail_meshes[index].position = Vector3(center.x, TRAIL_HEIGHT / 2.0, center.y)
	trail_meshes[index].scale = Vector3(rect.size.x, TRAIL_HEIGHT, rect.size.y)


## Ajoute à la carte la case de la moto et celles qu'elle voit droit devant.
func _discover() -> void:
	var cell := Vector2i((_flat(bike.position) / CELL).floor())
	var ahead := Vector2i(_flat(direction))
	map_view.discover(cell)
	while maze.is_open(cell, ahead):
		cell += ahead
		map_view.discover(cell)


## Renvoie la cause du choc, ou "" s'il n'y en a pas.
func _collision() -> String:
	var pos := _flat(bike.position)
	var dir := _flat(direction)
	var front := _segment_rect(pos + dir * 0.3, pos + dir * BIKE_NOSE, 0.0)
	var side := dir.abs()
	front = front.grow_individual(side.y * BIKE_HALF_WIDTH, side.x * BIKE_HALF_WIDTH,
			side.y * BIKE_HALF_WIDTH, side.x * BIKE_HALF_WIDTH)

	for rect in wall_rects:
		if rect.intersects(front):
			if mode == Mode.SURVIVAL:
				return "You hit a corridor wall."
			return "You hit a maze wall."

	# Les deux derniers pans partent de la moto : elle ne peut pas les percuter.
	for i in range(trail_points.size() - 2):
		if _segment_rect(trail_points[i], trail_points[i + 1], TRAIL_HALF).intersects(front):
			return "You hit your own light wall."
	return ""


func _segment_rect(a: Vector2, b: Vector2, half: float) -> Rect2:
	return Rect2(a, b - a).abs().grow(half)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# --- Caméra -------------------------------------------------------------

func _update_camera(delta: float) -> void:
	# La caméra pivote derrière la moto avec un léger retard
	cam_yaw = lerp_angle(cam_yaw, bike.rotation.y, 1.0 - exp(-6.0 * delta))
	var back := Vector3.BACK.rotated(Vector3.UP, cam_yaw)
	var distance := _free_distance(_flat(bike.position), _flat(back))
	camera.position = bike.position + back * distance + Vector3.UP * CAM_HEIGHT
	camera.look_at(bike.position - back * 6.0 + Vector3.UP * 0.5)


## Recul possible de la caméra avant de traverser un mur.
func _free_distance(from: Vector2, dir: Vector2) -> float:
	var d := 0.5
	while d < CAM_DISTANCE:
		for rect in wall_rects:
			if rect.grow(0.4).has_point(from + dir * d):
				return maxf(d - 0.25, 0.5)
		d += 0.25
	return CAM_DISTANCE


## Décale l'image pour centrer la moto dans les deux tiers gauches de l'écran.
func _update_projection() -> void:
	var screen := get_viewport().get_visible_rect().size
	var height := 2.0 * 0.1 * tan(deg_to_rad(CAM_FOV / 2.0))
	var width := height * screen.x / screen.y
	camera.set_frustum(height, Vector2(width * (1.0 - VIEW_SHARE) / 2.0, 0), 0.1, 400.0)


# --- Construction de la scène -------------------------------------------

func _make_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("02040a")
	env.glow_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _make_floor() -> void:
	var w := maze.cols * CELL
	var h := maze.rows * CELL

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, h)
	ground.mesh = plane
	ground.position = Vector3(w / 2.0, 0, h / 2.0)
	ground.material_override = _neon_material(Color("030d14"), 0.0)
	level_root.add_child(ground)

	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _neon_material(Color("1c6f86"), 0.0))
	for i in range(int(w / GRID_STEP) + 1):
		im.surface_add_vertex(Vector3(i * GRID_STEP, 0.02, 0))
		im.surface_add_vertex(Vector3(i * GRID_STEP, 0.02, h))
	for i in range(int(h / GRID_STEP) + 1):
		im.surface_add_vertex(Vector3(0, 0.02, i * GRID_STEP))
		im.surface_add_vertex(Vector3(w, 0.02, i * GRID_STEP))
	im.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = im
	level_root.add_child(lines)


## Construit des murs (en cases) sous `parent` et les ajoute à wall_rects.
func _make_walls(walls: Array[Vector4], parent: Node3D) -> void:
	var fills: Array[AABB] = []
	var edges: Array[AABB] = []
	for w in walls:
		var a := Vector2(w.x, w.y) * CELL
		var b := Vector2(w.z, w.w) * CELL
		var rect := _segment_rect(a, b, WALL_HALF)
		wall_rects.append(rect)
		fills.append(_box(rect, 0.0, WALL_HEIGHT))
		# Arêtes néon : en haut, en bas et aux deux bouts
		edges.append(_box(rect.grow(0.03), WALL_HEIGHT - 0.12, 0.15))
		edges.append(_box(rect.grow(0.03), 0.0, 0.12))
		for p: Vector2 in [a, b]:
			edges.append(_box(Rect2(p, Vector2.ZERO).grow(WALL_HALF + 0.03), 0.0, WALL_HEIGHT))
	_add_boxes(fills, _neon_material(Color("061a24"), 0.0), parent)
	_add_boxes(edges, _neon_material(CYAN, 1.0), parent)


# --- Couloir du mode survie ---------------------------------------------

## Quand la moto entre dans une nouvelle case, le couloir avance avec elle.
## Renvoie false si elle est revenue en arrière (après un demi-tour).
func _follow_corridor() -> bool:
	var cell := Vector2i((_flat(bike.position) / CELL).floor())
	var i: int = corridor.rank_of(cell, corridor_index)
	if i < corridor_index:
		return false
	if i > corridor_index:
		corridor_index = i
		_build_corridor()
		_update_call()
	return true


## Rallye : affiche le prochain virage, et à combien de mètres il est.
func _update_call() -> void:
	if mode != Mode.SURVIVAL:
		return
	var next := corridor.next_call(corridor_index)
	var colors := {turn = CYAN, hairpin = ORANGE, double = YELLOW, quick = PINK}
	call_icon.show_call(next.kind, next.side, colors[next.kind])


## Reconstruit les murs autour de la moto : quelques cases derrière, beaucoup devant.
func _build_corridor() -> void:
	if corridor_root:
		corridor_root.queue_free()
	corridor_root = Node3D.new()
	level_root.add_child(corridor_root)
	wall_rects.clear()
	var walls := corridor.walls_between(corridor_index - CORRIDOR_BEHIND, corridor_index + CORRIDOR_AHEAD)
	_make_walls(walls, corridor_root)


## Sol quadrillé qui suit la moto, recalé sur le quadrillage pour paraître immobile.
func _make_endless_floor() -> void:
	endless_floor = Node3D.new()
	level_root.add_child(endless_floor)
	var half := FLOOR_SIZE / 2.0
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	ground.mesh = plane
	ground.material_override = _neon_material(Color("030d14"), 0.0)
	endless_floor.add_child(ground)

	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES, _neon_material(Color("1c6f86"), 0.0))
	for i in range(int(FLOOR_SIZE / GRID_STEP) + 1):
		var t := -half + i * GRID_STEP
		im.surface_add_vertex(Vector3(t, 0.02, -half))
		im.surface_add_vertex(Vector3(t, 0.02, half))
		im.surface_add_vertex(Vector3(-half, 0.02, t))
		im.surface_add_vertex(Vector3(half, 0.02, t))
	im.surface_end()
	var lines := MeshInstance3D.new()
	lines.mesh = im
	endless_floor.add_child(lines)


func _follow_floor() -> void:
	endless_floor.position = Vector3(snappedf(bike.position.x, GRID_STEP), 0, snappedf(bike.position.z, GRID_STEP))


func _make_exit() -> void:
	var mat := _neon_material(Color(GREEN, 0.35), 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var area := Rect2(maze.exit_rect.position * CELL, maze.exit_rect.size * CELL)
	var boxes: Array[AABB] = [_box(area, 0.03, 0.02)]
	# Rideau lumineux sur chaque côté ouvert de la case de sortie
	var cell := Vector2i(maze.exit_rect.position)
	for dir in Maze.DIRS:
		if maze.is_open(cell, dir):
			var middle := area.get_center() + Vector2(dir) * CELL / 2.0
			var along := Vector2(dir.y, dir.x).abs() * CELL / 2.0
			boxes.append(_box(_segment_rect(middle - along, middle + along, 0.05), 0.0, WALL_HEIGHT))
	_add_boxes(boxes, mat)


func _box(rect: Rect2, bottom: float, height: float) -> AABB:
	return AABB(Vector3(rect.position.x, bottom, rect.position.y), Vector3(rect.size.x, height, rect.size.y))


## Dessine toutes les boîtes d'un coup, pour rester fluide sur les grands niveaux.
func _add_boxes(boxes: Array[AABB], mat: Material, parent: Node3D = null) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = BoxMesh.new()
	multi.instance_count = boxes.size()
	for i in boxes.size():
		multi.set_instance_transform(i, Transform3D(Basis.from_scale(boxes[i].size), boxes[i].get_center()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = mat
	(parent if parent else level_root).add_child(node)


func _make_bike() -> void:
	trail_root = Node3D.new()
	add_child(trail_root)
	bike = Node3D.new()
	add_child(bike)
	_add_bike_part(Vector3(0.4, 0.45, 1.7), Vector3(0, 0.55, 0), _neon_material(Color("0b0f14"), 0.0))
	_add_bike_part(Vector3(0.44, 0.1, 1.74), Vector3(0, 0.6, 0), _neon_material(ORANGE, 2.0))
	# Deux roues lumineuses
	for z: float in [-0.6, 0.6]:
		var wheel := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.36
		cylinder.bottom_radius = 0.36
		cylinder.height = 0.3
		wheel.mesh = cylinder
		wheel.rotation.z = PI / 2
		wheel.position = Vector3(0, 0.36, z)
		wheel.material_override = _neon_material(ORANGE, 1.5)
		bike.add_child(wheel)


func _add_bike_part(part_size: Vector3, pos: Vector3, mat: Material) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = part_size
	part.mesh = box
	part.position = pos
	part.material_override = mat
	bike.add_child(part)


func _make_camera() -> void:
	camera = Camera3D.new()
	add_child(camera)
	camera.make_current()


func _neon_material(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if energy > 0.0:
		mat.emission_enabled = true
		mat.emission = Color(color, 1.0)
		mat.emission_energy_multiplier = energy
	return mat


# --- Interface ----------------------------------------------------------

func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)

	# Arène vue de dessus, sous tout le reste de l'interface
	arena = Arena.new()
	arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	arena.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.hide()
	ui.add_child(arena)

	# Vue 3D, à gauche
	level_label = _label("", 11, Color("8fd9ea"))
	level_label.position = Vector2(16, 12)
	ui.add_child(level_label)
	countdown_label = _label("", 96, ORANGE)
	countdown_label.anchor_right = VIEW_SHARE
	countdown_label.anchor_bottom = 0.6
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(countdown_label)
	for k in 4:
		_add_duel_pad(ui, k)
	turn_buttons.append(_add_turn_button(ui, true, turn_left))
	turn_buttons.append(_add_turn_button(ui, false, turn_right))
	_place_turn_zones(VIEW_SHARE)

	# Carte, en haut à droite
	var map_box := _side_panel(ui, 0.0, 0.5, "MAP")
	map_panel = map_box.get_parent()
	map_view = MapView.new()
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_box.add_child(map_view)
	circuit_map = CircuitMap.new()
	circuit_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	circuit_map.hide()
	map_box.add_child(circuit_map)

	# Infos, en bas à droite
	var info_box := _side_panel(ui, 0.5, 1.0, "INFO")
	info_panel = info_box.get_parent()
	var row := HBoxContainer.new()
	info_box.add_child(row)
	speed_label = _add_info(row, "Speed", ORANGE)
	chrono_label = _add_info(row, "Time", TEXT)
	# Records sur 4 lignes : chaque titre, puis sa valeur sur toute la largeur
	var records_box := VBoxContainer.new()
	records_box.add_theme_constant_override("separation", 0)
	info_box.add_child(records_box)
	record_label = _add_record(records_box, "Personal best", GREEN)
	world_best_label = _add_record(records_box, "World best", YELLOW)
	world_best_title = records_box.get_child(2)
	# Rallye : sous le record, l'icône du prochain virage, centrée
	call_box = VBoxContainer.new()
	call_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	call_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	call_box.add_theme_constant_override("separation", 4)
	call_box.hide()
	info_box.add_child(call_box)
	call_icon = CallIcon.new()
	call_icon.custom_minimum_size = Vector2(104, 104)
	call_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	call_box.add_child(call_icon)

	# Écran par-dessus le jeu : accueil, game over, victoire
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	overlay_box = VBoxContainer.new()
	overlay_box.add_theme_constant_override("separation", 10)
	center.add_child(overlay_box)


func _side_panel(ui: Control, top: float, bottom: float, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = VIEW_SHARE
	panel.anchor_right = 1.0
	panel.anchor_top = top
	panel.anchor_bottom = bottom
	var style := _style(PANEL, BORDER, 1, 0)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	ui.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	box.add_child(_label(title, 11, Color("8fd9ea")))
	return box


## Un record sur deux lignes : le titre, puis la valeur, coupée par « … » si elle
## dépasse la largeur du panneau.
func _add_record(box: VBoxContainer, title: String, color: Color) -> Label:
	box.add_child(_label(title, 11, MUTED))
	var value := _label("--", 16, color)
	value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(value)
	return value


func _add_info(row: BoxContainer, title: String, color: Color) -> Label:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	row.add_child(box)
	box.add_child(_label(title, 11, MUTED))
	var value := _label("", 18, color)
	box.add_child(value)
	return value


## Bouton de virage : le carré visible garde sa taille (76 px, dans le coin),
## mais la zone sensible est une moitié entière de la vue de jeu, du haut en bas.
## On peut donc taper n'importe où à gauche ou à droite de l'écran de jeu.
func _add_turn_button(ui: Control, left: bool, action: Callable) -> Button:
	var zone := Button.new()
	zone.focus_mode = Control.FOCUS_NONE
	zone.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	zone.flat = true
	var empty := StyleBoxEmpty.new()
	for key: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		zone.add_theme_stylebox_override(key, empty)
	zone.anchor_top = 0.0
	zone.anchor_bottom = 1.0
	zone.pressed.connect(action)
	ui.add_child(zone)

	var fill := Color(0.016, 0.08, 0.11, 0.7)
	var normal := _style(fill, CYAN, 1, 38)
	var down := _style(fill.lerp(CYAN, 0.35), CYAN, 2, 38)
	var square := Panel.new()
	square.mouse_filter = Control.MOUSE_FILTER_IGNORE
	square.add_theme_stylebox_override("panel", normal)
	var corner := 0.0 if left else 1.0
	square.anchor_left = corner
	square.anchor_right = corner
	square.anchor_top = 1.0
	square.anchor_bottom = 1.0
	square.offset_left = 20.0 if left else -96.0
	square.offset_right = square.offset_left + 76
	square.offset_top = -96
	square.offset_bottom = -20
	zone.add_child(square)
	zone.button_down.connect(func() -> void: square.add_theme_stylebox_override("panel", down))
	zone.button_up.connect(func() -> void: square.add_theme_stylebox_override("panel", normal))

	var side := 1.0 if left else -1.0
	var arrow := Line2D.new()
	arrow.points = PackedVector2Array([Vector2(5 * side, -10), Vector2(-5 * side, 0), Vector2(5 * side, 10)])
	arrow.width = 3.5
	arrow.default_color = CYAN
	arrow.position = Vector2(38, 38)
	square.add_child(arrow)
	return zone


## Partage la vue de jeu (de 0 à « right », en part d'écran) en deux zones.
func _place_turn_zones(right: float) -> void:
	turn_buttons[0].anchor_left = 0.0
	turn_buttons[0].anchor_right = right / 2.0
	turn_buttons[1].anchor_left = right / 2.0
	turn_buttons[1].anchor_right = right
	for zone in turn_buttons:
		zone.offset_left = 0
		zone.offset_right = 0
		zone.offset_top = 0
		zone.offset_bottom = 0


func _show_overlay(title: String, color: Color, message: String, dim: float) -> void:
	for child in overlay_box.get_children():
		overlay_box.remove_child(child)
		child.queue_free()
	overlay.color = Color(0.008, 0.016, 0.04, dim)
	offer_open = false
	overlay_box.add_theme_constant_override("separation", 10)
	_add_message(title, 44, color, 6)
	_add_message(message, 15, TEXT)
	overlay.show()


func _add_message(text: String, font_size: int, color: Color, spacing := 0) -> void:
	var label := _label(text, font_size, color, spacing)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_box.add_child(label)


## Les niveaux, dix par page sur deux lignes, avec le record de chacun.
## Les flèches de chaque côté changent de page.
func _add_level_grid() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	overlay_box.add_child(row)
	page_buttons.clear()
	page_buttons.append(_add_page_button(row, "<", -1))
	var grid := GridContainer.new()
	grid.columns = 5
	row.add_child(grid)
	page_buttons.append(_add_page_button(row, ">", 1))
	level_buttons.clear()
	for i in range(1, Maze.LEVELS.size() + 1):
		var button := Button.new()
		var info := _format_time(records[i]) if records.has(i) else "--"
		if _paid_only(i, FREE_MAZE_LEVELS):
			info = "full version"
		elif not is_unlocked(i):
			info = "locked"
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
		button.text = "%d\n%s" % [i, info]
		button.custom_minimum_size = Vector2(88, 48)
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_select_level.bind(i))
		grid.add_child(button)
		level_buttons.append(button)
	_show_level_page((level - 1) / LEVELS_PER_PAGE)


func _add_page_button(row: HBoxContainer, text: String, move: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(52, 0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 24)
	_style_button(button, Color("04141c"), CYAN, 8)
	button.pressed.connect(func() -> void: _show_level_page(level_page + move))
	row.add_child(button)
	return button


## Sert aux deux grilles : niveaux du labyrinthe et niveaux du rallye.
func _show_level_page(page: int) -> void:
	var last := (level_buttons.size() - 1) / LEVELS_PER_PAGE
	level_page = clampi(page, 0, last)
	for i in level_buttons.size():
		level_buttons[i].visible = i / LEVELS_PER_PAGE == level_page
	page_buttons[0].disabled = level_page == 0
	page_buttons[1].disabled = level_page == last


func _select_level(number: int) -> void:
	if _paid_only(number, FREE_MAZE_LEVELS):
		_show_offer()
		return
	if not is_unlocked(number):
		return
	if number != level:
		load_level(number)
	for i in level_buttons.size():
		var color := ORANGE if i + 1 == level else (GREEN if records.has(i + 1) else MUTED)
		if _paid_only(i + 1, FREE_MAZE_LEVELS):
			color = YELLOW
		_style_button(level_buttons[i], Color(color, 0.2 if i + 1 == level else 0.05), color, 8)
	start_button.text = "START GAME: LEVEL %d" % level
	start_button.grab_focus()


## Les deux modes côte à côte ; celui qui est choisi est en orange.
func _add_mode_tabs() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	overlay_box.add_child(row)
	mode_buttons.clear()
	var paywall := not full_version()
	for entry: Array in [[Mode.LABYRINTH, "MAZE"], [Mode.SURVIVAL, "RALLY"],
			[Mode.ARENA, "ARENA"], [Mode.DUEL, "DUEL"], [Mode.SNAKE, "SNAKE"]]:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(108 if paywall else 136, 36)
		button.add_theme_font_size_override("font_size", 15)
		var color := ORANGE if entry[0] == mode else MUTED
		_style_button(button, Color(color, 0.15 if entry[0] == mode else 0.03), color, 8)
		button.pressed.connect(_select_mode.bind(entry[0]))
		row.add_child(button)
		mode_buttons.append(button)
	if paywall:
		var unlock := Button.new()
		unlock.text = "UNLOCK ALL %s" % store.price
		unlock.custom_minimum_size = Vector2(170, 36)
		unlock.add_theme_font_size_override("font_size", 14)
		_style_button(unlock, Color(YELLOW, 0.1), YELLOW, 8)
		unlock.pressed.connect(_show_offer)
		row.add_child(unlock)
		unlock_button = unlock


## Choix du nombre de bots, de 1 à 7.
func _add_bot_picker() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	overlay_box.add_child(row)
	var title := _label("Bots:", 15, TEXT)
	row.add_child(title)
	for n in range(1, Arena.MAX_BOTS + 1):
		var button := Button.new()
		button.text = str(n)
		button.custom_minimum_size = Vector2(48, 44)
		button.add_theme_font_size_override("font_size", 16)
		var color := ORANGE if n == bot_count else MUTED
		if _paid_only(n, FREE_MAX_BOTS):
			color = YELLOW
		_style_button(button, Color(color, 0.2 if n == bot_count else 0.04), color, 8)
		button.pressed.connect(_select_bots.bind(n))
		row.add_child(button)


## Choix du niveau des bots.
func _add_level_picker() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	overlay_box.add_child(row)
	row.add_child(_label("Level:", 15, TEXT))
	for n in Arena.LEVEL_NAMES.size():
		var button := Button.new()
		button.text = Arena.LEVEL_NAMES[n]
		button.custom_minimum_size = Vector2(110, 34)
		button.add_theme_font_size_override("font_size", 14)
		var color := ORANGE if n == bot_level else MUTED
		if _paid_only(n, FREE_BOT_LEVEL):
			color = YELLOW
		_style_button(button, Color(color, 0.2 if n == bot_level else 0.04), color, 8)
		button.pressed.connect(_select_bot_level.bind(n))
		row.add_child(button)


## Survie : SURVIE (sans fin, de plus en plus vite) ou NIVEAU (40 niveaux de 30 s).
func _add_survival_picker() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	overlay_box.add_child(row)
	var current := 2 if circuit else (1 if track_levels else 0)
	for entry: Array in [[0, "SURVIVAL"], [1, "LEVELS"], [2, "CIRCUIT"]]:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(140, 38)
		button.add_theme_font_size_override("font_size", 15)
		var on: bool = entry[0] == current
		var color := ORANGE if on else MUTED
		_style_button(button, Color(color, 0.2 if on else 0.04), color, 8)
		button.pressed.connect(_select_rally.bind(entry[0]))
		row.add_child(button)


## 0 = SURVIVAL, 1 = LEVELS, 2 = CIRCUIT.
func _select_rally(kind: int) -> void:
	track_levels = kind == 1
	circuit = kind == 2
	show_menu()


## Un niveau s'ouvre quand le précédent est réussi.
func is_track_unlocked(number: int) -> bool:
	if _paid_only(number, FREE_TRACK_LEVELS):
		return false
	return number == 1 or track_done.has(number - 1) or track_done.has(number)


## Vitesse d'un niveau RALLY : 100 km/h de plus par niveau jusqu'au 11
## (1100 km/h), puis 10 km/h de plus jusqu'au 20 (1190), puis 1 km/h (1210 au 40).
func track_kmh(number: int) -> float:
	if number <= TRACK_FAST_LEVEL:
		return number * TRACK_KMH_STEP
	return TRACK_FAST_LEVEL * TRACK_KMH_STEP + (number - TRACK_FAST_LEVEL) * 10.0   # +10 km/h par niveau


## Sous-mode NIVEAU : les 40 niveaux, dix par page sur deux lignes, comme
## le labyrinthe ; les flèches de chaque côté changent de page.
func _add_track_grid() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	overlay_box.add_child(row)
	page_buttons.clear()
	page_buttons.append(_add_page_button(row, "<", -1))
	var grid := GridContainer.new()
	grid.columns = 5
	row.add_child(grid)
	page_buttons.append(_add_page_button(row, ">", 1))
	level_buttons.clear()
	for i in range(1, TRACK_LEVELS + 1):
		var button := Button.new()
		var info := "%d km/h" % roundi(track_kmh(i))
		if _paid_only(i, FREE_TRACK_LEVELS):
			info = "full version"
		elif not is_track_unlocked(i):
			info = "locked"
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
		button.text = "%d\n%s" % [i, info]
		button.custom_minimum_size = Vector2(88, 48)
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_select_track_level.bind(i))
		grid.add_child(button)
		level_buttons.append(button)
	if not is_track_unlocked(track_level):
		track_level = 1
	_color_track_buttons()
	_show_level_page((track_level - 1) / LEVELS_PER_PAGE)


func _select_track_level(number: int) -> void:
	if _paid_only(number, FREE_TRACK_LEVELS):
		_show_offer()
		return
	if not is_track_unlocked(number):
		return
	track_level = number
	load_survival()
	_color_track_buttons()
	start_button.text = "START GAME: LEVEL %d" % track_level
	start_button.grab_focus()


func _color_track_buttons() -> void:
	for i in level_buttons.size():
		var n := i + 1
		var color := ORANGE if n == track_level else (GREEN if track_done.has(n) else MUTED)
		if _paid_only(n, FREE_TRACK_LEVELS):
			color = YELLOW
		_style_button(level_buttons[i], Color(color, 0.2 if n == track_level else 0.05), color, 8)


func _survival_best() -> float:
	return rally_record


func _select_bot_level(n: int) -> void:
	if _paid_only(n, FREE_BOT_LEVEL):
		_show_offer()
		return
	bot_level = n
	show_menu()


func _add_end_buttons() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	overlay_box.add_child(row)
	var buttons: Array[Button] = []
	if free_limit_hit:
		var unlock := _add_button("UNLOCK ALL", _show_offer)
		_style_button(unlock, Color(YELLOW, 0.12), YELLOW, 10)
		buttons.append(unlock)
	elif state == State.WON and mode == Mode.LABYRINTH and level < Maze.LEVELS.size():
		buttons.append(_add_button("NEXT LEVEL", next_level))
	elif state == State.WON and mode == Mode.SURVIVAL and circuit and circuit_level < CIRCUITS.size():
		buttons.append(_add_button("NEXT CIRCUIT", next_circuit))
	elif state == State.WON and mode == Mode.SURVIVAL and track_levels and track_level < TRACK_LEVELS:
		buttons.append(_add_button("NEXT LEVEL", next_track_level))
	buttons.append(_add_button("PLAY AGAIN", start_game))
	buttons.append(_add_button("MENU", show_menu))
	for button in buttons:
		button.reparent(row)
	buttons[0].grab_focus()
	# Classement Game Center du mode joué (pas en duel ni en snake, qui n'en ont pas)
	if leaderboards.is_available() and mode != Mode.DUEL and mode != Mode.SNAKE and not (mode == Mode.SURVIVAL and circuit):
		var board := _add_button("LEADERBOARD", func() -> void: leaderboards.show(_current_leaderboard()))
		_style_button(board, Color("04141c"), GREEN, 10)


func _add_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(190, 46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 16)
	_style_button(button, Color("04141c"), CYAN, 10)
	button.pressed.connect(action)
	overlay_box.add_child(button)
	return button


func _style_button(button: Button, fill: Color, color: Color, radius: int) -> void:
	for key: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(key, color)
	button.add_theme_stylebox_override("normal", _style(fill, color, 1, radius))
	button.add_theme_color_override("font_disabled_color", Color(MUTED, 0.45))
	button.add_theme_stylebox_override("disabled", _style(Color(PANEL, 0.6), BORDER, 1, radius))
	button.add_theme_stylebox_override("hover", _style(fill.lerp(color, 0.15), color, 1, radius))
	button.add_theme_stylebox_override("pressed", _style(fill.lerp(color, 0.35), color, 2, radius))
	button.add_theme_stylebox_override("focus", _style(Color(color, 0.12), color, 3, radius))


func _style(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	return style


func _label(text: String, font_size: int, color: Color, spacing := 1) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.spacing_glyph = spacing
	label.add_theme_font_override("font", font)
	return label


func _update_infos() -> void:
	speed_label.text = "%d km/h" % roundi(speed * KMH_PER_UNIT)
	chrono_label.text = _format_time(elapsed)
	if mode == Mode.SURVIVAL and circuit:
		var best: float = circuit_done.get(circuit_level, 0.0)
		record_label.text = _format_time(best) if best > 0.0 else "--"
		world_best_label.visible = false
		world_best_title.visible = false
		return
	if mode == Mode.SURVIVAL:
		# En survie, le chrono passe au vert quand on bat son record
		var best := _survival_best()
		var better := best > 0.0 and elapsed > best
		chrono_label.add_theme_color_override("font_color", GREEN if better else TEXT)
		record_label.text = _format_time(best) if best > 0.0 else "--"
		_update_game_center_label()
		return
	# Le chrono passe au rouge dès que le record n'est plus battable
	var beaten: bool = elapsed > records.get(level, INF)
	chrono_label.add_theme_color_override("font_color", RED if beaten else TEXT)
	record_label.text = _format_time(records[level]) if records.has(level) else "--"
	_update_game_center_label()


## Ajoute le rang du joueur à son record, et affiche le n°1 mondial avec son
## pseudo. Le record mondial est caché là où Game Center n'existe pas.
func _update_game_center_label() -> void:
	world_best_label.visible = leaderboards.is_supported()
	world_best_title.visible = world_best_label.visible
	var board := _current_leaderboard()
	var entry := leaderboards.player_score(board)
	if not entry.is_empty():
		record_label.text += " · rank " + _rank_text(entry[1])
	var top := leaderboards.top_score(board)
	world_best_label.text = "--"
	if not top.is_empty():
		var alias: String = top[1]
		world_best_label.text = _score_text(board, top[0]) + ("" if alias.is_empty() else " · " + alias)


## Un score Game Center lisible : temps en rallye survie, nombre de niveaux ailleurs.
func _score_text(board: String, score: int) -> String:
	if board == Leaderboards.RALLY_TIME:
		return _format_time((score + 0.5) / 100.0)   # + 0,5 : évite 80,1 s -> 01:20.09
	return "%d lvl" % score


## 1st, 2nd, 3rd, 4th... 11th, 12th, 13th, 21st...
func _ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		suffix = ["th", "st", "nd", "rd", "th", "th", "th", "th", "th", "th"][n % 10]
	return "%d%s" % [n, suffix]


func _rank_text(rank: int) -> String:
	return "#%d" % rank


## Distance parcourue, avec la même échelle que l'affichage de la vitesse.
func _format_distance(units: float) -> String:
	var meters := units * KMH_PER_UNIT / 3.6
	if meters < 1000.0:
		return "%d m" % roundi(meters)
	return "%.2f km" % (meters / 1000.0)


func _format_time(seconds: float) -> String:
	var cents := int(seconds * 100.0)
	return "%02d:%02d.%02d" % [cents / 6000, cents / 100 % 60, cents % 100]
