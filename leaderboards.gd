extends Node
## Classements Game Center, sur iPhone seulement (extension GameCenterKit,
## téléchargée par Codemagic au moment du build iOS). Ailleurs, rien ne se passe.
##
## Les identifiants doivent exister à l'identique dans App Store Connect.

signal connected   # le joueur est connecté à Game Center
signal failed(message: String)   # un écran Game Center n'a pas pu s'ouvrir

const MAZE_LEVELS := "tlight.maze.levels"        # labyrinthe : niveaux terminés
const RALLY_TIME := "tlight.rally.survival"       # rallye survie : plus longue survie (centièmes de s)
const RALLY_LEVELS := "tlight.rally.levels"       # rallye niveaux : niveaux réussis
const ARENA_EXPERT := "tlight.arena.expert"       # arène : victoires contre des bots experts

var game_center: Object = null
var ready_to_post := false


func _ready() -> void:
	if not Engine.has_singleton("GameCenterKit"):
		return
	game_center = Engine.get_singleton("GameCenterKit")
	game_center.authenticated.connect(_on_authenticated)
	game_center.score_submitted.connect(_on_score_submitted)
	game_center.panel_failed.connect(_on_panel_failed)
	game_center.authenticate()


## Vrai si on peut envoyer des scores et ouvrir les classements.
func is_available() -> bool:
	return ready_to_post


## Envoie un score entier. Game Center ne garde que le meilleur de chaque joueur.
func post(leaderboard_id: String, score: int) -> void:
	if ready_to_post and score > 0:
		game_center.submit_score(leaderboard_id, score)


## Le bouton Game Center natif, dans un coin de l'écran : visible au menu seulement.
func show_access_point(visible: bool) -> void:
	if ready_to_post:
		game_center.set_access_point_visible(visible)


## Ouvre l'écran natif d'un classement.
func show(leaderboard_id: String) -> void:
	if ready_to_post:
		game_center.show_leaderboard(leaderboard_id)


func _on_authenticated(ok: bool, error: String) -> void:
	ready_to_post = ok
	if ok:
		connected.emit()
	else:
		push_warning("Game Center : connexion impossible (%s)" % error)


func _on_score_submitted(ok: bool, leaderboard_id: String, error: String) -> void:
	if not ok:
		push_warning("Game Center : score refusé pour %s (%s)" % [leaderboard_id, error])


func _on_panel_failed(_panel: String, error: String) -> void:
	failed.emit(error)
