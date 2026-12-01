extends Node
## Outil de dev : charge Main.tscn, démarre une partie puis capture le
## viewport en PNG et affiche la position écran du runner.
## Usage : xvfb-run -a tools/godot --path . res://tests/screenshot.tscn

const MainScene = preload("res://scenes/Main.tscn")

var _main: Node
var _phase := 0
var _t := 0.0


func _ready() -> void:
	_main = MainScene.instantiate()
	add_child(_main)


func _process(delta: float) -> void:
	_t += delta
	match _phase:
		0:
			if _t > 1.0:
				_main.start_game()
				_phase = 1
				_t = 0.0
		1:
			if _t > 3.0:
				var img := get_viewport().get_texture().get_image()
				img.save_png("user://screenshot_gameplay.png")
				var cam: Camera3D = _main.camera
				print("runner screen=", cam.unproject_position(_main.runner.global_position))
				print("state=", _main.state, " dist=", _main.distance)
				get_tree().quit()
