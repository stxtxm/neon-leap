extends RefCounted
## Sauvegarde locale (records, runs, son) dans user://.

const PATH := "user://shorebreak_surfers.cfg"
const LEGACY_PATH := "user://neon_leap.cfg"


static func defaults() -> Dictionary:
	return {
		"best_score": 0,
		"best_distance": 0.0,
		"best_combo": 0,
		"runs": 0,
		"muted": false,
	}


static func load_data(path: String = PATH) -> Dictionary:
	var data := defaults()
	var cfg := ConfigFile.new()
	var source := path
	# Reprise des records de l'ancienne identité Neon Leap.
	if path == PATH and not FileAccess.file_exists(PATH) \
			and FileAccess.file_exists(LEGACY_PATH):
		source = LEGACY_PATH
	if cfg.load(source) != OK:
		return data
	data["best_score"] = int(cfg.get_value("records", "best_score", 0))
	data["best_distance"] = float(cfg.get_value("records", "best_distance", 0.0))
	data["best_combo"] = int(cfg.get_value("records", "best_combo", 0))
	data["runs"] = int(cfg.get_value("profile", "runs", 0))
	data["muted"] = bool(cfg.get_value("options", "muted", false))
	return data


static func write_data(data: Dictionary, path: String = PATH) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("records", "best_score", int(data.get("best_score", 0)))
	cfg.set_value("records", "best_distance", float(data.get("best_distance", 0.0)))
	cfg.set_value("records", "best_combo", int(data.get("best_combo", 0)))
	cfg.set_value("profile", "runs", int(data.get("runs", 0)))
	cfg.set_value("options", "muted", bool(data.get("muted", false)))
	return cfg.save(path) == OK


static func record(data: Dictionary, score: int, distance: float, combo: int) -> bool:
	var is_record := score > int(data.get("best_score", 0))
	data["best_score"] = maxi(score, int(data.get("best_score", 0)))
	data["best_distance"] = maxf(distance, float(data.get("best_distance", 0.0)))
	data["best_combo"] = maxi(combo, int(data.get("best_combo", 0)))
	data["runs"] = int(data.get("runs", 0)) + 1
	write_data(data)
	return is_record
