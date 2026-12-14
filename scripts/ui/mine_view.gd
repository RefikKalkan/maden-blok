class_name MineView
extends Control
## Adaptive 16:9 / 19.5:9 (iPhone 11/12) scrolling pixel-art world, zero-gap shaft soil patch, and gradual board tiles.

signal cabin_clicked

const PIXELS_PER_METER := 5.0
## Source texture ratios (756x1344):
## y=0..600 is pure underground/surface world; y=602 is exact top pixel of the stone board frame!
const SRC_W := 756.0
const SRC_H := 1344.0
const SRC_UPPER_END_RATIO := 600.0 / 1344.0
const SRC_BOARD_TOP_RATIO := 602.0 / 1344.0
const SRC_BOARD_OUTER_BOT_RATIO := 1193.0 / 1344.0
## Exact pixel-measured shaft interior between wooden posts [474..543] out of 756 (center = 508 -> 0.6720)
const SHAFT_CENTER_X := 508.0 / 756.0
const SHAFT_INNER_LEFT := 474.0 / 756.0
const SHAFT_INNER_WIDTH := 69.0 / 756.0
const BOARD_COL_LEFT := 83.0 / 756.0
const BOARD_COL_RIGHT := 675.0 / 756.0
const TRAY_COL_LEFT := 84.0 / 756.0
const TRAY_COL_RIGHT := 671.0 / 756.0
const BOARD_SCALE := 1.11
const TRAY_SCALE_X := 1.22
const TARGET_BOARD_TOP_RATIO := 0.334

var _layer_textures: Array[Texture2D] = []
var current_depth: float = 0.0
var _visual_depth: float = 0.0
var _layer_name: String = "Çimenlik"
var _layer_index: int = 0
var _next_layer_dist: int = 35
var _tool_tier: int = 0
var top_safe_inset: float = 0.0
var bottom_safe_inset: float = 0.0
var paused_by_overlay: bool = false

var _shovel_thrust: float = 0.0
var _shake: float = 0.0
var _flash_alpha: float = 0.0
var _time: float = 0.0
var _particles: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _floating_texts: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_layer_textures(textures: Array[Texture2D]) -> void:
	_layer_textures = textures
	queue_redraw()


## Computes aspect-correct geometry so 8x8 board tiles stay 100% square and trays fill flush to bottom edge!
func get_layout_metrics() -> Dictionary:
	var w: float = maxf(320.0, size.x)
	var h: float = maxf(480.0, size.y)
	var top_in: float = maxf(0.0, top_safe_inset)
	var bot_in: float = maxf(0.0, bottom_safe_inset)
	var avail_h: float = maxf(400.0, h - top_in)
	var board_h_ratio: float = ((1193.0 - 602.0) / SRC_H) * BOARD_SCALE
	var min_tray_h_ratio: float = ((1332.0 - 1193.0) / SRC_H) * TRAY_SCALE_X
	var needed_ratio: float = TARGET_BOARD_TOP_RATIO + board_h_ratio + min_tray_h_ratio
	var ref_h: float = minf(w * (SRC_H / SRC_W), avail_h / needed_ratio)
	var eff_w: float = ref_h * (SRC_W / SRC_H)
	var x_off: float = (w - eff_w) * 0.5
	var scale_px: float = (eff_w / SRC_W) * BOARD_SCALE
	var col_w: float = (675.0 - 83.0) * scale_px
	var col_x: float = x_off + (eff_w - col_w) * 0.5
	var board_frame_h: float = (1193.0 - 602.0) * scale_px

	var tray_scale_px: float = (eff_w / SRC_W) * TRAY_SCALE_X
	var tray_col_w: float = (671.0 - 84.0) * tray_scale_px
	var tray_col_x: float = x_off + (eff_w - tray_col_w) * 0.5
	var tray_gap_y: float = 10.0 * scale_px
	var min_tray_outer_h: float = (1332.0 - 1200.0) * tray_scale_px

	var board_top_y: float = top_in * 0.85 + ref_h * TARGET_BOARD_TOP_RATIO
	if board_top_y + board_frame_h + tray_gap_y + min_tray_outer_h > h:
		board_top_y = maxf(top_in, h - (board_frame_h + tray_gap_y + min_tray_outer_h))

	var board_frame_bot_y: float = board_top_y + board_frame_h
	var tray_outer_top_y: float = board_frame_bot_y + tray_gap_y
	var tray_outer_bot_y: float = h
	var tray_outer_h: float = maxf(min_tray_outer_h, tray_outer_bot_y - tray_outer_top_y)
	var slice_h: float = ref_h * SRC_UPPER_END_RATIO
	return {
		"w": w,
		"h": h,
		"bot_in": bot_in,
		"ref_h": ref_h,
		"eff_w": eff_w,
		"x_off": x_off,
		"scale_px": scale_px,
		"col_x": col_x,
		"col_w": col_w,
		"board_frame_h": board_frame_h,
		"board_top_y": board_top_y,
		"board_frame_bot_y": board_frame_bot_y,
		"tray_scale_px": tray_scale_px,
		"tray_col_x": tray_col_x,
		"tray_col_w": tray_col_w,
		"tray_outer_top_y": tray_outer_top_y,
		"tray_outer_bot_y": tray_outer_bot_y,
		"tray_outer_h": tray_outer_h,
		"slice_h": slice_h,
	}


