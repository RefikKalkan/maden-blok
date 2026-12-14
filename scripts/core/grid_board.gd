class_name GridBoard
extends Control
## 8x8 Block Blast grid with compact sizing, layer-colored coin gems, and emergency revive clear.

signal board_changed

const GRID_SIZE := 8
const CELL_GAP := 5.0
const CORNER_RADIUS := 10.0

## Each cell is either null or { "color": Color, "gem_color": Color, "gem_value": int }
var _grid: Array = []

var _theme_frame_color: Color = Color(0.24, 0.38, 0.22)
var _theme_slot_color: Color = Color(0.18, 0.28, 0.16)
var _theme_border_color: Color = Color(0.36, 0.56, 0.30)

var _ghost_cells: Array[Vector2i] = []
var _ghost_color: Color = Color.WHITE
var _ghost_valid: bool = false
var _preview_clear_rows: Array[int] = []
var _preview_clear_cols: Array[int] = []
var _clearing_cells: Array[Dictionary] = []


func _ready() -> void:
	reset_board()


func set_layer_theme(layer_col: Color, accent_col: Color) -> void:
	_theme_frame_color = layer_col.darkened(0.45)
	_theme_slot_color = layer_col.darkened(0.28)
	_theme_border_color = accent_col.darkened(0.15)
	queue_redraw()


func reset_board() -> void:
	_grid.clear()
	for y in range(GRID_SIZE):
		var row: Array = []
		row.resize(GRID_SIZE)
		row.fill(null)
		_grid.append(row)
	_clearing_cells.clear()
	clear_ghost()
	queue_redraw()


## Called by Emergency Revive Team: clears the middle 4x4 area so the player can continue.
func clear_emergency_space() -> void:
	for y in range(2, 6):
		for x in range(2, 6):
			var cell_data = _grid[y][x]
			if cell_data != null:
				_clearing_cells.append({
					"pos": Vector2i(x, y),
					"color": cell_data["color"],
					"gem_color": cell_data["gem_color"],
					"t": 0.0,
				})
				_grid[y][x] = null
	clear_ghost()
	queue_redraw()
	board_changed.emit()


func _process(delta: float) -> void:
	if _clearing_cells.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for item in _clearing_cells:
		item["t"] += delta * 4.5
		if item["t"] < 1.0:
			remaining.append(item)
	_clearing_cells = remaining
	queue_redraw()


func get_cell_size() -> float:
	var usable := minf(size.x, size.y) - CELL_GAP * (GRID_SIZE + 1)
	return maxf(24.0, usable / float(GRID_SIZE))


func get_board_origin() -> Vector2:
	var cell_sz := get_cell_size()
	var total_sz := cell_sz * GRID_SIZE + CELL_GAP * (GRID_SIZE + 1)
	return (size - Vector2(total_sz, total_sz)) * 0.5


func grid_to_local_rect(gx: int, gy: int) -> Rect2:
	var cell_sz := get_cell_size()
	var origin := get_board_origin()
	var x := origin.x + CELL_GAP + gx * (cell_sz + CELL_GAP)
	var y := origin.y + CELL_GAP + gy * (cell_sz + CELL_GAP)
	return Rect2(x, y, cell_sz, cell_sz)


func global_top_left_to_grid(top_left_global: Vector2) -> Vector2i:
	var local_pos := top_left_global - global_position
	var origin := get_board_origin()
	var step := get_cell_size() + CELL_GAP
	var rel := (local_pos - origin - Vector2(CELL_GAP, CELL_GAP)) / step
	return Vector2i(roundi(rel.x), roundi(rel.y))


func can_place_piece(cells: Array, grid_pos: Vector2i) -> bool:
	for c in cells:
		var gx: int = grid_pos.x + c.x
		var gy: int = grid_pos.y + c.y
		if gx < 0 or gx >= GRID_SIZE or gy < 0 or gy >= GRID_SIZE:
			return false
		if _grid[gy][gx] != null:
			return false
	return true


func can_piece_fit_anywhere(piece: Dictionary) -> bool:
	var cells: Array = piece["cells"]
	var bounds: Vector2i = piece["bounds"]
	for y in range(GRID_SIZE - bounds.y + 1):
		for x in range(GRID_SIZE - bounds.x + 1):
			if can_place_piece(cells, Vector2i(x, y)):
				return true
	return false


func can_any_piece_fit(pieces: Array) -> bool:
	for p in pieces:
		if p != null and can_piece_fit_anywhere(p):
			return true
	return false


