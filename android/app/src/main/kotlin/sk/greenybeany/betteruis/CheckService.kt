package sk.greenybeany.betteruis

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/// Runs one UIS check (notifier.dart checkEntrypoint) in its own Flutter
/// engine, as a short foreground service so it can't be cut off midway.
/// Its notification sits in a silent channel and Android shows it only if
/// the check takes longer than ~10 s.
class CheckService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var wake: PowerManager.WakeLock? = null
    private var running = false
    private val timeout = Runnable { finish("kontrola prekročila ${TIMEOUT_MS / 1000} s") }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        try {
            goForeground()
        } catch (e: Exception) {
            CheckScheduler.log(this, "služba sa nespustila: ${e.javaClass.simpleName}")
            stopSelf()
            return START_NOT_STICKY
        }
        if (running) return START_NOT_STICKY
        running = true
        wake = (getSystemService(POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "betteruis:check")
            .apply { acquire(TIMEOUT_MS + 10_000L) }
        handler.postDelayed(timeout, TIMEOUT_MS)
        val source = intent?.getStringExtra(CheckScheduler.EXTRA_SOURCE) ?: "budík"
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationCompleteAsync(applicationContext, null, handler) {
            if (!running) return@ensureInitializationCompleteAsync
            val e = FlutterEngine(applicationContext)
            engine = e
            MethodChannel(e.dartExecutor.binaryMessenger, "betteruis/check")
                .setMethodCallHandler { call, result ->
                    if (call.method == "done") {
                        result.success(null)
                        handler.post { finish(null) }
                    } else {
                        result.notImplemented()
                    }
                }
            e.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:betteruis/src/notifier.dart",
                    "checkEntrypoint"
                ),
                listOf(source)
            )
        }
        return START_NOT_STICKY
    }

    private fun goForeground() {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Kontrola na pozadí", NotificationManager.IMPORTANCE_MIN)
                    .apply { setShowBadge(false) }
            )
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        builder.setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Kontrola UIS")
            .setOngoing(true)
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_DEFERRED)
        }
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION_ID, builder.build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE)
        } else {
            startForeground(NOTIFICATION_ID, builder.build())
        }
    }

    /// Android 14+: a short service gets ~3 minutes.
    override fun onTimeout(startId: Int) {
        finish("systém ukončil kontrolu (časový limit)")
    }

    private fun finish(problem: String?) {
        if (problem != null) CheckScheduler.log(this, problem)
        running = false
        handler.removeCallbacks(timeout)
        engine?.destroy()
        engine = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        if (Build.VERSION.SDK_INT >= 24) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    override fun onDestroy() {
        if (running) finish(null)
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "check"
        private const val NOTIFICATION_ID = 7301
        private const val TIMEOUT_MS = 120_000L
    }
}
