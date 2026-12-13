class_name BlockShapes
extends RefCounted
## Defines Block Blast polyominoes, layer-adaptive coin gems, and soft modern block rendering.

const PIECE_COLORS: Array[Color] = [
	Color(0.32, 0.56, 0.84), # Yumuşak Mavi
	Color(0.84, 0.42, 0.38), # Yumuşak Mercan
	Color(0.32, 0.72, 0.48), # Yumuşak Zümrüt
	Color(0.86, 0.64, 0.28), # Sıcak Kehribar
	Color(0.62, 0.42, 0.80), # Yumuşak Ametist
	Color(0.28, 0.70, 0.74), # Mat Turkuaz
]

const SHAPES: Array[Dictionary] = [
	{"id": "dot_1", "weight": 8, "cells": [Vector2i(0, 0)]},
	{"id": "line_2h", "weight": 12, "cells": [Vector2i(0, 0), Vector2i(1, 0)]},
	{"id": "line_2v", "weight": 12, "cells": [Vector2i(0, 0), Vector2i(0, 1)]},
	{"id": "line_3h", "weight": 12, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]},
	{"id": "line_3v", "weight": 12, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)]},
	{"id": "line_4h", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]},
	{"id": "line_4v", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3)]},
	{"id": "line_5h", "weight": 4, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]},
	{"id": "line_5v", "weight": 4, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(0, 4)]},
	{"id": "sq_2x2", "weight": 12, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]},
	{"id": "sq_3x3", "weight": 3, "cells": [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
		Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1),
		Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2),
	]},
	{"id": "corner_tl", "weight": 9, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]},
	{"id": "corner_tr", "weight": 9, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]},
	{"id": "corner_bl", "weight": 9, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]},
	{"id": "corner_br", "weight": 9, "cells": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]},
	{"id": "big_l_bl", "weight": 4, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]},
	{"id": "big_l_br", "weight": 4, "cells": [Vector2i(2, 0), Vector2i(2, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]},
	{"id": "big_l_tl", "weight": 4, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(0, 2)]},
	{"id": "big_l_tr", "weight": 4, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)]},
	{"id": "l_1", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2)]},
	{"id": "l_2", "weight": 7, "cells": [Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(0, 2)]},
	{"id": "l_3", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1)]},
	{"id": "l_4", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1)]},
	{"id": "t_down", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(1, 1)]},
	{"id": "t_up", "weight": 7, "cells": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1)]},
	{"id": "t_right", "weight": 7, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)]},
	{"id": "t_left", "weight": 7, "cells": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)]},
	{"id": "z_h", "weight": 6, "cells": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1)]},
	{"id": "s_h", "weight": 6, "cells": [Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1)]},
	{"id": "z_v", "weight": 6, "cells": [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 2)]},
	{"id": "s_v", "weight": 6, "cells": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)]},
]


static func get_shape_bounds(cells: Array) -> Vector2i:
	var max_x := 0
	var max_y := 0
	for c in cells:
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	return Vector2i(max_x + 1, max_y + 1)


static func pick_random_piece(gem_color: Color, gem_value: int, gem_chance_bonus: float = 0.0) -> Dictionary:
	var total_weight := 0
	for shape in SHAPES:
		total_weight += shape["weight"]

	var roll := randi() % total_weight
	var accum := 0
	var chosen: Dictionary = SHAPES[0]
	for shape in SHAPES:
		accum += shape["weight"]
		if roll < accum:
			chosen = shape
			break

	var cells: Array[Vector2i] = []
	for c in chosen["cells"]:
		cells.append(c)

	var base_color: Color = PIECE_COLORS[randi() % PIECE_COLORS.size()]
	var gems: Dictionary = {}
	var dynamites: Dictionary = {}
	var chance := clampf(0.52 + gem_chance_bonus, 0.0, 0.95)
	if randf() < chance:
		var gem_cell: Vector2i = cells[randi() % cells.size()]
		gems[gem_cell] = {"color": gem_color, "value": gem_value}

	# ~12% chance to spawn a special Dynamite cell on multi-cell pieces
	if cells.size() >= 2 and randf() < 0.12:
		var dyn_cell: Vector2i = cells[randi() % cells.size()]
		if not gems.has(dyn_cell):
			dynamites[dyn_cell] = true

	return {
		"id": chosen["id"],
		"cells": cells,
		"bounds": get_shape_bounds(cells),
		"color": base_color,
		"gems": gems,
		"dynamites": dynamites,
	}


static var _box_cache: Dictionary = {}