func get_fill_ratio() -> float:
	var filled := 0
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			if _grid[y][x] != null:
				filled += 1
	return float(filled) / float(GRID_SIZE * GRID_SIZE)


func evaluate_piece_for_ai(piece: Dictionary) -> Dictionary:
	var cells: Array = piece["cells"]
	var bounds: Vector2i = piece["bounds"]
	var fit_count := 0
	var max_clears := 0

	for y in range(GRID_SIZE - bounds.y + 1):
		for x in range(GRID_SIZE - bounds.x + 1):
			var pos := Vector2i(x, y)
			if can_place_piece(cells, pos):
				fit_count += 1
				var placed_cells: Array[Vector2i] = []
				for c in cells:
					placed_cells.append(pos + c)
				var clr := _predict_clears(placed_cells)
				var total_clr: int = clr["rows"].size() + clr["cols"].size()
				if total_clr > max_clears:
					max_clears = total_clr

	return {
		"fits": fit_count > 0,
		"fit_count": fit_count,
		"max_clears": max_clears,
	}


## Returns a boolean 8x8 snapshot of the current board (true = occupied, false = empty).
func get_sim_snapshot() -> Array:
	var sim: Array = []
	for y in range(GRID_SIZE):
		var row: Array = []
		for x in range(GRID_SIZE):
			row.append(_grid[y][x] != null)
		sim.append(row)
	return sim


## Returns all valid placement positions for `cells` on a simulated 8x8 boolean board, sorted by line clears.
func get_sim_valid_placements(sim: Array, cells: Array, bounds: Vector2i) -> Array[Dictionary]:
	var placements: Array[Dictionary] = []
	for y in range(GRID_SIZE - bounds.y + 1):
		for x in range(GRID_SIZE - bounds.x + 1):
			var pos := Vector2i(x, y)
			if _sim_can_place(sim, cells, pos):
				var clr := _sim_count_clears(sim, cells, pos)
				placements.append({"pos": pos, "clears": clr})
	placements.sort_custom(func(a, b): return a["clears"] > b["clears"])
	return placements


## Simulates placing `cells` at `pos` on `sim` and clearing any completed rows/cols.
func simulate_step(sim: Array, cells: Array, pos: Vector2i) -> Array:
	return _sim_apply(sim, cells, pos)


## Verifies that a 3-piece trio has at least one valid placement order on the current board.
func is_trio_solvable(pieces: Array) -> bool:
	var sim := get_sim_snapshot()
	return _solve_trio_dfs(sim, pieces, 0)


func _solve_trio_dfs(sim: Array, pieces: Array, used_mask: int) -> bool:
	if used_mask == 7:
		return true

	for i in range(3):
		if (used_mask & (1 << i)) != 0:
			continue
		var p: Dictionary = pieces[i]
		var cells: Array = p["cells"]
		var bounds: Vector2i = p["bounds"]
		var candidates: Array[Dictionary] = []

		for y in range(GRID_SIZE - bounds.y + 1):
			for x in range(GRID_SIZE - bounds.x + 1):
				if _sim_can_place(sim, cells, Vector2i(x, y)):
					var clr_score := _sim_count_clears(sim, cells, Vector2i(x, y))
					candidates.append({"pos": Vector2i(x, y), "score": clr_score})

		if candidates.is_empty():
			continue

		# Try line-clearing placements first, limit branching to keep frame time < 1ms
		candidates.sort_custom(func(a, b): return a["score"] > b["score"])
		var limit := mini(candidates.size(), 5)
		for k in range(limit):
			var next_sim := _sim_apply(sim, cells, candidates[k]["pos"])
			if _solve_trio_dfs(next_sim, pieces, used_mask | (1 << i)):
				return true

	return false


func _sim_can_place(sim: Array, cells: Array, pos: Vector2i) -> bool:
	for c in cells:
		if sim[pos.y + c.y][pos.x + c.x]:
			return false
	return true


func _sim_count_clears(sim: Array, cells: Array, pos: Vector2i) -> int:
	var placed := {}
	for c in cells:
		placed[Vector2i(pos.x + c.x, pos.y + c.y)] = true
	var clears := 0
	for y in range(GRID_SIZE):
		var full := true
		for x in range(GRID_SIZE):
			if not sim[y][x] and not placed.has(Vector2i(x, y)):
				full = false
				break
		if full:
			clears += 1
	for x in range(GRID_SIZE):
		var full := true
		for y in range(GRID_SIZE):
			if not sim[y][x] and not placed.has(Vector2i(x, y)):
				full = false
				break
		if full:
			clears += 1
	return clears