func get_board_rect() -> Rect2:
	var m: Dictionary = get_layout_metrics()
	var col_x: float = m["col_x"]
	var b_top: float = m["board_top_y"]
	var scale_px: float = m["scale_px"]
	var gx: float = col_x + (105.0 - 83.0) * scale_px
	var gy: float = b_top + (626.0 - 602.0) * scale_px
	var g_sz: float = (649.0 - 105.0) * scale_px
	return Rect2(gx, gy, g_sz, g_sz)


func get_tray_rect() -> Rect2:
	var m: Dictionary = get_layout_metrics()
	var tray_col_x: float = m["tray_col_x"]
	var tray_scale_px: float = m["tray_scale_px"]
	var tray_top: float = m["tray_outer_top_y"]
	var tray_h: float = m["tray_outer_h"]
	var bot_in: float = m["bot_in"]
	var tx: float = tray_col_x + (87.0 - 84.0) * tray_scale_px
	var tw: float = (668.0 - 87.0) * tray_scale_px
	var top_rail: float = 18.0 * tray_scale_px
	var bot_rail: float = maxf(19.0 * tray_scale_px, 12.0 * tray_scale_px + bot_in * 0.30)
	var ty: float = tray_top + top_rail
	var th: float = maxf(80.0, tray_h - top_rail - bot_rail)
	return Rect2(tx, ty, tw, th)


func _gui_input(event: InputEvent) -> void:
	if _visual_depth < 35.0:
		var m: Dictionary = get_layout_metrics()
		var b_top: float = m["board_top_y"]
		var slice_h: float = m["slice_h"]
		var surf_top: float = b_top - slice_h - _visual_depth * PIXELS_PER_METER
		var cabin_area := Rect2(float(m["x_off"]) + float(m["eff_w"]) * 0.06, surf_top + slice_h * 0.22, float(m["eff_w"]) * 0.44, slice_h * 0.52)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if cabin_area.has_point(event.position):
				cabin_clicked.emit()
		elif event is InputEventScreenTouch and event.pressed:
			if cabin_area.has_point(event.position):
				cabin_clicked.emit()


func _process(delta: float) -> void:
	if paused_by_overlay:
		return

	_time += delta
	if absf(_visual_depth - current_depth) > 0.05:
		_visual_depth = lerpf(_visual_depth, current_depth, minf(1.0, delta * 6.5))

	if _shovel_thrust > 0.0:
		_shovel_thrust = maxf(0.0, _shovel_thrust - delta * 5.2)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 45.0)
	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 2.8)

	if not _shockwaves.is_empty():
		var next_sw: Array[Dictionary] = []
		for sw in _shockwaves:
			sw["t"] += delta * 2.6
			if sw["t"] < 1.0:
				next_sw.append(sw)
		_shockwaves = next_sw

	if not _particles.is_empty():
		var next_p: Array[Dictionary] = []
		for p in _particles:
			p["t"] += delta * 1.9
			p["pos"] += p["vel"] * delta
			p["vel"].y += 460.0 * delta
			if p["t"] < 1.0:
				next_p.append(p)
		_particles = next_p

	if not _floating_texts.is_empty():
		var next_f: Array[Dictionary] = []
		for ft in _floating_texts:
			ft["t"] += delta * 1.1
			ft["pos"].y -= delta * 62.0
			if ft["t"] < 1.0:
				next_f.append(ft)
		_floating_texts = next_f

	queue_redraw()


