package sk.greenybeany.betteruis

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// The check alarm (sets the next one first, then checks), and the system
/// events after which alarms have to be set again: restart, app update,
/// exact-alarm permission granted.
class CheckReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action == CheckScheduler.ACTION) {
            CheckScheduler.schedule(ctx)
            if (CheckScheduler.enabled(ctx)) CheckScheduler.start(ctx, "budík")
        } else {
            CheckScheduler.schedule(ctx, 60_000L)
        }
    }
}