func _sim_apply(sim: Array, cells: Array, pos: Vector2i) -> Array:
	var next_sim: Array = []
	for y in range(GRID_SIZE):
		next_sim.append(sim[y].duplicate())
	for c in cells:
		next_sim[pos.y + c.y][pos.x + c.x] = true

	var full_rows: Array[int] = []
	for y in range(GRID_SIZE):
		var full := true
		for x in range(GRID_SIZE):
			if not next_sim[y][x]:
				full = false
				break
		if full:
			full_rows.append(y)

	var full_cols: Array[int] = []
	for x in range(GRID_SIZE):
		var full := true
		for y in range(GRID_SIZE):
			if not next_sim[y][x]:
				full = false
				break
		if full:
			full_cols.append(x)

	for r in full_rows:
		for x in range(GRID_SIZE):
			next_sim[r][x] = false
	for col in full_cols:
		for y in range(GRID_SIZE):
			next_sim[y][col] = false

	return next_sim


func update_ghost(piece: Dictionary, top_left_global: Vector2) -> Vector2i:
	var grid_pos := global_top_left_to_grid(top_left_global)
	var cells: Array = piece["cells"]

	_ghost_cells.clear()
	_preview_clear_rows.clear()
	_preview_clear_cols.clear()

	if can_place_piece(cells, grid_pos):
		_ghost_valid = true
		_ghost_color = piece["color"]
		for c in cells:
			_ghost_cells.append(grid_pos + c)
		var clear_info := _predict_clears(_ghost_cells)
		_preview_clear_rows = clear_info["rows"]
		_preview_clear_cols = clear_info["cols"]
	else:
		_ghost_valid = false
		grid_pos = Vector2i(-1, -1)

	queue_redraw()
	return grid_pos


func clear_ghost() -> void:
	if _ghost_valid or not _ghost_cells.is_empty():
		_ghost_valid = false
		_ghost_cells.clear()
		_preview_clear_rows.clear()
		_preview_clear_cols.clear()
		queue_redraw()


func place_piece(piece: Dictionary, grid_pos: Vector2i) -> Dictionary:
	var cells: Array = piece["cells"]
	if not can_place_piece(cells, grid_pos):
		return {"success": false}

	var gems: Dictionary = piece.get("gems", {})
	var dynamites: Dictionary = piece.get("dynamites", {})
	var base_color: Color = piece["color"]

	for c in cells:
		var gx: int = grid_pos.x + c.x
		var gy: int = grid_pos.y + c.y
		var gem_info = gems.get(c, null)
		var g_col := Color.TRANSPARENT
		var g_val := 0
		if gem_info != null:
			g_col = gem_info["color"]
			g_val = gem_info["value"]
		var is_dyn: bool = dynamites.get(c, false)
		_grid[gy][gx] = {
			"color": base_color,
			"gem_color": g_col,
			"gem_value": g_val,
			"is_dynamite": is_dyn,
		}

	clear_ghost()

	var clear_info := _predict_clears([])
	var full_rows: Array[int] = clear_info["rows"]
	var full_cols: Array[int] = clear_info["cols"]

	var cleared_coins := 0
	var cleared_gem_count := 0
	var cleared_positions: Dictionary = {}

	for r in full_rows:
		for x in range(GRID_SIZE):
			cleared_positions[Vector2i(x, r)] = true

	for col in full_cols:
		for y in range(GRID_SIZE):
			cleared_positions[Vector2i(col, y)] = true

	# Expand mini blast (center + left/right neighbors = 1/3 of 3x3) for Dynamite cells
	var dynamite_blasts := 0
	var exploded_set := {}
	var queue: Array = cleared_positions.keys()
	while not queue.is_empty():
		var pos: Vector2i = queue.pop_front()
		var cell_data = _grid[pos.y][pos.x]
		if cell_data != null and cell_data.get("is_dynamite", false) and not exploded_set.has(pos):
			exploded_set[pos] = true
			dynamite_blasts += 1
			for offset: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
				var nx: int = pos.x + offset.x
				var ny: int = pos.y + offset.y
				if nx >= 0 and nx < GRID_SIZE and ny >= 0 and ny < GRID_SIZE:
					var npos := Vector2i(nx, ny)
					if not cleared_positions.has(npos):
						cleared_positions[npos] = true
						queue.append(npos)

	for pos in cleared_positions.keys():
		var cell_data = _grid[pos.y][pos.x]
		if cell_data != null:
			var g_val: int = cell_data["gem_value"]
			if g_val > 0:
				cleared_coins += g_val
				cleared_gem_count += 1
			_clearing_cells.append({
				"pos": pos,
				"color": cell_data["color"],
				"gem_color": cell_data["gem_color"],
				"is_dynamite": cell_data.get("is_dynamite", false),
				"t": 0.0,
			})
			_grid[pos.y][pos.x] = null

	queue_redraw()
	board_changed.emit()

	return {
		"success": true,
		"placed_count": cells.size(),
		"cleared_lines": full_rows.size() + full_cols.size(),
		"cleared_coins": cleared_coins,
		"cleared_gem_count": cleared_gem_count,
		"dynamite_blasts": dynamite_blasts,
	}


