@tool
extends EditorPlugin
## Fournit l'AAR du updater à l'export Android (Godot 4.2+, plugin v2).

var _export_plugin: AndroidExportPlugin


func _enter_tree() -> void:
	_export_plugin = AndroidExportPlugin.new()
	add_export_plugin(_export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(_export_plugin)
	_export_plugin = null


class AndroidExportPlugin extends EditorExportPlugin:
	const PLUGIN_NAME := "NeonLeapUpdater"
	const AAR_PATH := "neon_leap_updater/bin/NeonLeapUpdater.aar"

	func _supports_platform(platform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform, _debug) -> PackedStringArray:
		return PackedStringArray([AAR_PATH])

	func _get_name() -> String:
		return PLUGIN_NAME
