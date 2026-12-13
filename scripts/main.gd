extends Control
## Main game controller with Start Menu, iPhone 11/12 Safe Area & 19.5:9 adaptive layout, and persistent save.

const UpgradeMgrScript := preload("res://scripts/mining/upgrade_manager.gd")
const SoundMgrScript := preload("res://scripts/core/sound_manager.gd")
const SAVE_PATH := "user://mineblast_save.cfg"

@onready var mine_manager: MineManager = $MineManager
@onready var upgrade_manager: UpgradeMgrScript = $UpgradeManager
@onready var sound_manager: SoundMgrScript = $SoundManager
@onready var world_backdrop: TextureRect = $WorldBackdrop

@onready var mine_view: MineView = $MineView
@onready var grid_board: GridBoard = $GridBoard
@onready var piece_tray: PieceTray = $PieceTray

@onready var top_left_hud: VBoxContainer = $OverlayHud/TopLeft
@onready var top_right_hud: VBoxContainer = $OverlayHud/TopRight
@onready var depth_label: Label = $OverlayHud/TopLeft/DepthLabel
@onready var sub_stats_label: Label = $OverlayHud/TopLeft/SubStatsLabel
@onready var coins_label: Label = $OverlayHud/TopRight/CoinsLabel
@onready var settings_button: Button = $OverlayHud/TopRight/ButtonsRow/SettingsButton
@onready var shop_button: Button = $OverlayHud/TopRight/ButtonsRow/ShopButton

@onready var start_menu_overlay: Control = $StartMenuOverlay
@onready var start_menu_bg: TextureRect = $StartMenuOverlay/MenuBg
@onready var start_menu_card_bg: TextureRect = $StartMenuOverlay/MenuCard/CardBg
@onready var best_depth_label: Label = $StartMenuOverlay/MenuCard/Margin/VBox/BestDepthLabel
@onready var start_play_btn: Button = $StartMenuOverlay/MenuCard/Margin/VBox/StartPlayButton
@onready var start_settings_btn: Button = $StartMenuOverlay/MenuCard/Margin/VBox/StartSettingsButton

@onready var shop_overlay: ColorRect = $ShopOverlay
@onready var shop_bg: TextureRect = $ShopOverlay/Panel/ShopBg
@onready var tab_tools_btn: Button = $ShopOverlay/Panel/Margin/VBox/TabsRow/ToolsTabButton
@onready var tab_power_btn: Button = $ShopOverlay/Panel/Margin/VBox/TabsRow/PowerTabButton
@onready var shop_items_box: VBoxContainer = $ShopOverlay/Panel/Margin/VBox/Scroll/ItemsBox
@onready var shop_close_button: Button = $ShopOverlay/Panel/Margin/VBox/CloseButton

@onready var settings_overlay: ColorRect = $SettingsOverlay
@onready var music_toggle_btn: Button = $SettingsOverlay/Panel/VBox/MusicToggleButton
@onready var sfx_toggle_btn: Button = $SettingsOverlay/Panel/VBox/SfxToggleButton
@onready var main_menu_btn: Button = $SettingsOverlay/Panel/VBox/MainMenuButton
@onready var settings_close_btn: Button = $SettingsOverlay/Panel/VBox/CloseButton

@onready var game_over_overlay: ColorRect = $GameOverOverlay
@onready var summary_label: Label = $GameOverOverlay/Panel/VBox/SummaryLabel
@onready var revive_use_button: Button = $GameOverOverlay/Panel/VBox/ReviveUseButton
@onready var revive_ad_button: Button = $GameOverOverlay/Panel/VBox/ReviveAdButton
@onready var retry_button: Button = $GameOverOverlay/Panel/VBox/RetryButton

var _active_shop_tab: int = 0
var _backdrop_textures: Array[Texture2D] = []
var _current_backdrop_idx: int = -1
var _best_depth: int = 0
var _has_started_run: bool = false