func update_state(depth: int, layer_data: Dictionary, next_dist: int, _p_dig_power: int, p_tool_tier: int = 0, _p_upgrade_count: int = 0, p_layer_index: int = 0) -> void:
	current_depth = float(depth)
	_layer_name = layer_data["name"]
	_next_layer_dist = next_dist
	_tool_tier = p_tool_tier
	_layer_index = p_layer_index
	queue_redraw()


func snap_to_depth(depth: int) -> void:
	current_depth = float(depth)
	_visual_depth = float(depth)
	_particles.clear()
	_shockwaves.clear()
	_floating_texts.clear()
	_shake = 0.0
	_flash_alpha = 0.0
	queue_redraw()


func _get_base_tool_y(b_top: float, slice_h: float) -> float:
	var start_y: float = b_top - slice_h * 0.28
	var deep_y: float = b_top - slice_h * 0.19
	return lerpf(start_y, deep_y, clampf(_visual_depth / 12.0, 0.0, 1.0))


func play_dig(info: Dictionary, layer_color: Color) -> void:
	var dig_depth: int = info["dig_depth"]
	var cleared_lines: int = info["cleared_lines"]
	var combo: int = info["combo"]
	var dyn_blasts: int = info.get("dynamite_blasts", 0)

	_shovel_thrust = 1.0
	_shake = 4.0 if (cleared_lines == 0 and dyn_blasts == 0) else minf(26.0, 9.0 + float(cleared_lines) * 4.5 + float(dyn_blasts) * 8.0)

	var m: Dictionary = get_layout_metrics()
	var shaft_x: float = float(m["x_off"]) + float(m["eff_w"]) * SHAFT_CENTER_X
	var tip := Vector2(shaft_x, _get_base_tool_y(m["board_top_y"], m["slice_h"]))
	var count := 8 if (cleared_lines == 0 and dyn_blasts == 0) else (26 + cleared_lines * 14 + dyn_blasts * 20)

	if cleared_lines > 0 or dyn_blasts > 0:
		_flash_alpha = minf(0.45, 0.14 + float(cleared_lines) * 0.08 + float(dyn_blasts) * 0.12)
		for sw_i in range(mini(4, cleared_lines + dyn_blasts)):
			_shockwaves.append({
				"pos": tip,
				"max_r": 160.0 + float(cleared_lines + dyn_blasts) * 60.0 + float(sw_i) * 40.0,
				"color": Color(1.0, 0.35, 0.15) if dyn_blasts > 0 else (Color(1.0, 0.78, 0.24) if sw_i == 0 else Color(1.0, 0.45, 0.18)),
				"t": -float(sw_i) * 0.12,
			})

	for i in range(count):
		var angle := randf_range(-PI * 0.92, -PI * 0.08) if cleared_lines == 0 else randf_range(-PI * 1.15, PI * 0.15)
		var speed := randf_range(120.0, 280.0 + float(cleared_lines) * 100.0)
		var p_col := layer_color.lightened(randf_range(-0.1, 0.35))
		if cleared_lines > 0 and i % 2 == 0:
			p_col = Color(1.0, randf_range(0.55, 0.92), 0.20)
		_particles.append({
			"pos": tip + Vector2(randf_range(-16, 16), randf_range(-6, 6)),
			"vel": Vector2(cos(angle), sin(angle)) * speed,
			"size": randf_range(5.0, 12.0 if cleared_lines > 0 else 9.0),
			"color": p_col,
			"t": 0.0,
		})

	var msg := "+%dm" % dig_depth
	var col := Color(1.0, 0.90, 0.42)
	if dyn_blasts > 0:
		msg = "DİNAMİT! +%dm" % dig_depth
		col = Color(1.0, 0.38, 0.22)
	elif cleared_lines > 0:
		msg = "+%dm SÜPER!" % dig_depth
		col = Color(1.0, 0.60, 0.20)
		if combo >= 2:
			msg += " x%d" % combo
	_spawn_floating_text(msg, tip + Vector2(0, -48.0), col)

	if info.get("entered_new_layer", false):
		_spawn_floating_text(
			"%s!" % str(info["layer_name"]).to_upper(),
			Vector2(size.x * 0.5, float(m["board_top_y"]) * 0.52),
			Color(0.45, 0.98, 0.65)
		)


