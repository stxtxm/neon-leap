extends Node
## Mise à jour in-app : interroge la dernière release GitHub, télécharge l'APK,
## vérifie son empreinte SHA-256 puis délègue l'installation au plugin Android.

signal update_available(version: String)
signal download_started
signal download_progress(ratio: float)
signal download_ready
signal install_permission_required
signal install_launched
signal install_cancelled
signal failed(message: String)

enum State { IDLE, CHECKING, DOWNLOADING, AVAILABLE, INSTALLING }

const REPO := "stxtxm/shorebreak-surfers"
const API_LATEST := "https://api.github.com/repos/%s/releases/latest" % REPO
const RELEASES_URL := "https://github.com/%s/releases/latest" % REPO
const PLUGIN_NAME := "NeonLeapUpdater"
const UPDATE_DIR := "user://updates"
const API_TIMEOUT := 12.0
const DOWNLOAD_TIMEOUT := 300.0

var state := State.IDLE
var latest_version := ""
var download_url := ""
var asset_size := 0
var asset_digest := ""
var release_url := ""
var downloaded_path := ""

var _api: HTTPRequest
var _download: HTTPRequest
var _check_silent := true
var _checked := false
var _last_ratio := -1.0
var _target_path := ""


func _ready() -> void:
	_api = HTTPRequest.new()
	_api.timeout = API_TIMEOUT
	_api.body_size_limit = 1 << 20
	_api.request_completed.connect(_on_api_completed)
	add_child(_api)

	_download = HTTPRequest.new()
	_download.timeout = DOWNLOAD_TIMEOUT
	_download.download_chunk_size = 64 * 1024
	_download.request_completed.connect(_on_download_completed)
	add_child(_download)


func _process(_delta: float) -> void:
	if state != State.DOWNLOADING or _download == null:
		return
	var total := _download.get_body_size()
	if total <= 0:
		total = asset_size
	if total <= 0:
		return
	var ratio := clampf(float(_download.get_downloaded_bytes()) / float(total), 0.0, 1.0)
	if absf(ratio - _last_ratio) >= 0.005 or ratio >= 1.0:
		_last_ratio = ratio
		download_progress.emit(ratio)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and state == State.INSTALLING:
		state = State.AVAILABLE
		install_cancelled.emit()


# ---------------------------------------------------------------- vérification


func check_for_update(silent := true) -> void:
	if not OS.has_feature("android"):
		return
	if state == State.CHECKING or state == State.DOWNLOADING or state == State.INSTALLING:
		return
	if _checked and silent:
		return
	_checked = true
	_check_silent = silent
	state = State.CHECKING

	var err := _api.request(API_LATEST, _api_headers())
	if err != OK:
		state = State.IDLE
		if not silent:
			failed.emit("Vérification impossible (%s)." % error_string(err))


func _on_api_completed(result: int, response_code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	if state != State.CHECKING:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		state = State.IDLE
		if not _check_silent:
			if response_code == 403:
				failed.emit("GitHub limite les vérifications. Réessayez plus tard.")
			elif response_code == 404:
				failed.emit("Aucune release publiée pour l'instant.")
			else:
				failed.emit("Vérification impossible (HTTP %d)." % response_code)
		return

	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		state = State.IDLE
		if not _check_silent:
			failed.emit("Réponse GitHub invalide.")
		return

	var release: Dictionary = parsed
	var version := normalize_version(str(release.get("tag_name", "")))
	if version.is_empty() or not is_newer(version, current_version()):
		state = State.IDLE
		return

	var asset := pick_apk_asset(release.get("assets", []))
	if asset.is_empty():
		state = State.IDLE
		if not _check_silent:
			failed.emit("La release ne contient aucun APK.")
		return

	latest_version = version
	download_url = str(asset.get("browser_download_url", ""))
	asset_size = int(asset.get("size", 0))
	var digest_value = asset.get("digest", "")
	asset_digest = "" if digest_value == null else str(digest_value)
	release_url = str(release.get("html_url", RELEASES_URL))

	if download_url.is_empty():
		state = State.IDLE
		if not _check_silent:
			failed.emit("Lien de téléchargement absent.")
		return

	state = State.AVAILABLE
	update_available.emit(latest_version)


# ---------------------------------------------------------------- téléchargement


func begin_update() -> void:
	if state == State.CHECKING or state == State.DOWNLOADING or state == State.INSTALLING:
		return
	if not OS.has_feature("android"):
		failed.emit("Les mises à jour in-app sont réservées à Android.")
		return
	if not downloaded_path.is_empty() and FileAccess.file_exists(downloaded_path):
		_install()
		return
	if download_url.is_empty():
		failed.emit("Aucune mise à jour prête.")
		return

	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(UPDATE_DIR)) != OK:
		failed.emit("Impossible de préparer le dossier de mise à jour.")
		return
	_clean_updates()

	_target_path = "%s/ShorebreakSurfers-%s.apk" % [UPDATE_DIR, latest_version.validate_filename()]
	downloaded_path = ""
	_last_ratio = -1.0
	state = State.DOWNLOADING
	download_started.emit()

	_download.download_file = _target_path
	var err := _download.request(download_url, _download_headers())
	if err != OK:
		state = State.AVAILABLE
		failed.emit("Téléchargement impossible (%s)." % error_string(err))


