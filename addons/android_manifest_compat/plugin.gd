@tool
extends EditorPlugin

var exporter := ManifestCompatibilityExport.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)

class ManifestCompatibilityExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "SaveTheBabyManifestCompatibility"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_manifest_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		return '<uses-feature android:name="android.hardware.screen.portrait" android:required="false" />'
