class_name PieceTray
extends Control
## Manages the 3-piece Block Blast tray with mobile touch-drag and modern block visuals.

signal piece_placed(result: Dictionary)
signal no_moves_left

enum AIBias {
	HELPFUL = 1, ## Oyuncu dostu: satır temizlemeye ve boşluklara uygun parçalar seçer
	NEUTRAL = 0, ## Standart rastgele
	HARD = -1,   ## Reklam / zorlaştırma modu: zor sığan parçaları tercih eder
}

const SLOT_COUNT := 3
const TRAY_CELL_SCALE := 0.74
const DRAG_BOTTOM_CLEARANCE := 96.0
const DRAG_MIN_CENTER_LIFT := 150.0
const DRAG_CELL_GAP := 6.0
const CORNER_RADIUS := 10.0

var grid_board: GridBoard
var current_gem_color: Color = Color(0.58, 0.36, 0.20)
var current_gem_value: int = 5
var ai_bias: int = AIBias.NEUTRAL
var big_block_pressure: float = 0.0
var ore_spawn_bonus: float = 0.0

var _slots: Array = [null, null, null]
var _dragging_slot: int = -1
var _drag_pointer_global: Vector2 = Vector2.ZERO
var _last_valid_grid_pos: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(board: GridBoard) -> void:
	grid_board = board
	refill_tray(true)


func reset_tray() -> void:
	current_gem_color = Color(0.58, 0.36, 0.20)
	current_gem_value = 5
	refill_tray(true)


func refill_tray(_allow_any_fit: bool = false) -> void:
	if grid_board == null:
		for i in range(SLOT_COUNT):
			_slots[i] = BlockShapes.pick_random_piece(current_gem_color, current_gem_value, ore_spawn_bonus)
	else:
		_slots = _generate_solvable_trio()

	_dragging_slot = -1
	queue_redraw()

	if grid_board != null and not grid_board.can_any_piece_fit(_slots):
		no_moves_left.emit()


