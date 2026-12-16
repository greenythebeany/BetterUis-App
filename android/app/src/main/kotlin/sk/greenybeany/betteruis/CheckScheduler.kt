package sk.greenybeany.betteruis

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock

/// The 5-minute UIS check (notifier.dart): an alarm that fires in Doze too,
/// exact when Android allows it. Each alarm sets the next one
/// (CheckReceiver) and starts CheckService, which runs the Dart check.
object CheckScheduler {
    const val ACTION = "sk.greenybeany.betteruis.CHECK"
    const val EXTRA_SOURCE = "source"
    const val INTERVAL_MS = 5 * 60 * 1000L

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    /// shared_preferences key "notify" (kNotifyPref), on by default.
    fun enabled(ctx: Context) = prefs(ctx).getBoolean("flutter.notify", true)

    private fun alarms(ctx: Context) = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun pending(ctx: Context): PendingIntent {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getBroadcast(
            ctx, 1, Intent(ctx, CheckReceiver::class.java).setAction(ACTION), flags
        )
    }

    fun canExact(ctx: Context) =
        Build.VERSION.SDK_INT < 31 || alarms(ctx).canScheduleExactAlarms()

    fun batteryUnrestricted(ctx: Context) =
        Build.VERSION.SDK_INT < 23 ||
            (ctx.getSystemService(Context.POWER_SERVICE) as PowerManager)
                .isIgnoringBatteryOptimizations(ctx.packageName)

    fun schedule(ctx: Context, delayMs: Long = INTERVAL_MS) {
        if (!enabled(ctx)) {
            cancel(ctx)
            return
        }
        val am = alarms(ctx)
        val at = SystemClock.elapsedRealtime() + delayMs
        val pi = pending(ctx)
        try {
            if (canExact(ctx)) {
                am.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi)
            } else {
                am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi)
            }
        } catch (e: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, pi)
        }
    }

    fun cancel(ctx: Context) = alarms(ctx).cancel(pending(ctx))

    fun start(ctx: Context, source: String) {
        val intent = Intent(ctx, CheckService::class.java).putExtra(EXTRA_SOURCE, source)
        try {
            if (Build.VERSION.SDK_INT >= 26) ctx.startForegroundService(intent) else ctx.startService(intent)
        } catch (e: Exception) {
            log(ctx, "kontrola sa nespustila: ${e.javaClass.simpleName}")
        }
    }

    /// Read by notifier.dart's next run into the check log ("millis|message").
    fun log(ctx: Context, message: String) {
        prefs(ctx).edit()
            .putString("flutter.notify.native", "${System.currentTimeMillis()}|$message")
            .apply()
    }
}
