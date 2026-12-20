extends Node
## Classements en ligne : Game Center sur iPhone (extension GameCenterKit).
## Ailleurs (Linux, Android pour l'instant), tout est simplement ignoré.
##
## Un classement par mode : survie solo, rallye, et un par niveau de labyrinthe.
## Les temps sont envoyés en centièmes de seconde : dans App Store Connect,
## chaque classement est au format « temps écoulé, au centième de seconde ».
## Survie et rallye : le plus long gagne. Labyrinthe : le plus court gagne.

signal connected   # le joueur est connecté à Game Center

const SURVIVAL_ID := "tlight.survie.solo"
const RALLY_ID := "tlight.survie.rallye"
const MAZE_PREFIX := "tlight.labyrinthe."   # suivi du niveau sur 2 chiffres : tlight.labyrinthe.01

var game_center: Object = null
var ready_to_post := false


## Identifiant du classement d'un niveau de labyrinthe.
static func maze_id(level: int) -> String:
	return MAZE_PREFIX + "%02d" % level


static func survival_id(rally: bool) -> String:
	return RALLY_ID if rally else SURVIVAL_ID


func _ready() -> void:
	if not Engine.has_singleton("GameCenterKit"):
		return
	game_center = Engine.get_singleton("GameCenterKit")
	game_center.authenticated.connect(_on_authenticated)
	game_center.score_submitted.connect(_on_score_submitted)
	game_center.authenticate()


## Vrai si on peut envoyer des scores et ouvrir les classements.
func is_available() -> bool:
	return ready_to_post


## Envoie un temps (en secondes). Game Center ne garde que le meilleur de chacun.
func post_time(leaderboard_id: String, seconds: float) -> void:
	if not ready_to_post or seconds <= 0.0:
		return
	game_center.submit_score(leaderboard_id, roundi(seconds * 100.0))


## Ouvre le classement demandé (écran natif de Game Center).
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