func _spawn_floating_text(text: String, pos: Vector2, color: Color) -> void:
	_floating_texts.append({
		"text": text,
		"pos": pos,
		"color": color,
		"t": 0.0,
	})


func _get_slice_tex_idx(slice_idx: int) -> int:
	# Negative slices (extra top height on tall 19.5:9 iPhones when at 0m surface): night sky extension
	if slice_idx <= 0:
		return 0
	if slice_idx <= 4:
		return 1 if (slice_idx % 2) == 1 else 2
	if slice_idx <= 12:
		return 3 if (slice_idx % 2) == 1 else 4
	return 5 if (slice_idx % 2) == 1 else 6


func _get_layer_tex_idx(layer_idx: int) -> int:
	if layer_idx <= 0:
		return 0
	if layer_idx == 1:
		return 1
	if layer_idx <= 3:
		return 3
	return 5


func _draw() -> void:
	var m: Dictionary = get_layout_metrics()
	var w: float = m["w"]
	var h: float = m["h"]
	var eff_w: float = m["eff_w"]
	var x_off: float = m["x_off"]
	var col_x: float = m["col_x"]
	var col_w: float = m["col_w"]
	var board_top_y: float = m["board_top_y"]
	var board_frame_bot_y: float = m["board_frame_bot_y"]
	var slice_h: float = m["slice_h"]

	var shake_vec := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))

	var shaft_x: float = x_off + eff_w * SHAFT_CENTER_X
	var shaft_left: float = x_off + eff_w * SHAFT_INNER_LEFT
	var shaft_w: float = eff_w * SHAFT_INNER_WIDTH

	# Surface slice 0 sits right above `board_top_y` (`[board_top_y - slice_h .. board_top_y]`) at depth 0m!
	var scroll_px: float = _visual_depth * PIXELS_PER_METER
	var surface_origin_y: float = board_top_y - slice_h - scroll_px
	var pulley_y: float = surface_origin_y + slice_h * (0.215 / SRC_UPPER_END_RATIO)
	var rope_top := Vector2(shaft_x, maxf(0.0, pulley_y))

	var thrust_px := sin(_shovel_thrust * PI) * 24.0
	var bob_px := sin(_time * 2.5) * 3.0
	var tool_pos := Vector2(shaft_x, _get_base_tool_y(board_top_y, slice_h) + thrust_px + bob_px) + shake_vec
	var fill_top: float = tool_pos.y + 14.0

	# Base dark earth background (covers side bars on wide tablets or iPhone Home Bar inset at bottom)
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.07, 0.05, 0.04))

	if not _layer_textures.is_empty():
		# If tall phone (19.5:9 iPhone 11/12) shows sky above slice 0 (`surface_origin_y > 0`), extend top night sky seamlessly!
		if surface_origin_y > 0.0 and _layer_textures[0] != null:
			var sky_tex: Texture2D = _layer_textures[0]
			draw_texture_rect_region(
				sky_tex,
				Rect2(x_off, 0.0, eff_w, minf(board_top_y, surface_origin_y + 2.0)),
				Rect2(0.0, 0.0, float(sky_tex.get_width()), 24.0)
			)

		# 1. Scroll upper mining slices cleanly right down to `board_top_y` (touching exact stone board top y=602!)
		var first_s: int = maxi(0, int(floor((0.0 - surface_origin_y) / slice_h)))
		var last_s: int = int(ceil((board_top_y - surface_origin_y) / slice_h)) + 1
		for s in range(first_s, last_s):
			var tex_idx := _get_slice_tex_idx(s)
			var tex: Texture2D = _layer_textures[mini(tex_idx, _layer_textures.size() - 1)]
			if tex == null:
				continue
			var draw_y: float = surface_origin_y + float(s) * slice_h
			var vis_top: float = maxf(0.0, draw_y)
			var vis_bot: float = minf(board_top_y, draw_y + slice_h)
			if vis_bot <= vis_top:
				continue

			var tw := float(tex.get_width())
			var th := float(tex.get_height())
			var src_top_norm: float = (vis_top - draw_y) / slice_h
			var src_bot_norm: float = (vis_bot - draw_y) / slice_h
			var src_y: float = src_top_norm * (th * SRC_UPPER_END_RATIO)
			var src_h: float = (src_bot_norm - src_top_norm) * (th * SRC_UPPER_END_RATIO)

			draw_texture_rect_region(
				tex,
				Rect2(x_off, vis_top, eff_w, vis_bot - vis_top),
				Rect2(0.0, src_y, tw, src_h)
			)

			# Patch un-dug shaft interior ALL THE WAY down to `board_top_y` — ZERO dark gap above the board!
			var p_top: float = maxf(vis_top, fill_top)
			var p_bot: float = vis_bot
			if p_bot > p_top:
				var p_src_y: float = ((p_top - draw_y) / slice_h) * (th * SRC_UPPER_END_RATIO)
				var p_src_h: float = ((p_bot - p_top) / slice_h) * (th * SRC_UPPER_END_RATIO)
				if tex_idx == 0:
					p_src_y = th * 0.320
					p_src_h = th * 0.115
				draw_texture_rect_region(
					tex,
					Rect2(shaft_left, p_top, shaft_w, p_bot - p_top),
					Rect2(tw * 0.25, p_src_y, tw * SHAFT_INNER_WIDTH, maxf(4.0, p_src_h))
				)

		# 2. Scroll left & right side margins (`board_top_y .. board_frame_bot_y`)
		var left_w: float = maxf(0.0, col_x - x_off)
		var right_x: float = col_x + col_w
		var right_w: float = maxf(0.0, (x_off + eff_w) - right_x)
		var side_tile_h: float = maxf(64.0, board_frame_bot_y - board_top_y)
		var first_side: int = int(floor(scroll_px / side_tile_h))
		var last_side: int = int(ceil((scroll_px + side_tile_h) / side_tile_h)) + 1
		for s in range(first_side, last_side):
			var side_idx := _get_slice_tex_idx(s + 1 if s == 0 and _visual_depth > 20.0 else s)
			var side_tex: Texture2D = _layer_textures[mini(side_idx, _layer_textures.size() - 1)]
			if side_tex == null:
				continue
			var draw_y: float = board_top_y + float(s) * side_tile_h - scroll_px
			var vis_top: float = maxf(board_top_y, draw_y)
			var vis_bot: float = minf(board_frame_bot_y, draw_y + side_tile_h)
			if vis_bot <= vis_top:
				continue

			var tw := float(side_tex.get_width())
			var th := float(side_tex.get_height())
			var norm0: float = (vis_top - draw_y) / side_tile_h
			var norm1: float = (vis_bot - draw_y) / side_tile_h
			var side_src_base: float = th * SRC_BOARD_TOP_RATIO
			var side_src_span: float = th * ((1191.0 - 602.0) / 1344.0)
			var sy: float = side_src_base + norm0 * side_src_span
			var sh: float = (norm1 - norm0) * side_src_span

			if left_w > 0.5:
				draw_texture_rect_region(
					side_tex,
					Rect2(x_off, vis_top, left_w, vis_bot - vis_top),
					Rect2(tw * (10.0 / 756.0), sy, tw * (73.0 / 756.0), sh)
				)
			if right_w > 0.5:
				draw_texture_rect_region(
					side_tex,
					Rect2(right_x, vis_top, right_w, vis_bot - vis_top),
					Rect2(tw * (675.0 / 756.0), sy, tw * (71.0 / 756.0), sh)
				)

		# 3. Fixed center column (`board_top_y .. col_bot_y`) starting at exact stone board top `y=602`!
		_draw_fixed_board_and_trays(m)

	# 4. Active descending tool inside the aligned shaft
	draw_circle(tool_pos, 115.0, Color(1.0, 0.78, 0.28, 0.09))
	draw_circle(tool_pos, 64.0, Color(1.0, 0.85, 0.38, 0.16))

	draw_line(rope_top, tool_pos + Vector2(0, -28.0), Color(0.76, 0.60, 0.36), 5.0)
	draw_line(rope_top + Vector2(-1, 0), tool_pos + Vector2(-1, -28.0), Color(0.90, 0.74, 0.48), 2.0)
	_draw_evolving_tool(tool_pos, _tool_tier)

	# 5. Shockwaves, particles, flash, and floating texts
	for sw in _shockwaves:
		if sw["t"] < 0.0:
			continue
		var t: float = sw["t"]
		var r := lerpf(16.0, float(sw["max_r"]), t)
		var col: Color = sw["color"]
		col.a = (1.0 - t) * 0.85
		draw_arc(sw["pos"], r, 0.0, TAU, 36, col, maxf(2.0, (1.0 - t) * 9.0))

	for p in _particles:
		var col: Color = p["color"]
		col.a = 1.0 - p["t"]
		draw_rect(Rect2(p["pos"], Vector2(p["size"], p["size"])), col)

	if _flash_alpha > 0.01:
		draw_rect(Rect2(0.0, 0.0, w, h), Color(1.0, 0.86, 0.45, _flash_alpha))

	var font := ThemeDB.fallback_font
	for ft in _floating_texts:
		var col: Color = ft["color"]
		col.a = 1.0 - ft["t"]
		var text_pos: Vector2 = ft["pos"] - Vector2(180, 0)
		draw_string(font, text_pos, ft["text"], HORIZONTAL_ALIGNMENT_CENTER, 360, 28, col)

	# Layer badge positioned neatly above the top-left of the board frame
	var b_rect_badge: Rect2 = get_board_rect()
	var badge_rect := Rect2(b_rect_badge.position.x, board_top_y - 40.0, eff_w * 0.44, 34.0)
	BlockShapes.draw_rounded_box(self, badge_rect, Color(0.08, 0.06, 0.04, 0.84), 8.0, Color(0.45, 0.32, 0.20, 0.85), 2)
	var dist_txt := " (-%dm)" % _next_layer_dist if _next_layer_dist > 0 else ""
	draw_string(
		font,
		Vector2(badge_rect.position.x + 12.0, badge_rect.position.y + 24.0),
		"%s%s" % [_layer_name.to_upper(), dist_txt],
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		19,
		Color(0.98, 0.86, 0.52)
	)


