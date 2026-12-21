extends Control
## Carte vue de dessus, vide au départ, sauf la sortie, toujours visible :
## elle se remplit avec les cases découvertes.

const Maze := preload("res://maze.gd")
const CYAN := Color("3fe6ff")
const ORANGE := Color("ff9a3c")
const GREEN := Color("5dff9a")

var maze: Maze
var known_cells := {}              # cases découvertes
var known_walls: Array[Vector4] = []
var path := PackedVector2Array()   # trajet, en cases ; le dernier point est la moto


func clear() -> void:
	known_cells.clear()
	known_walls.clear()


## Ajoute une case : on retient les morceaux de murs qui la touchent.
func discover(cell: Vector2i) -> void:
	if known_cells.has(cell):
		return
	known_cells[cell] = true
	var low := Vector2(cell)
	var high := low + Vector2.ONE
	for w in maze.walls:
		var a := Vector2(w.x, w.y).max(low)
		var b := Vector2(w.z, w.w).min(high)
		if a.x <= b.x and a.y <= b.y and a != b:
			known_walls.append(Vector4(a.x, a.y, b.x, b.y))


func _draw() -> void:
	if maze == null:
		return
	var s := minf((size.x - 4.0) / maze.cols, (size.y - 4.0) / maze.rows)
	var o := (size - Vector2(maze.cols, maze.rows) * s) / 2.0
	var frame := Rect2(o, Vector2(maze.cols, maze.rows) * s)
	draw_rect(frame, Color("03090d"))
	draw_rect(frame, CYAN, false, 2.0)

	var exit_area := Rect2(o + maze.exit_rect.position * s, maze.exit_rect.size * s)
	draw_rect(exit_area, Color(GREEN, 0.45))
	draw_rect(exit_area, GREEN, false, 1.5)
	var font_size := clampi(int(s * 0.8), 8, 14)
	draw_string(ThemeDB.fallback_font, Vector2(exit_area.position.x, exit_area.get_center().y + font_size * 0.36),
			"E", HORIZONTAL_ALIGNMENT_CENTER, exit_area.size.x, font_size, Color.WHITE)

	for w in known_walls:
		draw_line(o + Vector2(w.x, w.y) * s, o + Vector2(w.z, w.w) * s, CYAN, 2.0)

	if path.size() >= 2:
		for i in range(path.size() - 1):
			draw_line(o + path[i] * s, o + path[i + 1] * s, ORANGE, 2.5)
	if path.size() >= 1:
		draw_circle(o + path[path.size() - 1] * s, 4.5, ORANGE)
