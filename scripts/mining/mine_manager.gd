class_name MineManager
extends Node
## Manages downward shovel digging, strata transitions, coin earnings from layer gems, and power-up multipliers.

signal stats_updated
signal dig_executed(info: Dictionary)
signal layer_entered(new_layer_name: String, new_depth: int)

const STRATA: Array[Dictionary] = [
	{"name": "Çimenlik", "start": 0, "end": 35, "color": Color(0.26, 0.62, 0.28), "accent": Color(0.36, 0.74, 0.34), "gem_color": Color(0.58, 0.36, 0.20), "gem_value": 5},
	{"name": "Kahverengi Toprak", "start": 35, "end": 480, "color": Color(0.50, 0.33, 0.20), "accent": Color(0.40, 0.25, 0.14), "gem_color": Color(0.68, 0.42, 0.22), "gem_value": 10},
	{"name": "Koyu Toprak", "start": 480, "end": 1300, "color": Color(0.28, 0.17, 0.11), "accent": Color(0.20, 0.12, 0.07), "gem_color": Color(0.52, 0.36, 0.24), "gem_value": 20},
	{"name": "Kireç Taşı", "start": 1300, "end": 2600, "color": Color(0.48, 0.50, 0.48), "accent": Color(0.38, 0.40, 0.38), "gem_color": Color(0.72, 0.76, 0.80), "gem_value": 35},
	{"name": "Kömür Damarı", "start": 2600, "end": 4500, "color": Color(0.22, 0.23, 0.28), "accent": Color(0.15, 0.16, 0.20), "gem_color": Color(0.34, 0.37, 0.44), "gem_value": 55},
	{"name": "Demir Yatağı", "start": 4500, "end": 7500, "color": Color(0.52, 0.38, 0.32), "accent": Color(0.40, 0.28, 0.22), "gem_color": Color(0.78, 0.82, 0.88), "gem_value": 90},
	{"name": "Altın Mağarası", "start": 7500, "end": 12000, "color": Color(0.68, 0.52, 0.18), "accent": Color(0.52, 0.38, 0.12), "gem_color": Color(0.98, 0.80, 0.22), "gem_value": 150},
	{"name": "Kristal Özü", "start": 12000, "end": 999999, "color": Color(0.20, 0.48, 0.64), "accent": Color(0.14, 0.36, 0.48), "gem_color": Color(0.30, 0.90, 0.98), "gem_value": 250},
]

var score: int = 0
var coins: int = 0
var combo_streak: int = 0
var depth_meters: int = 0
var layer_index: int = 0

## Tool & Power-up multipliers
var dig_power: int = 1
var line_clear_dig_bonus: int = 1
var super_clear_coin_mult: float = 1.0
var moves_in_layer: int = 0


func _ready() -> void:
	reset_run()


func reset_run() -> void:
	score = 0
	coins = 0
	combo_streak = 0
	depth_meters = 0
	layer_index = 0
	dig_power = 1
	line_clear_dig_bonus = 1
	super_clear_coin_mult = 1.0
	moves_in_layer = 0
	stats_updated.emit()


func get_layer_progress() -> float:
	var cur := get_current_layer()
	var start_d := float(cur["start"])
	var end_d := float(cur["end"])
	if end_d > start_d and end_d < 900000.0:
		return clampf((float(depth_meters) - start_d) / (end_d - start_d), 0.0, 1.0)
	return clampf(fmod(float(depth_meters), 1000.0) / 1000.0, 0.0, 1.0)


## Returns 0.0..1.0 pressure to spawn larger blocks when player reaches 50%+ of a layer (especially quickly).
func get_big_block_pressure() -> float:
	var prog := get_layer_progress()
	if prog < 0.50:
		return clampf(float(layer_index) * 0.08, 0.0, 0.30)
	# Past 50% of the layer: strong big-block pressure, even higher if reached in few moves!
	var speed_factor := 1.0 if moves_in_layer <= 14 else 0.72
	return clampf((0.55 + (prog - 0.50) * 0.90) * speed_factor, 0.45, 1.0)