func _generate_solvable_trio() -> Array:
	var initial_sim: Array = grid_board.get_sim_snapshot()
	var fill_ratio: float = grid_board.get_fill_ratio()

	# 1. Pre-filter shapes: ONLY allow shapes that visibly fit on the board RIGHT NOW,
	# and strictly ban giant 3x3 / 5-cell blocks when the board is crowded or tight!
	var allowed_initial: Array[Dictionary] = []
	for shape: Dictionary in BlockShapes.SHAPES:
		var cells: Array = shape["cells"]
		var cell_cnt: int = cells.size()
		var bounds: Vector2i = BlockShapes.get_shape_bounds(cells)
		var init_places: Array[Dictionary] = grid_board.get_sim_valid_placements(initial_sim, cells, bounds)
		var fit_cnt: int = init_places.size()

		if fit_cnt == 0:
			continue
		# Ban 3x3 (9 cells) unless board is open (<42% full) and has at least 4 distinct 3x3 spots
		if cell_cnt >= 9 and (fill_ratio > 0.42 or fit_cnt < 4):
			continue
		# Ban 5-cell giants (big L, 1x5) unless board has room (<56% full) and at least 3 spots
		if cell_cnt >= 5 and (fill_ratio > 0.56 or fit_cnt < 3):
			continue
		# Ban 4-cell pieces if they barely fit in 1 single spot on a very crowded board (>68% full)
		if cell_cnt == 4 and fill_ratio > 0.68 and fit_cnt < 2:
			continue

		var max_clr: int = int(init_places[0]["clears"])
		allowed_initial.append({
			"shape": shape,
			"bounds": bounds,
			"fit_count": fit_cnt,
			"max_clears": max_clr,
		})

	if allowed_initial.is_empty():
		var dead_hand: Array = []
		for i in range(SLOT_COUNT):
			dead_hand.append(BlockShapes.pick_random_piece(current_gem_color, current_gem_value, ore_spawn_bonus))
		return dead_hand

	# 2. Constructively simulate placing 3 pieces step-by-step on `cur_sim` so all 3 are 100% guaranteed
	# to fit together into the current board's actual empty spaces!
	var best_trio: Array = []
	var best_trio_cells: int = -1

	for attempt in range(14):
		var cur_sim: Array = initial_sim
		var built: Array = []
		var big_count: int = 0
		var total_cells: int = 0
		var prefer_disjoint: bool = (attempt < 10 and fill_ratio < 0.70)

		for step in range(SLOT_COUNT):
			var step_candidates: Array[Dictionary] = []
			var total_w: float = 0.0

			for entry: Dictionary in allowed_initial:
				var sh: Dictionary = entry["shape"]
				var sh_cells: Array = sh["cells"]
				var c_cnt: int = sh_cells.size()
				if big_count >= 1 and c_cnt >= 5:
					continue

				var sh_bounds: Vector2i = entry["bounds"]
				var places: Array[Dictionary] = grid_board.get_sim_valid_placements(cur_sim, sh_cells, sh_bounds)
				if places.is_empty():
					continue

				var w: float = float(sh["weight"])
				var top_clr: int = int(places[0]["clears"])

				if ai_bias == AIBias.HARD:
					w *= (1.0 + float(c_cnt) * 0.45)
					if top_clr > 0:
						w *= 0.35
				elif ai_bias == AIBias.HELPFUL:
					if top_clr > 0:
						w *= (2.2 + float(top_clr))
					if fill_ratio > 0.50 and c_cnt <= 3:
						w *= 1.6
				else:
					# Balanced skill mode: past 50% layer depth, favor 4-5 cell fitting blocks (never impossible ones)
					if big_block_pressure > 0.35 and c_cnt >= 4:
						w *= (1.0 + big_block_pressure * float(c_cnt) * 0.35)
					elif fill_ratio > 0.52 and c_cnt <= 4:
						w *= 1.35
					if top_clr > 0:
						w *= 1.45

				w = maxf(0.5, w)
				total_w += w
				step_candidates.append({
					"shape": sh,
					"bounds": sh_bounds,
					"places": places,
					"weight": w,
				})

			if step_candidates.is_empty():
				break

			var roll: float = randf() * total_w
			var accum: float = 0.0
			var chosen_cand: Dictionary = step_candidates[0]
			for sc: Dictionary in step_candidates:
				accum += float(sc["weight"])
				if roll <= accum:
					chosen_cand = sc
					break

			var chosen_sh: Dictionary = chosen_cand["shape"]
			var chosen_places: Array[Dictionary] = chosen_cand["places"]

			# Pick simulated placement: prefer non-clearing pocket if `prefer_disjoint` so all 3 pieces
			# fit into existing empty pockets simultaneously without requiring a miracle combo!
			var sim_pos: Vector2i = chosen_places[0]["pos"]
			if prefer_disjoint:
				var non_clear_places: Array[Vector2i] = []
				for pl: Dictionary in chosen_places:
					if int(pl["clears"]) == 0:
						non_clear_places.append(pl["pos"])
				if not non_clear_places.is_empty():
					sim_pos = non_clear_places[randi() % mini(4, non_clear_places.size())]
				else:
					sim_pos = chosen_places[randi() % mini(3, chosen_places.size())]["pos"]
			else:
				sim_pos = chosen_places[randi() % mini(3, chosen_places.size())]["pos"]

			cur_sim = grid_board.simulate_step(cur_sim, chosen_sh["cells"], sim_pos)

			var piece_dict: Dictionary = _make_piece_from_shape(chosen_sh)
			built.append(piece_dict)
			var p_cnt: int = chosen_sh["cells"].size()
			total_cells += p_cnt
			if p_cnt >= 5:
				big_count += 1

		if built.size() == SLOT_COUNT:
			if total_cells > best_trio_cells:
				best_trio_cells = total_cells
				best_trio = built
			if big_block_pressure <= 0.35 or total_cells >= 10:
				break

	if best_trio.size() == SLOT_COUNT:
		best_trio.shuffle()
		return best_trio

	# 3. Ultra-tight board fallback (< 3 empty cells left on board): pick smallest shapes that currently fit
	allowed_initial.sort_custom(func(a, b): return a["shape"]["cells"].size() < b["shape"]["cells"].size())
	var small_hand: Array = []
	for i in range(SLOT_COUNT):
		var pick_entry: Dictionary = allowed_initial[i % allowed_initial.size()]
		small_hand.append(_make_piece_from_shape(pick_entry["shape"]))
	return small_hand


func _make_piece_from_shape(shape: Dictionary) -> Dictionary:
	var cells: Array[Vector2i] = []
	for c: Vector2i in shape["cells"]:
		cells.append(c)
	var p: Dictionary = {
		"id": shape["id"],
		"cells": cells,
		"bounds": BlockShapes.get_shape_bounds(cells),
		"color": BlockShapes.PIECE_COLORS[randi() % BlockShapes.PIECE_COLORS.size()],
		"gems": {},
		"dynamites": {},
	}
	_attach_random_gem(p)
	return p


func _attach_random_gem(piece: Dictionary) -> void:
	var cells: Array = piece["cells"]
	if cells.is_empty():
		return
	var chance := clampf(0.52 + ore_spawn_bonus, 0.0, 0.95)
	if randf() < chance:
		var gem_cell: Vector2i = cells[randi() % cells.size()]
		piece["gems"] = {gem_cell: {"color": current_gem_color, "value": current_gem_value}}
	if cells.size() >= 2 and randf() < 0.12:
		var dyn_cell: Vector2i = cells[randi() % cells.size()]
		if not piece.get("gems", {}).has(dyn_cell):
			piece["dynamites"] = {dyn_cell: true}


