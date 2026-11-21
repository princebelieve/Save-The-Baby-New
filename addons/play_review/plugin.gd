@tool
extends EditorPlugin

var exporter := ReviewExport.new()

func _enter_tree() -> void:
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)

class ReviewExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "SaveTheBabyPlayReviews"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.google.android.play:review:2.0.2"])

	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		return '<meta-data android:name="org.godotengine.plugin.v2.PlayReview" android:value="com.savethebaby.review.PlayReviewPlugin" />'

	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if not features.has("android"):
			return
		var build_dir := str(get_option("gradle_build/gradle_build_directory"))
		if build_dir.is_empty():
			build_dir = "res://android/build"
		var target := build_dir.path_join("src/main/java/com/savethebaby/review")
		var error := DirAccess.make_dir_recursive_absolute(target)
		if error == OK:
			error = DirAccess.copy_absolute("res://addons/play_review/android/PlayReviewPlugin.java", target.path_join("PlayReviewPlugin.java"))
		if error != OK:
			push_error("Play Reviews: could not install Android source: " + error_string(error))
