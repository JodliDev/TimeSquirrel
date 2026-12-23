package at.jodlidev.timesquirrel.client

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Android starts the app with its last intent again when it is opened from the recent apps or restored.
        // The tap on a home screen widget was already handled then
        if (savedInstanceState != null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) {
            intent = Intent(Intent.ACTION_MAIN).setClass(this, MainActivity::class.java)
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BackgroundSyncWorker.listenToApp(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onNewIntent(intent: Intent) {
        // A tap on a widget while the app is in the recent apps, but was killed: Android restores the activity and calls
        // this before the Dart code listens for taps, which reads the intent of the activity when it starts
        setIntent(intent)
        super.onNewIntent(intent)
    }
}