func _ready() -> void:
	randomize()
	_backdrop_textures = [
		_load_backdrop("res://assets/art/world_backdrop.jpg"),
		_load_backdrop("res://assets/art/layer_brown.jpg"),
		_load_backdrop("res://assets/art/layer_brown_b.jpg"),
		_load_backdrop("res://assets/art/layer_dark_fossil.jpg"),
		_load_backdrop("res://assets/art/layer_dark_fossil_b.jpg"),
		_load_backdrop("res://assets/art/layer_gold_crystal.jpg"),
		_load_backdrop("res://assets/art/layer_gold_crystal_b.jpg"),
	]
	mine_view.set_layer_textures(_backdrop_textures)

	var panel_tex: Texture2D = _load_backdrop("res://assets/art/shop_panel_bg.jpg")
	shop_bg.texture = panel_tex
	start_menu_card_bg.texture = panel_tex
	start_menu_bg.texture = _load_backdrop("res://assets/art/start_menu_bg.jpg")

	_load_save_data()
	_update_backdrop_for_layer(0)

	get_viewport().size_changed.connect(_apply_responsive_layout)
	resized.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	_apply_responsive_layout.call_deferred()

	piece_tray.setup(grid_board)

	piece_tray.piece_placed.connect(_on_piece_placed)
	piece_tray.no_moves_left.connect(_on_no_moves_left)
	mine_manager.stats_updated.connect(_refresh_hud)
	mine_manager.dig_executed.connect(_on_dig_executed)
	upgrade_manager.upgrades_changed.connect(func(): _refresh_shop_ui.call_deferred())

	start_play_btn.pressed.connect(_on_start_play_pressed)
	start_settings_btn.pressed.connect(_open_settings)

	mine_view.cabin_clicked.connect(_open_shop)
	shop_button.pressed.connect(_open_shop)
	shop_close_button.pressed.connect(_close_shop)
	settings_button.pressed.connect(_open_settings)
	settings_close_btn.pressed.connect(_close_settings)
	music_toggle_btn.pressed.connect(_on_toggle_music)
	sfx_toggle_btn.pressed.connect(_on_toggle_sfx)
	main_menu_btn.pressed.connect(_return_to_start_menu)
	tab_tools_btn.pressed.connect(func(): _switch_shop_tab(0))
	tab_power_btn.pressed.connect(func(): _switch_shop_tab(1))

	revive_use_button.pressed.connect(_on_use_revive_pressed)
	revive_ad_button.pressed.connect(_on_ad_revive_pressed)
	retry_button.pressed.connect(_on_retry_pressed)

	start_menu_overlay.visible = true
	shop_overlay.visible = false
	settings_overlay.visible = false
	game_over_overlay.visible = false
	_sync_tray_gem_style()
	_refresh_start_menu_ui()
	_refresh_hud()
	_update_overlay_pause()


## Adapts HUD, Board, and Tray for iPhone 11 / iPhone 12 (19.5:9 + Notch + Home Indicator) and 16:9 screens!
func _apply_responsive_layout() -> void:
	var ctrl_sz: Vector2 = size
	if ctrl_sz.x < 10.0 or ctrl_sz.y < 10.0:
		return

	var safe_top_px: float = 0.0
	var safe_bot_px: float = 0.0
	var os_name: String = OS.get_name()
	if os_name == "iOS" or os_name == "Android":
		var win_sz: Vector2i = DisplayServer.window_get_size()
		var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
		if win_sz.y > 0 and safe_rect.size.y > 0:
			var scale_y: float = ctrl_sz.y / float(win_sz.y)
			safe_top_px = maxf(0.0, float(safe_rect.position.y) * scale_y)
			var raw_bot: int = win_sz.y - (safe_rect.position.y + safe_rect.size.y)
			safe_bot_px = maxf(0.0, float(raw_bot) * scale_y)

	# Keep HUD cleanly below iPhone 11 / iPhone 12 Notch
	var hud_top: float = maxf(24.0, safe_top_px + 12.0)
	top_left_hud.offset_top = hud_top
	top_left_hud.offset_bottom = hud_top + 132.0
	top_right_hud.offset_top = hud_top
	top_right_hud.offset_bottom = hud_top + 160.0

	# Keep bottom tray above iPhone 11 / iPhone 12 Home Indicator and preserve 1:1 square board cells!
	mine_view.bottom_safe_inset = safe_bot_px
	var b_rect: Rect2 = mine_view.get_board_rect()
	grid_board.position = b_rect.position
	grid_board.size = b_rect.size

	var t_rect: Rect2 = mine_view.get_tray_rect()
	piece_tray.position = t_rect.position
	piece_tray.size = t_rect.size

	mine_view.queue_redraw()
	grid_board.queue_redraw()
	piece_tray.queue_redraw()


