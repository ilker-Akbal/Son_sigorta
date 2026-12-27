@tool
extends EditorPlugin

var bridge := AndroidAds.new()

func _enter_tree() -> void:
	add_export_plugin(bridge)

func _exit_tree() -> void:
	remove_export_plugin(bridge)


class AndroidAds extends EditorExportPlugin:
	const SAMPLE_APP := "ca-app-pub-3940256099942544~3347511713"
	const APPLICATION := "ca-app-pub-6107626869594815~7993299685"
	const JAVA_DIR := "res://android/build/src/main/java/com/sonsigorta/ads/"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_name() -> String:
		return "SonAds"

	# Compile with the installed Godot Gradle template and its own exact Godot AAR.
	# Neither a second Gradle distribution nor a binary plugin needs to be committed.
	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if not features.has("android"):
			return
		var error := DirAccess.make_dir_recursive_absolute(JAVA_DIR)
		if error == OK:
			error = DirAccess.copy_absolute("res://addons/SonAds/native/SonAds.java", JAVA_DIR + "SonAds.java")
		if error != OK:
			push_error("SonAds Java source unavailable: " + error_string(error))

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([
			"com.google.android.gms:play-services-ads:25.6.0",
			"com.google.android.ump:user-messaging-platform:4.0.0"
		])

	func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, debug: bool) -> String:
		return """
		<meta-data android:name="org.godotengine.plugin.v2.SonAds" android:value="com.sonsigorta.ads.SonAds" />
		<meta-data android:name="com.google.android.gms.ads.APPLICATION_ID" android:value="%s" />
		<meta-data android:name="com.google.android.gms.ads.DELAY_APP_MEASUREMENT_INIT" android:value="true" />
		""" % (SAMPLE_APP if debug else APPLICATION)
