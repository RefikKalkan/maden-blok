extends Control
## Main game controller with Start Menu, iPhone 11/12 Safe Area & 19.5:9 adaptive layout, and persistent save.

const UpgradeMgrScript := preload("res://scripts/mining/upgrade_manager.gd")
const SoundMgrScript := preload("res://scripts/core/sound_manager.gd")
const SaveMgrScript := preload("res://scripts/core/save_manager.gd")
const SAVE_PATH := "user://mineblast_save.cfg"

@onready var mine_manager: MineManager = $MineManager
@onready var upgrade_manager: UpgradeMgrScript = $UpgradeManager
@onready var sound_manager: SoundMgrScript = $SoundManager
@onready var save_manager: SaveMgrScript = $SaveManager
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
@onready var shop_alert_dot: Panel = $OverlayHud/TopRight/ButtonsRow/ShopButton/ShopAlertDot

@onready var start_menu_overlay: Control = $StartMenuOverlay
@onready var start_menu_bg: TextureRect = $StartMenuOverlay/MenuBg
@onready var start_menu_card_bg: TextureRect = $StartMenuOverlay/MenuCard/CardBg
@onready var best_depth_label: Label = $StartMenuOverlay/MenuCard/Margin/VBox/BestDepthLabel
@onready var continue_btn: Button = $StartMenuOverlay/MenuCard/Margin/VBox/ContinueButton
@onready var new_game_btn: Button = $StartMenuOverlay/MenuCard/Margin/VBox/NewGameButton
@onready var load_game_btn: Button = $StartMenuOverlay/MenuCard/Margin/VBox/LoadGameButton
@onready var start_settings_btn: Button = $StartMenuOverlay/MenuCard/Margin/VBox/StartSettingsButton

@onready var shop_overlay: ColorRect = $ShopOverlay
@onready var shop_bg: TextureRect = $ShopOverlay/Panel/ShopBg
@onready var tab_tools_btn: Button = $ShopOverlay/Panel/Margin/VBox/TabsRow/ToolsTabButton
@onready var tab_power_btn: Button = $ShopOverlay/Panel/Margin/VBox/TabsRow/PowerTabButton
@onready var shop_items_box: VBoxContainer = $ShopOverlay/Panel/Margin/VBox/Scroll/ItemsBox
@onready var shop_close_button: Button = $ShopOverlay/Panel/Margin/VBox/CloseButton

@onready var settings_overlay: ColorRect = $SettingsOverlay
@onready var music_toggle_btn: Button = $SettingsOverlay/Panel/VBox/AudioRow/MusicToggleButton
@onready var sfx_toggle_btn: Button = $SettingsOverlay/Panel/VBox/AudioRow/SfxToggleButton
@onready var main_menu_btn: Button = $SettingsOverlay/Panel/VBox/MainMenuButton
@onready var single_save_btn: Button = $SettingsOverlay/Panel/VBox/SingleSaveButton
@onready var save_status_label: Label = $SettingsOverlay/Panel/VBox/SaveStatusLabel
@onready var manual_tab_btn: Button = $SettingsOverlay/Panel/VBox/SaveTabsRow/ManualTabButton
@onready var auto_tab_btn: Button = $SettingsOverlay/Panel/VBox/SaveTabsRow/AutoTabButton
@onready var saves_box: VBoxContainer = $SettingsOverlay/Panel/VBox/SavesScroll/SavesBox
@onready var settings_close_btn: Button = $SettingsOverlay/Panel/VBox/CloseButton

@onready var game_over_overlay: ColorRect = $GameOverOverlay
@onready var summary_label: Label = $GameOverOverlay/Panel/VBox/SummaryLabel
@onready var revive_use_button: Button = $GameOverOverlay/Panel/VBox/ReviveUseButton
@onready var revive_ad_button: Button = $GameOverOverlay/Panel/VBox/ReviveAdButton
@onready var retry_button: Button = $GameOverOverlay/Panel/VBox/RetryButton

@onready var new_game_confirm_overlay: ColorRect = $NewGameConfirmOverlay
@onready var cancel_new_game_btn: Button = $NewGameConfirmOverlay/Panel/VBox/ButtonsRow/CancelNewGameButton
@onready var confirm_new_game_btn: Button = $NewGameConfirmOverlay/Panel/VBox/ButtonsRow/ConfirmNewGameButton