func get_quarter_layer_penalty() -> int:
	var cur := get_current_layer()
	var span: int = int(cur["end"]) - int(cur["start"])
	if span > 50000:
		span = 4000
	return maxi(1, roundi(float(span) * 0.25))


## Pushes the player back by 1/4 of the current layer size instead of resetting to 0m.
func apply_loss_setback() -> int:
	var penalty := get_quarter_layer_penalty()
	depth_meters = maxi(0, depth_meters - penalty)
	layer_index = get_layer_index_at_depth(depth_meters)
	combo_streak = 0
	stats_updated.emit()
	return penalty


func set_dig_power(new_power: int) -> void:
	dig_power = maxi(1, new_power)
	stats_updated.emit()


func get_current_layer() -> Dictionary:
	return get_layer_at_depth(depth_meters)


func get_layer_index_at_depth(d: int) -> int:
	for i in range(STRATA.size()):
		var s: Dictionary = STRATA[i]
		if d >= s["start"] and d < s["end"]:
			return i
	return STRATA.size() - 1


func get_layer_at_depth(d: int) -> Dictionary:
	return STRATA[get_layer_index_at_depth(d)]


func get_next_layer_distance() -> int:
	var cur := get_current_layer()
	if layer_index >= STRATA.size() - 1:
		return 0
	return maxi(0, int(cur["end"]) - depth_meters)


func apply_puzzle_result(result: Dictionary) -> Dictionary:
	var placed: int = result.get("placed_count", 0)
	var cleared_lines: int = result.get("cleared_lines", 0)
	var raw_coins: int = result.get("cleared_coins", 0)
	var dynamite_blasts: int = result.get("dynamite_blasts", 0)

	if cleared_lines > 0:
		combo_streak += 1
	else:
		combo_streak = 0

	var base_digs := dig_power
	var bonus_digs := 0
	if cleared_lines > 0:
		bonus_digs = cleared_lines * dig_power * line_clear_dig_bonus * maxi(1, combo_streak)

	var dynamite_digs := dynamite_blasts * 5
	var total_dig_depth := base_digs + bonus_digs + dynamite_digs
	var prev_layer := layer_index
	depth_meters += total_dig_depth
	layer_index = get_layer_index_at_depth(depth_meters)
	moves_in_layer += 1

	var entered_new := layer_index > prev_layer
	if entered_new:
		moves_in_layer = 0
		var new_layer := get_current_layer()
		coins += int(new_layer["gem_value"]) * 3
		score += 250
		layer_entered.emit(new_layer["name"], depth_meters)

	# Super clear coin bonus from Power-ups & multi-line clears
	var earned_coins := 0
	if raw_coins > 0:
		var multi_mult := 1.0 + maxf(0, cleared_lines - 1) * 0.25
		earned_coins = roundi(float(raw_coins) * super_clear_coin_mult * multi_mult)
		coins += earned_coins

	var combo_mult := 1.0 + maxf(0, combo_streak - 1) * 0.5
	score += placed * 5 + roundi(float(cleared_lines) * 100.0 * combo_mult) + earned_coins * 2

	var info := {
		"dig_depth": total_dig_depth,
		"cleared_lines": cleared_lines,
		"combo": combo_streak,
		"coins_earned": earned_coins,
		"dynamite_blasts": dynamite_blasts,
		"entered_new_layer": entered_new,
		"layer_name": get_current_layer()["name"],
	}
	dig_executed.emit(info)
	stats_updated.emit()
	return info


func serialize_state() -> Dictionary:
	return {
		"score": score,
		"coins": coins,
		"combo_streak": combo_streak,
		"depth_meters": depth_meters,
		"moves_in_layer": moves_in_layer,
	}


func deserialize_state(data: Dictionary) -> void:
	score = int(data.get("score", 0))
	coins = int(data.get("coins", 0))
	combo_streak = int(data.get("combo_streak", 0))
	depth_meters = maxi(0, int(data.get("depth_meters", 0)))
	moves_in_layer = int(data.get("moves_in_layer", 0))
	layer_index = get_layer_index_at_depth(depth_meters)
	stats_updated.emit()
