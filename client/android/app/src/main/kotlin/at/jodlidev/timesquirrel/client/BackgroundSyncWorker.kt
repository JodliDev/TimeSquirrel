package at.jodlidev.timesquirrel.client

import android.content.Context
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Keep in sync with lib/background_sync/background_sync.dart */
private const val CHANNEL = "at.jodlidev.timesquirrel/background_sync"

/** Syncs with the server while the app is not running (see lib/background_sync/background_sync.dart) */
class BackgroundSyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    /** A failed sync is not retried before the next period */
    override suspend fun doWork(): Result = withContext(Dispatchers.Main) {
        if (BackgroundSyncEngine.sync(applicationContext)) Result.success() else Result.failure()
    }

    companion object {
        private const val WORK_NAME = "background_sync"
        private const val INTERVAL_HOURS = 6L

        /** Lets the app (its engine uses [messenger]) schedule and cancel the sync */
        fun listenToApp(context: Context, messenger: BinaryMessenger) {
            MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> schedule(context)
                    "cancel" -> WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
        }

        private fun schedule(context: Context) {
            val request = PeriodicWorkRequestBuilder<BackgroundSyncWorker>(INTERVAL_HOURS, TimeUnit.HOURS)
                // The app syncs itself when it is opened
                .setInitialDelay(INTERVAL_HOURS, TimeUnit.HOURS)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build()
            // UPDATE keeps the time of the next sync if it is scheduled already
            WorkManager.getInstance(context)
                .enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.UPDATE, request)
        }
    }
}

/**
 * The engine of [BackgroundSyncWorker], kept for the lifetime of the process (for the same reason as the one of
 * AddTaskActivity: the database isolate that is shared with the app may belong to it). Only used on the main thread.
 */
private object BackgroundSyncEngine {
    private const val ENTRYPOINT = "backgroundSyncMain"

    private var engine: FlutterEngine? = null
    /** Completed when the Dart code listens to the channel */
    private val readyChannel = CompletableDeferred<MethodChannel>()

    suspend fun sync(context: Context): Boolean {
        if (engine == null) create(context)
        val channel = readyChannel.await()
        val success = CompletableDeferred<Boolean>()
        channel.invokeMethod("sync", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                success.complete(result == true)
            }

            override fun error(code: String, message: String?, details: Any?) {
                success.complete(false)
            }

            override fun notImplemented() {
                success.complete(false)
            }
        })
        return success.await()
    }

    private fun create(context: Context) {
        val engine = FlutterEngine(context)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            if (call.method == "ready") readyChannel.complete(channel)
            result.success(null)
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(FlutterInjector.instance().flutterLoader().findAppBundlePath(), ENTRYPOINT),
        )
        this.engine = engine
    }
}