func _predict_clears(extra_cells: Array[Vector2i]) -> Dictionary:
	var extra_set: Dictionary = {}
	for c in extra_cells:
		extra_set[c] = true

	var rows: Array[int] = []
	for y in range(GRID_SIZE):
		var full := true
		for x in range(GRID_SIZE):
			if _grid[y][x] == null and not extra_set.has(Vector2i(x, y)):
				full = false
				break
		if full:
			rows.append(y)

	var cols: Array[int] = []
	for x in range(GRID_SIZE):
		var full := true
		for y in range(GRID_SIZE):
			if _grid[y][x] == null and not extra_set.has(Vector2i(x, y)):
				full = false
				break
		if full:
			cols.append(x)

	return {"rows": rows, "cols": cols}


func _draw() -> void:
	# Background frame & stone slots are rendered by WorldBackdrop; only draw active blocks & highlights!
	for y in range(GRID_SIZE):
		for x in range(GRID_SIZE):
			var rect := grid_to_local_rect(x, y)
			var is_preview_clear := (y in _preview_clear_rows) or (x in _preview_clear_cols)

			if _grid[y][x] == null:
				if is_preview_clear:
					BlockShapes.draw_rounded_box(
						self,
						rect,
						Color(1.0, 0.85, 0.32, 0.25),
						CORNER_RADIUS,
						Color(1.0, 0.85, 0.32, 0.75),
						2
					)
			else:
				var cell_data: Dictionary = _grid[y][x]
				var col: Color = cell_data["color"]
				if is_preview_clear:
					col = col.lightened(0.32)
				BlockShapes.draw_modern_block(self, rect, col, cell_data["gem_color"], CORNER_RADIUS, cell_data.get("is_dynamite", false))

	if _ghost_valid:
		for g_pos in _ghost_cells:
			var rect := grid_to_local_rect(g_pos.x, g_pos.y)
			var ghost_col := Color(_ghost_color.r, _ghost_color.g, _ghost_color.b, 0.50)
			BlockShapes.draw_rounded_box(self, rect, ghost_col, CORNER_RADIUS, Color(1, 1, 1, 0.45), 2)

	for item in _clearing_cells:
		var t: float = item["t"]
		var pos: Vector2i = item["pos"]
		var base_rect := grid_to_local_rect(pos.x, pos.y)
		var shrink := lerpf(0.0, base_rect.size.x * 0.48, t)
		var anim_rect := base_rect.grow(-shrink)
		var col: Color = item["color"].lightened(0.50 * (1.0 - t))
		col.a = 1.0 - t
		BlockShapes.draw_modern_block(self, anim_rect, col, item["gem_color"], CORNER_RADIUS * (1.0 - t * 0.5), item.get("is_dynamite", false))


func serialize_board() -> Array:
	var rows: Array = []
	for y in range(GRID_SIZE):
		var row: Array = []
		for x in range(GRID_SIZE):
			var c = _grid[y][x]
			if c == null:
				row.append(null)
			else:
				row.append({
					"color": c["color"],
					"gem_color": c["gem_color"],
					"gem_value": int(c.get("gem_value", 0)),
					"is_dynamite": bool(c.get("is_dynamite", false)),
				})
		rows.append(row)
	return rows


func deserialize_board(data: Array) -> void:
	reset_board()
	for y in range(mini(GRID_SIZE, data.size())):
		var row = data[y]
		if not (row is Array):
			continue
		for x in range(mini(GRID_SIZE, row.size())):
			var cell = row[x]
			if cell is Dictionary:
				_grid[y][x] = {
					"color": cell.get("color", Color.WHITE),
					"gem_color": cell.get("gem_color", Color.TRANSPARENT),
					"gem_value": int(cell.get("gem_value", 0)),
					"is_dynamite": bool(cell.get("is_dynamite", false)),
				}
			else:
				_grid[y][x] = null
	_clearing_cells.clear()
	clear_ghost()
	queue_redraw()
	board_changed.emit()
