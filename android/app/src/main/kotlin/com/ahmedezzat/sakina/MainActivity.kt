package com.ahmedezzat.sakina

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity is a FlutterActivity that shares its engine with the
// background playback service, so audio keeps going when the app is closed.
class MainActivity : AudioServiceActivity() {
    private val sounds = AdhanSounds(this)
    private val files = TextFiles(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Lets the app redraw the home screen widget as soon as the times change.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "update") {
                    PrayerWidget.updateAll(applicationContext)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        // Choosing the user's own adhan recording.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/sounds")
            .setMethodCallHandler(sounds)
        // Restoring a backup.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/files")
            .setMethodCallHandler(files)
        // Magnetic declination, so the Qibla compass points from true north,
        // and whether there is a compass at all.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/compass")
            .setMethodCallHandler(Compass(applicationContext))
        // Whether battery saving may stop the adhan, and the screen to allow it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/battery")
            .setMethodCallHandler(BatteryCheck(applicationContext))
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!sounds.onActivityResult(requestCode, resultCode, data) &&
            !files.onActivityResult(requestCode, resultCode, data)
        ) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }
}
