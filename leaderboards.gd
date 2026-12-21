extends Node
## Classements Game Center, sur iPhone seulement (extension godot-gamecenter
## d'Onibaku, licence MIT, téléchargée par Codemagic au moment du build iOS).
## Ailleurs, rien ne se passe et is_supported() est faux.
##
## Les identifiants doivent exister à l'identique dans App Store Connect.

signal connected       # le joueur est connecté à Game Center
signal scores_changed  # un score Game Center (du joueur ou n°1 mondial) vient d'être relu

const MAZE_LEVELS := "tlight.maze.levels"        # labyrinthe : niveaux terminés
const RALLY_TIME := "tlight.rally.survival"       # rallye survie : plus longue survie (centièmes de s)
const RALLY_LEVELS := "tlight.rally.levels"       # rallye niveaux : niveaux réussis
const ARENA_EXPERT := "tlight.arena.expert"       # arène : victoires contre des bots experts
const ALL := [MAZE_LEVELS, RALLY_TIME, RALLY_LEVELS, ARENA_EXPERT]

var game_center: Object = null
var ready_to_post := false
var scores := {}   # classement -> [score, rang] du joueur dans Game Center
var tops := {}     # classement -> [score, pseudo] du n°1 mondial


func _ready() -> void:
	if not Engine.has_singleton("GodotGameCenter"):
		return
	game_center = Engine.get_singleton("GodotGameCenter")
	game_center.authenticated.connect(_on_authenticated)
	game_center.score_submitted.connect(_on_score_submitted)
	game_center.player_score_loaded.connect(_on_player_score_loaded)
	# Ajout compilé par Codemagic (tools/gamecenter_top_score.patch) : absent de l'extension d'origine
	if game_center.has_signal("top_score_loaded"):
		game_center.top_score_loaded.connect(_on_top_score_loaded)
	game_center.authenticate()


## Vrai sur iPhone, là où Game Center existe.
func is_supported() -> bool:
	return game_center != null


## Vrai si on peut envoyer des scores et ouvrir les classements.
func is_available() -> bool:
	return ready_to_post


## Envoie un score entier. Game Center ne garde que le meilleur de chaque joueur.
func post(leaderboard_id: String, score: int) -> void:
	if ready_to_post and score > 0:
		game_center.submit_score(leaderboard_id, score)


## Score et rang du joueur dans un classement, ou [] s'il n'en a pas encore.
func player_score(leaderboard_id: String) -> Array:
	return scores.get(leaderboard_id, [])


## Score et pseudo du n°1 mondial d'un classement, ou [] si personne n'a de score.
func top_score(leaderboard_id: String) -> Array:
	return tops.get(leaderboard_id, [])


## Le bouton Game Center natif, en haut à gauche : visible au menu seulement.
func show_access_point(visible: bool) -> void:
	if ready_to_post:
		game_center.set_access_point(visible, "top_left")


## Ouvre l'écran natif d'un classement.
func show(leaderboard_id: String) -> void:
	if ready_to_post:
		game_center.show_leaderboard(leaderboard_id)


func _on_authenticated(ok: bool, _alias: String, error: String) -> void:
	ready_to_post = ok
	if ok:
		connected.emit()
		for id: String in ALL:
			_reload(id)
	else:
		push_warning("Game Center : connexion impossible (%s)" % error)


func _on_score_submitted(leaderboard_id: String, error: String) -> void:
	if error.is_empty():
		_reload(leaderboard_id)   # nouveau rang, peut-être nouveau record mondial
	else:
		push_warning("Game Center : score refusé pour %s (%s)" % [leaderboard_id, error])


func _on_player_score_loaded(leaderboard_id: String, score: int, rank: int, error: String) -> void:
	if not error.is_empty():
		push_warning("Game Center : lecture impossible pour %s (%s)" % [leaderboard_id, error])
		return
	if rank > 0:
		scores[leaderboard_id] = [score, rank]
	else:
		scores.erase(leaderboard_id)
	scores_changed.emit()


func _reload(leaderboard_id: String) -> void:
	game_center.load_player_score(leaderboard_id)
	if game_center.has_method("load_top_score"):
		game_center.load_top_score(leaderboard_id)


func _on_top_score_loaded(leaderboard_id: String, score: int, alias: String, error: String) -> void:
	if not error.is_empty():
		push_warning("Game Center : n°1 illisible pour %s (%s)" % [leaderboard_id, error])
		return
	if score > 0:
		tops[leaderboard_id] = [score, alias]
	else:
		tops.erase(leaderboard_id)
	scores_changed.emit()