func _update_overlay_pause() -> void:
	mine_view.paused_by_overlay = (
		start_menu_overlay.visible
		or shop_overlay.visible
		or settings_overlay.visible
		or game_over_overlay.visible
	)
	if not mine_view.paused_by_overlay:
		mine_view.queue_redraw()


func _on_start_play_pressed() -> void:
	sound_manager.ensure_music_playing()
	sound_manager.play_buy()
	_has_started_run = true
	start_menu_overlay.visible = false
	_apply_responsive_layout()
	_update_overlay_pause()


func _return_to_start_menu() -> void:
	settings_overlay.visible = false
	shop_overlay.visible = false
	_refresh_start_menu_ui()
	start_menu_overlay.visible = true
	_update_overlay_pause()


func _refresh_start_menu_ui() -> void:
	best_depth_label.text = "EN DERİN REKOR: %dm" % _best_depth
	start_play_btn.text = "DEVAM ET" if (_has_started_run and mine_manager.depth_meters > 0) else "OYUNA BAŞLA"


func _load_save_data() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		_best_depth = int(cfg.get_value("progress", "best_depth", 0))
		var mus: bool = bool(cfg.get_value("audio", "music", true))
		var sfx: bool = bool(cfg.get_value("audio", "sfx", true))
		sound_manager.set_music_enabled(mus)
		sound_manager.set_sfx_enabled(sfx)


func _save_data() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("progress", "best_depth", _best_depth)
	cfg.set_value("audio", "music", sound_manager.music_enabled)
	cfg.set_value("audio", "sfx", sound_manager.sfx_enabled)
	cfg.save(SAVE_PATH)


func _on_piece_placed(result: Dictionary) -> void:
	sound_manager.play_place()
	var info := mine_manager.apply_puzzle_result(result)
	if info.get("dynamite_blasts", 0) > 0:
		sound_manager.play_boom()
	elif info["cleared_lines"] > 0:
		sound_manager.play_clear(info["combo"])
	if info["coins_earned"] > 0:
		sound_manager.play_coin()
	if mine_manager.depth_meters > _best_depth:
		_best_depth = mine_manager.depth_meters
		_save_data()
	_sync_tray_gem_style()


func _sync_tray_gem_style() -> void:
	var layer := mine_manager.get_current_layer()
	piece_tray.current_gem_color = layer["gem_color"]
	piece_tray.current_gem_value = int(layer["gem_value"])
	piece_tray.big_block_pressure = mine_manager.get_big_block_pressure()


func _on_dig_executed(info: Dictionary) -> void:
	sound_manager.play_dig()
	var layer_col: Color = mine_manager.get_current_layer()["color"]
	mine_view.play_dig(info, layer_col)


func _open_shop() -> void:
	_refresh_shop_ui()
	shop_overlay.visible = true
	_update_overlay_pause()


func _close_shop() -> void:
	shop_overlay.visible = false
	_update_overlay_pause()


func _open_settings() -> void:
	_refresh_settings_ui()
	main_menu_btn.visible = not start_menu_overlay.visible
	settings_overlay.visible = true
	_update_overlay_pause()


func _close_settings() -> void:
	settings_overlay.visible = false
	_update_overlay_pause()


func _on_toggle_music() -> void:
	sound_manager.set_music_enabled(not sound_manager.music_enabled)
	_save_data()
	_refresh_settings_ui()


func _on_toggle_sfx() -> void:
	sound_manager.set_sfx_enabled(not sound_manager.sfx_enabled)
	_save_data()
	_refresh_settings_ui()


func _refresh_settings_ui() -> void:
	music_toggle_btn.text = "MÜZİK: AÇIK" if sound_manager.music_enabled else "MÜZİK: KAPALI"
	music_toggle_btn.modulate = Color(0.48, 0.95, 0.62) if sound_manager.music_enabled else Color(0.95, 0.48, 0.44)
	sfx_toggle_btn.text = "EFEKT SESLERİ: AÇIK" if sound_manager.sfx_enabled else "EFEKT SESLERİ: KAPALI"
	sfx_toggle_btn.modulate = Color(0.48, 0.95, 0.62) if sound_manager.sfx_enabled else Color(0.95, 0.48, 0.44)