func _input(event: InputEvent) -> void:
	if _dragging_slot == -1:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_drag()
	elif event is InputEventScreenTouch and not event.pressed:
		_end_drag()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_try_start_drag(event.position)
		else:
			_end_drag()
	elif event is InputEventMouseMotion and _dragging_slot != -1:
		_update_drag(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_try_start_drag(event.position)
		else:
			_end_drag()
	elif event is InputEventScreenDrag and _dragging_slot != -1:
		_update_drag(event.position)


func _try_start_drag(local_pos: Vector2) -> void:
	if _dragging_slot != -1:
		return
	var slot_idx := _get_slot_at_local_pos(local_pos)
	if slot_idx == -1 or _slots[slot_idx] == null:
		return
	_dragging_slot = slot_idx
	_update_drag(local_pos)


func _update_drag(local_pos: Vector2) -> void:
	_drag_pointer_global = global_position + local_pos
	if grid_board != null and _dragging_slot != -1 and _slots[_dragging_slot] != null:
		var piece: Dictionary = _slots[_dragging_slot]
		var top_left := _get_dragged_piece_top_left_global(piece)
		_last_valid_grid_pos = grid_board.update_ghost(piece, top_left)
	queue_redraw()


func _end_drag() -> void:
	if _dragging_slot == -1:
		return

	var slot_idx := _dragging_slot
	var piece = _slots[slot_idx]
	_dragging_slot = -1

	if grid_board != null:
		grid_board.clear_ghost()

	if piece != null and grid_board != null and _last_valid_grid_pos != Vector2i(-1, -1):
		var result := grid_board.place_piece(piece, _last_valid_grid_pos)
		if result.get("success", false):
			_slots[slot_idx] = null
			_last_valid_grid_pos = Vector2i(-1, -1)
			queue_redraw()
			piece_placed.emit(result)
			_check_tray_after_place()
			return

	_last_valid_grid_pos = Vector2i(-1, -1)
	queue_redraw()


func _check_tray_after_place() -> void:
	var remaining := 0
	for s in _slots:
		if s != null:
			remaining += 1

	if remaining == 0:
		refill_tray()
	elif grid_board != null and not grid_board.can_any_piece_fit(_slots):
		no_moves_left.emit()


func _get_slot_at_local_pos(local_pos: Vector2) -> int:
	var slot_w := size.x / float(SLOT_COUNT)
	var idx := int(floor(local_pos.x / slot_w))
	if idx < 0 or idx >= SLOT_COUNT:
		return -1
	if local_pos.y < 0.0 or local_pos.y > size.y:
		return -1
	return idx


func _get_slot_rect(slot_idx: int) -> Rect2:
	var slot_w := size.x / float(SLOT_COUNT)
	return Rect2(slot_idx * slot_w + 10.0, 10.0, slot_w - 20.0, size.y - 20.0)


func _get_dragged_piece_top_left_global(piece: Dictionary) -> Vector2:
	var cell_sz := _get_board_cell_size()
	var bounds: Vector2i = piece["bounds"]
	var total_size := Vector2(
		bounds.x * cell_sz + maxi(0, bounds.x - 1) * DRAG_CELL_GAP,
		bounds.y * cell_sz + maxi(0, bounds.y - 1) * DRAG_CELL_GAP
	)
	var lift_y := maxf(DRAG_MIN_CENTER_LIFT, total_size.y * 0.5 + DRAG_BOTTOM_CLEARANCE)
	return _drag_pointer_global + Vector2(0.0, -lift_y) - total_size * 0.5


func _get_board_cell_size() -> float:
	if grid_board != null:
		return grid_board.get_cell_size()
	return 104.0


func _draw() -> void:
	var board_cell_sz := _get_board_cell_size()
	var base_tray_cell_sz := board_cell_sz * TRAY_CELL_SCALE
	var base_tray_gap := DRAG_CELL_GAP * TRAY_CELL_SCALE

	for i in range(SLOT_COUNT):
		var slot_rect := _get_slot_rect(i)
		var piece = _slots[i]
		if piece == null or i == _dragging_slot:
			continue

		var bounds: Vector2i = piece["bounds"]
		var tray_cell_sz := base_tray_cell_sz
		var tray_gap := base_tray_gap
		var piece_px := Vector2(
			bounds.x * tray_cell_sz + maxi(0, bounds.x - 1) * tray_gap,
			bounds.y * tray_cell_sz + maxi(0, bounds.y - 1) * tray_gap
		)
		var max_w := maxf(40.0, slot_rect.size.x - 12.0)
		var max_h := maxf(40.0, slot_rect.size.y - 12.0)
		if piece_px.x > max_w or piece_px.y > max_h:
			var fit_scale := minf(max_w / piece_px.x, max_h / piece_px.y)
			tray_cell_sz *= fit_scale
			tray_gap *= fit_scale
			piece_px *= fit_scale

		var start := slot_rect.get_center() - piece_px * 0.5
		var rad := CORNER_RADIUS * (tray_cell_sz / maxf(1.0, board_cell_sz))
		_draw_piece_at(piece, start, tray_cell_sz, tray_gap, 1.0, rad)

	if _dragging_slot != -1 and _slots[_dragging_slot] != null:
		var piece: Dictionary = _slots[_dragging_slot]
		var top_left_local := _get_dragged_piece_top_left_global(piece) - global_position
		_draw_piece_at(piece, top_left_local, board_cell_sz, DRAG_CELL_GAP, 0.94, CORNER_RADIUS)


func _draw_piece_at(piece: Dictionary, origin: Vector2, cell_sz: float, gap: float, alpha: float, radius: float) -> void:
	var cells: Array = piece["cells"]
	var gems: Dictionary = piece.get("gems", {})
	var dynamites: Dictionary = piece.get("dynamites", {})
	var base_col: Color = piece["color"]
	base_col.a = alpha

	for c in cells:
		var rect := Rect2(
			origin.x + c.x * (cell_sz + gap),
			origin.y + c.y * (cell_sz + gap),
			cell_sz,
			cell_sz
		)
		var gem_info = gems.get(c, null)
		var g_col: Color = Color.TRANSPARENT if gem_info == null else gem_info["color"]
		var is_dyn: bool = dynamites.get(c, false)
		BlockShapes.draw_modern_block(self, rect, base_col, g_col, radius, is_dyn)


func serialize_tray() -> Array:
	var out: Array = []
	for i in range(SLOT_COUNT):
		var p = _slots[i]
		if p == null:
			out.append(null)
			continue
		var cells_arr: Array = []
		for c: Vector2i in p["cells"]:
			cells_arr.append([c.x, c.y])
		var gems_arr: Array = []
		var gems_dict: Dictionary = p.get("gems", {})
		for k: Vector2i in gems_dict.keys():
			var g: Dictionary = gems_dict[k]
			gems_arr.append({
				"x": k.x,
				"y": k.y,
				"color": g["color"],
				"value": int(g["value"]),
			})
		var dyn_arr: Array = []
		var dyn_dict: Dictionary = p.get("dynamites", {})
		for k: Vector2i in dyn_dict.keys():
			if bool(dyn_dict[k]):
				dyn_arr.append([k.x, k.y])
		out.append({
			"id": str(p.get("id", "dot_1")),
			"cells": cells_arr,
			"color": p["color"],
			"gems": gems_arr,
			"dynamites": dyn_arr,
		})
	return out


func deserialize_tray(slots_data: Array) -> void:
	_dragging_slot = -1
	_last_valid_grid_pos = Vector2i(-1, -1)
	if grid_board != null:
		grid_board.clear_ghost()

	var loaded_any := false
	for i in range(SLOT_COUNT):
		if i >= slots_data.size() or not (slots_data[i] is Dictionary):
			_slots[i] = null
			continue
		var raw: Dictionary = slots_data[i]
		var cells: Array[Vector2i] = []
		for item in raw.get("cells", []):
			if item is Array and item.size() >= 2:
				cells.append(Vector2i(int(item[0]), int(item[1])))
		if cells.is_empty():
			_slots[i] = null
			continue

		var gems: Dictionary = {}
		for g_item in raw.get("gems", []):
			if g_item is Dictionary:
				var gp := Vector2i(int(g_item.get("x", 0)), int(g_item.get("y", 0)))
				gems[gp] = {
					"color": g_item.get("color", current_gem_color),
					"value": int(g_item.get("value", current_gem_value)),
				}

		var dynamites: Dictionary = {}
		for d_item in raw.get("dynamites", []):
			if d_item is Array and d_item.size() >= 2:
				dynamites[Vector2i(int(d_item[0]), int(d_item[1]))] = true

		_slots[i] = {
			"id": str(raw.get("id", "dot_1")),
			"cells": cells,
			"bounds": BlockShapes.get_shape_bounds(cells),
			"color": raw.get("color", BlockShapes.PIECE_COLORS[0]),
			"gems": gems,
			"dynamites": dynamites,
		}
		loaded_any = true

	if not loaded_any:
		refill_tray(true)
	else:
		queue_redraw()
