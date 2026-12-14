class_name UpgradeManager
extends Node
## Manages 20-tier mining tool progression, emergency revive (ad-reward), and super-clear power-ups.

signal upgrades_changed

const TOOL_NAMES: Array[String] = [
	"Ahşap Kürek",
	"Demir Kürek",
	"Çelik Kürek",
	"Taş Kazma",
	"Demir Kazma",
	"Çelik Kazma",
	"Titanyum Kazma",
	"Elmas Kazma",
	"Demir Küskü",
	"Havalı Çekiç",
	"Mini Matkap",
	"Ağır Matkap",
	"Güçlü Kırıcı",
	"Dinamit",
	"Sismik Bomba",
	"Lazer Kesici",
	"Plazma Uç",
	"Kaya Sondajı",
	"Lav Matkabı",
	"Magma Sondajı",
]

const POWERUP_DEFS: Array[Dictionary] = [
	{
		"id": "super_dig",
		"name": "Kazı Dalgası",
		"desc": "Süper kırma kazısını +1 artırır.",
		"max_level": 8,
		"base_cost": 400,
		"cost_mult": 1.65,
	},
	{
		"id": "super_coin",
		"name": "Altın Çarpanı",
		"desc": "Süper kırma parasını +%25 artırır.",
		"max_level": 8,
		"base_cost": 500,
		"cost_mult": 1.70,
	},
	{
		"id": "ore_magnet",
		"name": "Cevher Mıknatısı",
		"desc": "Değerli taş şansını +%8 artırır.",
		"max_level": 5,
		"base_cost": 450,
		"cost_mult": 1.75,
	},
]

## 0 = none bought yet (base dig_power 1), up to 20 (Magma Delen Sondaj -> dig_power 21)
var tool_tier: int = 0
var revive_charges: int = 0
var powerup_levels: Dictionary = {
	"super_dig": 0,
	"super_coin": 0,
	"ore_magnet": 0,
}


func reset_upgrades() -> void:
	tool_tier = 0
	revive_charges = 0
	for k in powerup_levels.keys():
		powerup_levels[k] = 0
	upgrades_changed.emit()


func get_tool_cost(index: int) -> int:
	# Smooth exponential scaling from 150 coins up to Magma Delen Sondaj
	return roundi(150.0 * pow(1.42, float(index)))


func can_buy_tool(index: int, coins: int) -> bool:
	return index == tool_tier and coins >= get_tool_cost(index)


func buy_tool(index: int, mine_manager: MineManager, piece_tray: PieceTray) -> bool:
	if not can_buy_tool(index, mine_manager.coins):
		return false
	mine_manager.coins -= get_tool_cost(index)
	tool_tier += 1
	_apply_effects(mine_manager, piece_tray)
	mine_manager.stats_updated.emit()
	upgrades_changed.emit()
	return true


func get_powerup_level(id: String) -> int:
	return powerup_levels.get(id, 0)


func get_powerup_cost(def: Dictionary) -> int:
	var lvl := get_powerup_level(def["id"])
	return roundi(float(def["base_cost"]) * pow(float(def["cost_mult"]), float(lvl)))


func is_powerup_maxed(def: Dictionary) -> bool:
	return get_powerup_level(def["id"]) >= int(def["max_level"])


func can_buy_powerup(def: Dictionary, coins: int) -> bool:
	if is_powerup_maxed(def):
		return false
	return coins >= get_powerup_cost(def)


func buy_powerup(id: String, mine_manager: MineManager, piece_tray: PieceTray) -> bool:
	var target: Dictionary = {}
	for d in POWERUP_DEFS:
		if d["id"] == id:
			target = d
			break
	if target.is_empty() or not can_buy_powerup(target, mine_manager.coins):
		return false

	mine_manager.coins -= get_powerup_cost(target)
	powerup_levels[id] = get_powerup_level(id) + 1
	_apply_effects(mine_manager, piece_tray)
	mine_manager.stats_updated.emit()
	upgrades_changed.emit()
	return true


## Ad-reward hook for Emergency Revive Team
func watch_ad_for_revive() -> void:
	# Future AdMob / Rewarded Ad SDK integration goes here.
	revive_charges += 1
	upgrades_changed.emit()


func consume_revive() -> bool:
	if revive_charges <= 0:
		return false
	revive_charges -= 1
	upgrades_changed.emit()
	return true


func apply_all(mine_manager: MineManager, piece_tray: PieceTray) -> void:
	_apply_effects(mine_manager, piece_tray)


func has_affordable_upgrade(coins: int) -> bool:
	if tool_tier < TOOL_NAMES.size() and can_buy_tool(tool_tier, coins):
		return true
	for def in POWERUP_DEFS:
		if can_buy_powerup(def, coins):
			return true
	return false


func serialize_upgrades() -> Dictionary:
	return {
		"tool_tier": tool_tier,
		"revive_charges": revive_charges,
		"powerup_levels": powerup_levels.duplicate(true),
	}


func deserialize_upgrades(data: Dictionary, mine_manager: MineManager, piece_tray: PieceTray) -> void:
	tool_tier = clampi(int(data.get("tool_tier", 0)), 0, TOOL_NAMES.size())
	revive_charges = maxi(0, int(data.get("revive_charges", 0)))
	var saved_lvls = data.get("powerup_levels", {})
	for k in powerup_levels.keys():
		if saved_lvls is Dictionary:
			powerup_levels[k] = maxi(0, int(saved_lvls.get(k, 0)))
		else:
			powerup_levels[k] = 0
	_apply_effects(mine_manager, piece_tray)
	mine_manager.stats_updated.emit()
	upgrades_changed.emit()


func _apply_effects(mine_manager: MineManager, piece_tray: PieceTray) -> void:
	mine_manager.set_dig_power(1 + tool_tier)
	mine_manager.line_clear_dig_bonus = 1 + get_powerup_level("super_dig")
	mine_manager.super_clear_coin_mult = 1.0 + float(get_powerup_level("super_coin")) * 0.25
	if piece_tray != null:
		piece_tray.ore_spawn_bonus = float(get_powerup_level("ore_magnet")) * 0.08
