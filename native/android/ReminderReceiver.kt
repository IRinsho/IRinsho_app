package xyz.irinsho.irinsho_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

class ReminderReceiver : BroadcastReceiver() {
    companion object {
        private const val CHANNEL = "weekly_watch"
        private fun prefs(context: Context) = context.getSharedPreferences("watch_alarms", Context.MODE_PRIVATE)
        private fun intent(context: Context, id: Int): PendingIntent = PendingIntent.getBroadcast(
            context, id, Intent(context, ReminderReceiver::class.java).setAction("watch." + id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

        fun schedule(context: Context, data: JSONObject, persist: Boolean = true) {
            val id = data.getInt("id")
            val zone = data.optString("zone")
            val calendar = Calendar.getInstance(if (zone == "设备本地时区") TimeZone.getDefault() else TimeZone.getTimeZone(zone))
            val weekday = data.getInt("weekday").coerceIn(1, 7) % 7 + 1
            calendar.set(Calendar.DAY_OF_WEEK, weekday)
            calendar.set(Calendar.HOUR_OF_DAY, data.getInt("hour").coerceIn(0, 23))
            calendar.set(Calendar.MINUTE, data.getInt("minute").coerceIn(0, 59))
            calendar.set(Calendar.SECOND, 0)
            calendar.set(Calendar.MILLISECOND, 0)
            while (calendar.timeInMillis <= System.currentTimeMillis()) calendar.add(Calendar.DAY_OF_YEAR, 7)
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, calendar.timeInMillis, intent(context, id))
            if (persist) prefs(context).edit().putString(id.toString(), data.toString()).apply()
        }

        fun cancel(context: Context, id: Int) {
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarms.cancel(intent(context, id))
            prefs(context).edit().remove(id.toString()).apply()
        }
    }

    override fun onReceive(context: Context, incoming: Intent) {
        if (incoming.action == Intent.ACTION_BOOT_COMPLETED || incoming.action == Intent.ACTION_TIMEZONE_CHANGED) {
            for (raw in prefs(context).all.values) {
                try { schedule(context, JSONObject(raw as String), false) } catch (_: Exception) {}
            }
            return
        }
        val id = incoming.action?.removePrefix("watch.")?.toIntOrNull() ?: return
        val data = try { JSONObject(prefs(context).getString(id.toString(), null) ?: return) } catch (_: Exception) { return }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "追番提醒", NotificationManager.IMPORTANCE_DEFAULT))
        val open = PendingIntent.getActivity(context, id, Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL) else Notification.Builder(context)
        try {
            manager.notify(id, builder.setSmallIcon(context.applicationInfo.icon)
                .setContentTitle(data.optString("title")).setContentText("本周放送提醒")
                .setContentIntent(open).setAutoCancel(true).build())
        } catch (_: SecurityException) {}
        try { schedule(context, data, false) } catch (_: Exception) {}
    }
}