static func draw_rounded_box(canvas: CanvasItem, rect: Rect2, color: Color, radius: float, border_color: Color = Color.TRANSPARENT, border_w: int = 0) -> void:
	var r: int = int(clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5))
	var key: int = (r << 8) | border_w
	var style: StyleBoxFlat = _box_cache.get(key, null)
	if style == null:
		style = StyleBoxFlat.new()
		style.corner_radius_top_left = r
		style.corner_radius_top_right = r
		style.corner_radius_bottom_left = r
		style.corner_radius_bottom_right = r
		style.border_width_left = border_w
		style.border_width_top = border_w
		style.border_width_right = border_w
		style.border_width_bottom = border_w
		_box_cache[key] = style
	style.bg_color = color
	if border_w > 0:
		style.border_color = border_color
	canvas.draw_style_box(style, rect)


static func draw_modern_block(canvas: CanvasItem, rect: Rect2, color: Color, gem_color: Color, radius: float, is_dynamite: bool = false) -> void:
	var alpha := color.a
	# Soft drop shadow
	var shadow_rect := Rect2(rect.position + Vector2(0, 3.0), rect.size)
	draw_rounded_box(canvas, shadow_rect, Color(0.02, 0.03, 0.05, 0.40 * alpha), radius)

	# 3D bottom lip
	var lip_col := color.darkened(0.34)
	lip_col.a = alpha
	draw_rounded_box(canvas, rect, lip_col, radius)

	# Main face
	var face := Rect2(rect.position + Vector2(2.0, 2.0), Vector2(rect.size.x - 4.0, rect.size.y - 5.0))
	var face_col := color
	face_col.a = alpha
	draw_rounded_box(canvas, face, face_col, maxf(2.0, radius - 2.0))

	# Soft top highlight
	var top_bevel := Rect2(face.position + Vector2(3.0, 2.0), Vector2(face.size.x - 6.0, face.size.y * 0.30))
	draw_rounded_box(canvas, top_bevel, Color(1.0, 1.0, 1.0, 0.20 * alpha), maxf(2.0, radius * 0.45))

	if is_dynamite:
		_draw_dynamite_icon(canvas, face, alpha)
	elif gem_color.a > 0.01:
		_draw_gem_icon(canvas, face, gem_color, alpha)


static func _draw_dynamite_icon(canvas: CanvasItem, face: Rect2, alpha: float) -> void:
	var c := face.get_center()
	var s := face.size.x * 0.28
	# Dark socket
	draw_rounded_box(canvas, Rect2(c - Vector2(s * 1.1, s * 0.9), Vector2(s * 2.2, s * 2.0)), Color(0.08, 0.05, 0.04, 0.65 * alpha), 5.0)
	# Red TNT sticks
	draw_rounded_box(canvas, Rect2(c + Vector2(-s * 0.75, -s * 0.55), Vector2(s * 1.5, s * 1.35)), Color(0.92, 0.22, 0.18, alpha), 3.0)
	# Yellow band
	canvas.draw_rect(Rect2(c + Vector2(-s * 0.75, -s * 0.1), Vector2(s * 1.5, s * 0.35)), Color(0.98, 0.82, 0.24, alpha))
	# Fuse & glowing spark
	canvas.draw_line(c + Vector2(0, -s * 0.55), c + Vector2(s * 0.45, -s * 1.05), Color(0.85, 0.78, 0.65, alpha), 2.5)
	canvas.draw_circle(c + Vector2(s * 0.5, -s * 1.1), 4.0, Color(1.0, 0.92, 0.35, alpha))


static func _draw_gem_icon(canvas: CanvasItem, face: Rect2, gem_color: Color, alpha: float) -> void:
	var col := gem_color
	col.a = alpha
	var center := face.get_center()
	var r := face.size.x * 0.27

	# Soft socket
	var socket := PackedVector2Array([
		center + Vector2(0, -r * 1.18),
		center + Vector2(r * 1.18, 0),
		center + Vector2(0, r * 1.18),
		center + Vector2(-r * 1.18, 0),
	])
	canvas.draw_colored_polygon(socket, Color(0.05, 0.06, 0.09, 0.50 * alpha))

	# Outer gem
	var outer := PackedVector2Array([
		center + Vector2(0, -r),
		center + Vector2(r, 0),
		center + Vector2(0, r),
		center + Vector2(-r, 0),
	])
	canvas.draw_colored_polygon(outer, col)

	# Inner bright facet
	var inner_col := col.lightened(0.42)
	inner_col.a = alpha
	var inner := PackedVector2Array([
		center + Vector2(0, -r * 0.45),
		center + Vector2(r * 0.45, 0),
		center + Vector2(0, r * 0.45),
		center + Vector2(-r * 0.45, 0),
	])
	canvas.draw_colored_polygon(inner, inner_col)