func _switch_shop_tab(tab_idx: int) -> void:
	_active_shop_tab = tab_idx
	_refresh_shop_ui()


func _refresh_shop_ui() -> void:
	tab_tools_btn.modulate = Color(1.0, 0.88, 0.42) if _active_shop_tab == 0 else Color(0.75, 0.72, 0.68)
	tab_power_btn.modulate = Color(1.0, 0.88, 0.42) if _active_shop_tab == 1 else Color(0.75, 0.72, 0.68)

	for child in shop_items_box.get_children():
		shop_items_box.remove_child(child)
		child.queue_free()

	if _active_shop_tab == 0:
		_build_tools_tab()
	else:
		_build_powerups_tab()


func _build_tools_tab() -> void:
	for i in range(UpgradeManager.TOOL_NAMES.size()):
		var tool_name: String = UpgradeManager.TOOL_NAMES[i]
		var cost := upgrade_manager.get_tool_cost(i)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var title := Label.new()
		title.text = "%d. %s" % [i + 1, tool_name]
		title.add_theme_font_size_override("font_size", 34)
		title.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.9))
		title.add_theme_constant_override("shadow_offset_x", 2)
		title.add_theme_constant_override("shadow_offset_y", 2)

		var desc := Label.new()
		desc.text = "+1 Delme Gücü (Toplam: x%d)" % (i + 2)
		desc.add_theme_font_size_override("font_size", 23)
		desc.modulate = Color(0.88, 0.82, 0.72)

		vbox.add_child(title)
		vbox.add_child(desc)
		row.add_child(vbox)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220, 76)
		btn.add_theme_font_size_override("font_size", 26)

		if i < upgrade_manager.tool_tier:
			btn.text = "ALINDI"
			btn.disabled = true
			title.modulate = Color(0.45, 0.92, 0.56)
		elif i == upgrade_manager.tool_tier:
			btn.text = "%d G" % cost
			btn.disabled = not upgrade_manager.can_buy_tool(i, mine_manager.coins)
			var idx := i
			btn.pressed.connect(func():
				if upgrade_manager.buy_tool(idx, mine_manager, piece_tray):
					sound_manager.play_buy()
			)
		else:
			btn.text = "KİLİTLİ"
			btn.disabled = true
			title.modulate = Color(0.58, 0.54, 0.50)

		row.add_child(btn)
		shop_items_box.add_child(row)


func _build_powerups_tab() -> void:
	var revive_row := HBoxContainer.new()
	revive_row.add_theme_constant_override("separation", 14)

	var r_vbox := VBoxContainer.new()
	r_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var r_title := Label.new()
	r_title.text = "Acil Ekip (%d Hak)" % upgrade_manager.revive_charges
	r_title.add_theme_font_size_override("font_size", 34)
	r_title.modulate = Color(1.0, 0.66, 0.44)

	var r_desc := Label.new()
	r_desc.text = "Göçükte tahtayı açar ve diriltir"
	r_desc.add_theme_font_size_override("font_size", 23)
	r_desc.modulate = Color(0.88, 0.82, 0.74)

	r_vbox.add_child(r_title)
	r_vbox.add_child(r_desc)
	revive_row.add_child(r_vbox)

	var ad_btn := Button.new()
	ad_btn.custom_minimum_size = Vector2(220, 76)
	ad_btn.add_theme_font_size_override("font_size", 25)
	ad_btn.text = "REKLAM (+1)"
	ad_btn.pressed.connect(func():
		upgrade_manager.watch_ad_for_revive()
		_refresh_hud()
	)
	revive_row.add_child(ad_btn)
	shop_items_box.add_child(revive_row)

	shop_items_box.add_child(HSeparator.new())

	for def in UpgradeManager.POWERUP_DEFS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var lvl := upgrade_manager.get_powerup_level(def["id"])
		var title := Label.new()
		title.text = "%s (Sv.%d/%d)" % [def["name"], lvl, def["max_level"]]
		title.add_theme_font_size_override("font_size", 34)

		var desc := Label.new()
		desc.text = def["desc"]
		desc.add_theme_font_size_override("font_size", 23)
		desc.modulate = Color(0.88, 0.82, 0.74)

		vbox.add_child(title)
		vbox.add_child(desc)
		row.add_child(vbox)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(220, 76)
		btn.add_theme_font_size_override("font_size", 26)

		if upgrade_manager.is_powerup_maxed(def):
			btn.text = "MAKS"
			btn.disabled = true
		else:
			var cost := upgrade_manager.get_powerup_cost(def)
			btn.text = "%d G" % cost
			btn.disabled = not upgrade_manager.can_buy_powerup(def, mine_manager.coins)
			var pid: String = def["id"]
			btn.pressed.connect(func():
				if upgrade_manager.buy_powerup(pid, mine_manager, piece_tray):
					sound_manager.play_buy()
			)

		row.add_child(btn)
		shop_items_box.add_child(row)


