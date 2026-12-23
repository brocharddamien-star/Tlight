extends Control
## Circuit : le dessin du tracé en petit, dans le panneau de droite, avec un point
## pour la moto et un trait vert pour la ligne de départ.

const LINE := Color("3fe6ff")
const BIKE := Color("ff9a3c")
const START := Color("5dff9a")

var loop: Array[Vector2i] = []
var bike_cell := Vector2.ZERO    # position de la moto, en cases (à virgule)


func show_loop(cells: Array[Vector2i]) -> void:
	loop = cells
	queue_redraw()


func move_bike(cell: Vector2) -> void:
	bike_cell = cell
	queue_redraw()


func _draw() -> void:
	if loop.is_empty():
		return
	var lo := Vector2(loop[0])
	var hi := lo
	for c in loop:
		lo = lo.min(Vector2(c))
		hi = hi.max(Vector2(c))
	var span := hi - lo + Vector2.ONE
	var s := minf((size.x - 16.0) / span.x, (size.y - 16.0) / span.y)
	var o := (size - span * s) / 2.0 - lo * s
	var points := PackedVector2Array()
	for c in loop:
		points.append(o + (Vector2(c) + Vector2(0.5, 0.5)) * s)
	points.append(points[0])
	draw_polyline(points, Color(LINE, 0.25), s * 0.9, true)
	draw_polyline(points, LINE, maxf(s * 0.3, 2.0), true)
	# Ligne de départ : en travers de la case (0, 0), qu'on traverse vers le haut
	var start := o + Vector2(0.5, 1.0) * s
	draw_line(start - Vector2(s * 0.6, 0), start + Vector2(s * 0.6, 0), START, 2.0)
	draw_circle(o + bike_cell * s, maxf(s * 0.45, 4.0), BIKE)