var _active_shop_tab: int = 0
var _active_save_tab: int = 0
var _backdrop_textures: Array[Texture2D] = []
var _current_backdrop_idx: int = -1
var _best_depth: int = 0
var _has_started_run: bool = false
var _auto_save_elapsed: float = 0.0
var _status_flash_timer: float = 0.0
var _status_flash_msg: String = ""
var _ui_sec_accum: float = 0.0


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
	save_manager.load_slots_from_disk()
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
	upgrade_manager.upgrades_changed.connect(func():
		_refresh_shop_ui.call_deferred()
		_refresh_shop_alert_dot()
		if _has_started_run:
			_persist_active_session()
	)

	continue_btn.pressed.connect(_on_continue_pressed)
	new_game_btn.pressed.connect(_on_new_game_pressed)
	load_game_btn.pressed.connect(_on_load_game_pressed)
	start_settings_btn.pressed.connect(func(): _open_settings(true))

	mine_view.cabin_clicked.connect(_open_shop)
	shop_button.pressed.connect(_open_shop)
	shop_close_button.pressed.connect(_close_shop)
	settings_button.pressed.connect(func(): _open_settings(true))
	settings_close_btn.pressed.connect(_close_settings)
	music_toggle_btn.pressed.connect(_on_toggle_music)
	sfx_toggle_btn.pressed.connect(_on_toggle_sfx)
	main_menu_btn.pressed.connect(_return_to_start_menu)
	single_save_btn.pressed.connect(_on_single_save_pressed)
	manual_tab_btn.pressed.connect(func(): _switch_save_tab(0))
	auto_tab_btn.pressed.connect(func(): _switch_save_tab(1))
	tab_tools_btn.pressed.connect(func(): _switch_shop_tab(0))
	tab_power_btn.pressed.connect(func(): _switch_shop_tab(1))

	revive_use_button.pressed.connect(_on_use_revive_pressed)
	revive_ad_button.pressed.connect(_on_ad_revive_pressed)
	retry_button.pressed.connect(_on_retry_pressed)

	cancel_new_game_btn.pressed.connect(_on_cancel_new_game_pressed)
	confirm_new_game_btn.pressed.connect(_on_confirm_new_game_pressed)

	start_menu_overlay.visible = true
	shop_overlay.visible = false
	settings_overlay.visible = false
	game_over_overlay.visible = false
	new_game_confirm_overlay.visible = false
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

	# Keep HUD cleanly below iPhone 11 / iPhone 12 Notch and shifted high for maximum playroom
	var hud_top: float = maxf(8.0, safe_top_px + 4.0)
	top_left_hud.offset_top = hud_top
	top_left_hud.offset_bottom = hud_top + 116.0
	top_right_hud.offset_top = hud_top
	top_right_hud.offset_bottom = hud_top + 138.0

	# Shift board + tray upward while preserving 1:1 square board cells and safe-area insets
	mine_view.top_safe_inset = safe_top_px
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


func _notification(what: int) -> void:
	if (
		what == NOTIFICATION_WM_CLOSE_REQUEST
		or what == NOTIFICATION_APPLICATION_PAUSED
		or what == NOTIFICATION_APPLICATION_FOCUS_OUT
		or what == NOTIFICATION_WM_GO_BACK_REQUEST
	):
		_perform_exit_auto_save()


func _update_overlay_pause() -> void:
	mine_view.paused_by_overlay = (
		start_menu_overlay.visible
		or shop_overlay.visible
		or settings_overlay.visible
		or game_over_overlay.visible
		or new_game_confirm_overlay.visible
	)
	if not mine_view.paused_by_overlay:
		mine_view.queue_redraw()


func _on_continue_pressed() -> void:
	sound_manager.ensure_music_playing()
	sound_manager.play_buy()
	if _has_started_run:
		start_menu_overlay.visible = false
		_apply_responsive_layout()
		_update_overlay_pause()
		return
	var cont_snap = save_manager.get_continue_snapshot()
	if cont_snap is Dictionary:
		_apply_loaded_snapshot(cont_snap)


func _on_new_game_pressed() -> void:
	sound_manager.play_buy()
	new_game_confirm_overlay.visible = true
	_update_overlay_pause()


func _on_cancel_new_game_pressed() -> void:
	new_game_confirm_overlay.visible = false
	_update_overlay_pause()


func _on_confirm_new_game_pressed() -> void:
	save_manager.clear_all_saves()
	_best_depth = 0
	_save_data()

	mine_manager.reset_run()
	upgrade_manager.reset_upgrades()
	upgrade_manager.apply_all(mine_manager, piece_tray)
	grid_board.reset_board()
	_sync_tray_gem_style()
	piece_tray.reset_tray()
	mine_view.snap_to_depth(0)

	_has_started_run = true
	_auto_save_elapsed = 0.0
	new_game_confirm_overlay.visible = false
	start_menu_overlay.visible = false
	settings_overlay.visible = false
	shop_overlay.visible = false
	game_over_overlay.visible = false

	_persist_active_session()
	_refresh_hud()
	_apply_responsive_layout()
	_update_overlay_pause()
	sound_manager.ensure_music_playing()
	sound_manager.play_buy()