func _on_no_moves_left() -> void:
	sound_manager.play_gameover()
	var penalty := mine_manager.get_quarter_layer_penalty()
	summary_label.text = "-%dm Geri Çekildin" % penalty
	revive_use_button.visible = upgrade_manager.revive_charges > 0
	revive_use_button.text = "ACİL YARDIM İLE DİRİL (%d)" % upgrade_manager.revive_charges
	game_over_overlay.visible = true
	_update_overlay_pause()


func _on_use_revive_pressed() -> void:
	if upgrade_manager.consume_revive():
		_execute_revive()


func _on_ad_revive_pressed() -> void:
	_execute_revive()


func _execute_revive() -> void:
	game_over_overlay.visible = false
	_update_overlay_pause()
	grid_board.clear_emergency_space()
	piece_tray.refill_tray()
	_refresh_hud()


func _on_retry_pressed() -> void:
	game_over_overlay.visible = false
	shop_overlay.visible = false
	_update_overlay_pause()
	grid_board.reset_board()
	mine_manager.apply_loss_setback()
	piece_tray.reset_tray()
	_sync_tray_gem_style()
	_refresh_hud()


func _refresh_hud() -> void:
	if mine_manager.depth_meters > _best_depth:
		_best_depth = mine_manager.depth_meters
		_save_data()

	depth_label.text = "%dm" % mine_manager.depth_meters
	sub_stats_label.text = "DELME x%d  •  KOMBO x%d  •  EKİP: %d" % [
		mine_manager.dig_power,
		maxi(1, mine_manager.combo_streak),
		upgrade_manager.revive_charges,
	]
	coins_label.text = "%d G" % mine_manager.coins

	var layer := mine_manager.get_current_layer()
	var l_col: Color = layer["color"]
	var l_acc: Color = layer["accent"]
	grid_board.set_layer_theme(l_col, l_acc)
	_update_backdrop_for_layer(mine_manager.layer_index)

	var total_ups := upgrade_manager.tool_tier
	for k in upgrade_manager.powerup_levels.keys():
		total_ups += int(upgrade_manager.powerup_levels[k])

	mine_view.update_state(
		mine_manager.depth_meters,
		layer,
		mine_manager.get_next_layer_distance(),
		mine_manager.dig_power,
		upgrade_manager.tool_tier,
		total_ups,
		mine_manager.layer_index
	)
	if shop_overlay.visible:
		_refresh_shop_ui.call_deferred()


func _update_backdrop_for_layer(layer_idx: int) -> void:
	var bg_idx := 0
	if layer_idx == 1:
		bg_idx = 1
	elif layer_idx == 2 or layer_idx == 3:
		bg_idx = 3
	elif layer_idx >= 4:
		bg_idx = 5

	if bg_idx != _current_backdrop_idx and bg_idx < _backdrop_textures.size():
		_current_backdrop_idx = bg_idx
		if _backdrop_textures[bg_idx] != null:
			world_backdrop.texture = _backdrop_textures[bg_idx]


func _load_backdrop(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res := ResourceLoader.load(res_path)
		if res is Texture2D:
			return res
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_path)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null
