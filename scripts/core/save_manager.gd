class_name SaveManager
extends Node
## Manages 20 persistent save slots (10 manual + 10 automatic) and active session resume using ConfigFile.

const SLOTS_PATH := "user://mineblast_slots_v1.cfg"
const MANUAL_SLOT_COUNT := 10
const AUTO_SLOT_COUNT := 10
const AUTO_SAVE_INTERVAL_SEC := 600.0

var manual_slots: Array = []
var auto_slots: Array = []
var active_session = null
var _last_auto_fingerprint: String = ""


func _init() -> void:
	_init_empty_arrays()


func _init_empty_arrays() -> void:
	manual_slots.clear()
	manual_slots.resize(MANUAL_SLOT_COUNT)
	manual_slots.fill(null)
	auto_slots.clear()
	auto_slots.resize(AUTO_SLOT_COUNT)
	auto_slots.fill(null)
	active_session = null
	_last_auto_fingerprint = ""


func load_slots_from_disk() -> void:
	_init_empty_arrays()
	var cfg := ConfigFile.new()
	if cfg.load(SLOTS_PATH) != OK:
		return

	if cfg.has_section_key("session", "active_run"):
		var sess = cfg.get_value("session", "active_run", null)
		if sess is Dictionary:
			active_session = sess

	for i in range(MANUAL_SLOT_COUNT):
		var key := "slot_%d" % i
		if cfg.has_section_key("manual", key):
			var val = cfg.get_value("manual", key, null)
			if val is Dictionary:
				manual_slots[i] = val

	for i in range(AUTO_SLOT_COUNT):
		var key := "slot_%d" % i
		if cfg.has_section_key("auto", key):
			var val = cfg.get_value("auto", key, null)
			if val is Dictionary:
				auto_slots[i] = val

	if auto_slots[0] is Dictionary:
		_last_auto_fingerprint = _snapshot_fingerprint(auto_slots[0])


func save_slots_to_disk() -> void:
	var cfg := ConfigFile.new()
	if active_session is Dictionary:
		cfg.set_value("session", "active_run", active_session)
	for i in range(MANUAL_SLOT_COUNT):
		if manual_slots[i] is Dictionary:
			cfg.set_value("manual", "slot_%d" % i, manual_slots[i])
	for i in range(AUTO_SLOT_COUNT):
		if auto_slots[i] is Dictionary:
			cfg.set_value("auto", "slot_%d" % i, auto_slots[i])
	cfg.save(SLOTS_PATH)


func _snapshot_fingerprint(snapshot: Dictionary) -> String:
	return "%d_%d_%d_%s" % [
		int(snapshot.get("depth_meters", 0)),
		int(snapshot.get("coins", 0)),
		int(snapshot.get("tool_tier", 0)),
		str(snapshot.get("board", []).hash()),
	]


func build_snapshot(mine_mgr: MineManager, upg_mgr: UpgradeManager, board: GridBoard, tray: PieceTray) -> Dictionary:
	var dt := Time.get_datetime_dict_from_system()
	var date_str := "%02d.%02d.%04d %02d:%02d" % [
		int(dt.get("day", 1)),
		int(dt.get("month", 1)),
		int(dt.get("year", 2026)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
	]
	var layer := mine_mgr.get_current_layer()
	return {
		"timestamp_unix": int(Time.get_unix_time_from_system()),
		"date_str": date_str,
		"depth_meters": mine_mgr.depth_meters,
		"coins": mine_mgr.coins,
		"layer_name": str(layer.get("name", "Çimenlik")),
		"tool_tier": upg_mgr.tool_tier,
		"mine": mine_mgr.serialize_state(),
		"upgrades": upg_mgr.serialize_upgrades(),
		"board": board.serialize_board(),
		"tray": tray.serialize_tray(),
	}


func save_active_session(snapshot: Dictionary) -> void:
	active_session = snapshot
	save_slots_to_disk()


func push_manual_save(snapshot: Dictionary) -> void:
	for i in range(MANUAL_SLOT_COUNT - 1, 0, -1):
		manual_slots[i] = manual_slots[i - 1]
	manual_slots[0] = snapshot
	active_session = snapshot
	save_slots_to_disk()


func save_manual(slot_idx: int, snapshot: Dictionary) -> bool:
	if slot_idx < 0 or slot_idx >= MANUAL_SLOT_COUNT:
		return false
	manual_slots[slot_idx] = snapshot
	active_session = snapshot
	save_slots_to_disk()
	return true


func push_auto_save(snapshot: Dictionary, deduplicate: bool = false) -> bool:
	var fp := _snapshot_fingerprint(snapshot)
	active_session = snapshot
	if deduplicate and fp == _last_auto_fingerprint:
		save_slots_to_disk()
		return false
	for i in range(AUTO_SLOT_COUNT - 1, 0, -1):
		auto_slots[i] = auto_slots[i - 1]
	auto_slots[0] = snapshot
	_last_auto_fingerprint = fp
	save_slots_to_disk()
	return true


func get_slot(is_auto: bool, slot_idx: int):
	var arr := auto_slots if is_auto else manual_slots
	if slot_idx < 0 or slot_idx >= arr.size():
		return null
	if arr[slot_idx] is Dictionary:
		return arr[slot_idx]
	return null


func has_any_save() -> bool:
	if active_session is Dictionary:
		return true
	for s in manual_slots:
		if s is Dictionary:
			return true
	for s in auto_slots:
		if s is Dictionary:
			return true
	return false


func get_continue_snapshot():
	if active_session is Dictionary:
		return active_session
	var best_snap = null
	var best_ts: int = -1
	for arr in [auto_slots, manual_slots]:
		for s in arr:
			if s is Dictionary:
				var ts := int(s.get("timestamp_unix", 0))
				if ts >= best_ts:
					best_ts = ts
					best_snap = s
	return best_snap


func clear_all_saves() -> void:
	_init_empty_arrays()
	var abs_path := ProjectSettings.globalize_path(SLOTS_PATH)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
	var cfg := ConfigFile.new()
	cfg.save(SLOTS_PATH)