func _on_load_game_pressed() -> void:
	sound_manager.play_buy()
	_open_settings(true)


func _return_to_start_menu() -> void:
	_perform_exit_auto_save()
	settings_overlay.visible = false
	shop_overlay.visible = false
	_refresh_start_menu_ui()
	start_menu_overlay.visible = true
	_update_overlay_pause()


func _refresh_start_menu_ui() -> void:
	best_depth_label.text = "EN DERİN REKOR: %dm" % _best_depth
	var can_continue: bool = _has_started_run or (save_manager.get_continue_snapshot() != null)
	continue_btn.disabled = not can_continue
	continue_btn.modulate = Color.WHITE if can_continue else Color(0.62, 0.60, 0.56, 0.72)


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
	if _has_started_run:
		_persist_active_session()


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


func _process(delta: float) -> void:
	if _status_flash_timer > 0.0:
		_status_flash_timer = maxf(0.0, _status_flash_timer - delta)
		if _status_flash_timer <= 0.0:
			_status_flash_msg = ""
			if settings_overlay.visible:
				_update_save_status_label()

	if _has_started_run and not start_menu_overlay.visible and not game_over_overlay.visible:
		_auto_save_elapsed += delta
		if _auto_save_elapsed >= SaveMgrScript.AUTO_SAVE_INTERVAL_SEC:
			_auto_save_elapsed = 0.0
			_trigger_auto_save()

	if shop_alert_dot.visible:
		shop_alert_dot.modulate.a = 0.78 + 0.22 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.006))

	if settings_overlay.visible:
		_ui_sec_accum += delta
		if _ui_sec_accum >= 1.0:
			_ui_sec_accum = 0.0
			_update_save_status_label()


func _open_settings(reset_to_manual: bool = true) -> void:
	if reset_to_manual:
		_active_save_tab = 0
	_refresh_settings_ui()
	_refresh_saves_ui()
	main_menu_btn.visible = not start_menu_overlay.visible
	single_save_btn.disabled = not _has_started_run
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
	sfx_toggle_btn.text = "EFEKT: AÇIK" if sound_manager.sfx_enabled else "EFEKT: KAPALI"
	sfx_toggle_btn.modulate = Color(0.48, 0.95, 0.62) if sound_manager.sfx_enabled else Color(0.95, 0.48, 0.44)
	_update_save_status_label()


func _update_save_status_label() -> void:
	if _status_flash_timer > 0.0 and not _status_flash_msg.is_empty():
		save_status_label.text = _status_flash_msg
		save_status_label.modulate = Color(0.52, 0.98, 0.66)
		return
	var rem := maxi(0, int(ceil(SaveMgrScript.AUTO_SAVE_INTERVAL_SEC - _auto_save_elapsed)))
	var mins := rem / 60
	var secs := rem % 60
	save_status_label.text = "Otomatik kayıt: Her 10 dk  •  Sonraki: %02d:%02d" % [mins, secs]
	save_status_label.modulate = Color(0.96, 0.86, 0.56)


func _switch_save_tab(tab_idx: int) -> void:
	_active_save_tab = tab_idx
	_refresh_saves_ui()


func _refresh_saves_ui() -> void:
	manual_tab_btn.modulate = Color(1.0, 0.88, 0.42) if _active_save_tab == 0 else Color(0.75, 0.72, 0.68)
	auto_tab_btn.modulate = Color(1.0, 0.88, 0.42) if _active_save_tab == 1 else Color(0.75, 0.72, 0.68)

	for child in saves_box.get_children():
		saves_box.remove_child(child)
		child.queue_free()

	var is_auto := (_active_save_tab == 1)
	var count := SaveMgrScript.AUTO_SLOT_COUNT if is_auto else SaveMgrScript.MANUAL_SLOT_COUNT
	for i in range(count):
		var slot_data = save_manager.get_slot(is_auto, i)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var vbox := VBoxContainer.new()
		vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var title := Label.new()
		title.add_theme_font_size_override("font_size", 28)
		title.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.9))
		title.add_theme_constant_override("shadow_offset_x", 2)
		title.add_theme_constant_override("shadow_offset_y", 2)

		var desc := Label.new()
		desc.add_theme_font_size_override("font_size", 20)

		var prefix := "Otomatik #%d" % (i + 1) if is_auto else "Manuel #%d" % (i + 1)
		if slot_data is Dictionary:
			var d_m: int = int(slot_data.get("depth_meters", 0))
			var c_g: int = int(slot_data.get("coins", 0))
			var l_name: String = str(slot_data.get("layer_name", "Çimenlik"))
			var d_str: String = str(slot_data.get("date_str", ""))
			title.text = "%s  •  %dm  •  %d G" % [prefix, d_m, c_g]
			title.modulate = Color(0.98, 0.90, 0.62)
			desc.text = "%s  •  %s" % [l_name, d_str]
			desc.modulate = Color(0.84, 0.80, 0.72)
		else:
			title.text = "%s" % prefix
			title.modulate = Color(0.62, 0.58, 0.54)
			desc.text = "Boş Kayıt Slotu"
			desc.modulate = Color(0.55, 0.51, 0.47)

		vbox.add_child(title)
		vbox.add_child(desc)
		row.add_child(vbox)

		var slot_idx := i
		var load_btn := Button.new()
		load_btn.custom_minimum_size = Vector2(156, 66)
		load_btn.add_theme_font_size_override("font_size", 24)
		load_btn.text = "YÜKLE"
		load_btn.disabled = not (slot_data is Dictionary)
		load_btn.pressed.connect(func(): _load_from_slot(is_auto, slot_idx))
		row.add_child(load_btn)

		saves_box.add_child(row)
		if i < count - 1:
			saves_box.add_child(HSeparator.new())