func _draw_fixed_board_and_trays(m: Dictionary) -> void:
	var cur_tex_idx := _get_layer_tex_idx(_layer_index)
	var cur_tex: Texture2D = _layer_textures[mini(cur_tex_idx, _layer_textures.size() - 1)]
	if cur_tex == null:
		return

	var h: float = m["h"]
	var eff_w: float = m["eff_w"]
	var x_off: float = m["x_off"]
	var col_x: float = m["col_x"]
	var col_w: float = m["col_w"]
	var board_frame_h: float = m["board_frame_h"]
	var board_top_y: float = m["board_top_y"]
	var board_frame_bot_y: float = m["board_frame_bot_y"]
	var tray_scale_px: float = m["tray_scale_px"]
	var tray_col_x: float = m["tray_col_x"]
	var tray_col_w: float = m["tray_col_w"]
	var tray_outer_top_y: float = m["tray_outer_top_y"]
	var tray_outer_h: float = m["tray_outer_h"]

	var tw := float(cur_tex.get_width())
	var th := float(cur_tex.get_height())

	# Seamless dark underground earth background behind tray gap and narrow tray side margins down to bottom edge
	if h > board_frame_bot_y - 1.0:
		draw_texture_rect_region(
			cur_tex,
			Rect2(x_off, board_frame_bot_y - 1.0, eff_w, h - (board_frame_bot_y - 1.0)),
			Rect2(0.0, th * (1334.0 / 1344.0), tw, th * (10.0 / 1344.0))
		)

	# 8x8 Stone Board frame starting at EXACT SRC_BOARD_TOP_RATIO (y=602)
	draw_texture_rect_region(
		cur_tex,
		Rect2(col_x, board_top_y, col_w, board_frame_h),
		Rect2(tw * BOARD_COL_LEFT, th * SRC_BOARD_TOP_RATIO, tw * (BOARD_COL_RIGHT - BOARD_COL_LEFT), th * (SRC_BOARD_OUTER_BOT_RATIO - SRC_BOARD_TOP_RATIO))
	)

	# Enlarged 3 Wooden Piece Trays extended flush to bottom edge via vertical 3-slice (crisp rails & rivets)
	var tray_src_x: float = tw * TRAY_COL_LEFT
	var tray_src_w: float = tw * (TRAY_COL_RIGHT - TRAY_COL_LEFT)
	var top_cap_h: float = 30.0 * tray_scale_px
	var bot_cap_h: float = 32.0 * tray_scale_px
	var mid_h: float = maxf(1.0, tray_outer_h - top_cap_h - bot_cap_h)

	draw_texture_rect_region(
		cur_tex,
		Rect2(tray_col_x, tray_outer_top_y, tray_col_w, top_cap_h + 1.0),
		Rect2(tray_src_x, th * (1200.0 / 1344.0), tray_src_w, th * (30.0 / 1344.0))
	)
	draw_texture_rect_region(
		cur_tex,
		Rect2(tray_col_x, tray_outer_top_y + top_cap_h - 0.5, tray_col_w, mid_h + 1.5),
		Rect2(tray_src_x, th * (1230.0 / 1344.0), tray_src_w, th * (70.0 / 1344.0))
	)
	draw_texture_rect_region(
		cur_tex,
		Rect2(tray_col_x, tray_outer_top_y + tray_outer_h - bot_cap_h - 0.5, tray_col_w, bot_cap_h + 0.5),
		Rect2(tray_src_x, th * (1300.0 / 1344.0), tray_src_w, th * (32.0 / 1344.0))
	)

	# Gradual piece-by-piece 64-tile transition aligned to get_board_rect()
	var next_tex_idx := _get_layer_tex_idx(_layer_index + 1)
	if next_tex_idx != cur_tex_idx and next_tex_idx < _layer_textures.size():
		var layer_dict: Dictionary = MineManager.STRATA[clampi(_layer_index, 0, MineManager.STRATA.size() - 1)]
		var start_d := float(layer_dict["start"])
		var end_d := float(layer_dict["end"])
		var prog := clampf((_visual_depth - start_d) / maxf(1.0, end_d - start_d), 0.0, 1.0)
		var next_tex: Texture2D = _layer_textures[next_tex_idx]
		if next_tex != null and prog > 0.02:
			var ntw := float(next_tex.get_width())
			var nth := float(next_tex.get_height())
			var b_rect: Rect2 = get_board_rect()
			var cell_w: float = b_rect.size.x / 8.0
			var cell_h: float = b_rect.size.y / 8.0
			var src_gx0: float = 105.0 / 756.0
			var src_gy0: float = 626.0 / 1344.0
			var src_cw: float = ((649.0 - 105.0) / 756.0) / 8.0
			var src_ch: float = ((1170.0 - 626.0) / 1344.0) / 8.0
			for gy in range(8):
				for gx in range(8):
					var order := float(((gy * 17 + gx * 31) % 64)) / 64.0
					if prog > order:
						draw_texture_rect_region(
							next_tex,
							Rect2(b_rect.position.x + float(gx) * cell_w, b_rect.position.y + float(gy) * cell_h, cell_w, cell_h),
							Rect2(ntw * (src_gx0 + float(gx) * src_cw), nth * (src_gy0 + float(gy) * src_ch), ntw * src_cw, nth * src_ch)
						)


