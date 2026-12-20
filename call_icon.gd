extends Control
## Rallye : icône du prochain virage, comme un panneau de copilote.
## Quatre dessins : gauche, droite, demi-tour gauche, demi-tour droite.

var side := 1          # -1 gauche, 1 droite
var hairpin := false
var color := Color.CYAN

const WIDTH := 9.0


func show_turn(new_side: int, new_hairpin: bool, new_color: Color) -> void:
	side = new_side
	hairpin = new_hairpin
	color = new_color
	queue_redraw()


func _draw() -> void:
	var s := size / 100.0   # dessin fait dans un carré de 100 x 100
	draw_style_box(_frame(), Rect2(Vector2.ZERO, size))
	var points := PackedVector2Array()
	var tip: Vector2
	var dir: Vector2
	if hairpin:
		# Monte, fait le tour par le haut, redescend : un U
		points.append(Vector2(32, 88))
		points.append(Vector2(32, 46))
		for k in range(1, 20):
			var a := PI + PI * k / 20.0
			points.append(Vector2(50, 46) + Vector2(cos(a), sin(a)) * 18.0)
		points.append(Vector2(68, 46))
		points.append(Vector2(68, 66))
		tip = Vector2(68, 82)
		dir = Vector2.DOWN
	else:
		# Monte puis tourne : un L à l'envers
		points.append(Vector2(38, 88))
		points.append(Vector2(38, 42))
		points.append(Vector2(68, 42))
		tip = Vector2(84, 42)
		dir = Vector2.RIGHT
	if side < 0:   # à gauche : le même dessin en miroir
		for i in points.size():
			points[i].x = 100.0 - points[i].x
		tip.x = 100.0 - tip.x
		dir.x = -dir.x
	for i in points.size():
		points[i] *= s
	draw_polyline(points, color, WIDTH * s.x, true)
	var back := tip - dir * 20.0
	var across := Vector2(-dir.y, dir.x) * 15.0
	draw_colored_polygon(PackedVector2Array([tip * s, (back + across) * s, (back - across) * s]), color)


func _frame() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.016, 0.06, 0.09, 0.75)
	box.border_color = color
	box.set_border_width_all(2)
	box.set_corner_radius_all(14)
	return box