func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray,
		_body: PackedByteArray) -> void:
	if state != State.DOWNLOADING:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_remove_target()
		state = State.AVAILABLE
		failed.emit("Téléchargement échoué (HTTP %d)." % response_code)
		return

	var file := FileAccess.open(_target_path, FileAccess.READ)
	if file == null:
		_remove_target()
		state = State.AVAILABLE
		failed.emit("Fichier téléchargé introuvable.")
		return
	var length := file.get_length()
	file.close()

	if asset_size > 0 and length != asset_size:
		_remove_target()
		state = State.AVAILABLE
		failed.emit("Téléchargement incomplet (%d/%d octets)." % [length, asset_size])
		return

	if not asset_digest.is_empty():
		var expected := asset_digest.strip_edges().to_lower()
		if expected.begins_with("sha256:"):
			expected = expected.substr(7)
		if not expected.is_empty():
			var actual := FileAccess.get_sha256(_target_path).to_lower()
			if actual != expected:
				_remove_target()
				state = State.AVAILABLE
				failed.emit("Empreinte SHA-256 invalide. Téléchargement annulé.")
				return

	downloaded_path = _target_path
	state = State.AVAILABLE
	download_ready.emit()
	_install()


# ---------------------------------------------------------------- installation


func _install() -> void:
	if downloaded_path.is_empty() or not FileAccess.file_exists(downloaded_path):
		failed.emit("APK de mise à jour introuvable.")
		return
	if not Engine.has_singleton(PLUGIN_NAME):
		state = State.AVAILABLE
		failed.emit("Module d'installation absent de cette build.")
		return

	var plugin = Engine.get_singleton(PLUGIN_NAME)
	var result := str(plugin.installApk(ProjectSettings.globalize_path(downloaded_path)))
	match result:
		"ok":
			state = State.INSTALLING
			install_launched.emit()
		"permission":
			state = State.AVAILABLE
			install_permission_required.emit()
		_:
			state = State.AVAILABLE
			failed.emit("Installation impossible (%s)." % result)


func _remove_target() -> void:
	if _target_path.is_empty():
		return
	if FileAccess.file_exists(_target_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_target_path))
	downloaded_path = ""


func _clean_updates() -> void:
	var dir := DirAccess.open(UPDATE_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir():
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()


# ---------------------------------------------------------------- utilitaires


func _api_headers() -> PackedStringArray:
	return PackedStringArray([
		"Accept: application/vnd.github+json",
		"X-GitHub-Api-Version: 2022-11-28",
		"User-Agent: ShorebreakSurfers-Updater/%s" % current_version(),
	])


func _download_headers() -> PackedStringArray:
	return PackedStringArray([
		"Accept: application/octet-stream",
		"User-Agent: ShorebreakSurfers-Updater/%s" % current_version(),
	])


static func current_version() -> String:
	return normalize_version(str(ProjectSettings.get_setting("application/config/version", "0.0.0")))


static func normalize_version(value: String) -> String:
	var version := value.strip_edges()
	if version.begins_with("v") or version.begins_with("V"):
		version = version.substr(1)
	return version


static func version_parts(value: String) -> Array[int]:
	var core := value
	var cut := core.find("-")
	if cut >= 0:
		core = core.substr(0, cut)
	cut = core.find("+")
	if cut >= 0:
		core = core.substr(0, cut)

	var parts: Array[int] = []
	for piece in core.split(".", false):
		var digits := ""
		for i in piece.length():
			var c := piece[i]
			if c.is_valid_int():
				digits += c
			else:
				break
		parts.append(int(digits) if not digits.is_empty() else 0)
	while parts.size() < 3:
		parts.append(0)
	return parts


static func is_newer(candidate: String, current: String) -> bool:
	var a := version_parts(normalize_version(candidate))
	var b := version_parts(normalize_version(current))
	for i in range(maxi(a.size(), b.size())):
		var left := a[i] if i < a.size() else 0
		var right := b[i] if i < b.size() else 0
		if left != right:
			return left > right
	return false


static func pick_apk_asset(assets: Array) -> Dictionary:
	for entry in assets:
		if not (entry is Dictionary):
			continue
		var asset: Dictionary = entry
		if str(asset.get("state", "uploaded")) != "uploaded":
			continue
		if str(asset.get("name", "")).to_lower().ends_with(".apk"):
			return asset
	return {}
