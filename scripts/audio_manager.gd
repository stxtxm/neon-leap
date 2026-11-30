extends Node
## Musique bouclée + pool de lecteurs pour les SFX.

const PATHS := {
	"jump": "res://audio/jump.wav",
	"double_jump": "res://audio/double_jump.wav",
	"land": "res://audio/land.wav",
	"coin": "res://audio/coin.wav",
	"hit": "res://audio/hit.wav",
	"slide": "res://audio/slide.wav",
	"rush": "res://audio/rush.wav",
	"ui": "res://audio/ui.wav",
	"record": "res://audio/record.wav",
}
const MUSIC_PATH := "res://audio/music.wav"
const POOL_SIZE := 12
const MUSIC_VOLUME := -8.0
const MUSIC_DUCKED := -15.0

var streams: Dictionary = {}
var players: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var next_player := 0
var muted := false
var ducked := false


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for key in PATHS:
		if ResourceLoader.exists(PATHS[key]):
			streams[key] = load(PATHS[key])
	for i in POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.volume_db = -4.0
		add_child(player)
		players.append(player)
	if ResourceLoader.exists(MUSIC_PATH):
		music = AudioStreamPlayer.new()
		music.volume_db = MUSIC_VOLUME
		music.stream = _looped_music(load(MUSIC_PATH))
		add_child(music)
		music.play()


func _looped_music(stream: AudioStream) -> AudioStream:
	var wav := stream as AudioStreamWAV
	if wav != null:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var bytes := 1
		if wav.format == AudioStreamWAV.FORMAT_16_BITS:
			bytes = 2
		elif wav.format == AudioStreamWAV.FORMAT_IMA_ADPCM:
			bytes = 1
		var channels := 2 if wav.stereo else 1
		wav.loop_end = wav.data.size() / maxi(1, bytes * channels)
	return stream


func play_sfx(key: String, pitch: float = 1.0, volume_db: float = -4.0) -> void:
	if muted or not streams.has(key) or players.is_empty():
		return
	var player := players[next_player]
	next_player = (next_player + 1) % players.size()
	player.stop()
	player.stream = streams[key]
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.volume_db = volume_db
	player.play()


func stop_all() -> void:
	for player in players:
		player.stop()
	if music != null:
		music.stop()


func _exit_tree() -> void:
	stop_all()


func set_muted(value: bool) -> void:
	muted = value
	AudioServer.set_bus_mute(0, muted)


func duck_music(value: bool) -> void:
	ducked = value
	if music != null:
		music.volume_db = MUSIC_DUCKED if ducked else MUSIC_VOLUME


func restart_music() -> void:
	if music != null:
		music.play()