func _draw_evolving_tool(center: Vector2, tier: int) -> void:
	draw_rect(Rect2(center + Vector2(-10, -30), Vector2(20, 12)), Color(0.28, 0.22, 0.18))
	draw_rect(Rect2(center + Vector2(-7, -27), Vector2(14, 6)), Color(0.56, 0.42, 0.28))

	if tier <= 2:
		var blade_cols := [Color(0.56, 0.38, 0.22), Color(0.62, 0.68, 0.76), Color(0.84, 0.90, 0.98)]
		var bc: Color = blade_cols[tier]
		draw_rect(Rect2(center + Vector2(-4, -18), Vector2(8, 16)), Color(0.52, 0.36, 0.20))
		var blade := PackedVector2Array([
			center + Vector2(-17, -2), center + Vector2(17, -2),
			center + Vector2(14, 22), center + Vector2(0, 34), center + Vector2(-14, 22)
		])
		draw_colored_polygon(blade, bc)
		draw_line(center + Vector2(-17, -2), center + Vector2(0, 34), bc.darkened(0.45), 2.5)
		draw_line(center + Vector2(17, -2), center + Vector2(0, 34), bc.darkened(0.45), 2.5)
	elif tier <= 7:
		var head_cols := [
			Color(0.52, 0.54, 0.56), Color(0.68, 0.74, 0.82), Color(0.86, 0.92, 0.98),
			Color(0.68, 0.50, 0.88), Color(0.26, 0.90, 1.0)
		]
		var hc: Color = head_cols[tier - 3]
		draw_rect(Rect2(center + Vector2(-4, -18), Vector2(8, 22)), Color(0.52, 0.36, 0.20))
		var pick_arc := PackedVector2Array([
			center + Vector2(-28, 6), center + Vector2(-14, -4), center + Vector2(14, -4),
			center + Vector2(28, 6), center + Vector2(22, 16), center + Vector2(0, 8), center + Vector2(-22, 16)
		])
		draw_colored_polygon(pick_arc, hc)
		draw_rect(Rect2(center + Vector2(-5, 6), Vector2(10, 22)), hc.lightened(0.2))
	elif tier <= 12:
		var drill_cols := [
			Color(0.76, 0.56, 0.26), Color(0.74, 0.78, 0.86), Color(0.96, 0.74, 0.20),
			Color(0.32, 0.78, 0.92), Color(0.92, 0.34, 0.26)
		]
		var dc: Color = drill_cols[tier - 8]
		draw_rect(Rect2(center + Vector2(-14, -18), Vector2(28, 16)), Color(0.26, 0.28, 0.34))
		var cone := PackedVector2Array([
			center + Vector2(-16, -2), center + Vector2(16, -2), center + Vector2(0, 42)
		])
		draw_colored_polygon(cone, dc)
		draw_line(center + Vector2(-12, 6), center + Vector2(10, 14), dc.darkened(0.45), 4.0)
		draw_line(center + Vector2(-9, 18), center + Vector2(7, 25), dc.darkened(0.45), 3.5)
		draw_line(center + Vector2(-5, 29), center + Vector2(4, 34), dc.darkened(0.45), 3.0)
	elif tier <= 16:
		var glow_cols := [
			Color(0.96, 0.34, 0.26), Color(0.98, 0.66, 0.18),
			Color(0.22, 0.96, 0.90), Color(0.84, 0.34, 1.0)
		]
		var gc: Color = glow_cols[tier - 13]
		draw_rect(Rect2(center + Vector2(-14, -18), Vector2(28, 18)), Color(0.20, 0.22, 0.28))
		draw_rect(Rect2(center + Vector2(-8, -14), Vector2(16, 10)), gc)
		var beam := PackedVector2Array([
			center + Vector2(-10, 0), center + Vector2(10, 0), center + Vector2(0, 46)
		])
		draw_colored_polygon(beam, gc.lightened(0.35))
	else:
		draw_rect(Rect2(center + Vector2(-16, -18), Vector2(32, 20)), Color(0.18, 0.14, 0.16))
		draw_rect(Rect2(center + Vector2(-10, -14), Vector2(20, 12)), Color(1.0, 0.40, 0.12))
		var pulse := 0.88 + 0.12 * sin(_time * 8.0)
		var magma_cone := PackedVector2Array([
			center + Vector2(-18, 2), center + Vector2(18, 2), center + Vector2(0, 48 * pulse)
		])
		draw_colored_polygon(magma_cone, Color(1.0, 0.56, 0.16))
		draw_line(center + Vector2(-12, 10), center + Vector2(10, 18), Color(1.0, 0.92, 0.42), 4.0)
		draw_line(center + Vector2(-8, 24), center + Vector2(6, 30), Color(1.0, 0.92, 0.42), 3.5)