func _on_single_save_pressed() -> void:
	if not _has_started_run:
		return
	var snap := save_manager.build_snapshot(mine_manager, upgrade_manager, grid_board, piece_tray)
	save_manager.push_manual_save(snap)
	_active_save_tab = 0
	sound_manager.play_buy()
	_status_flash_msg = "✓ Oyun kaydedildi! (Manuel #1)"
	_status_flash_timer = 3.0
	_update_save_status_label()
	_refresh_saves_ui()


func _persist_active_session() -> void:
	var snap := save_manager.build_snapshot(mine_manager, upgrade_manager, grid_board, piece_tray)
	save_manager.save_active_session(snap)


func _perform_exit_auto_save() -> void:
	if not _has_started_run:
		return
	var snap := save_manager.build_snapshot(mine_manager, upgrade_manager, grid_board, piece_tray)
	save_manager.push_auto_save(snap, true)


func _trigger_auto_save() -> void:
	var snap := save_manager.build_snapshot(mine_manager, upgrade_manager, grid_board, piece_tray)
	save_manager.push_auto_save(snap, false)
	_status_flash_msg = "✓ Otomatik kayıt alındı! (Otomatik #1)"
	_status_flash_timer = 3.5
	if settings_overlay.visible:
		_update_save_status_label()
		if _active_save_tab == 1:
			_refresh_saves_ui()


func _load_from_slot(is_auto: bool, slot_idx: int) -> void:
	var slot_data = save_manager.get_slot(is_auto, slot_idx)
	if not (slot_data is Dictionary):
		return
	_apply_loaded_snapshot(slot_data)


func _apply_loaded_snapshot(slot_data: Dictionary) -> void:
	var mine_d = slot_data.get("mine", {})
	if mine_d is Dictionary:
		mine_manager.deserialize_state(mine_d)

	var upg_d = slot_data.get("upgrades", {})
	if upg_d is Dictionary:
		upgrade_manager.deserialize_upgrades(upg_d, mine_manager, piece_tray)

	var board_d = slot_data.get("board", [])
	if board_d is Array:
		grid_board.deserialize_board(board_d)

	_sync_tray_gem_style()
	var tray_d = slot_data.get("tray", [])
	if tray_d is Array:
		piece_tray.deserialize_tray(tray_d)

	_has_started_run = true
	_auto_save_elapsed = 0.0
	settings_overlay.visible = false
	start_menu_overlay.visible = false
	shop_overlay.visible = false
	game_over_overlay.visible = false
	new_game_confirm_overlay.visible = false

	_persist_active_session()
	_refresh_hud()
	mine_view.snap_to_depth(mine_manager.depth_meters)
	_apply_responsive_layout()
	_update_overlay_pause()
	sound_manager.ensure_music_playing()
	sound_manager.play_buy()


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
	if _has_started_run:
		_persist_active_session()


func _on_retry_pressed() -> void:
	game_over_overlay.visible = false
	shop_overlay.visible = false
	_update_overlay_pause()
	grid_board.reset_board()
	mine_manager.apply_loss_setback()
	piece_tray.reset_tray()
	_sync_tray_gem_style()
	_refresh_hud()
	if _has_started_run:
		_persist_active_session()


func _refresh_shop_alert_dot() -> void:
	shop_alert_dot.visible = upgrade_manager.has_affordable_upgrade(mine_manager.coins)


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
	_refresh_shop_alert_dot()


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
