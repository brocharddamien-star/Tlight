extends Control
## Rallye : icône du prochain virage, comme un panneau de copilote.
## Quatre formes, chacune à gauche ou à droite :
## - virage simple : une flèche coudée ;
## - demi-tour (deux virages collés) : un U serré et arrondi ;
## - double virage (une case droite entre les deux) : un U carré et large ;
## - gauche-droite / droite-gauche rapide : une flèche en S.

var kind := "turn"     # "turn", "hairpin", "double" ou "quick"
var side := 1          # côté du premier virage : -1 gauche, 1 droite
var color := Color.CYAN

const WIDTH := 9.0


func show_call(new_kind: String, new_side: int, new_color: Color) -> void:
	kind = new_kind
	side = new_side
	color = new_color
	queue_redraw()


func _draw() -> void:
	var s := size / 100.0   # dessin fait dans un carré de 100 x 100
	draw_style_box(_frame(), Rect2(Vector2.ZERO, size))
	var points := PackedVector2Array()
	var tip: Vector2
	var dir: Vector2
	match kind:
		"hairpin":
			# Monte, fait le tour par le haut, redescend : un U serré
			points.append(Vector2(32, 88))
			points.append(Vector2(32, 46))
			for k in range(1, 20):
				var a := PI + PI * k / 20.0
				points.append(Vector2(50, 46) + Vector2(cos(a), sin(a)) * 18.0)
			points.append(Vector2(68, 46))
			points.append(Vector2(68, 66))
			tip = Vector2(68, 82)
			dir = Vector2.DOWN
		"double":
			# Deux angles droits avec un palier entre eux : un U carré et large
			points.append(Vector2(22, 88))
			points.append(Vector2(22, 26))
			points.append(Vector2(78, 26))
			points.append(Vector2(78, 64))
			tip = Vector2(78, 82)
			dir = Vector2.DOWN
		"quick":
			# Un pas de côté puis on remonte : un S anguleux
			points.append(Vector2(34, 90))
			points.append(Vector2(34, 60))
			points.append(Vector2(66, 60))
			points.append(Vector2(66, 32))
			tip = Vector2(66, 14)
			dir = Vector2.UP
		_:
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
